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

    const { service_request_id, worker_id, worker_name, scheduled_time, apartment_id } =
      await req.json();

    if (!service_request_id || !worker_id || !worker_name || !scheduled_time || !apartment_id) {
      return new Response(JSON.stringify({ error: 'Missing required fields' }), {
        status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const accessStart = new Date(scheduled_time);
    const accessEnd = new Date(accessStart.getTime() + 2 * 60 * 60 * 1000); // +2 hours

    const { data, error } = await supabase
      .from('worker_access_log')
      .insert({
        apartment_id,
        worker_id,
        worker_name,
        service_request_id,
        access_start: accessStart.toISOString(),
        access_end: accessEnd.toISOString(),
        status: 'active',
      })
      .select()
      .single();

    if (error) throw error;

    // Update service request with worker_id
    await supabase
      .from('community_service_requests')
      .update({ worker_id, status: 'confirmed' })
      .eq('id', service_request_id);

    return new Response(JSON.stringify({ access_log: data }), {
      status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (e) {
    return new Response(JSON.stringify({ error: e.message }), {
      status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
