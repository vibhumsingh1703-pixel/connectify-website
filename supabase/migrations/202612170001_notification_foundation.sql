-- Connectify notification foundation
-- Additive migration: does not modify existing app tables or existing RLS policies.
-- Apply only to the Connectify Supabase project after reviewing this file.

create table if not exists public.notification_preferences (
  user_id uuid primary key references auth.users(id) on delete cascade,
  push_enabled boolean not null default false,
  email_enabled boolean not null default true,
  whatsapp_enabled boolean not null default false,
  whatsapp_phone_e164 text,
  whatsapp_phone_verified_at timestamptz,
  whatsapp_consent_at timestamptz,
  whatsapp_opted_out_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint notification_preferences_phone_format
    check (whatsapp_phone_e164 is null or (left(whatsapp_phone_e164, 1) = '+' and length(whatsapp_phone_e164) between 9 and 16 and substring(whatsapp_phone_e164 from 2) !~ '[^0-9]')),
  constraint notification_preferences_whatsapp_consent
    check (
      whatsapp_enabled = false
      or (
        whatsapp_phone_e164 is not null
        and whatsapp_phone_verified_at is not null
        and whatsapp_consent_at is not null
        and whatsapp_opted_out_at is null
      )
    )
);

create table if not exists public.connectify_push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  endpoint text not null unique,
  p256dh text not null,
  auth_secret text not null,
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists connectify_push_subscriptions_user_id_idx
  on public.connectify_push_subscriptions(user_id);

create table if not exists public.notification_delivery_log (
  id uuid primary key default gen_random_uuid(),
  event_key text not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  event_type text not null,
  channel text not null check (channel in ('push', 'email', 'whatsapp')),
  status text not null default 'queued'
    check (status in ('queued', 'sent', 'failed', 'skipped')),
  provider text,
  provider_message_id text,
  attempt_count integer not null default 0 check (attempt_count >= 0),
  last_error text,
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  updated_at timestamptz not null default now(),
  constraint notification_delivery_log_event_channel_unique
    unique (event_key, channel)
);

create index if not exists notification_delivery_log_user_created_idx
  on public.notification_delivery_log(user_id, created_at desc);

create index if not exists notification_delivery_log_status_created_idx
  on public.notification_delivery_log(status, created_at);

create or replace function public.connectify_set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists connectify_notification_preferences_updated_at
  on public.notification_preferences;
create trigger connectify_notification_preferences_updated_at
before update on public.notification_preferences
for each row execute function public.connectify_set_updated_at();

drop trigger if exists connectify_push_subscriptions_updated_at
  on public.connectify_push_subscriptions;
create trigger connectify_push_subscriptions_updated_at
before update on public.connectify_push_subscriptions
for each row execute function public.connectify_set_updated_at();

drop trigger if exists connectify_notification_delivery_log_updated_at
  on public.notification_delivery_log;
create trigger connectify_notification_delivery_log_updated_at
before update on public.notification_delivery_log
for each row execute function public.connectify_set_updated_at();

alter table public.notification_preferences enable row level security;
alter table public.connectify_push_subscriptions enable row level security;
alter table public.notification_delivery_log enable row level security;

-- A user can read and manage only their own notification preferences.
drop policy if exists "Users can view their notification preferences"
  on public.notification_preferences;
create policy "Users can view their notification preferences"
  on public.notification_preferences for select to authenticated
  using (auth.uid() = user_id);

drop policy if exists "Users can create their notification preferences"
  on public.notification_preferences;
create policy "Users can create their notification preferences"
  on public.notification_preferences for insert to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "Users can update their notification preferences"
  on public.notification_preferences;
create policy "Users can update their notification preferences"
  on public.notification_preferences for update to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "Users can delete their notification preferences"
  on public.notification_preferences;
create policy "Users can delete their notification preferences"
  on public.notification_preferences for delete to authenticated
  using (auth.uid() = user_id);

-- A user can manage only their own browser push subscriptions.
drop policy if exists "Users can view their own push subscriptions"
  on public.connectify_push_subscriptions;
create policy "Users can view their own push subscriptions"
  on public.connectify_push_subscriptions for select to authenticated
  using (auth.uid() = user_id);

drop policy if exists "Users can create their own push subscriptions"
  on public.connectify_push_subscriptions;
create policy "Users can create their own push subscriptions"
  on public.connectify_push_subscriptions for insert to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "Users can update their own push subscriptions"
  on public.connectify_push_subscriptions;
create policy "Users can update their own push subscriptions"
  on public.connectify_push_subscriptions for update to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "Users can delete their own push subscriptions"
  on public.connectify_push_subscriptions;
create policy "Users can delete their own push subscriptions"
  on public.connectify_push_subscriptions for delete to authenticated
  using (auth.uid() = user_id);

-- Delivery records are server-managed only. No anon/authenticated policies are created.
revoke all on public.notification_delivery_log from anon, authenticated;
grant all on public.notification_delivery_log to service_role;

grant select, insert, update, delete
  on public.notification_preferences to authenticated;
grant select, insert, update, delete
  on public.connectify_push_subscriptions to authenticated;

comment on table public.notification_preferences is
  'Private per-user notification channel settings and explicit WhatsApp consent metadata.';
comment on table public.connectify_push_subscriptions is
  'Private browser push subscription endpoints and encryption keys, accessible only to the owning user and trusted server functions.';
comment on table public.notification_delivery_log is
  'Server-managed idempotent delivery audit log for push, email, and WhatsApp notifications.';
