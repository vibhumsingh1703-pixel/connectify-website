-- Connectify business ratings
-- One editable rating per customer/business pair; averages are derived from real rows.
create table if not exists public.business_ratings (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.profiles(id) on delete cascade,
  customer_id uuid not null references public.profiles(id) on delete cascade,
  rating smallint not null check (rating between 1 and 5),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint business_ratings_one_per_customer unique (business_id, customer_id),
  constraint business_ratings_not_self check (business_id <> customer_id)
);
create index if not exists business_ratings_business_idx on public.business_ratings(business_id);
alter table public.business_ratings enable row level security;
drop policy if exists "Business ratings are publicly readable" on public.business_ratings;
create policy "Business ratings are publicly readable" on public.business_ratings
  for select to anon, authenticated using (true);
drop policy if exists "Customers can submit business ratings" on public.business_ratings;
create policy "Customers can submit business ratings" on public.business_ratings
  for insert to authenticated
  with check (
    auth.uid() = customer_id
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.user_type = 'Customer')
    and exists (select 1 from public.profiles b where b.id = business_id and b.user_type = 'Business')
  );
drop policy if exists "Customers can update their own business ratings" on public.business_ratings;
create policy "Customers can update their own business ratings" on public.business_ratings
  for update to authenticated
  using (auth.uid() = customer_id)
  with check (
    auth.uid() = customer_id
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.user_type = 'Customer')
    and exists (select 1 from public.profiles b where b.id = business_id and b.user_type = 'Business')
  );
grant select on public.business_ratings to anon, authenticated;
grant insert, update on public.business_ratings to authenticated;
comment on table public.business_ratings is 'Customer-submitted public 1-to-5-star ratings for Connectify business profiles. One current rating per customer per business.';
