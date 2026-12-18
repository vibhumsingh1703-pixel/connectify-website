-- Connectify product purchase enquiries. No checkout, payment, commission or order creation.
create table if not exists public.connectify_product_enquiries (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.connectify_products(id) on delete cascade,
  seller_id uuid not null references public.profiles(id) on delete cascade,
  customer_id uuid not null references public.profiles(id) on delete cascade,
  quantity integer not null default 1 check (quantity between 1 and 99),
  message text not null default '' check (char_length(message) <= 2000),
  seller_response text check (seller_response is null or char_length(seller_response) <= 2000),
  status text not null default 'pending'
    check (status in ('pending','responded','accepted','declined','closed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists connectify_product_enquiries_seller_created_idx
  on public.connectify_product_enquiries (seller_id, created_at desc);
create index if not exists connectify_product_enquiries_customer_created_idx
  on public.connectify_product_enquiries (customer_id, created_at desc);

alter table public.connectify_product_enquiries enable row level security;

revoke all on public.connectify_product_enquiries from anon;
grant select, insert on public.connectify_product_enquiries to authenticated;
revoke update on public.connectify_product_enquiries from authenticated;
grant update (status, seller_response, updated_at)
  on public.connectify_product_enquiries to authenticated;

drop policy if exists "Enquiry participants can view their enquiries"
  on public.connectify_product_enquiries;
create policy "Enquiry participants can view their enquiries"
  on public.connectify_product_enquiries
  for select to authenticated
  using (
    (select auth.uid()) = customer_id
    or (select auth.uid()) = seller_id
  );

drop policy if exists "Customers can enquire about published products"
  on public.connectify_product_enquiries;
create policy "Customers can enquire about published products"
  on public.connectify_product_enquiries
  for insert to authenticated
  with check (
    customer_id = (select auth.uid())
    and seller_id <> customer_id
    and status = 'pending'
    and seller_response is null
    and exists (
      select 1
      from public.profiles customer_profile
      where customer_profile.id = (select auth.uid())
        and customer_profile.user_type = 'Customer'
    )
    and exists (
      select 1
      from public.connectify_products product
      where product.id = product_id
        and product.seller_id = seller_id
        and product.status = 'published'
        and product.is_active = true
    )
  );

drop policy if exists "Sellers can respond to their product enquiries"
  on public.connectify_product_enquiries;
create policy "Sellers can respond to their product enquiries"
  on public.connectify_product_enquiries
  for update to authenticated
  using (
    seller_id = (select auth.uid())
  )
  with check (
    seller_id = (select auth.uid())
    and status in ('pending','responded','accepted','declined','closed')
  );