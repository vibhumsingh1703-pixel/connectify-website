-- Connectify secure admin foundation
-- Additive only: does not alter existing business/customer tables or policies.
-- Admin membership is provisioned manually by a trusted project owner in Supabase SQL Editor.
--
-- Safe to re-run: policy creation is guarded; no DROP statements are used.
-- updated_at is set explicitly by trusted admin-provisioning SQL, so this
-- migration does not depend on a separately-installed timestamp trigger function.

create table if not exists public.connectify_admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'super_admin'
    check (role in ('super_admin', 'seller_moderator', 'support_admin', 'finance_admin')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  created_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now()
);

create index if not exists connectify_admin_users_active_role_idx
  on public.connectify_admin_users(is_active, role);

alter table public.connectify_admin_users enable row level security;

do $policy$
begin
  if not exists (
    select 1
    from pg_policies
    where schemaname = 'public'
      and tablename = 'connectify_admin_users'
      and policyname = 'Admins can view their own active membership'
  ) then
    create policy "Admins can view their own active membership"
      on public.connectify_admin_users
      for select to authenticated
      using (auth.uid() = user_id and is_active = true);
  end if;
end
$policy$;

-- No browser-side insert, update, or delete policies are intentionally provided.
revoke all on public.connectify_admin_users from anon, authenticated;
grant select on public.connectify_admin_users to authenticated;
grant all on public.connectify_admin_users to service_role;

create table if not exists public.connectify_admin_audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_user_id uuid references auth.users(id) on delete set null,
  action text not null,
  target_type text,
  target_id text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists connectify_admin_audit_actor_created_idx
  on public.connectify_admin_audit_logs(actor_user_id, created_at desc);
create index if not exists connectify_admin_audit_created_idx
  on public.connectify_admin_audit_logs(created_at desc);

alter table public.connectify_admin_audit_logs enable row level security;

-- Audit records are trusted-server-only. Do not add browser policies.
revoke all on public.connectify_admin_audit_logs from anon, authenticated;
grant all on public.connectify_admin_audit_logs to service_role;

comment on table public.connectify_admin_users is
  'Private allowlist of Connectify administrators. Membership is manually provisioned; no public admin registration exists.';
comment on table public.connectify_admin_audit_logs is
  'Append-only-by-convention trusted-server audit trail. Browser roles have no access; privileged server functions write audit events.';
