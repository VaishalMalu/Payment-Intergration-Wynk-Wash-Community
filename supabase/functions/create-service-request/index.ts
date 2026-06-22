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

    const {
      user_id, apartment_id, service_id, vehicle_id,
      scheduled_date, slot_preference, amount_paid, payment_id, notes,
    } = await req.json();

    if (!user_id || !apartment_id || !service_id || !vehicle_id || !scheduled_date || !amount_paid) {
      return new Response(JSON.stringify({ error: 'Missing required fields' }), {
        status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const { data, error } = await supabase
      .from('community_service_requests')
      .insert({
        user_id,
        apartment_id,
        service_id,
        vehicle_id,
        scheduled_date,
        slot_preference,
        status: 'pending',
        amount_paid,
        payment_id,
        worker_id: null,
        notes,
      })
      .select()
      .single();

    if (error) throw error;

    return new Response(JSON.stringify({ service_request: data }), {
      status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (e) {
    return new Response(JSON.stringify({ error: e.message }), {
      status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
