# Connectify push notifications — Phase 2

## What this phase adds

- A web app manifest and Connectify app icon.
- A service worker to display push notifications and handle notification taps.
- A signed-in user control to enable or disable push notifications.
- Private per-user subscription storage using the Phase 1 table and RLS policies.
- A server-only Supabase Edge Function named `send-push` to deliver to registered devices and remove expired subscriptions.

This phase does not yet connect every application event to the sender. Event automation is a later phase; no push is sent merely because this PR is merged.

## Security

- The VAPID public key is intentionally included in website JavaScript.
- The VAPID private key must be stored only as a Supabase Edge Function secret.
- The sender requires the project's service-role bearer token and must only be called by trusted server-side code. Never call it from browser code.
- Never commit the service-role key or VAPID private key to GitHub or website JavaScript.
- WhatsApp and email preferences are not changed by this phase.

## Configure the sender after merging

1. In Supabase, open **Edge Functions** and deploy a function named `send-push` using `supabase/functions/send-push/index.ts`.
2. Add these function secrets in Supabase:
   - `VAPID_PUBLIC_KEY`: the public key shown in `index.html` as `VAPID_PUBLIC_KEY`.
   - `VAPID_PRIVATE_KEY`: supplied separately to the project owner; never add it to this repository.
   - `VAPID_SUBJECT`: a contact URI such as `mailto:your-real-support-email@example.com`.
3. Supabase provides `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` to Edge Functions automatically. Do not add the service-role key to website code.
4. Keep JWT verification enabled. The function also checks that the request bearer token exactly matches the server-side service-role key.
5. Do not invoke this function from the browser. A later trusted event dispatcher will call it.

## Enable push on iPhone

1. Open the live Connectify site in Safari.
2. Tap Share → **Add to Home Screen**.
3. Launch Connectify from its Home Screen icon and sign in.
4. Open **Notifications** → **Push notifications** → **Enable push notifications**.
5. Allow the iOS notification permission prompt.

Push requires a supported browser, HTTPS, an installed Home Screen web app on iOS, and user permission. If permission was denied, change it in device settings.

## Test status

The repository changes are prepared for review. Live push delivery is not active until the Edge Function is deployed, its secrets are configured, and a later phase connects notification events to the server sender.
