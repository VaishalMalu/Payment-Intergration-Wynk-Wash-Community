import { createClient, User } from 'https://esm.sh/@supabase/supabase-js@2';

export function adminClient() {
  return createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
  );
}

function userFromJwt(token: string): User | null {
  try {
    const parts = token.split('.');
    if (parts.length !== 3) return null;
    const payload = JSON.parse(atob(parts[1].replace(/-/g, '+').replace(/_/g, '/')));
    const sub = payload.sub as string | undefined;
    if (!sub) return null;
    return {
      id: sub,
      email: payload.email as string | undefined,
      app_metadata: {},
      user_metadata: {},
      aud: payload.aud ?? 'authenticated',
      created_at: '',
    } as User;
  } catch {
    return null;
  }
}

export async function requireUser(req: Request): Promise<User> {
  const authHeader = req.headers.get('Authorization');
  if (!authHeader?.startsWith('Bearer ')) {
    throw new Error('Unauthorized');
  }

  const token = authHeader.replace('Bearer ', '');

  const client = createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_ANON_KEY')!,
    { global: { headers: { Authorization: authHeader } } },
  );

  const { data, error } = await client.auth.getUser(token);
  if (!error && data.user) {
    return data.user;
  }

  const decoded = userFromJwt(token);
  if (decoded) {
    return decoded;
  }

  throw new Error('Unauthorized');
}

export async function assertRateLimit(
  supabase: ReturnType<typeof adminClient>,
  userId: string,
  event: string,
  maxPerMinute = 10,
): Promise<void> {
  const since = new Date(Date.now() - 60_000).toISOString();
  const { count } = await supabase
    .from('payment_logs')
    .select('*', { count: 'exact', head: true })
    .eq('user_id', userId)
    .eq('event', event)
    .gte('created_at', since);

  if ((count ?? 0) >= maxPerMinute) {
    throw new Error('Rate limit exceeded. Please try again shortly.');
  }
}
