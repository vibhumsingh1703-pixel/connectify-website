-- Connectify: make Business publishing free for every verified Business account.
-- Additive policy update; existing product ideas and user data are preserved.

drop policy if exists "Subscribed businesses can publish product ideas" on public.product_ideas;
drop policy if exists "Subscribed businesses can update their product ideas" on public.product_ideas;
drop policy if exists "Businesses can publish product ideas" on public.product_ideas;
drop policy if exists "Businesses can update their product ideas" on public.product_ideas;

create policy "Businesses can publish product ideas"
on public.product_ideas for insert to authenticated
with check (
  auth.uid() = owner_id
  and exists (select 1 from public.profiles p where p.id = auth.uid() and p.user_type = 'Business')
);

create policy "Businesses can update their product ideas"
on public.product_ideas for update to authenticated
using (
  auth.uid() = owner_id
  and exists (select 1 from public.profiles p where p.id = auth.uid() and p.user_type = 'Business')
)
with check (
  auth.uid() = owner_id
  and exists (select 1 from public.profiles p where p.id = auth.uid() and p.user_type = 'Business')
);
