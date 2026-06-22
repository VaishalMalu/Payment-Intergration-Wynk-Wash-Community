import { serve } from 'https://deno.land/std@0.168.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

// Pricing in paise
const ULTRA_PRO_PRICES: Record<number, number> = { 1: 600000, 3: 1600000, 6: 3000000 };

serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });

  try {
    const supabase = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );

    const { subscription_id } = await req.json();
    if (!subscription_id) {
      return new Response(JSON.stringify({ error: 'subscription_id required' }), {
        status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const { data: sub, error } = await supabase
      .from('community_subscriptions')
      .select('*')
      .eq('id', subscription_id)
      .single();

    if (error || !sub) throw error ?? new Error('Subscription not found');
    if (sub.plan_type === 'ultra_pro') {
      return new Response(JSON.stringify({ error: 'Already on Ultra Pro' }), {
        status: 422, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const newPlanTotal = ULTRA_PRO_PRICES[sub.duration_months] ?? 600000;
    const usageRatio = sub.total_washes > 0 ? sub.washes_used / sub.total_washes : 0;
    const usageCredit = Math.floor(usageRatio * (sub.amount_paid ?? sub.price_paid * 100));
    const amountPaid = sub.amount_paid ?? Math.round(sub.price_paid * 100);
    const upgradeCost = Math.max(0, newPlanTotal - amountPaid - usageCredit);

    return new Response(
      JSON.stringify({
        upgrade_cost: upgradeCost,
        new_plan_total: newPlanTotal,
        amount_paid: amountPaid,
        usage_credit: usageCredit,
        washes_taken: sub.washes_used,
        total_washes: sub.total_washes,
      }),
      { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
    );
  } catch (e) {
    return new Response(JSON.stringify({ error: e.message }), {
      status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
