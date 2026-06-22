# WynkWash Razorpay Payment Architecture

Enterprise payment gateway for subscription purchases. **Subscriptions are never created from Flutter** — all activation happens server-side after HMAC verification.

---

## 1. Architecture Review

### Before (removed)
- Mock `PaymentService` simulated success
- `PaymentPage._createSubscriptionDirect()` inserted into `community_subscriptions` via REST
- Only `payment_id` stored; no signature, order, or webhook

### After
```
PaymentPage → PaymentController → PaymentService → PaymentRepository
     ↓                                      ↓
RazorpayCheckoutService              Edge Functions (Supabase)
     ↓                                      ↓
User completes checkout            verify-payment → subscription + wash days
```

| Layer | Responsibility |
|-------|----------------|
| **Flutter UI** | Checkout UX, loading, success/failure |
| **PaymentRepository** | HTTP to edge functions only |
| **Edge Functions** | Razorpay API, HMAC verify, DB writes |
| **PostgreSQL** | Subscriptions, transactions, audit logs |
| **Webhooks** | Async capture confirmation, refunds |

### Reused (unchanged)
- `AuthService`, OTP login, secretary login
- `Subscription`, `PlanType`, `PricingConfig` models
- `SubscriptionService` (read/skip/slot updates)
- Navigation: `/subscription/plans` → `PaymentPage` → `/home`
- `onboarding_flow.dart`, `plan_selection_page.dart`

---

## 2. Folder Changes

```
lib/payments/
  models/payment_models.dart
  repositories/payment_repository.dart
  services/payment_service.dart
  services/razorpay_checkout_service.dart
  controllers/payment_controller.dart
  controllers/payment_state.dart
  widgets/payment_loading_overlay.dart
  widgets/payment_success_view.dart
  widgets/payment_failed_view.dart
  screens/payment_history_screen.dart

lib/config/payment_config.dart          ← dart-define keys
supabase/migrations/20260621000001_razorpay_payments.sql
supabase/functions/
  _shared/{cors,auth,razorpay,subscription}.ts
  create-payment-order/
  verify-payment/
  payment-history/
  subscription-status/
  payment-webhook/
  refund-handler/
```

---

## 3. Sequence Diagram

```mermaid
sequenceDiagram
    participant R as Resident App
    participant EF1 as create-payment-order
    participant RZ as Razorpay
    participant EF2 as verify-payment
    participant DB as PostgreSQL

    R->>EF1: plan_type, duration_months, JWT
    EF1->>RZ: POST /v1/orders
    RZ-->>EF1: order_id
    EF1->>DB: payment_transactions (pending)
    EF1-->>R: order_id, amount, key

    R->>RZ: Open checkout (order_id)
    RZ-->>R: payment_id, order_id, signature

    R->>EF2: payment_id, order_id, signature, JWT
    EF2->>EF2: HMAC SHA256 verify
    EF2->>RZ: GET /v1/payments/{id}
    EF2->>DB: subscription + wash_days + transaction (captured)
    EF2-->>R: success + subscription
    R->>R: Navigate /home
```

---

## 4. API Documentation

### POST `/functions/v1/create-payment-order`
**Auth:** Bearer JWT

**Body:**
```json
{
  "plan_type": "basic",
  "duration_months": 1,
  "vehicle_id": "uuid-optional"
}
```

**Response:**
```json
{
  "order_id": "order_xxx",
  "amount": 300000,
  "currency": "INR",
  "key": "rzp_test_xxx",
  "prefill": { "email": "", "contact": "", "name": "" }
}
```

### POST `/functions/v1/verify-payment`
**Auth:** Bearer JWT

**Body:**
```json
{
  "razorpay_payment_id": "pay_xxx",
  "razorpay_order_id": "order_xxx",
  "razorpay_signature": "hex",
  "plan_type": "basic",
  "duration_months": 1
}
```

**Response:** `{ success, subscription, payment_transaction, extended, wash_days_generated }`

### GET `/functions/v1/payment-history?limit=20&offset=0`
### GET `/functions/v1/subscription-status?vehicle_id=`
### POST `/functions/v1/payment-webhook` (Razorpay → server)
### POST `/functions/v1/refund-handler`

---

## 5. Environment Variables

| Variable | Where | Purpose |
|----------|-------|---------|
| `RAZORPAY_KEY_ID` | Flutter `--dart-define` + Edge | Public checkout key |
| `RAZORPAY_KEY_SECRET` | Edge only | Order creation, verify, API fetch |
| `RAZORPAY_WEBHOOK_SECRET` | Edge only | Webhook HMAC |
| `SUPABASE_SERVICE_ROLE_KEY` | Edge only | DB writes bypassing RLS |

**Never** put `RAZORPAY_KEY_SECRET` in Flutter.

### Run (test)
```bash
flutter run --dart-define=RAZORPAY_KEY_ID=rzp_test_T1qrB7P8HHQwmB
```

---

## 6. Deployment Checklist

- [ ] Apply migration `20260621000001_razorpay_payments.sql`
- [ ] Deploy all 6 edge functions
- [ ] Set edge secrets (KEY_ID, KEY_SECRET, WEBHOOK_SECRET)
- [ ] Configure Razorpay webhook URL → `payment-webhook`
- [ ] Enable auto-capture in Razorpay Dashboard
- [ ] Test with Razorpay test cards ([docs](https://razorpay.com/docs/payments/payment-gateway/flutter-integration/standard/integration-steps/))
- [ ] Build Android with `--dart-define=RAZORPAY_KEY_ID=...`

## 7. Live Key Migration

1. Generate live keys in Razorpay Dashboard (Live mode)
2. Update edge function secrets
3. Update Flutter `--dart-define=RAZORPAY_KEY_ID=rzp_live_...`
4. Update webhook URL for production domain
5. Run end-to-end test with ₹1 live transaction

## 8. Rollback Strategy

1. Revert Flutter to previous release (mock still in `core/services/payment_service.dart` for add-ons)
2. Disable edge functions in Supabase dashboard
3. Migration is additive — no columns removed; rollback SQL not required for emergency
4. Re-enable permissive RLS only if needed (not recommended)

## 9. Security Audit Summary

| Control | Status |
|---------|--------|
| HMAC SHA256 signature verification | ✅ verify-payment |
| Server-side amount validation | ✅ vs payment_transactions |
| Razorpay API payment fetch | ✅ verify-payment |
| Idempotent verify (duplicate payment_id) | ✅ |
| Webhook signature + dedupe table | ✅ |
| Rate limiting (payment_logs) | ✅ |
| RLS: no client subscription insert | ✅ |
| Secret never in client | ✅ |
| Audit logs (payment_logs) | ✅ |

## 10. Test Cases

| Case | Expected |
|------|----------|
| Success payment | Subscription active, wash days created |
| Failed payment | status=failed, no subscription |
| Cancelled checkout | UI shows cancelled, retry available |
| Duplicate verify | Returns existing subscription |
| Invalid signature | 400, no DB activation |
| Webhook retry | Duplicate event ignored |
| Active sub exists | end_date extended, wash days appended |
| Expired sub | New subscription created |

---

References:
- [razorpay_flutter](https://pub.dev/packages/razorpay_flutter)
- [Razorpay Flutter integration steps](https://razorpay.com/docs/payments/payment-gateway/flutter-integration/standard/integration-steps/?preferred-country=IN)
