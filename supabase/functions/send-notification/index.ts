import { serve } from 'https://deno.land/std@0.168.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

// Map notification type to preference column
const PREF_COLUMN: Record<string, string> = {
  wash_complete: 'notif_wash_complete',
  skip_confirm: 'notif_skip_confirm',
  subscription_expiry: 'notif_expiry',
  upgrade_nudge: 'notif_upgrade_nudge',
  worker_update: 'notif_wash_complete', // view users always get worker updates
};

serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });

  try {
    const supabase = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );

    const { user_id, type, title, body, data } = await req.json();
    if (!user_id || !type || !title || !body) {
      return new Response(JSON.stringify({ error: 'Missing required fields' }), {
        status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    // Fetch user FCM token and preferences
    const prefCol = PREF_COLUMN[type] ?? 'notif_wash_complete';
    const { data: user, error: userErr } = await supabase
      .from('users')
      .select(`fcm_token, ${prefCol}`)
      .eq('id', user_id)
      .single();

    if (userErr || !user) {
      return new Response(JSON.stringify({ error: 'User not found' }), {
        status: 404, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    if (!user.fcm_token) {
      return new Response(JSON.stringify({ skipped: 'No FCM token registered' }), {
        status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    if (user[prefCol] === false) {
      return new Response(JSON.stringify({ skipped: 'Notification preference disabled' }), {
        status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    // Send FCM message via Firebase HTTP v1 API
    const fcmServerKey = Deno.env.get('FCM_SERVER_KEY');
    if (!fcmServerKey) {
      return new Response(JSON.stringify({ error: 'FCM_SERVER_KEY not configured' }), {
        status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const fcmPayload = {
      to: user.fcm_token,
      notification: { title, body },
      data: { type, ...(data ?? {}) },
    };

    const fcmRes = await fetch('https://fcm.googleapis.com/fcm/send', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `key=${fcmServerKey}`,
      },
      body: JSON.stringify(fcmPayload),
    });

    const fcmData = await fcmRes.json();

    return new Response(JSON.stringify({ sent: true, fcm_response: fcmData }), {
      status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (e) {
    return new Response(JSON.stringify({ error: e.message }), {
      status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
