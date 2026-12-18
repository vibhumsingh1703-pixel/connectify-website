# Connectify Admin Foundation — Setup

This phase creates the private administrator allowlist, a server-only audit-log table, and separate Admin sign-in/dashboard pages.

## 1. Apply the migration

In the Connectify Supabase project, open **SQL Editor** and run the complete file:

`supabase/migrations/202612180005_secure_admin_foundation.sql`

The migration is additive. It does not change existing Business or Customer tables and does not weaken their RLS policies.

## 2. Create the first administrator account

1. In Supabase Dashboard, open **Authentication → Users**.
2. Create the intended administrator user with an email and a strong temporary password. Do not create a public admin sign-up form.
3. Copy that user's UUID from the Users list.
4. In SQL Editor, run the following after replacing the UUID:

```sql
insert into public.connectify_admin_users (user_id, role, is_active)
values ('REPLACE-WITH-AUTH-USER-UUID', 'super_admin', true)
on conflict (user_id) do update
set role = excluded.role,
    is_active = true,
    updated_at = now();
```

Only a trusted project owner should provision or deactivate administrator memberships.

## 3. Sign in and configure MFA

Open:

`https://vibhumsingh1703-pixel.github.io/connectify-website/admin/login/`

Sign in with the provisioned email and password. On first sign-in, scan the displayed QR code with an authenticator app and verify the 6-digit code. Future sign-ins require the authenticator code.

If Supabase Authentication settings restrict or disable TOTP MFA, enable TOTP for the project before testing.

## Security boundaries in this phase

- There is no public admin registration.
- The browser can only read the signed-in user's own active admin membership.
- Browser clients cannot insert, update or delete administrator memberships.
- Audit logs have no anon/authenticated policies and are reserved for trusted server functions.
- The dashboard does not yet expose customer, seller, order or financial records.
- A hidden URL is not the security boundary; database RLS and server-side authorization remain mandatory.
- This static site is a presentation layer. Sensitive admin actions must be implemented in authenticated Edge Functions with role checks, MFA assurance checks and audit logging before they are enabled.

## Not activated yet

No Blue Dart API credentials, courier booking, payment collection, commissions, seller payouts, refunds or marketplace checkout are activated by this phase. Blue Dart is the selected planned courier provider; live integration requires an approved business account and provider credentials stored only as server-side secrets.
