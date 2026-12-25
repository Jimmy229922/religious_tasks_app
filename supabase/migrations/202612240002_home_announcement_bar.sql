begin;

create table if not exists public.home_announcement_bar (
  id integer primary key default 1 check (id = 1),
  is_active boolean not null default false,
  message text not null default '',
  badge_label text not null default 'تنويه',
  tone text not null default 'gold' check (tone in ('gold', 'emerald', 'info', 'alert')),
  action_target text not null default 'none',
  is_dismissible boolean not null default true,
  revision integer not null default 1,
  expires_at timestamptz,
  updated_at timestamptz not null default now()
);

insert into public.home_announcement_bar (
  id,
  is_active,
  message,
  badge_label,
  tone,
  action_target,
  is_dismissible,
  revision,
  expires_at
)
values (1, false, '', 'تنويه', 'gold', 'none', true, 1, null)
on conflict (id) do nothing;

alter table public.home_announcement_bar enable row level security;
alter table public.home_announcement_bar force row level security;
revoke all on table public.home_announcement_bar from public, anon, authenticated;
grant select on table public.home_announcement_bar to anon, authenticated;

drop policy if exists home_announcement_bar_public_read on public.home_announcement_bar;
create policy home_announcement_bar_public_read
  on public.home_announcement_bar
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
      and tablename = 'home_announcement_bar'
  ) then
    alter publication supabase_realtime add table public.home_announcement_bar;
  end if;
exception
  when others then null;
end $$;

commit;
