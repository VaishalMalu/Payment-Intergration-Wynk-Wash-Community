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

    const { subscription_id, user_id, wash_date } = await req.json();
    if (!subscription_id || !user_id || !wash_date) {
      return new Response(JSON.stringify({ error: 'Missing required fields' }), {
        status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const monthYear = wash_date.substring(0, 7); // YYYY-MM

    // Count skips this month
    const { count: skipCount } = await supabase
      .from('wash_skips')
      .select('*', { count: 'exact', head: true })
      .eq('subscription_id', subscription_id)
      .eq('month_year', monthYear);

    if ((skipCount ?? 0) >= 3) {
      return new Response(JSON.stringify({ error: 'Monthly skip limit reached (max 3)' }), {
        status: 422, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    // Check remaining non-skipped days in this month
    const monthStart = `${monthYear}-01`;
    const nextMonth = new Date(wash_date);
    nextMonth.setMonth(nextMonth.getMonth() + 1);
    nextMonth.setDate(1);
    const monthEnd = nextMonth.toISOString().split('T')[0];

    const { count: remainingCount } = await supabase
      .from('subscription_wash_days')
      .select('*', { count: 'exact', head: true })
      .eq('subscription_id', subscription_id)
      .gte('wash_date', monthStart)
      .lt('wash_date', monthEnd)
      .neq('status', 'skipped');

    if ((remainingCount ?? 0) <= 1) {
      return new Response(
        JSON.stringify({ error: 'Cannot skip — this is your only wash day this month' }),
        { status: 422, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    // Insert skip record
    const { error: skipErr } = await supabase.from('wash_skips').insert({
      subscription_id,
      user_id,
      skip_date: wash_date,   // existing column name is skip_date
      month_year: monthYear,
    });
    if (skipErr) throw skipErr;

    // Update wash day status
    const { error: wdErr } = await supabase
      .from('subscription_wash_days')
      .update({ status: 'skipped' })
      .eq('subscription_id', subscription_id)
      .eq('wash_date', wash_date);
    if (wdErr) throw wdErr;

    const newSkipCount = (skipCount ?? 0) + 1;
    return new Response(
      JSON.stringify({ success: true, skips_used: newSkipCount, skips_remaining: 3 - newSkipCount }),
      { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
    );
  } catch (e) {
    return new Response(JSON.stringify({ error: e.message }), {
      status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
