create table public.business_profile_categories (
  user_id uuid not null references auth.users(id) on delete cascade,
  category_id bigint not null references public.categories(id) on delete restrict,
  created_at timestamptz not null default now(),
  primary key (user_id, category_id)
);

alter table public.business_profile_categories enable row level security;

grant select, insert, delete on public.business_profile_categories to authenticated;

create policy "Businesses can view their own profile categories"
on public.business_profile_categories
for select to authenticated
using (
  user_id = (select auth.uid())
  and exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.user_type = 'Business'
  )
);

create policy "Businesses can add their own profile categories"
on public.business_profile_categories
for insert to authenticated
with check (
  user_id = (select auth.uid())
  and exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.user_type = 'Business'
  )
);

create policy "Businesses can remove their own profile categories"
on public.business_profile_categories
for delete to authenticated
using (
  user_id = (select auth.uid())
  and exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.user_type = 'Business'
  )
);

insert into public.business_profile_categories (user_id, category_id)
select p.id, c.id
from public.profiles p
join public.categories c on lower(btrim(c.name)) = lower(btrim(p.category))
where p.user_type = 'Business' and nullif(btrim(p.category), '') is not null
on conflict do nothing;

insert into public.business_profile_categories (user_id, category_id)
select b.owner_id, bc.category_id
from public.businesses b
join public.business_categories bc on bc.business_id = b.id
where b.owner_id is not null
on conflict do nothing;

drop policy if exists "Customers and matching businesses can view needs" on public.customer_needs;

create policy "Customers and matching businesses can view needs"
on public.customer_needs
for select to authenticated
using (
  (select auth.uid()) = customer_id
  or exists (
    select 1 from public.business_profile_categories bpc
    where bpc.user_id = (select auth.uid())
      and bpc.category_id = customer_needs.category_id
  )
  or exists (
    select 1 from public.profiles p
    join public.categories c on lower(btrim(c.name)) = lower(btrim(p.category))
    where p.id = (select auth.uid())
      and p.user_type = 'Business'
      and c.id = customer_needs.category_id
  )
);
