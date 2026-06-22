import { adminClient, requireUser } from '../_shared/auth.ts';
import { handleOptions, jsonResponse } from '../_shared/cors.ts';

Deno.serve(async (req) => {
  const opt = handleOptions(req);
  if (opt) return opt;

  try {
    const user = await requireUser(req);
    const supabase = adminClient();

    const url = new URL(req.url);
    const limit = Math.min(parseInt(url.searchParams.get('limit') ?? '20', 10), 100);
    const offset = parseInt(url.searchParams.get('offset') ?? '0', 10);

    const { data, error, count } = await supabase
      .from('payment_transactions')
      .select(
        'id, subscription_id, provider, provider_order_id, provider_payment_id, amount, currency, payment_method, status, purpose, email, contact, metadata, created_at, updated_at',
        { count: 'exact' },
      )
      .eq('user_id', user.id)
      .order('created_at', { ascending: false })
      .range(offset, offset + limit - 1);

    if (error) throw error;

    return jsonResponse({
      transactions: data ?? [],
      total: count ?? 0,
      limit,
      offset,
    });
  } catch (e) {
    const message = e instanceof Error ? e.message : 'Unknown error';
    return jsonResponse({ error: message }, message === 'Unauthorized' ? 401 : 500);
  }
});
