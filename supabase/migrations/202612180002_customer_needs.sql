-- Connectify Customer Needs: customer-published demand signals for businesses.
-- Additive migration only; no existing tables or data are removed.
create table if not exists public.customer_needs (
 id uuid primary key default gen_random_uuid(),
 customer_id uuid not null references public.profiles(id) on delete cascade,
 title text not null check(char_length(btrim(title)) between 3 and 120),
 description text not null check(char_length(btrim(description)) between 10 and 2000),
 category text not null default 'General',
 status text not null default 'open' check(status in ('open','addressed','closed')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index if not exists customer_needs_status_created_idx on public.customer_needs(status,created_at desc);
alter table public.customer_needs enable row level security;
drop policy if exists "Customer needs are publicly readable" on public.customer_needs;
create policy "Customer needs are publicly readable" on public.customer_needs for select to anon,authenticated using(true);
drop policy if exists "Customers can publish their needs" on public.customer_needs;
create policy "Customers can publish their needs" on public.customer_needs for insert to authenticated with check(auth.uid()=customer_id and exists(select 1 from public.profiles p where p.id=auth.uid() and p.user_type='Customer'));
drop policy if exists "Customers can update their own needs" on public.customer_needs;
create policy "Customers can update their own needs" on public.customer_needs for update to authenticated using(auth.uid()=customer_id) with check(auth.uid()=customer_id and exists(select 1 from public.profiles p where p.id=auth.uid() and p.user_type='Customer'));
drop policy if exists "Customers can delete their own needs" on public.customer_needs;
create policy "Customers can delete their own needs" on public.customer_needs for delete to authenticated using(auth.uid()=customer_id);
grant select on public.customer_needs to anon,authenticated;
grant insert,update,delete on public.customer_needs to authenticated;
comment on table public.customer_needs is 'Customer-published product/service needs and requests visible to Connectify businesses.';
