create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text not null
    check (char_length(btrim(display_name)) between 2 and 32),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

revoke all on table public.profiles from anon, authenticated;
grant select on table public.profiles to authenticated;
grant update (display_name) on table public.profiles to authenticated;

drop policy if exists "Players can read their own profile" on public.profiles;
create policy "Players can read their own profile"
  on public.profiles
  for select
  to authenticated
  using ((select auth.uid()) = id);

drop policy if exists "Players can update their own profile" on public.profiles;
create policy "Players can update their own profile"
  on public.profiles
  for update
  to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

create or replace function public.create_spa_profile_for_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  player_name text;
begin
  player_name := coalesce(
    nullif(btrim(new.raw_user_meta_data ->> 'display_name'), ''),
    nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''),
    nullif(btrim(new.raw_user_meta_data ->> 'name'), ''),
    'Spa player'
  );
  if char_length(player_name) not between 2 and 32 then
    player_name := 'Spa player';
  end if;

  insert into public.profiles (id, display_name)
  values (new.id, player_name);
  return new;
end;
$$;

revoke all on function public.create_spa_profile_for_auth_user() from public;

drop trigger if exists on_auth_user_created_spa_profile on auth.users;
create trigger on_auth_user_created_spa_profile
  after insert on auth.users
  for each row execute function public.create_spa_profile_for_auth_user();

create or replace function public.touch_spa_profile_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

revoke all on function public.touch_spa_profile_updated_at() from public;

drop trigger if exists touch_spa_profile_updated_at on public.profiles;
create trigger touch_spa_profile_updated_at
  before update on public.profiles
  for each row execute function public.touch_spa_profile_updated_at();
