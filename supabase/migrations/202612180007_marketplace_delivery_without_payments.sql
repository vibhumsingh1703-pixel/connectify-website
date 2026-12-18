-- Connectify marketplace + delivery foundation (payments/commission intentionally excluded)
-- Additive, rerunnable. Existing customer/community tables and data are preserved.
-- Blue Dart is the selected carrier; live booking requires approved credentials and a verified API contract.

alter table public.customer_orders
  add column if not exists delivery_type text not null default 'physical',
  add column if not exists items_subtotal numeric(12,2) not null default 0,
  add column if not exists shipping_amount numeric(12,2) not null default 0,
  add column if not exists shipping_charge_type text not null default 'paid',
  add column if not exists shipping_provider text,
  add column if not exists delivery_status text not null default 'awaiting_payment',
  add column if not exists delivered_at timestamptz,
  add column if not exists cancelled_at timestamptz;

do $constraints$
begin
  if not exists (select 1 from pg_constraint where conname='customer_orders_delivery_type_check') then
    alter table public.customer_orders add constraint customer_orders_delivery_type_check check (delivery_type in ('physical','digital'));
  end if;
  if not exists (select 1 from pg_constraint where conname='customer_orders_shipping_charge_type_check') then
    alter table public.customer_orders add constraint customer_orders_shipping_charge_type_check check (shipping_charge_type in ('free','paid'));
  end if;
  if not exists (select 1 from pg_constraint where conname='customer_orders_delivery_status_check') then
    alter table public.customer_orders add constraint customer_orders_delivery_status_check check (delivery_status in ('awaiting_payment','confirmed','processing','ready_for_pickup','pickup_requested','picked_up','in_transit','out_for_delivery','delivered','delivery_failed','rto_initiated','returned','cancelled','exception'));
  end if;
  if not exists (select 1 from pg_constraint where conname='customer_orders_delivery_amounts_check') then
    alter table public.customer_orders add constraint customer_orders_delivery_amounts_check check (items_subtotal >= 0 and shipping_amount >= 0);
  end if;
end
$constraints$;

create table if not exists public.connectify_seller_profiles (
  seller_id uuid primary key references public.profiles(id) on delete restrict,
  store_name text not null,
  store_description text not null default '',
  support_email text,
  support_phone text,
  gstin text,
  verification_status text not null default 'pending' check (verification_status in ('pending','approved','rejected','suspended')),
  admin_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists connectify_seller_profiles_status_idx on public.connectify_seller_profiles(verification_status,created_at desc);

create table if not exists public.connectify_products (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles(id) on delete restrict,
  name text not null check (length(trim(name)) between 2 and 180),
  description text not null default '',
  category text not null default 'Other',
  product_type text not null default 'physical' check (product_type in ('physical','digital')),
  price numeric(12,2) not null check (price >= 0),
  currency text not null default 'INR' check (currency='INR'),
  image_urls text[] not null default '{}',
  sku text,
  stock_quantity integer check (stock_quantity is null or stock_quantity >= 0),
  shipping_mode text not null default 'paid' check (shipping_mode in ('free','paid')),
  shipping_fee numeric(12,2) not null default 0 check (shipping_fee >= 0),
  digital_file_path text,
  digital_file_name text,
  digital_license_terms text,
  status text not null default 'draft' check (status in ('draft','pending_review','published','rejected','archived')),
  moderation_note text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (seller_id,sku),
  check ((product_type='physical') or (shipping_mode='free' and shipping_fee=0))
);
create index if not exists connectify_products_seller_status_idx on public.connectify_products(seller_id,status,created_at desc);
create index if not exists connectify_products_public_catalog_idx on public.connectify_products(status,is_active,created_at desc);
create index if not exists connectify_products_category_idx on public.connectify_products(category,status,is_active);

create table if not exists public.connectify_seller_pickup_addresses (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles(id) on delete cascade,
  contact_name text not null,
  contact_phone text not null,
  address_line1 text not null,
  address_line2 text,
  landmark text,
  city text not null,
  state text not null,
  pincode text not null,
  country text not null default 'India',
  is_default boolean not null default false,
  verification_status text not null default 'unverified' check (verification_status in ('unverified','pending','verified','rejected')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists connectify_pickup_addresses_seller_idx on public.connectify_seller_pickup_addresses(seller_id,is_default);
create unique index if not exists connectify_pickup_addresses_one_default_uidx on public.connectify_seller_pickup_addresses(seller_id) where is_default=true;

create table if not exists public.connectify_order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.customer_orders(id) on delete restrict,
  product_id uuid references public.connectify_products(id) on delete set null,
  seller_id uuid not null references public.profiles(id) on delete restrict,
  product_name_snapshot text not null,
  product_type_snapshot text not null check (product_type_snapshot in ('physical','digital')),
  sku_snapshot text,
  quantity integer not null check (quantity > 0),
  unit_price numeric(12,2) not null check (unit_price >= 0),
  line_subtotal numeric(12,2) not null check (line_subtotal >= 0),
  shipping_mode_snapshot text not null check (shipping_mode_snapshot in ('free','paid')),
  line_shipping_amount numeric(12,2) not null default 0 check (line_shipping_amount >= 0),
  created_at timestamptz not null default now()
);
create index if not exists connectify_order_items_order_idx on public.connectify_order_items(order_id);
create index if not exists connectify_order_items_seller_idx on public.connectify_order_items(seller_id,created_at desc);

create table if not exists public.connectify_delivery_addresses (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.customer_orders(id) on delete restrict,
  customer_id uuid not null references public.profiles(id) on delete restrict,
  recipient_name text not null,
  contact_phone text not null,
  address_line1 text not null,
  address_line2 text,
  landmark text,
  city text not null,
  state text not null,
  pincode text not null,
  country text not null default 'India',
  created_at timestamptz not null default now()
);
create index if not exists connectify_delivery_addresses_customer_idx on public.connectify_delivery_addresses(customer_id);

create table if not exists public.connectify_shipments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.customer_orders(id) on delete restrict,
  seller_id uuid not null references public.profiles(id) on delete restrict,
  customer_id uuid not null references public.profiles(id) on delete restrict,
  courier_provider text not null default 'blue_dart' check (courier_provider='blue_dart'),
  service_type text,
  awb_number text unique,
  tracking_url text,
  shipment_status text not null default 'awaiting_booking' check (shipment_status in ('awaiting_booking','pickup_requested','pickup_scheduled','picked_up','in_transit','out_for_delivery','delivered','delivery_failed','rto_initiated','returned','cancelled','exception')),
  shipping_amount numeric(12,2) not null default 0 check (shipping_amount >= 0),
  pickup_requested_at timestamptz,
  picked_up_at timestamptz,
  expected_delivery_at timestamptz,
  delivered_at timestamptz,
  last_tracking_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists connectify_shipments_seller_status_idx on public.connectify_shipments(seller_id,shipment_status,created_at desc);
create index if not exists connectify_shipments_customer_idx on public.connectify_shipments(customer_id,created_at desc);

create table if not exists public.connectify_shipment_events (
  id uuid primary key default gen_random_uuid(),
  shipment_id uuid not null references public.connectify_shipments(id) on delete restrict,
  provider_event_id text,
  event_code text,
  event_status text not null,
  description text not null,
  location text,
  occurred_at timestamptz not null,
  created_at timestamptz not null default now()
);
create unique index if not exists connectify_shipment_events_provider_event_uidx on public.connectify_shipment_events(provider_event_id) where provider_event_id is not null;
create index if not exists connectify_shipment_events_timeline_idx on public.connectify_shipment_events(shipment_id,occurred_at desc);

create table if not exists public.connectify_courier_webhook_events (
  id uuid primary key default gen_random_uuid(),
  provider text not null default 'blue_dart' check (provider='blue_dart'),
  provider_event_id text,
  signature_verified boolean not null default false,
  payload jsonb not null,
  processing_status text not null default 'received' check (processing_status in ('received','processed','ignored','failed')),
  processing_error text,
  received_at timestamptz not null default now(),
  processed_at timestamptz
);
create unique index if not exists connectify_courier_webhook_event_uidx on public.connectify_courier_webhook_events(provider,provider_event_id) where provider_event_id is not null;

alter table public.connectify_seller_profiles enable row level security;
alter table public.connectify_products enable row level security;
alter table public.connectify_seller_pickup_addresses enable row level security;
alter table public.connectify_order_items enable row level security;
alter table public.connectify_delivery_addresses enable row level security;
alter table public.connectify_shipments enable row level security;
alter table public.connectify_shipment_events enable row level security;
alter table public.connectify_courier_webhook_events enable row level security;

do $policies$
begin
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='connectify_seller_profiles' and policyname='Sellers view and create own seller profile') then
    create policy "Sellers view and create own seller profile" on public.connectify_seller_profiles for select to authenticated using (seller_id=(select auth.uid()));
    create policy "Sellers create own seller profile" on public.connectify_seller_profiles for insert to authenticated with check (seller_id=(select auth.uid()) and exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.user_type='Business'));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='connectify_seller_profiles' and policyname='Sellers update own pending seller profile') then
    create policy "Sellers update own pending seller profile" on public.connectify_seller_profiles for update to authenticated using (seller_id=(select auth.uid()) and verification_status in ('pending','rejected')) with check (seller_id=(select auth.uid()) and verification_status in ('pending','rejected'));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='connectify_products' and policyname='Public can view active published products') then
    create policy "Public can view active published products" on public.connectify_products for select to anon,authenticated using (status='published' and is_active=true);
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='connectify_products' and policyname='Sellers can view their own products') then
    create policy "Sellers can view their own products" on public.connectify_products for select to authenticated using (seller_id=(select auth.uid()));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='connectify_products' and policyname='Sellers create products for review') then
    create policy "Sellers create products for review" on public.connectify_products for insert to authenticated with check (seller_id=(select auth.uid()) and status in ('draft','pending_review') and exists(select 1 from public.profiles p join public.connectify_seller_profiles sp on sp.seller_id=p.id where p.id=(select auth.uid()) and p.user_type='Business' and sp.verification_status='approved'));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='connectify_products' and policyname='Sellers update own unapproved products') then
    create policy "Sellers update own unapproved products" on public.connectify_products for update to authenticated using (seller_id=(select auth.uid()) and status in ('draft','pending_review','rejected','archived')) with check (seller_id=(select auth.uid()) and status in ('draft','pending_review','rejected','archived'));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='connectify_seller_pickup_addresses' and policyname='Sellers manage own pickup addresses') then
    create policy "Sellers manage own pickup addresses" on public.connectify_seller_pickup_addresses for all to authenticated using (seller_id=(select auth.uid()) and exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.user_type='Business')) with check (seller_id=(select auth.uid()) and exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.user_type='Business'));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='connectify_order_items' and policyname='Customers and sellers view their order items') then
    create policy "Customers and sellers view their order items" on public.connectify_order_items for select to authenticated using (seller_id=(select auth.uid()) or exists(select 1 from public.customer_orders o where o.id=connectify_order_items.order_id and o.customer_id=(select auth.uid())));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='connectify_delivery_addresses' and policyname='Customers view own delivery address snapshots') then
    create policy "Customers view own delivery address snapshots" on public.connectify_delivery_addresses for select to authenticated using (customer_id=(select auth.uid()));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='connectify_shipments' and policyname='Customers and sellers view their shipments') then
    create policy "Customers and sellers view their shipments" on public.connectify_shipments for select to authenticated using (customer_id=(select auth.uid()) or seller_id=(select auth.uid()));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='connectify_shipment_events' and policyname='Customers and sellers view shipment events') then
    create policy "Customers and sellers view shipment events" on public.connectify_shipment_events for select to authenticated using (exists(select 1 from public.connectify_shipments s where s.id=connectify_shipment_events.shipment_id and (s.customer_id=(select auth.uid()) or s.seller_id=(select auth.uid()))));
  end if;
end
$policies$;

grant select on public.connectify_seller_profiles to authenticated;
grant insert,update on public.connectify_seller_profiles to authenticated;
grant select on public.connectify_products to anon,authenticated;
grant insert,update on public.connectify_products to authenticated;
grant select,insert,update,delete on public.connectify_seller_pickup_addresses to authenticated;
grant select on public.connectify_order_items,public.connectify_delivery_addresses,public.connectify_shipments,public.connectify_shipment_events to authenticated;
grant all on public.connectify_seller_profiles,public.connectify_products,public.connectify_seller_pickup_addresses,public.connectify_order_items,public.connectify_delivery_addresses,public.connectify_shipments,public.connectify_shipment_events,public.connectify_courier_webhook_events,public.customer_orders to service_role;
revoke all on public.connectify_courier_webhook_events from anon,authenticated;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('connectify-digital-products','connectify-digital-products',false,52428800,array['application/pdf','application/zip','application/epub+zip','image/jpeg','image/png'])
on conflict (id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

do $storage_policies$
begin
  if not exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='Sellers upload digital files to their own product folders') then
    create policy "Sellers upload digital files to their own product folders" on storage.objects for insert to authenticated with check (
      bucket_id='connectify-digital-products'
      and (storage.foldername(name))[1]=(select auth.uid())::text
      and exists(select 1 from public.connectify_products p where p.id::text=(storage.foldername(name))[2] and p.seller_id=(select auth.uid()) and p.product_type='digital')
    );
  end if;
  if not exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='Sellers read their own digital files') then
    create policy "Sellers read their own digital files" on storage.objects for select to authenticated using (
      bucket_id='connectify-digital-products' and (storage.foldername(name))[1]=(select auth.uid())::text
    );
  end if;
  if not exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='Sellers update their own digital files') then
    create policy "Sellers update their own digital files" on storage.objects for update to authenticated using (
      bucket_id='connectify-digital-products' and (storage.foldername(name))[1]=(select auth.uid())::text
    ) with check (
      bucket_id='connectify-digital-products' and (storage.foldername(name))[1]=(select auth.uid())::text
    );
  end if;
  if not exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='Sellers delete their own digital files') then
    create policy "Sellers delete their own digital files" on storage.objects for delete to authenticated using (
      bucket_id='connectify-digital-products' and (storage.foldername(name))[1]=(select auth.uid())::text
    );
  end if;
end
$storage_policies$;


do $seller_update_policy$
begin
  if not exists(select 1 from pg_policies where schemaname='public' and tablename='connectify_seller_profiles' and policyname='Approved sellers update store details without changing approval') then
    create policy "Approved sellers update store details without changing approval" on public.connectify_seller_profiles for update to authenticated
    using (seller_id=(select auth.uid()) and verification_status='approved')
    with check (seller_id=(select auth.uid()) and verification_status='approved');
  end if;
end
$seller_update_policy$;

create table if not exists public.connectify_wishlists (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles(id) on delete cascade,
  product_id uuid not null references public.connectify_products(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique(customer_id,product_id)
);
alter table public.connectify_wishlists enable row level security;
do $wishlist_policy$
begin
  if not exists(select 1 from pg_policies where schemaname='public' and tablename='connectify_wishlists' and policyname='Customers manage their own wishlist') then
    create policy "Customers manage their own wishlist" on public.connectify_wishlists for all to authenticated
    using (customer_id=(select auth.uid()))
    with check (customer_id=(select auth.uid()) and exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.user_type='Customer'));
  end if;
end
$wishlist_policy$;
grant select,insert,delete on public.connectify_wishlists to authenticated;

create table if not exists public.connectify_product_reviews (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.connectify_products(id) on delete cascade,
  customer_id uuid not null references public.profiles(id) on delete restrict,
  order_id uuid not null references public.customer_orders(id) on delete restrict,
  rating integer not null check (rating between 1 and 5),
  title text not null default '',
  review text not null check (length(trim(review)) between 5 and 3000),
  created_at timestamptz not null default now(),
  unique(product_id,customer_id,order_id)
);
create index if not exists connectify_product_reviews_product_idx on public.connectify_product_reviews(product_id,created_at desc);
alter table public.connectify_product_reviews enable row level security;
do $review_policy$
begin
  if not exists(select 1 from pg_policies where schemaname='public' and tablename='connectify_product_reviews' and policyname='Public can read reviews for published products') then
    create policy "Public can read reviews for published products" on public.connectify_product_reviews for select to anon,authenticated
    using (exists(select 1 from public.connectify_products p where p.id=connectify_product_reviews.product_id and p.status='published' and p.is_active=true));
  end if;
  if not exists(select 1 from pg_policies where schemaname='public' and tablename='connectify_product_reviews' and policyname='Customers review products from delivered orders') then
    create policy "Customers review products from delivered orders" on public.connectify_product_reviews for insert to authenticated
    with check (customer_id=(select auth.uid()) and exists(
      select 1 from public.customer_orders o join public.connectify_order_items i on i.order_id=o.id
      where o.id=connectify_product_reviews.order_id and o.customer_id=(select auth.uid())
      and o.delivery_status='delivered' and i.product_id=connectify_product_reviews.product_id
    ));
  end if;
end
$review_policy$;
grant select,insert on public.connectify_product_reviews to anon,authenticated;


-- Deliberately no customer insert/update policies for orders, shipment rows, payment data or digital downloads.
-- Those operations require a later, separately authorized secure checkout/payment implementation.
