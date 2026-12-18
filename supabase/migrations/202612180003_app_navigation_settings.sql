begin;

create table if not exists public.app_navigation_settings (
  id integer primary key default 1 check (id = 1),
  show_ibadat boolean not null default true,
  show_services boolean not null default true,
  show_community boolean not null default true,
  show_garden boolean not null default true,
  show_videos boolean not null default true,
  updated_at timestamptz not null default now()
);

insert into public.app_navigation_settings (
  id,
  show_ibadat,
  show_services,
  show_community,
  show_garden,
  show_videos
)
values (1, true, true, true, true, true)
on conflict (id) do nothing;

alter table public.app_navigation_settings enable row level security;
alter table public.app_navigation_settings force row level security;
revoke all on table public.app_navigation_settings from public, anon, authenticated;
grant select on table public.app_navigation_settings to anon, authenticated;

drop policy if exists app_navigation_settings_public_read on public.app_navigation_settings;
create policy app_navigation_settings_public_read
  on public.app_navigation_settings
  for select
  to anon, authenticated
  using (true);

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'app_navigation_settings'
  ) then
    alter publication supabase_realtime add table public.app_navigation_settings;
  end if;
exception
  when others then null;
end $$;

commit;
