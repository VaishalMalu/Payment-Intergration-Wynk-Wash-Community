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

    const { user_id, apartment_id, plan_type, duration_months, payment_id, amount_paid } =
      await req.json();

    if (!user_id || !apartment_id || !plan_type || !duration_months || !amount_paid) {
      return new Response(JSON.stringify({ error: 'Missing required fields' }), {
        status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const intervalDays = plan_type === 'ultra_pro' ? 2 : 3;
    const startDate = new Date();
    startDate.setHours(0, 0, 0, 0);
    const endDate = new Date(startDate);
    endDate.setMonth(endDate.getMonth() + duration_months);

    // Calculate wash days
    const washDays: string[] = [];
    const cur = new Date(startDate);
    while (cur < endDate) {
      washDays.push(cur.toISOString().split('T')[0]);
      cur.setDate(cur.getDate() + intervalDays);
    }
    const totalWashes = washDays.length;

    // Insert subscription
    const { data: sub, error: subErr } = await supabase
      .from('community_subscriptions')
      .insert({
        user_id,
        apartment_id,
        plan_type,
        duration_months,
        duration: duration_months === 1 ? 'monthly' : duration_months === 3 ? 'quarterly' : 'biannual',
        start_date: startDate.toISOString().split('T')[0],
        end_date: endDate.toISOString().split('T')[0],
        status: 'active',
        total_washes: totalWashes,
        washes_used: 0,
        price_paid: amount_paid / 100, // convert paise to INR for price_paid
        amount_paid,                   // also store paise version
        payment_id,
      })
      .select()
      .single();

    if (subErr) throw subErr;

    // Bulk insert wash days
    const washDayRows = washDays.map((d) => ({
      subscription_id: sub.id,
      wash_date: d,
      status: 'scheduled',
    }));

    const { error: wdErr } = await supabase
      .from('subscription_wash_days')
      .insert(washDayRows);

    if (wdErr) throw wdErr;

    return new Response(JSON.stringify({ subscription: sub, total_washes: totalWashes }), {
      status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (e) {
    return new Response(JSON.stringify({ error: e.message }), {
      status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
