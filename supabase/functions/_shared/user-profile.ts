import { adminClient } from './auth.ts';

export type CommunityUserProfile = {
  id: string;
  apartment_id: string;
  name?: string | null;
  phone?: string | null;
  email?: string | null;
};

function jwtPayload(token: string): Record<string, unknown> | null {
  try {
    const parts = token.split('.');
    if (parts.length !== 3) return null;
    return JSON.parse(atob(parts[1].replace(/-/g, '+').replace(/_/g, '/')));
  } catch {
    return null;
  }
}

function normalizePhone(phone: string): string {
  const digits = phone.replace(/\D/g, '');
  if (digits.length === 10) return `91${digits}`;
  return digits;
}

function phoneVariants(phone: string): string[] {
  const normalized = normalizePhone(phone);
  const variants = new Set<string>([phone, normalized]);
  if (normalized.startsWith('91') && normalized.length > 10) {
    variants.add(normalized.slice(2));
  }
  return [...variants];
}

/**
 * Resolves the community user row + apartment_id.
 * Handles JWT/auth.users id differing from public.users id (phone upsert flow).
 */
export async function resolveCommunityUser(
  supabase: ReturnType<typeof adminClient>,
  authUserId: string,
  token: string,
  hints?: { userId?: string; phone?: string; vehicleId?: string },
): Promise<CommunityUserProfile | null> {
  const select = 'id, apartment_id, name, phone, email';
  const candidateIds = new Set<string>([authUserId]);
  if (hints?.userId) candidateIds.add(hints.userId);

  const payload = jwtPayload(token);
  const jwtPhone =
    (payload?.phone as string | undefined) ??
    ((payload?.user_metadata as Record<string, unknown> | undefined)?.phone as string | undefined);
  const hintPhone = hints?.phone ?? jwtPhone;

  if (hintPhone) {
    const variants = phoneVariants(hintPhone);
    const { data: phoneRows } = await supabase
      .from('users')
      .select(select)
      .in('phone', variants);

    for (const row of phoneRows ?? []) {
      if (row.apartment_id) return row as CommunityUserProfile;
      if (row.id) candidateIds.add(row.id as string);
    }
  }

  for (const id of candidateIds) {
    const { data } = await supabase.from('users').select(select).eq('id', id).maybeSingle();
    if (data?.apartment_id) return data as CommunityUserProfile;
  }

  const resolveFromVehicle = async (
    userId: string,
    apartmentId: string,
  ): Promise<CommunityUserProfile | null> => {
    const { data: userRow } = await supabase.from('users').select(select).eq('id', userId).maybeSingle();
    if (!userRow) {
      return { id: userId, apartment_id: apartmentId };
    }
    if (!userRow.apartment_id) {
      await supabase.from('users').update({ apartment_id: apartmentId }).eq('id', userId);
    }
    return { ...userRow, apartment_id: apartmentId } as CommunityUserProfile;
  };

  if (hints?.vehicleId) {
    const { data: vehicle } = await supabase
      .from('vehicles')
      .select('user_id, apartment_id')
      .eq('id', hints.vehicleId)
      .maybeSingle();
    if (vehicle?.apartment_id && vehicle.user_id) {
      const resolved = await resolveFromVehicle(
        vehicle.user_id as string,
        vehicle.apartment_id as string,
      );
      if (resolved) return resolved;
    }
  }

  for (const id of candidateIds) {
    const { data: vehicle } = await supabase
      .from('vehicles')
      .select('apartment_id')
      .eq('user_id', id)
      .in('status', ['ACTIVE', 'active'])
      .not('apartment_id', 'is', null)
      .limit(1)
      .maybeSingle();
    if (vehicle?.apartment_id) {
      const resolved = await resolveFromVehicle(id, vehicle.apartment_id as string);
      if (resolved) return resolved;
    }
  }

  return null;
}
