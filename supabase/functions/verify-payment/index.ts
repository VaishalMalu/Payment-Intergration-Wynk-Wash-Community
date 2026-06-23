import { adminClient, assertRateLimit, requireUser } from '../_shared/auth.ts';
import { handleOptions, jsonResponse } from '../_shared/cors.ts';
import {
  fetchRazorpayPayment,
  verifyPaymentSignature,
} from '../_shared/razorpay.ts';
import {
  addMonths,
  buildWashDays,
  computeStartDate,
  formatDate,
  insertWashDays,
  washIntervalDays,
} from '../_shared/subscription.ts';

interface VerifyBody {
  razorpay_payment_id: string;
  razorpay_order_id: string;
  razorpay_signature: string;
  plan_type: string;
  duration_months: number;
  vehicle_id?: string;
}

Deno.serve(async (req) => {
  const opt = handleOptions(req);
  if (opt) return opt;

  try {
    const user = await requireUser(req);
    const supabase = adminClient();
    await assertRateLimit(supabase, user.id, 'verify_payment', 5);

    const body = (await req.json()) as VerifyBody;
    const {
      razorpay_payment_id,
      razorpay_order_id,
      razorpay_signature,
      plan_type,
      duration_months,
      vehicle_id,
    } = body;

    if (!razorpay_payment_id || !razorpay_order_id || !razorpay_signature) {
      return jsonResponse({ error: 'Missing payment verification fields' }, 400);
    }

    // Idempotency — return existing result if already verified
    const { data: existingTx } = await supabase
      .from('payment_transactions')
      .select('*, community_subscriptions:subscription_id(*)')
      .eq('provider_payment_id', razorpay_payment_id)
      .maybeSingle();

    if (existingTx?.status === 'captured' && existingTx.subscription_id) {
      const { data: sub } = await supabase
        .from('community_subscriptions')
        .select('*')
        .eq('id', existingTx.subscription_id)
        .single();
      return jsonResponse({
        success: true,
        duplicate: true,
        subscription: sub,
        payment_transaction_id: existingTx.id,
      });
    }

    const signatureValid = await verifyPaymentSignature(
      razorpay_order_id,
      razorpay_payment_id,
      razorpay_signature,
    );
    if (!signatureValid) {
      await supabase.from('payment_logs').insert({
        user_id: user.id,
        event: 'verify_payment',
        status: 'invalid_signature',
        payload: { razorpay_order_id, razorpay_payment_id },
      });
      return jsonResponse({ error: 'Invalid payment signature' }, 400);
    }

    const payment = await fetchRazorpayPayment(razorpay_payment_id);
    const paymentStatus = payment.status as string;
    const paymentAmount = payment.amount as number;
    const paymentCurrency = payment.currency as string;
    const paymentOrderId = payment.order_id as string;

    if (paymentOrderId !== razorpay_order_id) {
      return jsonResponse({ error: 'Order ID mismatch' }, 400);
    }
    if (!['authorized', 'captured'].includes(paymentStatus)) {
      return jsonResponse({ error: `Payment not successful: ${paymentStatus}` }, 402);
    }
    if (paymentCurrency !== 'INR') {
      return jsonResponse({ error: 'Invalid currency' }, 400);
    }

    const { data: pendingTx, error: txLookupErr } = await supabase
      .from('payment_transactions')
      .select('*')
      .eq('provider_order_id', razorpay_order_id)
      .maybeSingle();
    if (txLookupErr) throw txLookupErr;
    if (!pendingTx) {
      return jsonResponse({ error: 'Payment order not found' }, 404);
    }

    const effectiveUserId = pendingTx.user_id as string;
    const metaAuth = (pendingTx.metadata as Record<string, unknown>)?.auth_user_id as string | undefined;
    if (effectiveUserId !== user.id && metaAuth !== user.id) {
      return jsonResponse({ error: 'Payment order not found' }, 404);
    }
    if (paymentAmount !== pendingTx.amount) {
      return jsonResponse({ error: 'Amount mismatch' }, 400);
    }

    const finishVerified = async (
      subscription: Record<string, unknown>,
      duplicate = false,
      extended = false,
      washDaysGenerated = 0,
      txUpdated?: Record<string, unknown>,
    ) => jsonResponse({
      success: true,
      duplicate,
      extended,
      subscription,
      payment_transaction: txUpdated ?? pendingTx,
      wash_days_generated: washDaysGenerated,
    });

    if (pendingTx.subscription_id) {
      const { data: linkedSub } = await supabase
        .from('community_subscriptions')
        .select('*')
        .eq('id', pendingTx.subscription_id as string)
        .maybeSingle();
      if (linkedSub) {
        return finishVerified(linkedSub, true);
      }
    }

    const { data: orderSub } = await supabase
      .from('community_subscriptions')
      .select('*')
      .eq('provider_order_id', razorpay_order_id)
      .maybeSingle();
    if (orderSub) {
      await supabase
        .from('payment_transactions')
        .update({
          subscription_id: orderSub.id,
          provider_payment_id: razorpay_payment_id,
          provider_signature: razorpay_signature,
          status: paymentStatus === 'captured' ? 'captured' : 'authorized',
          updated_at: new Date().toISOString(),
        })
        .eq('id', pendingTx.id);
      return finishVerified(orderSub, true);
    }

    const meta = (pendingTx.metadata ?? {}) as Record<string, unknown>;
    const resolvedPlanType = (meta.plan_type as string) ?? plan_type;
    const resolvedDuration = Number(meta.duration_months ?? duration_months);
    const resolvedVehicleId = (meta.vehicle_id as string | null) ?? vehicle_id ?? null;
    const apartmentId = meta.apartment_id as string;

    const intervalDays = washIntervalDays(resolvedPlanType);

    // Check for active subscription to extend
    let activeQuery = supabase
      .from('community_subscriptions')
      .select('*')
      .eq('user_id', effectiveUserId)
      .eq('status', 'active')
      .order('end_date', { ascending: false })
      .limit(1);

    if (resolvedVehicleId) {
      activeQuery = activeQuery.eq('vehicle_id', resolvedVehicleId);
    }

    const { data: activeSubs } = await activeQuery;
    let activeSub = activeSubs?.[0] ?? null;
    if (activeSub?.provider_order_id === razorpay_order_id ||
        activeSub?.provider_payment_id === razorpay_payment_id) {
      activeSub = null;
    }

    let subscription;
    let washDaysGenerated = 0;

    if (activeSub) {
      const currentEnd = new Date(activeSub.end_date as string);
      const extensionStart = currentEnd > new Date() ? currentEnd : new Date();
      const newEnd = addMonths(extensionStart, resolvedDuration);
      const extensionWashDays = buildWashDays(extensionStart, newEnd, intervalDays);

      const { data: updated, error: updErr } = await supabase
        .from('community_subscriptions')
        .update({
          end_date: formatDate(newEnd),
          duration_months: resolvedDuration,
          total_washes: (activeSub.total_washes as number) + extensionWashDays.length,
          amount_paid: (activeSub.amount_paid as number ?? 0) + paymentAmount,
          price_paid: ((activeSub.price_paid as number ?? 0) + paymentAmount / 100),
          payment_provider: 'razorpay',
          provider_order_id: razorpay_order_id,
          provider_payment_id: razorpay_payment_id,
          provider_signature: razorpay_signature,
          payment_status: paymentStatus === 'captured' ? 'captured' : 'authorized',
          payment_id: razorpay_payment_id,
          payment_order_id: razorpay_order_id,
          verified_at: new Date().toISOString(),
          paid_at: new Date().toISOString(),
          status: 'active',
          metadata: {
            ...(activeSub.metadata as Record<string, unknown> ?? {}),
            last_extension: {
              at: new Date().toISOString(),
              months: resolvedDuration,
              payment_id: razorpay_payment_id,
            },
          },
          updated_at: new Date().toISOString(),
        })
        .eq('id', activeSub.id)
        .select()
        .single();
      if (updErr) throw updErr;
      subscription = updated;
      try {
        await insertWashDays(supabase, activeSub.id as string, extensionWashDays);
        washDaysGenerated = extensionWashDays.length;
      } catch (washErr) {
        console.error('wash_days_extension_failed', washErr);
      }
    } else {
      const startDate = computeStartDate(resolvedPlanType);
      const endDate = addMonths(startDate, resolvedDuration);
      const washDays = buildWashDays(startDate, endDate, intervalDays);

      const durationLabel =
        resolvedDuration === 1 ? 'monthly' :
        resolvedDuration === 3 ? 'quarterly' : 'biannual';

      const { data: created, error: createErr } = await supabase
        .from('community_subscriptions')
        .insert({
          user_id: effectiveUserId,
          apartment_id: apartmentId,
          plan_type: resolvedPlanType,
          duration: durationLabel,
          duration_months: resolvedDuration,
          start_date: formatDate(startDate),
          end_date: formatDate(endDate),
          status: 'active',
          total_washes: washDays.length,
          washes_used: 0,
          price_paid: paymentAmount / 100,
          amount_paid: paymentAmount,
          payment_provider: 'razorpay',
          provider_order_id: razorpay_order_id,
          provider_payment_id: razorpay_payment_id,
          provider_signature: razorpay_signature,
          payment_status: paymentStatus === 'captured' ? 'captured' : 'authorized',
          payment_id: razorpay_payment_id,
          payment_order_id: razorpay_order_id,
          verified_at: new Date().toISOString(),
          paid_at: new Date().toISOString(),
          ...(resolvedVehicleId ? { vehicle_id: resolvedVehicleId } : {}),
          metadata: { created_via: 'verify-payment', plan_type: resolvedPlanType },
        })
        .select()
        .single();
      if (createErr) {
        if (createErr.code === '23505') {
          const { data: dupSub } = await supabase
            .from('community_subscriptions')
            .select('*')
            .eq('provider_order_id', razorpay_order_id)
            .maybeSingle();
          if (dupSub) {
            subscription = dupSub;
          } else {
            throw createErr;
          }
        } else {
          throw createErr;
        }
      } else {
        subscription = created;
        try {
          await insertWashDays(supabase, created!.id as string, washDays);
          washDaysGenerated = washDays.length;
        } catch (washErr) {
          console.error('wash_days_create_failed', washErr);
        }
      }
    }

    const { data: txUpdated, error: txUpdErr } = await supabase
      .from('payment_transactions')
      .update({
        subscription_id: subscription.id,
        provider_payment_id: razorpay_payment_id,
        provider_signature: razorpay_signature,
        status: paymentStatus === 'captured' ? 'captured' : 'authorized',
        payment_method: payment.method as string ?? null,
        raw_response: payment,
        updated_at: new Date().toISOString(),
      })
      .eq('id', pendingTx.id)
      .select()
      .single();
    if (txUpdErr) throw txUpdErr;

    await supabase.from('payment_logs').insert({
      user_id: effectiveUserId,
      event: 'verify_payment',
      status: 'success',
      payload: {
        subscription_id: subscription.id,
        payment_id: razorpay_payment_id,
        order_id: razorpay_order_id,
        wash_days_generated: washDaysGenerated,
        extended: !!activeSub,
      },
    });

    return jsonResponse({
      success: true,
      subscription,
      payment_transaction: txUpdated,
      wash_days_generated: washDaysGenerated,
      extended: !!activeSub,
    });
  } catch (e) {
    console.error('Edge Function Crash:', e); const message = e instanceof Error ? e.message : (e as any).message || JSON.stringify(e) || 'Unknown error';
    const status = message === 'Unauthorized' ? 401 : 500;
    return jsonResponse({ error: message }, status);
  }
});
