# WynkWash Community - Payment Integration & Support Chat Developer Guide

Welcome to the WynkWash Community app codebase! This guide explains everything you need to know about how the Razorpay Payment Integration and Support Chat features were built, where the files are located, and how you can manage them.

---

## 1. Razorpay Payment Integration

The payment integration allows users to subscribe to washing plans. It connects the Flutter app with Razorpay, handles the payment gateway checkout, and uses a Supabase Edge Function to securely verify the payment signature and update the database.

### 📁 Key Folders & Files
- **Flutter App (Frontend):**
  - `lib/payments/services/razorpay_checkout_service.dart`: Handles opening the Razorpay web checkout via `window.wynkOpenRazorpay` (which is a JS interop bridge) and waiting for the success/failure callbacks.
  - `web/checkout.js` (or similar JS in `web/index.html`): Contains the actual Razorpay JS SDK initialization script (`var rzp1 = new Razorpay(options);`). This is required because Razorpay Web Checkout must run natively in the browser.
  - `lib/subscription/` & `lib/payments/`: Contains the UI and logic for displaying plans, selecting a plan, and initiating the checkout flow.
  - `lib/payments/repositories/payment_repository.dart`: Sends the successful payment details (`razorpay_payment_id`, `razorpay_order_id`, `razorpay_signature`) to the Supabase Edge Function to verify.

- **Supabase Edge Function (Backend):**
  - `supabase/functions/verify-payment/index.ts`: **CRITICAL FILE.** This function receives the payment details from Flutter. It securely verifies the Razorpay signature using the `RAZORPAY_SECRET`, checks if the payment was successful, and then securely writes the new subscription details to the database (bypassing normal RLS because it uses the `supabase_service_role` key).
  - `supabase/functions/_shared/subscription.ts`: Contains shared helper functions used by the Edge Functions (such as calculating pricing logic or creating dates).

- **Database Migrations:**
  - `supabase/migrations/20260621000001_razorpay_payments.sql`: Sets up all the tables needed for payments (`subscriptions`, `payments`, `subscription_wash_days`, etc.), including triggers that ensure data integrity (e.g., verifying `wash_date`).

### ⚙️ How it Works (The Flow)
1. User clicks "Subscribe" in the Flutter App.
2. Flutter calls the Supabase Edge Function to create a Razorpay Order ID.
3. Flutter passes the Order ID to the `razorpay_checkout_service.dart`, which uses JS interop to open the Razorpay Web Checkout dialog.
4. User completes the payment in the dialog. Razorpay returns a `payment_id` and a `signature`.
5. Flutter sends the `payment_id`, `order_id`, and `signature` to the `verify-payment` Supabase Edge Function.
6. The Edge Function verifies the signature using the hidden `RAZORPAY_SECRET` to prevent fraud.
7. If valid, the Edge Function inserts the subscription into the database, inserts the `wash_days`, and returns `success: true`.
8. Flutter receives the success response and refreshes the user's subscription UI.

### 🛠 What You Need to Do (Setup/Maintenance)
- **API Keys:** Make sure you have `RAZORPAY_KEY` and `RAZORPAY_SECRET` configured in your Supabase Edge Function secrets. You can set them using the Supabase CLI:
  `supabase secrets set RAZORPAY_KEY=rzp_test_xxxx RAZORPAY_SECRET=yyyy`
- **Deploying Updates:** If you ever change `verify-payment/index.ts` or `_shared/subscription.ts`, you **MUST** deploy the Edge Function. If you don't have CLI permissions, you can manually copy-paste the code into the Supabase Dashboard Edge Functions editor.

---

## 2. In-App Support Chat

The Contact Support page allows residents to chat with the WynkWash support team. It uses a Supabase table with Row Level Security (RLS) to ensure users can only see and send their own messages.

### 📁 Key Folders & Files
- **Flutter App:**
  - `lib/support/contact_support_page.dart`: The UI page that shows the chat interface. It uses Supabase's real-time streams to listen for new messages and display them instantly.

- **Database Migrations:**
  - `supabase/migrations/20260622000001_support_chat.sql`: Creates the `support_chat_messages` table and defines the RLS policies.

### 🔒 Security & Policies
- The `support_chat_messages` table has **Row Level Security (RLS) enabled**.
- By default, policies are created `FOR SELECT TO public` and `FOR INSERT TO public`. This ensures that only authenticated users (who are logged into the app) can send and receive messages.
- *Note:* If you ever get a `403 Forbidden` when sending a chat message, it means the RLS policy is incorrectly set to `TO anon`. Always ensure policies on authenticated features are set to `public` or `authenticated`.

### 🛠 What You Need to Do (Setup/Maintenance)
- **Applying the Database:** If you set up a new Supabase environment, you must run the `20260622000001_support_chat.sql` migration in the Supabase SQL Editor to create the table and its policies.
- **Support Dashboard:** To reply to these users, you will need a separate internal admin dashboard (or use the Supabase Studio table viewer) to insert messages into `support_chat_messages` with `sender_type = 'support'`.

---

## 💡 Troubleshooting Guide for Future Developers

1. **"Unknown Error" (500) during Payment Verification:** 
   This means the `verify-payment` Edge Function crashed. Check the Edge Function logs in the Supabase Dashboard. Often, this is caused by an outdated script (e.g., trying to use an old `day_of_week` insertion instead of `wash_date`). Fix the `index.ts` or `subscription.ts` script and deploy it via the dashboard.
   
2. **"401 Unauthorized" or "No Active Subscription" after being idle:**
   Supabase JWT tokens expire after 1 hour. If the app is left open and the token expires, API calls will fail with `401 Unauthorized`. To fix this during development, clear the browser's Local Storage, refresh, and log in again to get a fresh token.

3. **CORS Errors on Razorpay Checkout:**
   You may see a CORS error in the browser console from `lumberjack.razorpay.com`. This is an internal Razorpay tracking pixel block and **does not affect** the actual payment checkout. You can safely ignore it.

Good luck!
