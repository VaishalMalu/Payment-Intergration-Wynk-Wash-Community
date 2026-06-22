import { adminClient, requireUser } from '../_shared/auth.ts';
import { handleOptions, jsonResponse } from '../_shared/cors.ts';

Deno.serve(async (req) => {
  const opt = handleOptions(req);
  if (opt) return opt;

  try {
    const user = await requireUser(req);
    const supabase = adminClient();

    const url = new URL(req.url);
    const vehicleId = url.searchParams.get('vehicle_id');

    let query = supabase
      .from('community_subscriptions')
      .select('*')
      .eq('user_id', user.id)
      .order('created_at', { ascending: false });

    if (vehicleId) {
      query = query.eq('vehicle_id', vehicleId);
    }

    const { data: subscriptions, error } = await query;
    if (error) throw error;

    const active = (subscriptions ?? []).find((s) => s.status === 'active') ?? null;

    if (active?.end_date) {
      const end = new Date(active.end_date as string);
      if (end < new Date() && active.status === 'active') {
        await supabase
          .from('community_subscriptions')
          .update({ status: 'expired', updated_at: new Date().toISOString() })
          .eq('id', active.id);
        active.status = 'expired';
      }
    }

    return jsonResponse({
      active_subscription: active?.status === 'active' ? active : null,
      subscriptions: subscriptions ?? [],
      has_active: active?.status === 'active',
    });
  } catch (e) {
    const message = e instanceof Error ? e.message : 'Unknown error';
    return jsonResponse({ error: message }, message === 'Unauthorized' ? 401 : 500);
  }
});
