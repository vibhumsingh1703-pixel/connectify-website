-- Require each customer need to use a canonical Connectify category.
-- Businesses can read open requests only when their registered category matches.

alter table public.customer_needs
  add column category_id bigint;

update public.customer_needs n
set category_id = coalesce(
  (
    select c.id
    from public.categories c
    where lower(btrim(c.name)) = lower(btrim(n.category))
    order by c.id
    limit 1
  ),
  (select c.id from public.categories c where c.name = 'Other' order by c.id limit 1)
);

alter table public.customer_needs
  alter column category_id set not null;

alter table public.customer_needs
  add constraint customer_needs_category_id_fkey
  foreign key (category_id) references public.categories(id) on delete restrict;

create index customer_needs_category_id_idx
  on public.customer_needs(category_id);

create or replace function public.connectify_sync_customer_need_category()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  select c.name
    into new.category
  from public.categories c
  where c.id = new.category_id;

  if new.category is null then
    raise exception 'Choose a valid Connectify category.';
  end if;

  return new;
end;
$$;

revoke all on function public.connectify_sync_customer_need_category() from public, anon, authenticated;

create trigger connectify_sync_customer_need_category
before insert or update of category_id, category
on public.customer_needs
for each row
execute function public.connectify_sync_customer_need_category();

drop policy if exists "Customer needs are publicly readable" on public.customer_needs;

create policy "Customers and matching businesses can view needs"
on public.customer_needs
for select
to authenticated
using (
  (select auth.uid()) = customer_id
  or exists (
    select 1
    from public.profiles p
    where p.id = (select auth.uid())
      and p.user_type = 'Business'
      and lower(btrim(p.category)) = lower(btrim(customer_needs.category))
  )
  or exists (
    select 1
    from public.businesses b
    join public.business_categories bc on bc.business_id = b.id
    where b.owner_id = (select auth.uid())
      and b.status = 'published'
      and bc.category_id = customer_needs.category_id
  )
);
