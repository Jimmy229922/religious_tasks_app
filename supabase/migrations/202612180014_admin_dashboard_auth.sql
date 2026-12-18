create table if not exists public.admin_dashboard_otps (
  id uuid primary key default gen_random_uuid(),
  code_hash text not null,
  source_ip text,
  attempts integer not null default 0,
  max_attempts integer not null default 5,
  expires_at timestamptz not null,
  consumed_at timestamptz,
  created_at timestamptz not null default timezone('utc', now())
);

create index if not exists idx_admin_dashboard_otps_created_at
  on public.admin_dashboard_otps (created_at desc);

create index if not exists idx_admin_dashboard_otps_active
  on public.admin_dashboard_otps (expires_at desc)
  where consumed_at is null;

create table if not exists public.admin_dashboard_sessions (
  id uuid primary key default gen_random_uuid(),
  token_hash text not null unique,
  expires_at timestamptz not null,
  revoked_at timestamptz,
  last_used_at timestamptz not null default timezone('utc', now()),
  created_at timestamptz not null default timezone('utc', now())
);

create index if not exists idx_admin_dashboard_sessions_expires_at
  on public.admin_dashboard_sessions (expires_at desc)
  where revoked_at is null;

alter table public.admin_dashboard_otps enable row level security;
alter table public.admin_dashboard_otps force row level security;

alter table public.admin_dashboard_sessions enable row level security;
alter table public.admin_dashboard_sessions force row level security;

revoke all on table public.admin_dashboard_otps from public, anon, authenticated;
revoke all on table public.admin_dashboard_sessions from public, anon, authenticated;
grant all on table public.admin_dashboard_otps to service_role;
grant all on table public.admin_dashboard_sessions to service_role;

create or replace function public.cleanup_admin_dashboard_auth()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_deleted integer := 0;
  v_part integer := 0;
begin
  delete from public.admin_dashboard_otps
  where expires_at < timezone('utc', now()) - interval '1 day'
     or (consumed_at is not null and consumed_at < timezone('utc', now()) - interval '1 day');
  get diagnostics v_part = row_count;
  v_deleted := v_deleted + v_part;

  delete from public.admin_dashboard_sessions
  where expires_at < timezone('utc', now()) - interval '7 days'
     or (revoked_at is not null and revoked_at < timezone('utc', now()) - interval '7 days');
  get diagnostics v_part = row_count;
  v_deleted := v_deleted + v_part;

  return v_deleted;
end;
$$;

revoke all on function public.cleanup_admin_dashboard_auth() from public, anon, authenticated;
grant execute on function public.cleanup_admin_dashboard_auth() to service_role;
