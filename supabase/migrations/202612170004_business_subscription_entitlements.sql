-- Connectify 3.0: server-enforced Business subscription entitlements.
-- Additive only. No existing user data or tables are deleted.

create table if not exists public.business_subscriptions (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  provider text,
  provider_customer_id text,
  provider_subscription_id text unique,
  plan_key text,
  status text not null default 'inactive'
    check (status in ('inactive','incomplete','trialing','active','past_due','canceled','expired')),
  current_period_end timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.business_subscriptions enable row level security;

drop policy if exists "Businesses can view their own subscription" on public.business_subscriptions;
create policy "Businesses can view their own subscription"
on public.business_subscriptions for select to authenticated
using (auth.uid() = user_id);

revoke all on public.business_subscriptions from anon, authenticated;
grant select on public.business_subscriptions to authenticated;
grant all on public.business_subscriptions to service_role;

create or replace function public.connectify_has_active_business_subscription()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.business_subscriptions s
    join public.profiles p on p.id = s.user_id
    where s.user_id = auth.uid()
      and p.user_type = 'Business'
      and s.status in ('active','trialing')
      and (s.current_period_end is null or s.current_period_end > now())
  );
$$;

revoke all on function public.connectify_has_active_business_subscription() from public;
grant execute on function public.connectify_has_active_business_subscription() to authenticated;

-- Replace the original broad publisher policy with subscription-aware rules.
drop policy if exists "Businesses can publish product ideas" on public.product_ideas;
drop policy if exists "Subscribed businesses can publish product ideas" on public.product_ideas;
drop policy if exists "Owners can update their product ideas" on public.product_ideas;
drop policy if exists "Subscribed businesses can update their product ideas" on public.product_ideas;
create policy "Subscribed businesses can update their product ideas"
on public.product_ideas for update to authenticated
using (auth.uid() = owner_id and public.connectify_has_active_business_subscription())
with check (auth.uid() = owner_id and public.connectify_has_active_business_subscription());
create policy "Subscribed businesses can publish product ideas"
on public.product_ideas for insert to authenticated
with check (
  auth.uid() = owner_id
  and exists (
    select 1 from public.profiles p
    where p.id = auth.uid() and p.user_type = 'Business'
  )
  and public.connectify_has_active_business_subscription()
);

comment on table public.business_subscriptions is
'Server-managed business subscription entitlements. Only trusted payment webhooks or administrators using service_role may create or update entitlement rows.';
comment on function public.connectify_has_active_business_subscription() is
'Returns true only when the authenticated Business account has an active or trialing subscription entitlement.';
