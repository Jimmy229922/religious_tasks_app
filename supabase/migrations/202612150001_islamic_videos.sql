begin;

create table if not exists public.featured_creators (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 2 and 100),
  title_badge text not null default 'داعية ومنشئ محتوى',
  bio text not null default '',
  avatar_url text,
  is_verified boolean not null default true,
  is_active boolean not null default true,
  sort_order integer not null default 0,
  youtube_url text,
  facebook_url text,
  tiktok_url text,
  instagram_url text,
  telegram_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_featured_creators_active
  on public.featured_creators (sort_order asc, created_at asc)
  where is_active = true;

alter table public.featured_creators enable row level security;
alter table public.featured_creators force row level security;
revoke all on table public.featured_creators from public, anon, authenticated;
grant select on table public.featured_creators to anon, authenticated;

drop policy if exists featured_creators_read_active on public.featured_creators;
create policy featured_creators_read_active
  on public.featured_creators
  for select
  to anon, authenticated
  using (is_active = true);

create table if not exists public.creator_videos (
  id uuid primary key default gen_random_uuid(),
  creator_id uuid references public.featured_creators(id) on delete set null,
  title text not null check (char_length(btrim(title)) between 2 and 180),
  description text not null default '',
  video_url text not null check (video_url ~* '^https://'),
  platform text not null default 'other' check (platform in ('youtube', 'facebook', 'tiktok', 'instagram', 'telegram', 'other')),
  thumbnail_url text,
  category text not null default 'مقاطع قصيرة',
  duration_label text not null default '',
  is_featured boolean not null default false,
  is_active boolean not null default true,
  sort_order integer not null default 0,
  clicks_count bigint not null default 0 check (clicks_count >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_creator_videos_active_order
  on public.creator_videos (is_active, is_featured desc, sort_order asc, created_at desc);

create index if not exists idx_creator_videos_creator
  on public.creator_videos (creator_id, is_active);

alter table public.creator_videos enable row level security;
alter table public.creator_videos force row level security;
revoke all on table public.creator_videos from public, anon, authenticated;
grant select on table public.creator_videos to anon, authenticated;

drop policy if exists creator_videos_read_active on public.creator_videos;
create policy creator_videos_read_active
  on public.creator_videos
  for select
  to anon, authenticated
  using (is_active = true);

create or replace function public.track_creator_video_click(
  p_video_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if p_video_id is null then
    return;
  end if;

  update public.creator_videos
  set clicks_count = clicks_count + 1
  where id = p_video_id
    and is_active = true;
end;
$function$;

revoke all on function public.track_creator_video_click(uuid) from public;
grant execute on function public.track_creator_video_click(uuid) to anon, authenticated;

insert into storage.buckets (id, name, public)
values ('creator-media', 'creator-media', true)
on conflict (id) do update set public = true;

drop policy if exists creator_media_public_read on storage.objects;
create policy creator_media_public_read
  on storage.objects
  for select
  to anon, authenticated
  using (bucket_id = 'creator-media');

do $$
begin
  alter publication supabase_realtime add table public.featured_creators;
exception when duplicate_object then
  null;
end $$;

do $$
begin
  alter publication supabase_realtime add table public.creator_videos;
exception when duplicate_object then
  null;
end $$;

commit;
