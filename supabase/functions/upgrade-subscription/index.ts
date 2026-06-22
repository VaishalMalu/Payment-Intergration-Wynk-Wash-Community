import { serve } from 'https://deno.land/std@0.168.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });

  try {
    const supabase = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );

    const { subscription_id, payment_id, amount_paid } = await req.json();
    if (!subscription_id || !amount_paid) {
      return new Response(JSON.stringify({ error: 'Missing required fields' }), {
        status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const { data: sub, error: fetchErr } = await supabase
      .from('community_subscriptions')
      .select('*')
      .eq('id', subscription_id)
      .single();

    if (fetchErr || !sub) throw fetchErr ?? new Error('Subscription not found');

    const today = new Date().toISOString().split('T')[0];

    // Delete future scheduled wash days from today onward
    await supabase
      .from('subscription_wash_days')
      .delete()
      .eq('subscription_id', subscription_id)
      .eq('status', 'scheduled')
      .gte('wash_date', today);

    // Re-generate wash days with 2-day interval from today to end_date
    const endDate = new Date(sub.end_date);
    const newWashDays: string[] = [];
    const cur = new Date(today);
    while (cur <= endDate) {
      newWashDays.push(cur.toISOString().split('T')[0]);
      cur.setDate(cur.getDate() + 2);
    }

    if (newWashDays.length > 0) {
      await supabase.from('subscription_wash_days').insert(
        newWashDays.map((d) => ({
          subscription_id,
          wash_date: d,
          status: 'scheduled',
        })),
      );
    }

    // Update subscription plan
    const newTotal = sub.washes_used + newWashDays.length;
    const { data: updated, error: updateErr } = await supabase
      .from('community_subscriptions')
      .update({
        plan_type: 'ultra_pro',
        payment_id,
        amount_paid: (sub.amount_paid ?? Math.round(sub.price_paid * 100)) + amount_paid,
        price_paid: ((sub.amount_paid ?? Math.round(sub.price_paid * 100)) + amount_paid) / 100,
        total_washes: newTotal,
      })
      .eq('id', subscription_id)
      .select()
      .single();

    if (updateErr) throw updateErr;

    return new Response(JSON.stringify({ subscription: updated }), {
      status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (e) {
    return new Response(JSON.stringify({ error: e.message }), {
      status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
