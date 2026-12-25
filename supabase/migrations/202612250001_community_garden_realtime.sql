begin;

alter table public.community_posts replica identity full;

create table if not exists public.garden_live_signals (
  id integer primary key default 1 check (id = 1),
  leaderboard_revision bigint not null default 0,
  blessing_revision bigint not null default 0,
  award_revision bigint not null default 0,
  last_garden_owner_id uuid,
  updated_at timestamptz not null default now()
);

insert into public.garden_live_signals (id)
values (1)
on conflict (id) do nothing;

alter table public.garden_live_signals enable row level security;
alter table public.garden_live_signals force row level security;
revoke all on table public.garden_live_signals from public, anon, authenticated;
grant select on table public.garden_live_signals to anon, authenticated;

drop policy if exists garden_live_signals_public_read on public.garden_live_signals;
create policy garden_live_signals_public_read
  on public.garden_live_signals
  for select
  to anon, authenticated
  using (true);

create or replace function public._bump_garden_signal_on_garden()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.garden_live_signals
  set leaderboard_revision = leaderboard_revision + 1,
      last_garden_owner_id = coalesce(new.user_id, old.user_id),
      updated_at = now()
  where id = 1;
  return coalesce(new, old);
end;
$$;

drop trigger if exists trg_garden_live_signal_garden on public.user_dhikr_gardens;
create trigger trg_garden_live_signal_garden
  after insert or update of total_score, palms_count, trees_count, salawat_roses_count, treasures_count, palaces_count, blessings_count, is_public, display_name, intention_banner, is_permanently_banned, spam_ban_until
  on public.user_dhikr_gardens
  for each row
  execute function public._bump_garden_signal_on_garden();

create or replace function public._bump_garden_signal_on_blessing()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.garden_live_signals
  set blessing_revision = blessing_revision + 1,
      last_garden_owner_id = new.garden_owner_id,
      updated_at = now()
  where id = 1;
  return new;
end;
$$;

drop trigger if exists trg_garden_live_signal_blessing on public.garden_blessings;
create trigger trg_garden_live_signal_blessing
  after insert on public.garden_blessings
  for each row
  execute function public._bump_garden_signal_on_blessing();

create or replace function public._bump_garden_signal_on_award()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.garden_live_signals
  set award_revision = award_revision + 1,
      last_garden_owner_id = coalesce(new.user_id, old.user_id),
      updated_at = now()
  where id = 1;
  return coalesce(new, old);
end;
$$;

drop trigger if exists trg_garden_live_signal_award on public.user_legendary_awards;
create trigger trg_garden_live_signal_award
  after insert or update or delete on public.user_legendary_awards
  for each row
  execute function public._bump_garden_signal_on_award();

do $$
declare
  tbl text;
begin
  foreach tbl in array array[
    'community_posts',
    'garden_contests',
    'garden_live_signals'
  ] loop
    if to_regclass('public.' || tbl) is not null and not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = tbl
    ) then
      execute format('alter publication supabase_realtime add table public.%I', tbl);
    end if;
  end loop;
end
$$;

commit;
