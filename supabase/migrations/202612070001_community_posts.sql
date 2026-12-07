begin;

create table if not exists public.community_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (char_length(btrim(display_name)) between 2 and 35),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.community_posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references auth.users(id) on delete cascade,
  author_name text not null check (char_length(btrim(author_name)) between 2 and 35),
  content text not null check (char_length(btrim(content)) between 5 and 600),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  likes_count integer not null default 0 check (likes_count >= 0),
  rejection_reason text,
  created_at timestamptz not null default now(),
  approved_at timestamptz,
  expires_at timestamptz,
  deleted_at timestamptz
);

alter table public.community_posts
  add column if not exists deleted_at timestamptz;

create index if not exists idx_community_posts_feed
  on public.community_posts (approved_at desc)
  where status = 'approved';

create index if not exists idx_community_posts_author
  on public.community_posts (author_id, created_at desc);

create table if not exists public.community_post_likes (
  post_id uuid not null references public.community_posts(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

create table if not exists public.community_post_reports (
  post_id uuid not null references public.community_posts(id) on delete cascade,
  reporter_id uuid not null references auth.users(id) on delete cascade,
  reason text not null default 'محتوى غير مناسب' check (char_length(btrim(reason)) between 2 and 200),
  created_at timestamptz not null default now(),
  primary key (post_id, reporter_id)
);

alter table public.community_profiles enable row level security;
alter table public.community_profiles force row level security;
revoke all on table public.community_profiles from public, anon, authenticated;
grant select on table public.community_profiles to anon, authenticated;

drop policy if exists community_profiles_public_read on public.community_profiles;
create policy community_profiles_public_read
  on public.community_profiles
  for select
  to anon, authenticated
  using (true);

alter table public.community_posts enable row level security;
alter table public.community_posts force row level security;
revoke all on table public.community_posts from public, anon, authenticated;
grant select on table public.community_posts to anon, authenticated;

drop policy if exists community_posts_read on public.community_posts;
create policy community_posts_read
  on public.community_posts
  for select
  to anon, authenticated
  using (
    deleted_at is null
    and (
      (status = 'approved' and expires_at is not null and expires_at > now())
      or author_id = (select auth.uid())
    )
  );

alter table public.community_post_likes enable row level security;
alter table public.community_post_likes force row level security;
revoke all on table public.community_post_likes from public, anon, authenticated;
grant select on table public.community_post_likes to authenticated;

drop policy if exists community_post_likes_read_own on public.community_post_likes;
create policy community_post_likes_read_own
  on public.community_post_likes
  for select
  to authenticated
  using (user_id = (select auth.uid()));

alter table public.community_post_reports enable row level security;
alter table public.community_post_reports force row level security;
revoke all on table public.community_post_reports from public, anon, authenticated;

create or replace function public._handle_community_post_moderation()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if new.status = 'approved' then
    if tg_op = 'INSERT' or old.status is distinct from 'approved' or new.approved_at is null then
      new.approved_at := coalesce(new.approved_at, now());
      new.expires_at := coalesce(new.expires_at, new.approved_at + interval '30 days');
    elsif new.expires_at is null then
      new.expires_at := new.approved_at + interval '30 days';
    end if;
    new.rejection_reason := null;
  else
    new.approved_at := null;
    new.expires_at := null;
  end if;
  return new;
end;
$function$;

drop trigger if exists trg_community_posts_moderation on public.community_posts;
create trigger trg_community_posts_moderation
  before insert or update on public.community_posts
  for each row
  execute function public._handle_community_post_moderation();

create or replace function public._require_verified_google_uid()
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  current_uid uuid := auth.uid();
begin
  if current_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '42501';
  end if;

  if not exists (
    select 1
    from auth.users as users
    where users.id = current_uid
      and users.email_confirmed_at is not null
      and exists (
        select 1
        from auth.identities as identities
        where identities.user_id = current_uid
          and identities.provider = 'google'
      )
  ) then
    raise exception 'GOOGLE_IDENTITY_REQUIRED' using errcode = '42501';
  end if;

  return current_uid;
end;
$function$;

revoke all on function public._require_verified_google_uid() from public, anon, authenticated;

create or replace function public.upsert_community_display_name(p_name text)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_clean text := regexp_replace(btrim(coalesce(p_name, '')), '\s+', ' ', 'g');
begin
  if char_length(v_clean) < 2 or char_length(v_clean) > 35 then
    raise exception 'INVALID_DISPLAY_NAME' using errcode = '22023';
  end if;

  insert into public.community_profiles (user_id, display_name)
  values (v_uid, v_clean)
  on conflict (user_id)
  do update set
    display_name = excluded.display_name,
    updated_at = now();

  update public.community_posts
  set author_name = v_clean
  where author_id = v_uid
    and deleted_at is null
    and (status = 'pending' or (status = 'approved' and expires_at > now()));

  return v_clean;
end;
$function$;

revoke all on function public.upsert_community_display_name(text) from public, anon;
grant execute on function public.upsert_community_display_name(text) to authenticated;

create or replace function public.get_my_community_quota()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_name text;
  v_used integer;
begin
  select display_name
  into v_name
  from public.community_profiles
  where user_id = v_uid;

  select count(*)::integer
  into v_used
  from public.community_posts
  where author_id = v_uid
    and status in ('pending', 'approved')
    and created_at >= now() - interval '30 days';

  return jsonb_build_object(
    'display_name', v_name,
    'used_posts', v_used,
    'max_posts', 5,
    'remaining_posts', greatest(0, 5 - v_used)
  );
end;
$function$;

revoke all on function public.get_my_community_quota() from public, anon;
grant execute on function public.get_my_community_quota() to authenticated;

create or replace function public.create_community_post(p_content text)
returns public.community_posts
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_clean text := btrim(coalesce(p_content, ''));
  v_name text;
  v_used integer;
  v_last_created timestamptz;
  v_inserted public.community_posts;
begin
  if char_length(v_clean) < 5 or char_length(v_clean) > 600 then
    raise exception 'INVALID_POST_CONTENT' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtext(v_uid::text));

  select display_name
  into v_name
  from public.community_profiles
  where user_id = v_uid;

  if v_name is null or char_length(btrim(v_name)) < 2 then
    raise exception 'DISPLAY_NAME_REQUIRED' using errcode = '22023';
  end if;

  select max(created_at)
  into v_last_created
  from public.community_posts
  where author_id = v_uid;

  if v_last_created is not null and v_last_created > now() - interval '20 seconds' then
    raise exception 'POST_COOLDOWN' using errcode = '22023';
  end if;

  select count(*)::integer
  into v_used
  from public.community_posts
  where author_id = v_uid
    and status in ('pending', 'approved')
    and created_at >= now() - interval '30 days';

  if v_used >= 5 then
    raise exception 'MONTHLY_LIMIT_REACHED' using errcode = '22023';
  end if;

  insert into public.community_posts (author_id, author_name, content, status)
  values (v_uid, v_name, v_clean, 'pending')
  returning * into v_inserted;

  return v_inserted;
end;
$function$;

revoke all on function public.create_community_post(text) from public, anon;
grant execute on function public.create_community_post(text) to authenticated;

create or replace function public.toggle_community_post_like(p_post_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_post public.community_posts;
  v_liked boolean;
  v_new_count integer;
begin
  select *
  into v_post
  from public.community_posts
  where id = p_post_id
    and deleted_at is null
    and status = 'approved'
    and expires_at is not null
    and expires_at > now()
  for update;

  if not found then
    raise exception 'POST_UNAVAILABLE' using errcode = '22023';
  end if;

  delete from public.community_post_likes
  where post_id = p_post_id
    and user_id = v_uid;

  if found then
    v_liked := false;
    update public.community_posts
    set likes_count = greatest(0, likes_count - 1)
    where id = p_post_id
    returning likes_count into v_new_count;
  else
    v_liked := true;
    insert into public.community_post_likes (post_id, user_id)
    values (p_post_id, v_uid);

    update public.community_posts
    set likes_count = likes_count + 1
    where id = p_post_id
    returning likes_count into v_new_count;
  end if;

  return jsonb_build_object(
    'liked', v_liked,
    'likes_count', v_new_count
  );
end;
$function$;

revoke all on function public.toggle_community_post_like(uuid) from public, anon;
grant execute on function public.toggle_community_post_like(uuid) to authenticated;

create or replace function public.delete_own_community_post(p_post_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
begin
  update public.community_posts
  set deleted_at = now()
  where id = p_post_id
    and author_id = v_uid
    and deleted_at is null;

  return found;
end;
$function$;

revoke all on function public.delete_own_community_post(uuid) from public, anon;
grant execute on function public.delete_own_community_post(uuid) to authenticated;

create or replace function public.report_community_post(
  p_post_id uuid,
  p_reason text default 'محتوى غير مناسب'
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_clean text := btrim(coalesce(p_reason, 'محتوى غير مناسب'));
begin
  if char_length(v_clean) < 2 or char_length(v_clean) > 200 then
    v_clean := 'محتوى غير مناسب';
  end if;

  if not exists (
    select 1
    from public.community_posts
    where id = p_post_id
      and deleted_at is null
      and status = 'approved'
      and expires_at is not null
      and expires_at > now()
  ) then
    raise exception 'POST_UNAVAILABLE' using errcode = '22023';
  end if;

  insert into public.community_post_reports (post_id, reporter_id, reason)
  values (p_post_id, v_uid, v_clean)
  on conflict (post_id, reporter_id) do nothing;

  return true;
end;
$function$;

revoke all on function public.report_community_post(uuid, text) from public, anon;
grant execute on function public.report_community_post(uuid, text) to authenticated;

commit;
