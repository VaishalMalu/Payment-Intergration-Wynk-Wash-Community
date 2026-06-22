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
  supabase: { from: (t: string) => { insert: (rows: unknown) => Promise<{ error: { message: string } | null }> } },
  subscriptionId: string,
  washDays: string[],
): Promise<void> {
  const rows = washDays.map((d) => ({
    subscription_id: subscriptionId,
    wash_date: d,
    status: 'scheduled',
  }));

  for (let i = 0; i < rows.length; i += 50) {
    const batch = rows.slice(i, i + 50);
    const { error } = await supabase.from('subscription_wash_days').insert(batch);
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
