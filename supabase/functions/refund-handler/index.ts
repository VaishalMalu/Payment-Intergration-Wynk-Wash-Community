import { adminClient, requireUser } from '../_shared/auth.ts';
import { handleOptions, jsonResponse } from '../_shared/cors.ts';

const RAZORPAY_BASE = 'https://api.razorpay.com/v1';

Deno.serve(async (req) => {
  const opt = handleOptions(req);
  if (opt) return opt;

  try {
    const user = await requireUser(req);
    const supabase = adminClient();

    const { payment_transaction_id, amount, reason } = await req.json();
    if (!payment_transaction_id) {
      return jsonResponse({ error: 'payment_transaction_id required' }, 400);
    }

    const { data: tx, error: txErr } = await supabase
      .from('payment_transactions')
      .select('*')
      .eq('id', payment_transaction_id)
      .eq('user_id', user.id)
      .maybeSingle();
    if (txErr) throw txErr;
    if (!tx) return jsonResponse({ error: 'Transaction not found' }, 404);
    if (!tx.provider_payment_id) {
      return jsonResponse({ error: 'No payment to refund' }, 422);
    }
    if (tx.status === 'refunded') {
      return jsonResponse({ error: 'Already refunded', duplicate: true }, 409);
    }

    const keyId = Deno.env.get('RAZORPAY_KEY_ID')!;
    const keySecret = Deno.env.get('RAZORPAY_KEY_SECRET')!;
    const auth = 'Basic ' + btoa(`${keyId}:${keySecret}`);

    const refundAmount = amount ?? tx.amount;
    const res = await fetch(`${RAZORPAY_BASE}/payments/${tx.provider_payment_id}/refund`, {
      method: 'POST',
      headers: {
        Authorization: auth,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        amount: refundAmount,
        notes: { reason: reason ?? 'customer_request', user_id: user.id },
      }),
    });

    const refundData = await res.json();
    if (!res.ok) {
      throw new Error(refundData?.error?.description ?? 'Refund failed');
    }

    await supabase
      .from('payment_transactions')
      .update({
        status: 'refunded',
        raw_response: { ...(tx.raw_response as object ?? {}), refund: refundData },
        updated_at: new Date().toISOString(),
      })
      .eq('id', tx.id);

    if (tx.subscription_id) {
      await supabase
        .from('community_subscriptions')
        .update({ status: 'cancelled', payment_status: 'refunded' })
        .eq('id', tx.subscription_id);
    }

    await supabase.from('payment_logs').insert({
      user_id: user.id,
      event: 'refund',
      status: 'success',
      payload: { payment_transaction_id, refund: refundData },
    });

    return jsonResponse({ success: true, refund: refundData });
  } catch (e) {
    const message = e instanceof Error ? e.message : 'Unknown error';
    return jsonResponse({ error: message }, message === 'Unauthorized' ? 401 : 500);
  }
});
