const RAZORPAY_BASE = 'https://api.razorpay.com/v1';

function basicAuth(): string {
  const keyId = Deno.env.get('RAZORPAY_KEY_ID');
  const keySecret = Deno.env.get('RAZORPAY_KEY_SECRET');
  if (!keyId || !keySecret) {
    throw new Error('Razorpay credentials not configured');
  }
  return 'Basic ' + btoa(`${keyId}:${keySecret}`);
}

export function publicKeyId(): string {
  const keyId = Deno.env.get('RAZORPAY_KEY_ID');
  if (!keyId) throw new Error('RAZORPAY_KEY_ID not configured');
  return keyId;
}

export async function createRazorpayOrder(params: {
  amount: number;
  currency?: string;
  receipt: string;
  notes?: Record<string, string>;
}): Promise<Record<string, unknown>> {
  const res = await fetch(`${RAZORPAY_BASE}/orders`, {
    method: 'POST',
    headers: {
      Authorization: basicAuth(),
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      amount: params.amount,
      currency: params.currency ?? 'INR',
      receipt: params.receipt,
      notes: params.notes ?? {},
    }),
  });

  const data = await res.json();
  if (!res.ok) {
    throw new Error((data as { error?: { description?: string } }).error?.description ?? 'Order creation failed');
  }
  return data as Record<string, unknown>;
}

export async function fetchRazorpayPayment(paymentId: string): Promise<Record<string, unknown>> {
  const res = await fetch(`${RAZORPAY_BASE}/payments/${paymentId}`, {
    headers: { Authorization: basicAuth() },
  });
  const data = await res.json();
  if (!res.ok) {
    throw new Error((data as { error?: { description?: string } }).error?.description ?? 'Payment fetch failed');
  }
  return data as Record<string, unknown>;
}

export async function verifyPaymentSignature(
  orderId: string,
  paymentId: string,
  signature: string,
): Promise<boolean> {
  const secret = Deno.env.get('RAZORPAY_KEY_SECRET');
  if (!secret) throw new Error('RAZORPAY_KEY_SECRET not configured');

  const encoder = new TextEncoder();
  const key = await crypto.subtle.importKey(
    'raw',
    encoder.encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sig = await crypto.subtle.sign(
    'HMAC',
    key,
    encoder.encode(`${orderId}|${paymentId}`),
  );
  const expected = Array.from(new Uint8Array(sig))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');

  return expected === signature;
}

export async function verifyWebhookSignature(body: string, signature: string): Promise<boolean> {
  const secret = Deno.env.get('RAZORPAY_WEBHOOK_SECRET') ?? Deno.env.get('WEBHOOK_SECRET');
  if (!secret) throw new Error('WEBHOOK_SECRET not configured');

  const encoder = new TextEncoder();
  const key = await crypto.subtle.importKey(
    'raw',
    encoder.encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sig = await crypto.subtle.sign('HMAC', key, encoder.encode(body));
  const expected = Array.from(new Uint8Array(sig))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');

  return expected === signature;
}
