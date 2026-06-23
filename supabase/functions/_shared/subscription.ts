export function washIntervalDays(planType: string): number {
  return planType === 'pro' || planType === 'ultra_pro' ? 2 : 2;
}

export function computeStartDate(planType: string): Date {
  const now = new Date();
  const start = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  if (planType === 'basic') {
    start.setDate(start.getDate() + 1);
    return start;
  }
  const serviceEndHour = 20;
  if (now.getHours() >= serviceEndHour) {
    start.setDate(start.getDate() + 1);
  }
  return start;
}

export function addMonths(date: Date, months: number): Date {
  return new Date(date.getFullYear(), date.getMonth() + months, date.getDate());
}

export function formatDate(d: Date): string {
  return d.toISOString().split('T')[0];
}

const DAY_NAMES = ['sunday', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday'];

export function dayOfWeekFromIsoDate(isoDate: string): string {
  const parts = isoDate.split('-').map(Number);
  const d = new Date(parts[0], parts[1] - 1, parts[2]);
  return DAY_NAMES[d.getDay()] ?? 'monday';
}

export function buildWashDays(start: Date, end: Date, intervalDays: number): string[] {
  const days: string[] = [];
  const cur = new Date(start);
  while (cur < end) {
    days.push(formatDate(cur));
    cur.setDate(cur.getDate() + intervalDays);
  }
  return days;
}

export async function insertWashDays(
  supabase: {
    rpc: (
      fn: string,
      args: Record<string, unknown>,
    ) => Promise<{ error: { message: string } | null }>;
    from: (t: string) => {
      upsert: (
        rows: unknown,
        opts?: { onConflict?: string; ignoreDuplicates?: boolean },
      ) => Promise<{ error: { message: string } | null }>;
    };
  },
  subscriptionId: string,
  washDays: string[],
): Promise<void> {
  if (washDays.length === 0) return;

  const intervalDays =
    washDays.length >= 2
      ? Math.max(
        1,
        Math.round(
          (new Date(washDays[1]).getTime() - new Date(washDays[0]).getTime()) /
            86_400_000,
        ),
      )
      : 2;

  const endExclusive = new Date(washDays[washDays.length - 1]);
  endExclusive.setDate(endExclusive.getDate() + intervalDays);

  const { error: rpcErr } = await supabase.rpc('generate_subscription_wash_days', {
    p_subscription_id: subscriptionId,
    p_start_date: washDays[0],
    p_end_date: formatDate(endExclusive),
    p_interval_days: intervalDays,
  });
  if (!rpcErr) return;

  const rows = washDays.map((d) => ({
    subscription_id: subscriptionId,
    wash_date: d,
    day_of_week: dayOfWeekFromIsoDate(d),
    status: 'scheduled',
  }));

  for (let i = 0; i < rows.length; i += 50) {
    const batch = rows.slice(i, i + 50);
    const { error } = await supabase.from('subscription_wash_days').upsert(batch, {
      onConflict: 'subscription_id,wash_date',
      ignoreDuplicates: true,
    });
    if (error) throw new Error(error.message);
  }
}

export async function resolvePlanAmount(
  supabase: {
    from: (t: string) => {
      select: (s: string) => {
        eq: (c: string, v: string) => {
          eq: (c2: string, v2: string) => {
            eq: (c3: string, v3: boolean) => {
              maybeSingle: () => Promise<{ data: Record<string, unknown> | null; error: { message: string } | null }>;
            };
          };
        };
      };
    };
  },
  planType: string,
  durationMonths: number,
  isTrialEligible: boolean,
): Promise<number> {
  const durationLabel =
    durationMonths === 1 ? 'monthly' :
    durationMonths === 3 ? 'quarterly' :
    durationMonths === 6 ? 'biannual' : `${durationMonths}_months`;

  const { data, error } = await supabase
    .from('subscription_plans')
    .select('price, discounted_price')
    .eq('plan_type', planType)
    .eq('duration', durationLabel)
    .eq('is_active', true)
    .maybeSingle();

  if (error) throw new Error(error.message);

  if (data) {
    const price = data.price as number;
    const discounted = data.discounted_price as number | null;
    const inr = isTrialEligible && discounted != null ? discounted : price;
    return Math.round(inr * 100);
  }

  // Fallback pricing (paise) aligned with Flutter PricingConfig
  if (planType === 'basic') {
    return durationMonths === 1 && isTrialEligible ? 300_000 : 600_000 * durationMonths;
  }
  return 600_000 * durationMonths;
}
