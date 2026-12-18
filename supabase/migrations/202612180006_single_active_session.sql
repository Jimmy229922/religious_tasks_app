begin;

create table if not exists public.user_active_sessions (
  user_id uuid primary key references auth.users(id) on delete cascade,
  session_token text not null default '',
  auth_session_id text,
  device_id text not null default '',
  device_label text not null default '',
  status text not null default 'active' check (status in ('active', 'signed_out')),
  known_device_ids text[] not null default '{}'::text[],
  last_seen_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.user_active_sessions replica identity full;

alter table public.user_active_sessions enable row level security;
alter table public.user_active_sessions force row level security;
revoke all on table public.user_active_sessions from public, anon, authenticated;
grant select on table public.user_active_sessions to authenticated;

drop policy if exists user_active_sessions_select_own on public.user_active_sessions;
create policy user_active_sessions_select_own
  on public.user_active_sessions
  for select
  to authenticated
  using (user_id = (select auth.uid()));

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'user_active_sessions'
  ) then
    alter publication supabase_realtime add table public.user_active_sessions;
  end if;
exception
  when others then null;
end $$;

create table if not exists public.multi_device_login_alerts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  email text not null default '',
  display_name text not null default 'ذاكر لله',
  previous_device_id text not null default '',
  previous_device_label text not null default '',
  new_device_id text not null default '',
  new_device_label text not null default '',
  previous_status text not null default 'active',
  devices_count integer not null default 2 check (devices_count >= 1),
  detected_at timestamptz not null default now()
);

create index if not exists idx_multi_device_login_alerts_user_detected
  on public.multi_device_login_alerts (user_id, detected_at desc);

alter table public.multi_device_login_alerts enable row level security;
alter table public.multi_device_login_alerts force row level security;
revoke all on table public.multi_device_login_alerts from public, anon, authenticated;

create or replace function public._assert_verified_google_uid()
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

revoke all on function public._assert_verified_google_uid() from public, anon, authenticated;

create or replace function public._is_current_session_active(p_uid uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_row public.user_active_sessions%rowtype;
  v_jwt_sid text := nullif(btrim(coalesce(auth.jwt() ->> 'session_id', '')), '');
begin
  if p_uid is null then
    return false;
  end if;

  select *
  into v_row
  from public.user_active_sessions
  where user_id = p_uid;

  if not found then
    return true;
  end if;

  if v_row.status <> 'active' then
    return false;
  end if;

  if v_row.auth_session_id is not null and v_jwt_sid is not null then
    return v_row.auth_session_id = v_jwt_sid;
  end if;

  return true;
end;
$function$;

revoke all on function public._is_current_session_active(uuid) from public, anon;
grant execute on function public._is_current_session_active(uuid) to authenticated;

create or replace function public._require_verified_google_uid()
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  current_uid uuid := public._assert_verified_google_uid();
begin
  if not public._is_current_session_active(current_uid) then
    raise exception 'SESSION_REPLACED' using errcode = '42501';
  end if;

  return current_uid;
end;
$function$;

revoke all on function public._require_verified_google_uid() from public, anon, authenticated;

drop policy if exists app_backups_select_own on public.app_backups;
create policy app_backups_select_own
  on public.app_backups
  for select
  to authenticated
  using (owner_id = (select auth.uid()) and public._is_current_session_active(owner_id));

drop policy if exists app_backups_insert_own on public.app_backups;
create policy app_backups_insert_own
  on public.app_backups
  for insert
  to authenticated
  with check (owner_id = (select auth.uid()) and public._is_current_session_active(owner_id));

drop policy if exists app_backups_update_own on public.app_backups;
create policy app_backups_update_own
  on public.app_backups
  for update
  to authenticated
  using (owner_id = (select auth.uid()) and public._is_current_session_active(owner_id))
  with check (owner_id = (select auth.uid()) and public._is_current_session_active(owner_id));

drop policy if exists app_backups_delete_own on public.app_backups;
create policy app_backups_delete_own
  on public.app_backups
  for delete
  to authenticated
  using (owner_id = (select auth.uid()) and public._is_current_session_active(owner_id));

create or replace function public.delete_user_account()
returns void
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if auth.uid() is null then
    raise exception 'Authentication is required'
      using errcode = '42501';
  end if;

  if not public._is_current_session_active(auth.uid()) then
    raise exception 'SESSION_REPLACED'
      using errcode = '42501';
  end if;

  delete from auth.users where id = auth.uid();
end;
$function$;

revoke all on function public.delete_user_account() from public, anon;
grant execute on function public.delete_user_account() to authenticated;

create or replace function public.claim_active_user_session(
  p_session_token text,
  p_device_id text,
  p_device_label text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._assert_verified_google_uid();
  v_token text := left(btrim(coalesce(p_session_token, '')), 128);
  v_device_id text := left(btrim(coalesce(p_device_id, '')), 128);
  v_device_label text := left(btrim(coalesce(p_device_label, '')), 120);
  v_jwt_sid text := nullif(btrim(coalesce(auth.jwt() ->> 'session_id', '')), '');
  v_existing public.user_active_sessions%rowtype;
  v_row_found boolean := false;
  v_known_devices text[];
  v_was_active_other_device boolean := false;
  v_prev_device_id text := '';
  v_prev_device_label text := '';
  v_prev_status text := '';
  v_email text := '';
  v_display_name text := 'ذاكر لله';
begin
  if char_length(v_token) < 8 then
    raise exception 'INVALID_SESSION_TOKEN' using errcode = '22023';
  end if;

  if char_length(v_device_id) < 2 then
    raise exception 'INVALID_DEVICE_ID' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtext('ses_' || v_uid::text));

  select *
  into v_existing
  from public.user_active_sessions
  where user_id = v_uid
  for update;

  v_row_found := found;

  if v_row_found then
    v_prev_device_id := btrim(coalesce(v_existing.device_id, ''));
    v_prev_device_label := btrim(coalesce(v_existing.device_label, ''));
    v_prev_status := coalesce(v_existing.status, 'active');

    select coalesce(
      array_agg(distinct item) filter (where item <> ''),
      array[v_device_id]
    )
    into v_known_devices
    from unnest(
      coalesce(v_existing.known_device_ids, '{}'::text[])
      || array[v_prev_device_id, v_device_id]
    ) as t(item);

    v_was_active_other_device :=
      v_prev_status = 'active'
      and v_prev_device_id <> ''
      and v_prev_device_id <> v_device_id;
  else
    v_known_devices := array[v_device_id];
  end if;

  insert into public.user_active_sessions (
    user_id,
    session_token,
    auth_session_id,
    device_id,
    device_label,
    status,
    known_device_ids,
    last_seen_at,
    updated_at
  )
  values (
    v_uid,
    v_token,
    v_jwt_sid,
    v_device_id,
    v_device_label,
    'active',
    v_known_devices,
    now(),
    now()
  )
  on conflict (user_id) do update
  set
    session_token = excluded.session_token,
    auth_session_id = excluded.auth_session_id,
    device_id = excluded.device_id,
    device_label = excluded.device_label,
    status = 'active',
    known_device_ids = excluded.known_device_ids,
    last_seen_at = now(),
    updated_at = now();

  if v_was_active_other_device then
    select
      coalesce(nullif(btrim(coalesce(u.email, '')), ''), ''),
      coalesce(
        nullif(btrim(coalesce(g.display_name, '')), ''),
        nullif(btrim(coalesce(v.display_name, '')), ''),
        nullif(btrim(coalesce(u.raw_user_meta_data ->> 'full_name', '')), ''),
        nullif(btrim(coalesce(u.raw_user_meta_data ->> 'name', '')), ''),
        'ذاكر لله'
      )
    into v_email, v_display_name
    from auth.users as u
    left join public.user_dhikr_gardens as g on g.user_id = u.id
    left join public.user_verification_records as v on v.user_id = u.id
    where u.id = v_uid;

    insert into public.multi_device_login_alerts (
      user_id,
      email,
      display_name,
      previous_device_id,
      previous_device_label,
      new_device_id,
      new_device_label,
      previous_status,
      devices_count
    )
    values (
      v_uid,
      coalesce(v_email, ''),
      coalesce(v_display_name, 'ذاكر لله'),
      v_prev_device_id,
      v_prev_device_label,
      v_device_id,
      v_device_label,
      v_prev_status,
      coalesce(array_length(v_known_devices, 1), 2)
    );
  end if;

  return jsonb_build_object(
    'status', 'active',
    'claimed', true,
    'replaced_other_device', v_was_active_other_device,
    'session_token', v_token,
    'devices_count', coalesce(array_length(v_known_devices, 1), 1)
  );
end;
$function$;

revoke all on function public.claim_active_user_session(text, text, text) from public, anon;
grant execute on function public.claim_active_user_session(text, text, text) to authenticated;

create or replace function public.verify_or_register_active_session(
  p_session_token text,
  p_device_id text,
  p_device_label text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._assert_verified_google_uid();
  v_token text := left(btrim(coalesce(p_session_token, '')), 128);
  v_device_id text := left(btrim(coalesce(p_device_id, '')), 128);
  v_device_label text := left(btrim(coalesce(p_device_label, '')), 120);
  v_jwt_sid text := nullif(btrim(coalesce(auth.jwt() ->> 'session_id', '')), '');
  v_existing public.user_active_sessions%rowtype;
begin
  if char_length(v_token) < 8 then
    raise exception 'INVALID_SESSION_TOKEN' using errcode = '22023';
  end if;

  if char_length(v_device_id) < 2 then
    raise exception 'INVALID_DEVICE_ID' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtext('ses_' || v_uid::text));

  select *
  into v_existing
  from public.user_active_sessions
  where user_id = v_uid
  for update;

  if not found then
    insert into public.user_active_sessions (
      user_id,
      session_token,
      auth_session_id,
      device_id,
      device_label,
      status,
      known_device_ids,
      last_seen_at,
      updated_at
    )
    values (
      v_uid,
      v_token,
      v_jwt_sid,
      v_device_id,
      v_device_label,
      'active',
      array[v_device_id],
      now(),
      now()
    );

    return jsonb_build_object(
      'status', 'active',
      'registered', true,
      'session_token', v_token
    );
  end if;

  if v_existing.status <> 'active' then
    return jsonb_build_object(
      'status', 'signed_out',
      'active_device_label', coalesce(v_existing.device_label, ''),
      'updated_at', v_existing.updated_at
    );
  end if;

  if v_existing.session_token = v_token
     or (
       v_existing.auth_session_id is not null
       and v_jwt_sid is not null
       and v_existing.auth_session_id = v_jwt_sid
       and v_existing.device_id = v_device_id
     ) then
    update public.user_active_sessions
    set
      session_token = case
        when v_existing.session_token = v_token then session_token
        else v_token
      end,
      auth_session_id = coalesce(v_jwt_sid, auth_session_id),
      device_label = case
        when v_device_label <> '' then v_device_label
        else device_label
      end,
      last_seen_at = now(),
      updated_at = now()
    where user_id = v_uid;

    return jsonb_build_object(
      'status', 'active',
      'registered', false,
      'session_token', v_token
    );
  end if;

  return jsonb_build_object(
    'status', 'replaced',
    'active_device_label', coalesce(v_existing.device_label, ''),
    'active_device_id', coalesce(v_existing.device_id, ''),
    'updated_at', v_existing.updated_at
  );
end;
$function$;

revoke all on function public.verify_or_register_active_session(text, text, text) from public, anon;
grant execute on function public.verify_or_register_active_session(text, text, text) to authenticated;

create or replace function public.release_active_user_session(
  p_session_token text default ''
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_token text := left(btrim(coalesce(p_session_token, '')), 128);
begin
  if v_uid is null then
    return false;
  end if;

  update public.user_active_sessions
  set
    status = 'signed_out',
    session_token = '',
    auth_session_id = null,
    updated_at = now()
  where user_id = v_uid
    and status = 'active'
    and (v_token = '' or session_token = v_token);

  return found;
end;
$function$;

revoke all on function public.release_active_user_session(text) from public, anon;
grant execute on function public.release_active_user_session(text) to authenticated;

commit;
