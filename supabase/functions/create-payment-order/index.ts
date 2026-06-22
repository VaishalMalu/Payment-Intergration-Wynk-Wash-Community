import { adminClient, assertRateLimit, requireUser } from '../_shared/auth.ts';
import { handleOptions, jsonResponse } from '../_shared/cors.ts';
import { createRazorpayOrder, publicKeyId } from '../_shared/razorpay.ts';
import { resolvePlanAmount } from '../_shared/subscription.ts';
import { resolveCommunityUser } from '../_shared/user-profile.ts';

interface CreateOrderBody {
  plan_type: string;
  duration_months: number;
  vehicle_id?: string;
  purpose?: string;
  email?: string;
  contact?: string;
  user_id?: string;
  phone?: string;
}

Deno.serve(async (req) => {
  const opt = handleOptions(req);
  if (opt) return opt;

  try {
    const authHeader = req.headers.get('Authorization') ?? '';
    const token = authHeader.replace('Bearer ', '');
    const user = await requireUser(req);
    const supabase = adminClient();
    await assertRateLimit(supabase, user.id, 'create_order');

    const body = (await req.json()) as CreateOrderBody;
    const {
      plan_type,
      duration_months,
      vehicle_id,
      purpose = 'subscription',
      email,
      contact,
      user_id: bodyUserId,
      phone: bodyPhone,
    } = body;

    if (!plan_type || !duration_months || ![1, 3, 6].includes(duration_months)) {
      return jsonResponse({ error: 'Invalid plan_type or duration_months' }, 400);
    }

    const profile = await resolveCommunityUser(supabase, user.id, token, {
      userId: bodyUserId,
      phone: bodyPhone,
      vehicleId: vehicle_id,
    });

    if (!profile?.apartment_id) {
      return jsonResponse({
        error: 'No apartment linked to your account. Please complete your profile or re-add your vehicle.',
      }, 422);
    }

    const effectiveUserId = profile.id;

    const { count: priorSubs } = await supabase
      .from('community_subscriptions')
      .select('*', { count: 'exact', head: true })
      .eq('user_id', effectiveUserId);

    const isTrialEligible = (priorSubs ?? 0) === 0;
    const amount = await resolvePlanAmount(supabase, plan_type, duration_months, isTrialEligible);

    const receipt = `wynk_${effectiveUserId.slice(0, 8)}_${Date.now()}`.slice(0, 40);
    const idempotencyKey = req.headers.get('x-idempotency-key') ?? crypto.randomUUID();

    const order = await createRazorpayOrder({
      amount,
      currency: 'INR',
      receipt,
      notes: {
        user_id: effectiveUserId,
        plan_type,
        duration_months: String(duration_months),
        apartment_id: profile.apartment_id,
        purpose,
        ...(vehicle_id ? { vehicle_id } : {}),
      },
    });

    const orderId = order.id as string;

    const { error: txErr } = await supabase.from('payment_transactions').insert({
      user_id: effectiveUserId,
      provider: 'razorpay',
      provider_order_id: orderId,
      amount,
      currency: 'INR',
      status: 'pending',
      purpose,
      email: email ?? profile.email ?? user.email,
      contact: contact ?? profile.phone,
      idempotency_key: idempotencyKey,
      metadata: {
        plan_type,
        duration_months,
        vehicle_id: vehicle_id ?? null,
        apartment_id: profile.apartment_id,
        is_trial: isTrialEligible,
        auth_user_id: user.id,
      },
      raw_response: order,
    });
    if (txErr) throw txErr;

    await supabase.from('payment_logs').insert({
      user_id: effectiveUserId,
      event: 'create_order',
      status: 'success',
      device: req.headers.get('x-client-device'),
      payload: { order_id: orderId, amount, plan_type, duration_months },
    });

    return jsonResponse({
      order_id: orderId,
      amount,
      currency: 'INR',
      key: publicKeyId(),
      receipt,
      prefill: {
        email: email ?? profile.email ?? user.email ?? '',
        contact: contact ?? profile.phone ?? '',
        name: profile.name ?? '',
      },
    });
  } catch (e) {
    const message = e instanceof Error ? e.message : 'Unknown error';
    const status = message === 'Unauthorized' ? 401 : message.includes('Rate limit') ? 429 : 500;
    return jsonResponse({ error: message }, status);
  }
});
