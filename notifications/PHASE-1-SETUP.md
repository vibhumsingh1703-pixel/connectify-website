# Connectify notifications — Phase 1

This phase prepares private database storage for notification preferences, browser push subscriptions, and delivery tracking.

## Safety and scope

- Additive only: it creates three new tables and one small timestamp trigger function.
- It does not alter the existing `profiles`, `notifications`, `messages`, `connection_requests`, or collaboration tables.
- It does not disable or weaken existing Row Level Security.
- Phone numbers are stored in a private preferences table, not in public profiles.
- WhatsApp is disabled by default. A user can only enable it after a verified phone number and explicit consent are recorded.
- Delivery logs are server-managed; ordinary authenticated users receive no access policy for that table.
- No provider credentials, service-role keys, or VAPID private keys belong in the website code or this repository.

## Apply the migration

1. Open the Connectify project in Supabase.
2. Open **SQL Editor** and create a new query.
3. Open `supabase/migrations/202612170001_notification_foundation.sql` in this pull request.
4. Copy the complete SQL file into the SQL Editor.
5. Review it, then run it once.
6. If Supabase reports an error, stop and share the exact error text before retrying.

The migration uses `IF NOT EXISTS` for new tables and indexes and can be reviewed before execution. The trigger and policy definitions are safely recreated if the script is rerun.

## Not enabled by this phase

No notifications are sent by this migration. It does not create event triggers on existing business tables and does not send email, WhatsApp, or push messages. Those are later phases after this schema is applied and provider setup is complete.
