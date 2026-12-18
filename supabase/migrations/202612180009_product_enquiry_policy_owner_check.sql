-- Fix explicit outer-row qualification in the product enquiry insert policy.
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
      where product.id = connectify_product_enquiries.product_id
        and product.seller_id = connectify_product_enquiries.seller_id
        and product.status = 'published'
        and product.is_active = true
    )
  );