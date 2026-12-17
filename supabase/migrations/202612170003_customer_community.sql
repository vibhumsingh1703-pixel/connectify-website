-- Connectify Customer Community: product discovery, idea validation and reviews.
-- Additive migration only. Existing tables, columns and policies remain untouched.

create table if not exists public.product_ideas (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  product_name text not null check (char_length(btrim(product_name)) between 2 and 120),
  description text not null check (char_length(btrim(description)) between 10 and 5000),
  category text not null default 'Other',
  price_range text,
  launch_stage text not null default 'idea'
    check (launch_stage in ('idea','prototype','coming_soon','launched')),
  cover_image_url text,
  published boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists product_ideas_published_created_idx
  on public.product_ideas(published, created_at desc);
create index if not exists product_ideas_owner_idx on public.product_ideas(owner_id);

create table if not exists public.product_idea_votes (
  id uuid primary key default gen_random_uuid(),
  idea_id uuid not null references public.product_ideas(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  vote text not null check (vote in ('interested','maybe','not_for_me')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (idea_id,user_id)
);
create index if not exists product_idea_votes_idea_idx on public.product_idea_votes(idea_id);

create table if not exists public.product_idea_feedback (
  id uuid primary key default gen_random_uuid(),
  idea_id uuid not null references public.product_ideas(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  message text not null check (char_length(btrim(message)) between 2 and 1500),
  created_at timestamptz not null default now()
);
create index if not exists product_idea_feedback_idea_idx
  on public.product_idea_feedback(idea_id,created_at desc);

create table if not exists public.customer_product_reviews (
  id uuid primary key default gen_random_uuid(),
  idea_id uuid not null references public.product_ideas(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  rating integer not null check (rating between 1 and 5),
  review text not null check (char_length(btrim(review)) between 5 and 2000),
  experience_type text not null default 'tried_self_reported'
    check (experience_type in ('purchased_self_reported','tried_self_reported')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (idea_id,user_id)
);
create index if not exists customer_product_reviews_idea_idx
  on public.customer_product_reviews(idea_id,created_at desc);

create table if not exists public.product_idea_follows (
  idea_id uuid not null references public.product_ideas(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (idea_id,user_id)
);

alter table public.product_ideas enable row level security;
alter table public.product_idea_votes enable row level security;
alter table public.product_idea_feedback enable row level security;
alter table public.customer_product_reviews enable row level security;
alter table public.product_idea_follows enable row level security;

-- Published ideas are discoverable publicly; owners can also see their own unpublished ideas.
drop policy if exists "Published product ideas are discoverable" on public.product_ideas;
create policy "Published product ideas are discoverable" on public.product_ideas
for select to anon, authenticated using (published = true or auth.uid() = owner_id);

drop policy if exists "Businesses can publish product ideas" on public.product_ideas;
create policy "Businesses can publish product ideas" on public.product_ideas
for insert to authenticated with check (
  auth.uid() = owner_id and exists (
    select 1 from public.profiles p where p.id = auth.uid()
    and p.user_type in ('Business','Service Provider')
  )
);
drop policy if exists "Owners can update their product ideas" on public.product_ideas;
create policy "Owners can update their product ideas" on public.product_ideas
for update to authenticated using (auth.uid() = owner_id)
with check (auth.uid() = owner_id);
drop policy if exists "Owners can delete their product ideas" on public.product_ideas;
create policy "Owners can delete their product ideas" on public.product_ideas
for delete to authenticated using (auth.uid() = owner_id);

-- Votes: one current vote per customer per idea; updates replace the prior vote.
drop policy if exists "Votes are publicly readable" on public.product_idea_votes;
drop policy if exists "Users can view their own idea votes" on public.product_idea_votes;
create policy "Users can view their own idea votes" on public.product_idea_votes
for select to authenticated using (auth.uid() = user_id);

-- Return aggregate vote totals without exposing individual customer identities.
create or replace function public.connectify_product_idea_vote_counts(p_idea_id uuid)
returns table(vote text, total bigint)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select v.vote, count(*)::bigint
  from public.product_idea_votes v
  where v.idea_id = p_idea_id
  group by v.vote;
$$;
revoke all on function public.connectify_product_idea_vote_counts(uuid) from public;
grant execute on function public.connectify_product_idea_vote_counts(uuid) to anon, authenticated;
drop policy if exists "Customers can vote on product ideas" on public.product_idea_votes;
create policy "Customers can vote on product ideas" on public.product_idea_votes
for insert to authenticated with check (
  auth.uid() = user_id and exists (
    select 1 from public.profiles p where p.id = auth.uid() and p.user_type = 'Customer'
  ) and exists (
    select 1 from public.product_ideas i where i.id = idea_id and i.published = true
  )
);
drop policy if exists "Customers can change their own votes" on public.product_idea_votes;
create policy "Customers can change their own votes" on public.product_idea_votes
for update to authenticated using (auth.uid() = user_id)
with check (auth.uid() = user_id and exists (
  select 1 from public.profiles p where p.id = auth.uid() and p.user_type = 'Customer'
));
drop policy if exists "Customers can remove their own votes" on public.product_idea_votes;
create policy "Customers can remove their own votes" on public.product_idea_votes
for delete to authenticated using (auth.uid() = user_id);

-- Feedback is public to read, but only customer accounts can post it.
drop policy if exists "Idea feedback is publicly readable" on public.product_idea_feedback;
create policy "Idea feedback is publicly readable" on public.product_idea_feedback
for select to anon, authenticated using (true);
drop policy if exists "Customers can leave idea feedback" on public.product_idea_feedback;
create policy "Customers can leave idea feedback" on public.product_idea_feedback
for insert to authenticated with check (
  auth.uid() = user_id and exists (
    select 1 from public.profiles p where p.id = auth.uid() and p.user_type = 'Customer'
  ) and exists (
    select 1 from public.product_ideas i where i.id = idea_id and i.published = true
  )
);
drop policy if exists "Authors can edit their idea feedback" on public.product_idea_feedback;
create policy "Authors can edit their idea feedback" on public.product_idea_feedback
for update to authenticated using (auth.uid() = user_id)
with check (auth.uid() = user_id);
drop policy if exists "Authors can delete their idea feedback" on public.product_idea_feedback;
create policy "Authors can delete their idea feedback" on public.product_idea_feedback
for delete to authenticated using (auth.uid() = user_id);

-- Reviews are only allowed after a product is marked launched. Experience labels are self-reported,
-- not independently verified purchases; the UI must never display a verified-purchase badge.
drop policy if exists "Product reviews are publicly readable" on public.customer_product_reviews;
create policy "Product reviews are publicly readable" on public.customer_product_reviews
for select to anon, authenticated using (true);
drop policy if exists "Customers can review launched products" on public.customer_product_reviews;
create policy "Customers can review launched products" on public.customer_product_reviews
for insert to authenticated with check (
  auth.uid() = user_id and exists (
    select 1 from public.profiles p where p.id = auth.uid() and p.user_type = 'Customer'
  ) and exists (
    select 1 from public.product_ideas i where i.id = idea_id and i.published = true and i.launch_stage = 'launched'
  )
);
drop policy if exists "Customers can update their own reviews" on public.customer_product_reviews;
create policy "Customers can update their own reviews" on public.customer_product_reviews
for update to authenticated using (auth.uid() = user_id)
with check (auth.uid() = user_id and exists (
  select 1 from public.profiles p where p.id = auth.uid() and p.user_type = 'Customer'
));
drop policy if exists "Customers can delete their own reviews" on public.customer_product_reviews;
create policy "Customers can delete their own reviews" on public.customer_product_reviews
for delete to authenticated using (auth.uid() = user_id);

-- Customers can follow ideas privately.
drop policy if exists "Customers can view their product follows" on public.product_idea_follows;
create policy "Customers can view their product follows" on public.product_idea_follows
for select to authenticated using (auth.uid() = user_id);
drop policy if exists "Customers can follow product ideas" on public.product_idea_follows;
create policy "Customers can follow product ideas" on public.product_idea_follows
for insert to authenticated with check (
  auth.uid() = user_id and exists (
    select 1 from public.profiles p where p.id = auth.uid() and p.user_type = 'Customer'
  )
);
drop policy if exists "Customers can unfollow product ideas" on public.product_idea_follows;
create policy "Customers can unfollow product ideas" on public.product_idea_follows
for delete to authenticated using (auth.uid() = user_id);

grant select on public.product_ideas, public.product_idea_votes,
  public.product_idea_feedback, public.customer_product_reviews to anon, authenticated;
grant insert, update, delete on public.product_ideas to authenticated;
grant insert, update, delete on public.product_idea_votes to authenticated;
grant insert, update, delete on public.product_idea_feedback to authenticated;
grant insert, update, delete on public.customer_product_reviews to authenticated;
grant select, insert, delete on public.product_idea_follows to authenticated;

comment on table public.product_ideas is 'Business-published ideas, prototypes, upcoming products and launches for the Connectify Customer Community.';
comment on table public.customer_product_reviews is 'Customer reviews with self-reported experience labels; no independent purchase verification is asserted.';
