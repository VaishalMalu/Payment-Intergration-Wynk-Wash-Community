import { adminClient } from '../_shared/auth.ts';
import { jsonResponse } from '../_shared/cors.ts';
import { fetchRazorpayPayment, verifyWebhookSignature } from '../_shared/razorpay.ts';

Deno.serve(async (req) => {
  if (req.method !== 'POST') {
    return jsonResponse({ error: 'Method not allowed' }, 405);
  }

  try {
    const rawBody = await req.text();
    const signature = req.headers.get('x-razorpay-signature') ?? '';

    const valid = await verifyWebhookSignature(rawBody, signature);
    if (!valid) {
      return jsonResponse({ error: 'Invalid webhook signature' }, 401);
    }

    const payload = JSON.parse(rawBody) as {
      event: string;
      payload: {
        payment?: { entity: Record<string, unknown> };
        order?: { entity: Record<string, unknown> };
        refund?: { entity: Record<string, unknown> };
      };
    };

    const eventType = payload.event;
    const eventId =
      (payload.payload.payment?.entity?.id as string) ??
      (payload.payload.order?.entity?.id as string) ??
      `${eventType}_${Date.now()}`;

    const supabase = adminClient();

    const { error: dedupeErr } = await supabase.from('payment_webhook_events').insert({
      provider: 'razorpay',
      event_id: eventId,
      event_type: eventType,
      payload: payload as unknown as Record<string, unknown>,
    });
    if (dedupeErr?.code === '23505') {
      return jsonResponse({ received: true, duplicate: true });
    }
    if (dedupeErr) throw dedupeErr;

    const paymentEntity = payload.payload.payment?.entity;
    const orderEntity = payload.payload.order?.entity;

    if (['payment.authorized', 'payment.captured', 'order.paid'].includes(eventType)) {
      const paymentId = paymentEntity?.id as string | undefined;
      const orderId =
        (paymentEntity?.order_id as string | undefined) ??
        (orderEntity?.id as string | undefined);

      if (paymentId && orderId) {
        let payment = paymentEntity;
        if (!payment?.status) {
          payment = await fetchRazorpayPayment(paymentId);
        }

        const status = payment.status as string;
        const txStatus = status === 'captured' ? 'captured' : status === 'authorized' ? 'authorized' : 'failed';

        await supabase
          .from('payment_transactions')
          .update({
            provider_payment_id: paymentId,
            status: txStatus,
            raw_response: payment,
            updated_at: new Date().toISOString(),
          })
          .eq('provider_order_id', orderId);

        if (txStatus === 'captured' || txStatus === 'authorized') {
          const { data: tx } = await supabase
            .from('payment_transactions')
            .select('subscription_id, user_id')
            .eq('provider_order_id', orderId)
            .maybeSingle();

          if (tx?.subscription_id) {
            await supabase
              .from('community_subscriptions')
              .update({
                status: 'active',
                payment_status: txStatus,
                provider_payment_id: paymentId,
                payment_id: paymentId,
                verified_at: new Date().toISOString(),
                paid_at: new Date().toISOString(),
              })
              .eq('id', tx.subscription_id)
              .eq('status', 'pending_payment');
          }

          await supabase.from('payment_logs').insert({
            user_id: tx?.user_id ?? null,
            event: `webhook_${eventType}`,
            status: 'processed',
            payload: { payment_id: paymentId, order_id: orderId },
          });
        }
      }
    }

    if (eventType === 'payment.failed') {
      const orderId = paymentEntity?.order_id as string | undefined;
      if (orderId) {
        await supabase
          .from('payment_transactions')
          .update({ status: 'failed', updated_at: new Date().toISOString() })
          .eq('provider_order_id', orderId);
      }
    }

    if (eventType === 'refund.created') {
      const refund = payload.payload.refund?.entity;
      const paymentId = refund?.payment_id as string | undefined;
      if (paymentId) {
        await supabase
          .from('payment_transactions')
          .update({ status: 'refunded', updated_at: new Date().toISOString() })
          .eq('provider_payment_id', paymentId);

        const { data: tx } = await supabase
          .from('payment_transactions')
          .select('subscription_id')
          .eq('provider_payment_id', paymentId)
          .maybeSingle();

        if (tx?.subscription_id) {
          await supabase
            .from('community_subscriptions')
            .update({ status: 'cancelled', payment_status: 'refunded' })
            .eq('id', tx.subscription_id);
        }
      }
    }

    return jsonResponse({ received: true });
  } catch (e) {
    const message = e instanceof Error ? e.message : 'Unknown error';
    return jsonResponse({ error: message }, 500);
  }
});
