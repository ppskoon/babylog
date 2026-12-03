-- Baby Log: run once in Supabase → SQL Editor → New query → Run.
-- Then add your two email addresses with the INSERT at the bottom.

create table if not exists public.members (email text primary key);
create table if not exists public.entries (
  id text primary key,
  data jsonb,
  deleted boolean not null default false,
  updated_at timestamptz not null default now()
);
create table if not exists public.meta (
  id text primary key,
  data jsonb,
  updated_at timestamptz not null default now()
);
create index if not exists entries_updated_at on public.entries (updated_at);

create or replace function public.touch() returns trigger language plpgsql as $$
begin new.updated_at = clock_timestamp(); return new; end $$;
drop trigger if exists entries_touch on public.entries;
create trigger entries_touch before insert or update on public.entries for each row execute function public.touch();
drop trigger if exists meta_touch on public.meta;
create trigger meta_touch before insert or update on public.meta for each row execute function public.touch();

-- only people on the members list can read or write anything
create or replace function public.is_member() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.members where lower(email) = lower(auth.jwt() ->> 'email'))
$$;

alter table public.members enable row level security;
alter table public.entries enable row level security;
alter table public.meta    enable row level security;

drop policy if exists "members read own" on public.members;
create policy "members read own" on public.members for select to authenticated
  using (lower(email) = lower(auth.jwt() ->> 'email'));
drop policy if exists "family entries" on public.entries;
create policy "family entries" on public.entries for all to authenticated
  using (public.is_member()) with check (public.is_member());
drop policy if exists "family meta" on public.meta;
create policy "family meta" on public.meta for all to authenticated
  using (public.is_member()) with check (public.is_member());

-- the app talks to these tables through the API as a signed-in user
grant usage on schema public to authenticated;
grant select, insert, update on public.entries, public.meta to authenticated;
grant select on public.members to authenticated;
revoke all on public.entries, public.meta, public.members from anon;

-- live updates between phones
do $$ begin
  alter publication supabase_realtime add table public.entries, public.meta;
exception when duplicate_object then null; end $$;

-- ↓ put your own two addresses here, then run
-- insert into public.members (email) values ('you@example.com'), ('maria@example.com');
