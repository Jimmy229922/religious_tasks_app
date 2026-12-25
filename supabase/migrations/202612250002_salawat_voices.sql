begin;

insert into storage.buckets (id, name, public, allowed_mime_types, file_size_limit)
values (
  'salawat-audio',
  'salawat-audio',
  true,
  array[
    'audio/mpeg',
    'audio/mp3',
    'audio/mp4',
    'audio/x-m4a',
    'audio/m4a',
    'audio/ogg',
    'audio/wav',
    'audio/x-wav',
    'audio/aac'
  ],
  3145728
)
on conflict (id) do update
set public = true,
    allowed_mime_types = excluded.allowed_mime_types,
    file_size_limit = 3145728;

create table if not exists public.salawat_voices (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9_-]{2,48}$'),
  title text not null check (char_length(trim(title)) >= 2 and char_length(title) <= 80),
  description text not null default '' check (char_length(description) <= 180),
  audio_url text not null,
  storage_path text,
  file_ext text not null default 'mp3' check (file_ext in ('mp3', 'm4a', 'ogg', 'wav', 'aac')),
  size_bytes integer not null default 0 check (size_bytes >= 0),
  is_active boolean not null default true,
  sort_order integer not null default 100,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_salawat_voices_active_order
  on public.salawat_voices (is_active, sort_order asc, created_at asc);

alter table public.salawat_voices enable row level security;
alter table public.salawat_voices force row level security;
revoke all on table public.salawat_voices from public, anon, authenticated;
grant select on table public.salawat_voices to anon, authenticated;

drop policy if exists salawat_voices_public_read on public.salawat_voices;
create policy salawat_voices_public_read
  on public.salawat_voices
  for select
  to anon, authenticated
  using (is_active = true);

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'salawat_voices'
  ) then
    alter publication supabase_realtime add table public.salawat_voices;
  end if;
exception
  when others then null;
end $$;

commit;
