-- Connectify privacy and chat contact-safety foundation
-- Additive migration. Does not drop tables, columns, or existing RLS policies.

create table if not exists public.private_contact_details (
  user_id uuid primary key references auth.users(id) on delete cascade,
  phone_number text,
  personal_email text,
  instagram_handle text,
  whatsapp_number text,
  allow_premium_access boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.private_contact_details enable row level security;

drop policy if exists "Users can read their own private contact details" on public.private_contact_details;
create policy "Users can read their own private contact details"
on public.private_contact_details for select to authenticated
using (auth.uid() = user_id);

drop policy if exists "Users can insert their own private contact details" on public.private_contact_details;
create policy "Users can insert their own private contact details"
on public.private_contact_details for insert to authenticated
with check (auth.uid() = user_id);

drop policy if exists "Users can update their own private contact details" on public.private_contact_details;
create policy "Users can update their own private contact details"
on public.private_contact_details for update to authenticated
using (auth.uid() = user_id)
with check (auth.uid() = user_id);

drop policy if exists "Users can delete their own private contact details" on public.private_contact_details;
create policy "Users can delete their own private contact details"
on public.private_contact_details for delete to authenticated
using (auth.uid() = user_id);

grant select, insert, update, delete on public.private_contact_details to authenticated;
revoke all on public.private_contact_details from anon;

-- Preserve existing Instagram values privately before blanking the public profile field.
insert into public.private_contact_details (user_id, instagram_handle)
select id, nullif(btrim(instagram), '')
from public.profiles
where nullif(btrim(instagram), '') is not null
on conflict (user_id) do update
set instagram_handle = coalesce(
  nullif(btrim(public.private_contact_details.instagram_handle), ''),
  excluded.instagram_handle
),
updated_at = now();

-- Prevent old clients or direct profile writes from putting Instagram back in public profiles.
create or replace function public.connectify_keep_profile_instagram_private()
returns trigger
language plpgsql
set search_path = pg_catalog, public
as $$
begin
  new.instagram := '';
  if coalesce(new.website, '') ~* '(instagram[.]com|instagr[.]am)' then
    new.website := '';
  end if;
  return new;
end;
$$;

drop trigger if exists connectify_keep_profile_instagram_private on public.profiles;
create trigger connectify_keep_profile_instagram_private
before insert or update of instagram, website on public.profiles
for each row execute function public.connectify_keep_profile_instagram_private();

update public.profiles
set instagram = '',
    website = case when coalesce(website, '') ~* '(instagram[.]com|instagr[.]am)' then '' else website end
where (instagram is not null and instagram <> '')
   or coalesce(website, '') ~* '(instagram[.]com|instagr[.]am)';

-- Database-level chat guard: this runs even if a client bypasses the website UI.
create or replace function public.connectify_block_contact_details_in_chat()
returns trigger
language plpgsql
set search_path = pg_catalog, public
as $$
declare
  message_text text;
begin
  message_text := coalesce(new.message, '');

  -- Standard email addresses.
  if message_text ~* '[A-Z0-9._%+-]+@[A-Z0-9.-]+[.][A-Z]{2,}' then
    raise exception using
      errcode = '22023',
      message = 'Connectify chat does not allow phone numbers, personal email addresses, or Instagram accounts.';
  end if;

  -- Commonly disguised email addresses such as name [at] domain [dot] com.
  if message_text ~* '[A-Z0-9._%+-]+[[:space:]]*(\[at\]|\(at\)|[[:space:]]at[[:space:]])[[:space:]]*[A-Z0-9.-]+[[:space:]]*(\[dot\]|\(dot\)|[[:space:]]dot[[:space:]])[[:space:]]*[A-Z]{2,}' then
    raise exception using
      errcode = '22023',
      message = 'Connectify chat does not allow phone numbers, personal email addresses, or Instagram accounts.';
  end if;

  -- Phone-like sequences with at least eight digits, including spaced or punctuated formats.
  if message_text !~ '(^|[^0-9])[0-9]{4}-[0-9]{2}-[0-9]{2}([^0-9]|$)'
     and message_text ~ '(^|[^[:alnum:]])[+]?[0-9][0-9[:space:]().-]{6,}[0-9]([^[:alnum:]]|$)' then
    raise exception using
      errcode = '22023',
      message = 'Connectify chat does not allow phone numbers, personal email addresses, or Instagram accounts.';
  end if;

  -- Instagram URLs, short links, and @handles.
  if message_text ~* '(instagram[.]com|instagr[.]am|instagram[[:space:]]*[:=][[:space:]]*@?[A-Z0-9._]{2,30}|(^|[^[:alnum:]])@[A-Z0-9._]{2,30}([^[:alnum:]_]|$))' then
    raise exception using
      errcode = '22023',
      message = 'Connectify chat does not allow phone numbers, personal email addresses, or Instagram accounts.';
  end if;

  return new;
end;
$$;

drop trigger if exists connectify_block_contact_details_in_chat on public.messages;
create trigger connectify_block_contact_details_in_chat
before insert or update of message on public.messages
for each row execute function public.connectify_block_contact_details_in_chat();

comment on table public.private_contact_details is
'Private contact details visible only to their owner by RLS. Premium access is not enabled by this migration.';
