begin;

do $$
declare
  r record;
begin
  for r in (
    select conname
    from pg_constraint
    where conrelid = 'public.community_posts'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) like '%status%'
  ) loop
    execute format('alter table public.community_posts drop constraint %I', r.conname);
  end loop;
end
$$;

alter table public.community_posts
  add constraint community_posts_status_check
  check (status in ('pending', 'approved', 'rejected', 'needs_edit'));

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
    and deleted_at is null
    and status in ('pending', 'approved', 'needs_edit')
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

create or replace function public.create_community_post(
  p_content text,
  p_category text default 'thought'
)
returns public.community_posts
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_clean text := btrim(coalesce(p_content, ''));
  v_category text := coalesce(nullif(btrim(p_category), ''), 'thought');
  v_name text;
  v_used integer;
  v_last_created timestamptz;
  v_inserted public.community_posts;
begin
  if char_length(v_clean) < 5 or char_length(v_clean) > 600 then
    raise exception 'INVALID_POST_CONTENT' using errcode = '22023';
  end if;

  if v_category not in ('thought', 'dua', 'ayah') then
    raise exception 'INVALID_POST_CATEGORY' using errcode = '22023';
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
  where author_id = v_uid
    and deleted_at is null;

  if v_last_created is not null and v_last_created > now() - interval '20 seconds' then
    raise exception 'POST_COOLDOWN' using errcode = '22023';
  end if;

  select count(*)::integer
  into v_used
  from public.community_posts
  where author_id = v_uid
    and deleted_at is null
    and status in ('pending', 'approved', 'needs_edit')
    and created_at >= now() - interval '30 days';

  if v_used >= 5 then
    raise exception 'MONTHLY_LIMIT_REACHED' using errcode = '22023';
  end if;

  insert into public.community_posts (author_id, author_name, content, category, status)
  values (v_uid, v_name, v_clean, v_category, 'pending')
  returning * into v_inserted;

  return v_inserted;
end;
$function$;

revoke all on function public.create_community_post(text, text) from public, anon;
grant execute on function public.create_community_post(text, text) to authenticated;

create table if not exists public.app_notifications (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(btrim(title)) between 2 and 120),
  body text not null check (char_length(btrim(body)) between 2 and 1200),
  kind text not null default 'announcement'
    check (kind in ('announcement', 'interactive', 'community_edit_request')),
  target_user_id uuid references auth.users(id) on delete cascade,
  action_type text not null default 'none'
    check (action_type in ('none', 'open_route', 'community_edit')),
  action_target text,
  action_label text,
  related_post_id uuid references public.community_posts(id) on delete cascade,
  post_original_content text,
  edit_note text,
  response_status text not null default 'none'
    check (response_status in ('none', 'pending', 'accepted', 'cancelled')),
  is_active boolean not null default true,
  starts_at timestamptz not null default now(),
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  responded_at timestamptz
);

create index if not exists idx_app_notifications_active
  on public.app_notifications (created_at desc)
  where is_active = true;

create index if not exists idx_app_notifications_target_user
  on public.app_notifications (target_user_id, created_at desc)
  where target_user_id is not null;

alter table public.app_notifications enable row level security;
alter table public.app_notifications force row level security;
revoke all on table public.app_notifications from public, anon, authenticated;
grant select on table public.app_notifications to anon, authenticated;

drop policy if exists app_notifications_read on public.app_notifications;
create policy app_notifications_read
  on public.app_notifications
  for select
  to anon, authenticated
  using (
    is_active = true
    and now() >= starts_at
    and (expires_at is null or now() <= expires_at)
    and (
      target_user_id is null
      or target_user_id = (select auth.uid())
    )
  );

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'app_notifications'
  ) then
    alter publication supabase_realtime add table public.app_notifications;
  end if;
end
$$;

create or replace function public.respond_to_community_post_edit(
  p_notification_id uuid,
  p_accept boolean,
  p_edited_content text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_notif public.app_notifications;
  v_clean text := btrim(coalesce(p_edited_content, ''));
begin
  select *
  into v_notif
  from public.app_notifications
  where id = p_notification_id
    and target_user_id = v_uid
    and kind = 'community_edit_request'
    and is_active = true
    and response_status = 'pending'
  for update;

  if not found then
    raise exception 'NOTIFICATION_UNAVAILABLE' using errcode = '22023';
  end if;

  if v_notif.related_post_id is null then
    raise exception 'POST_UNAVAILABLE' using errcode = '22023';
  end if;

  if p_accept then
    if char_length(v_clean) < 5 or char_length(v_clean) > 600 then
      raise exception 'INVALID_POST_CONTENT' using errcode = '22023';
    end if;

    update public.community_posts
    set
      content = v_clean,
      status = 'pending',
      rejection_reason = null
    where id = v_notif.related_post_id
      and author_id = v_uid
      and deleted_at is null;

    if not found then
      raise exception 'POST_UNAVAILABLE' using errcode = '22023';
    end if;

    update public.app_notifications
    set
      response_status = 'accepted',
      responded_at = now()
    where id = v_notif.id;

    return jsonb_build_object('status', 'accepted');
  else
    update public.community_posts
    set
      deleted_at = now(),
      is_pinned = false,
      pinned_at = null
    where id = v_notif.related_post_id
      and author_id = v_uid
      and deleted_at is null;

    update public.app_notifications
    set
      response_status = 'cancelled',
      responded_at = now()
    where id = v_notif.id;

    return jsonb_build_object('status', 'cancelled');
  end if;
end;
$function$;

revoke all on function public.respond_to_community_post_edit(uuid, boolean, text) from public, anon;
grant execute on function public.respond_to_community_post_edit(uuid, boolean, text) to authenticated;

commit;
