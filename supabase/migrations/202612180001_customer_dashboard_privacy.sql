-- Connectify Customer Dashboard 2.0 and customer-controlled contact sharing.
-- Additive migration: creates private customer profile, order foundation and consent requests.
-- No checkout is activated by this migration. Orders are created only by trusted server code.

create table if not exists public.customer_private_profiles (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  full_name text not null default '',
  address_line text not null default '',
  city text not null default '',
  state text not null default '',
  pincode text not null default '',
  contact_number text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.customer_private_profiles enable row level security;
drop policy if exists "Customers manage their own private profile" on public.customer_private_profiles;
create policy "Customers manage their own private profile"
on public.customer_private_profiles for all to authenticated
using (auth.uid() = user_id and exists (
  select 1 from public.profiles p where p.id = auth.uid() and p.user_type = 'Customer'
))
with check (auth.uid() = user_id and exists (
  select 1 from public.profiles p where p.id = auth.uid() and p.user_type = 'Customer'
));

-- A business may read a customer's private profile only for an existing order,
-- with an active subscription AND a customer-approved access request.
create table if not exists public.customer_orders (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles(id) on delete restrict,
  business_id uuid not null references public.profiles(id) on delete restrict,
  order_reference text not null unique,
  status text not null default 'placed'
    check (status in ('placed','confirmed','processing','shipped','delivered','cancelled','refunded')),
  total_amount numeric(12,2),
  currency text not null default 'INR',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (customer_id <> business_id)
);
create index if not exists customer_orders_customer_created_idx
  on public.customer_orders(customer_id, created_at desc);
create index if not exists customer_orders_business_created_idx
  on public.customer_orders(business_id, created_at desc);

alter table public.customer_orders enable row level security;
drop policy if exists "Customers can view their own orders" on public.customer_orders;
create policy "Customers can view their own orders"
on public.customer_orders for select to authenticated using (auth.uid() = customer_id);
drop policy if exists "Businesses can view their own orders" on public.customer_orders;
create policy "Businesses can view their own orders"
on public.customer_orders for select to authenticated using (auth.uid() = business_id);

-- No authenticated or anonymous client can create or alter orders.
revoke all on public.customer_orders from anon, authenticated;
grant select on public.customer_orders to authenticated;
grant all on public.customer_orders to service_role;

create table if not exists public.customer_contact_access_requests (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.customer_orders(id) on delete cascade,
  customer_id uuid not null references public.profiles(id) on delete cascade,
  business_id uuid not null references public.profiles(id) on delete cascade,
  reason text not null default 'Order fulfilment and delivery',
  status text not null default 'pending'
    check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  unique (order_id, business_id)
);
create index if not exists customer_contact_requests_customer_idx
  on public.customer_contact_access_requests(customer_id, created_at desc);
create index if not exists customer_contact_requests_business_idx
  on public.customer_contact_access_requests(business_id, created_at desc);

alter table public.customer_contact_access_requests enable row level security;
drop policy if exists "Customers can view contact requests addressed to them" on public.customer_contact_access_requests;
create policy "Customers can view contact requests addressed to them"
on public.customer_contact_access_requests for select to authenticated
using (auth.uid() = customer_id);
drop policy if exists "Businesses can view their contact requests" on public.customer_contact_access_requests;
create policy "Businesses can view their contact requests"
on public.customer_contact_access_requests for select to authenticated
using (auth.uid() = business_id);
drop policy if exists "Subscribed businesses can request order contact access" on public.customer_contact_access_requests;
create policy "Subscribed businesses can request order contact access"
on public.customer_contact_access_requests for insert to authenticated
with check (
  auth.uid() = business_id
  and status = 'pending'
  and exists (
    select 1 from public.profiles p
    where p.id = auth.uid() and p.user_type = 'Business'
  )
  and exists (
    select 1 from public.customer_orders o
    where o.id = order_id
      and o.customer_id = customer_id
      and o.business_id = auth.uid()
  )
  and exists (
    select 1 from public.business_subscriptions s
    where s.user_id = auth.uid()
      and s.status in ('active','trialing')
      and (s.current_period_end is null or s.current_period_end > now())
  )
);

revoke all on public.customer_contact_access_requests from anon, authenticated;
grant select, insert on public.customer_contact_access_requests to authenticated;
grant all on public.customer_contact_access_requests to service_role;

-- Customers respond through this RPC so they cannot change the request's owner/order/business.
create or replace function public.connectify_respond_customer_contact_request(
  p_request_id uuid,
  p_approve boolean
)
returns text
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  new_status text;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;
  new_status := case when p_approve then 'approved' else 'rejected' end;
  update public.customer_contact_access_requests
     set status = new_status, responded_at = now()
   where id = p_request_id
     and customer_id = auth.uid()
     and status = 'pending';
  if not found then
    raise exception 'This request is unavailable or has already been answered';
  end if;
  return new_status;
end;
$$;
revoke all on function public.connectify_respond_customer_contact_request(uuid,boolean) from public;
grant execute on function public.connectify_respond_customer_contact_request(uuid,boolean) to authenticated;

-- Only the customer or a currently subscribed business with approved access for
-- an order belonging to that same business can read private contact details.
drop policy if exists "Approved subscribed businesses can view customer contact" on public.customer_private_profiles;
create policy "Approved subscribed businesses can view customer contact"
on public.customer_private_profiles for select to authenticated
using (
  exists (
    select 1
    from public.customer_contact_access_requests r
    join public.customer_orders o on o.id = r.order_id
    join public.business_subscriptions s on s.user_id = r.business_id
    join public.profiles b on b.id = r.business_id
    where r.customer_id = customer_private_profiles.user_id
      and r.business_id = auth.uid()
      and o.customer_id = customer_private_profiles.user_id
      and o.business_id = auth.uid()
      and r.status = 'approved'
      and b.user_type = 'Business'
      and s.status in ('active','trialing')
      and (s.current_period_end is null or s.current_period_end > now())
  )
);

grant select, insert, update, delete on public.customer_private_profiles to authenticated;
revoke all on public.customer_private_profiles from anon;

comment on table public.customer_private_profiles is
'Customer private profile. Visible to the owner; businesses require an existing order, active subscription, and explicit customer approval.';
comment on table public.customer_orders is
'Order foundation. Rows must be created/updated by trusted server-side checkout or order management only; no client checkout is enabled by this migration.';
comment on table public.customer_contact_access_requests is
'Business contact access requests tied to a real order. Customer consent is required and can be checked/revoked by future server workflows.';


-- Extend the database chat guard to cover obvious attempts to exchange home or delivery details.
-- This is a safety layer in addition to the customer dashboard's input warning.
create or replace function public.connectify_block_contact_details_in_chat()
returns trigger
language plpgsql
set search_path = pg_catalog, public
as $$
declare
  message_text text;
begin
  message_text := coalesce(new.message, '');
  if message_text ~* '[A-Z0-9._%+-]+@[A-Z0-9.-]+[.][A-Z]{2,}'
     or message_text ~* '[A-Z0-9._%+-]+[[:space:]]*(\\[at\\]|\\(at\\)|[[:space:]]at[[:space:]])[[:space:]]*[A-Z0-9.-]+[[:space:]]*(\\[dot\\]|\\(dot\\)|[[:space:]]dot[[:space:]])[[:space:]]*[A-Z]{2,}'
     or (message_text !~ '(^|[^0-9])[0-9]{4}-[0-9]{2}-[0-9]{2}([^0-9]|$)'
         and message_text ~ '(^|[^[:alnum:]])[+]?[0-9][0-9[:space:]().-]{6,}[0-9]([^[:alnum:]]|$)')
     or message_text ~* '(instagram[.]com|instagr[.]am|instagram[[:space:]]*[:=][[:space:]]*@?[A-Z0-9._]{2,30}|(^|[^[:alnum:]])@[A-Z0-9._]{2,30}([^[:alnum:]_]|$))'
     or message_text ~* '(my[[:space:]]+address|home[[:space:]]+address|delivery[[:space:]]+address|address[[:space:]]+is|house[[:space:]]+(number|no)|flat[[:space:]]+(number|no)|pin[[:space:]]*code|pincode)'
  then
    raise exception using
      errcode = '22023',
      message = 'Connectify chat does not allow sharing phone numbers, personal email addresses, social accounts, PIN codes, or home and delivery addresses.';
  end if;
  return new;
end;
$$;
