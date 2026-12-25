begin;

create table if not exists public.app_version_config (
  id integer primary key default 1 check (id = 1),
  is_active boolean not null default false,
  latest_version text not null default '9.0.0',
  latest_build_number integer not null default 69,
  force_update_enabled boolean not null default false,
  min_supported_build_number integer not null default 0,
  release_notes text not null default '',
  updated_at timestamptz not null default now()
);

insert into public.app_version_config (
  id,
  is_active,
  latest_version,
  latest_build_number,
  force_update_enabled,
  min_supported_build_number,
  release_notes
)
values (1, false, '9.0.0', 69, false, 0, '')
on conflict (id) do nothing;

alter table public.app_version_config enable row level security;
alter table public.app_version_config force row level security;
revoke all on table public.app_version_config from public, anon, authenticated;
grant select on table public.app_version_config to anon, authenticated;

drop policy if exists app_version_config_public_read on public.app_version_config;
create policy app_version_config_public_read
  on public.app_version_config
  for select
  to anon, authenticated
  using (true);

commit;
