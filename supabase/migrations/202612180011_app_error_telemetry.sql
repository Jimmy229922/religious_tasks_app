begin;

create table if not exists public.app_error_groups (
  id uuid primary key default gen_random_uuid(),
  short_id uuid not null unique default gen_random_uuid(),
  fingerprint text not null unique,
  layer text not null check (layer in ('flutter_ui', 'dart_async', 'service', 'native_android')),
  severity text not null default 'error' check (severity in ('fatal', 'error', 'warning')),
  source text not null default 'app',
  error_type text not null,
  title text not null,
  sample_message text not null default '',
  sample_stack text not null default '',
  status text not null default 'open' check (status in ('open', 'resolved', 'ignored')),
  occurrences_count bigint not null default 1 check (occurrences_count >= 1),
  affected_devices_count integer not null default 1 check (affected_devices_count >= 1),
  affected_versions text[] not null default '{}'::text[],
  affected_models text[] not null default '{}'::text[],
  latest_app_version text not null default '',
  latest_os_version text not null default '',
  latest_device_model text not null default '',
  latest_route text not null default '',
  last_telegram_notified_at timestamptz,
  last_telegram_notified_devices integer not null default 0 check (last_telegram_notified_devices >= 0),
  regression_count integer not null default 0 check (regression_count >= 0),
  resolved_at timestamptz,
  first_seen_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_app_error_groups_status_last_seen
  on public.app_error_groups (status, last_seen_at desc);

create index if not exists idx_app_error_groups_severity_last_seen
  on public.app_error_groups (severity, last_seen_at desc);

create index if not exists idx_app_error_groups_short_id
  on public.app_error_groups (short_id);

alter table public.app_error_groups enable row level security;
alter table public.app_error_groups force row level security;
revoke all on table public.app_error_groups from public, anon, authenticated;

create table if not exists public.app_error_affected_devices (
  group_id uuid not null references public.app_error_groups(id) on delete cascade,
  device_key text not null,
  device_id text not null default '',
  user_id uuid references auth.users(id) on delete set null,
  device_model text not null default '',
  os_version text not null default '',
  app_version text not null default '',
  occurrences_count integer not null default 1 check (occurrences_count >= 1),
  first_seen_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  primary key (group_id, device_key)
);

create index if not exists idx_app_error_affected_devices_group
  on public.app_error_affected_devices (group_id, last_seen_at desc);

alter table public.app_error_affected_devices enable row level security;
alter table public.app_error_affected_devices force row level security;
revoke all on table public.app_error_affected_devices from public, anon, authenticated;

create table if not exists public.app_error_events (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.app_error_groups(id) on delete cascade,
  device_id text not null default '',
  user_id uuid references auth.users(id) on delete set null,
  app_version text not null default '',
  os_version text not null default '',
  device_model text not null default '',
  route text not null default '',
  message text not null default '',
  stack_trace text not null default '',
  context jsonb not null default '{}'::jsonb,
  occurred_at timestamptz not null default now()
);

create index if not exists idx_app_error_events_group_occurred
  on public.app_error_events (group_id, occurred_at desc);

create index if not exists idx_app_error_events_occurred
  on public.app_error_events (occurred_at desc);

alter table public.app_error_events enable row level security;
alter table public.app_error_events force row level security;
revoke all on table public.app_error_events from public, anon, authenticated;

create table if not exists public.app_error_device_rates (
  device_id text primary key,
  window_started_at timestamptz not null default now(),
  window_count integer not null default 0 check (window_count >= 0),
  updated_at timestamptz not null default now()
);

alter table public.app_error_device_rates enable row level security;
alter table public.app_error_device_rates force row level security;
revoke all on table public.app_error_device_rates from public, anon, authenticated;

create or replace function public._sanitize_app_error_context(p_raw jsonb)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $function$
declare
  v_out jsonb := '{}'::jsonb;
  v_k text;
  v_v jsonb;
  v_count integer := 0;
begin
  if p_raw is null or jsonb_typeof(p_raw) <> 'object' then
    return '{}'::jsonb;
  end if;

  for v_k, v_v in
    select key, value
    from jsonb_each(p_raw)
  loop
    v_count := v_count + 1;
    exit when v_count > 16;
    if v_k ~* '(token|secret|password|authorization|apikey|cookie|email)' then
      continue;
    end if;
    v_out := jsonb_set(
      v_out,
      array[left(v_k, 48)],
      to_jsonb(left(coalesce(v_v #>> '{}', ''), 280))
    );
  end loop;

  return v_out;
end;
$function$;

revoke all on function public._sanitize_app_error_context(jsonb) from public, anon, authenticated;

create or replace function public._append_limited_text_array(
  p_arr text[],
  p_item text,
  p_max integer default 12
)
returns text[]
language plpgsql
immutable
set search_path = ''
as $function$
declare
  v_clean text := left(btrim(coalesce(p_item, '')), 80);
  v_curr text[] := coalesce(p_arr, '{}'::text[]);
begin
  if v_clean = '' then
    return v_curr;
  end if;
  if v_clean = any(v_curr) then
    return v_curr;
  end if;
  if coalesce(array_length(v_curr, 1), 0) >= greatest(1, p_max) then
    return v_curr;
  end if;
  return array_append(v_curr, v_clean);
end;
$function$;

revoke all on function public._append_limited_text_array(text[], text, integer) from public, anon, authenticated;

create or replace function public.cleanup_old_app_error_events(
  p_days integer default 30
)
returns integer
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_days integer := greatest(1, least(coalesce(p_days, 30), 365));
  v_deleted integer := 0;
begin
  delete from public.app_error_events
  where ctid in (
    select ctid
    from public.app_error_events
    where occurred_at < now() - make_interval(days => v_days)
    limit 500
  );
  get diagnostics v_deleted = row_count;
  return v_deleted;
end;
$function$;

revoke all on function public.cleanup_old_app_error_events(integer) from public, anon, authenticated;

create or replace function public.report_app_error(
  p_fingerprint text,
  p_layer text,
  p_severity text default 'error',
  p_source text default 'app',
  p_error_type text default 'UnknownError',
  p_title text default '',
  p_message text default '',
  p_stack_trace text default '',
  p_app_version text default '',
  p_os_version text default '',
  p_device_model text default '',
  p_route text default '',
  p_device_id text default '',
  p_context jsonb default '{}'::jsonb,
  p_verified_user_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_now timestamptz := now();
  v_role text := coalesce(current_setting('request.jwt.claim.role', true), '');
  v_uid uuid := case
    when v_role = 'service_role' then p_verified_user_id
    else auth.uid()
  end;
  v_fp text := left(btrim(coalesce(p_fingerprint, '')), 180);
  v_layer text := case
    when p_layer in ('flutter_ui', 'dart_async', 'service', 'native_android') then p_layer
    else 'service'
  end;
  v_severity text := case
    when p_severity in ('fatal', 'error', 'warning') then p_severity
    else 'error'
  end;
  v_source text := left(coalesce(nullif(btrim(p_source), ''), 'app'), 80);
  v_error_type text := left(coalesce(nullif(btrim(p_error_type), ''), 'UnknownError'), 160);
  v_title text := left(coalesce(nullif(btrim(p_title), ''), v_error_type), 300);
  v_message text := left(btrim(coalesce(p_message, '')), 1000);
  v_stack text := left(btrim(coalesce(p_stack_trace, '')), 6000);
  v_app_version text := left(btrim(coalesce(p_app_version, '')), 48);
  v_os_version text := left(btrim(coalesce(p_os_version, '')), 64);
  v_device_model text := left(btrim(coalesce(p_device_model, '')), 80);
  v_route text := left(btrim(coalesce(p_route, '')), 120);
  v_device text := left(coalesce(nullif(btrim(p_device_id), ''), 'unknown'), 120);
  v_device_key text := case
    when v_uid is not null then 'u:' || v_uid::text
    else 'd:' || v_device
  end;
  v_context jsonb := public._sanitize_app_error_context(p_context);
  v_rate public.app_error_device_rates;
  v_group public.app_error_groups;
  v_is_new_group boolean := false;
  v_is_new_device boolean := false;
  v_became_reopened boolean := false;
  v_notify_reason text := null;
  v_next_devices integer := 1;
  v_should_surge boolean := false;
begin
  if v_fp = '' then
    v_fp := md5(v_layer || '|' || v_source || '|' || v_error_type || '|' || left(v_message, 160));
  end if;

  perform pg_advisory_xact_lock(hashtext('err_dev_' || v_device));
  insert into public.app_error_device_rates (device_id, window_started_at, window_count, updated_at)
  values (v_device, v_now, 0, v_now)
  on conflict (device_id) do nothing;

  select * into v_rate
  from public.app_error_device_rates
  where device_id = v_device
  for update;

  if v_rate.window_started_at < v_now - interval '1 hour' then
    update public.app_error_device_rates
    set window_started_at = v_now,
        window_count = 1,
        updated_at = v_now
    where device_id = v_device;
  elsif v_rate.window_count < 40 then
    update public.app_error_device_rates
    set window_count = window_count + 1,
        updated_at = v_now
    where device_id = v_device;
  else
    return jsonb_build_object(
      'ok', true,
      'accepted', false,
      'reason', 'rate_limited'
    );
  end if;

  perform pg_advisory_xact_lock(hashtext('err_fp_' || v_fp));

  select * into v_group
  from public.app_error_groups
  where fingerprint = v_fp
  for update;

  if not found then
    v_is_new_group := true;
    insert into public.app_error_groups (
      fingerprint,
      layer,
      severity,
      source,
      error_type,
      title,
      sample_message,
      sample_stack,
      status,
      occurrences_count,
      affected_devices_count,
      affected_versions,
      affected_models,
      latest_app_version,
      latest_os_version,
      latest_device_model,
      latest_route,
      last_telegram_notified_at,
      last_telegram_notified_devices,
      first_seen_at,
      last_seen_at,
      updated_at
    )
    values (
      v_fp,
      v_layer,
      v_severity,
      v_source,
      v_error_type,
      v_title,
      v_message,
      v_stack,
      'open',
      1,
      1,
      public._append_limited_text_array('{}'::text[], v_app_version, 12),
      public._append_limited_text_array('{}'::text[], v_device_model, 12),
      v_app_version,
      v_os_version,
      v_device_model,
      v_route,
      v_now,
      1,
      v_now,
      v_now,
      v_now
    )
    returning * into v_group;

    insert into public.app_error_affected_devices (
      group_id, device_key, device_id, user_id, device_model, os_version, app_version,
      occurrences_count, first_seen_at, last_seen_at
    )
    values (
      v_group.id, v_device_key, v_device, v_uid, v_device_model, v_os_version, v_app_version,
      1, v_now, v_now
    )
    on conflict (group_id, device_key) do nothing;

    v_notify_reason := 'new_error';
  else
    insert into public.app_error_affected_devices (
      group_id, device_key, device_id, user_id, device_model, os_version, app_version,
      occurrences_count, first_seen_at, last_seen_at
    )
    values (
      v_group.id, v_device_key, v_device, v_uid, v_device_model, v_os_version, v_app_version,
      1, v_now, v_now
    )
    on conflict (group_id, device_key) do nothing;

    if found then
      v_is_new_device := true;
    else
      update public.app_error_affected_devices
      set occurrences_count = occurrences_count + 1,
          user_id = coalesce(user_id, v_uid),
          device_model = case when v_device_model <> '' then v_device_model else device_model end,
          os_version = case when v_os_version <> '' then v_os_version else os_version end,
          app_version = case when v_app_version <> '' then v_app_version else app_version end,
          last_seen_at = v_now
      where group_id = v_group.id
        and device_key = v_device_key;
    end if;

    v_next_devices := v_group.affected_devices_count + (case when v_is_new_device then 1 else 0 end);
    v_became_reopened := (v_group.status = 'resolved');

    if v_became_reopened then
      v_notify_reason := 'regression';
    elsif v_group.status = 'open' and v_is_new_device then
      v_should_surge := (
        (v_next_devices >= 5 and v_group.last_telegram_notified_devices < 5) or
        (v_next_devices >= 15 and v_group.last_telegram_notified_devices < 15) or
        (v_next_devices >= 30 and v_group.last_telegram_notified_devices < 30) or
        (v_next_devices >= 50 and v_group.last_telegram_notified_devices < 50) or
        (v_next_devices >= 100 and v_group.last_telegram_notified_devices < 100)
      );
      if v_should_surge then
        v_notify_reason := 'surge';
      end if;
    end if;

    update public.app_error_groups
    set
      severity = case
        when severity = 'fatal' or v_severity = 'fatal' then 'fatal'
        when severity = 'error' or v_severity = 'error' then 'error'
        else 'warning'
      end,
      sample_message = case when v_message <> '' then v_message else sample_message end,
      sample_stack = case when v_stack <> '' and char_length(v_stack) >= char_length(sample_stack) then v_stack else sample_stack end,
      status = case when v_became_reopened then 'open' else status end,
      resolved_at = case when v_became_reopened then null else resolved_at end,
      regression_count = regression_count + (case when v_became_reopened then 1 else 0 end),
      occurrences_count = occurrences_count + 1,
      affected_devices_count = v_next_devices,
      affected_versions = public._append_limited_text_array(affected_versions, v_app_version, 12),
      affected_models = public._append_limited_text_array(affected_models, v_device_model, 12),
      latest_app_version = case when v_app_version <> '' then v_app_version else latest_app_version end,
      latest_os_version = case when v_os_version <> '' then v_os_version else latest_os_version end,
      latest_device_model = case when v_device_model <> '' then v_device_model else latest_device_model end,
      latest_route = case when v_route <> '' then v_route else latest_route end,
      last_telegram_notified_at = case when v_notify_reason is not null then v_now else last_telegram_notified_at end,
      last_telegram_notified_devices = case when v_notify_reason is not null then v_next_devices else last_telegram_notified_devices end,
      last_seen_at = v_now,
      updated_at = v_now
    where id = v_group.id
    returning * into v_group;
  end if;

  insert into public.app_error_events (
    group_id, device_id, user_id, app_version, os_version, device_model, route, message, stack_trace, context, occurred_at
  )
  values (
    v_group.id, v_device, v_uid, v_app_version, v_os_version, v_device_model, v_route, v_message, v_stack, v_context, v_now
  );

  if random() < 0.08 then
    perform public.cleanup_old_app_error_events(30);
  end if;

  return jsonb_build_object(
    'ok', true,
    'accepted', true,
    'notify_reason', v_notify_reason,
    'group_id', v_group.id,
    'short_id', v_group.short_id,
    'fingerprint', v_group.fingerprint,
    'layer', v_group.layer,
    'severity', v_group.severity,
    'source', v_group.source,
    'error_type', v_group.error_type,
    'title', v_group.title,
    'status', v_group.status,
    'occurrences_count', v_group.occurrences_count,
    'affected_devices_count', v_group.affected_devices_count,
    'affected_versions', to_jsonb(v_group.affected_versions),
    'affected_models', to_jsonb(v_group.affected_models),
    'latest_app_version', v_group.latest_app_version,
    'latest_os_version', v_group.latest_os_version,
    'latest_device_model', v_group.latest_device_model,
    'latest_route', v_group.latest_route,
    'regression_count', v_group.regression_count,
    'first_seen_at', v_group.first_seen_at,
    'last_seen_at', v_group.last_seen_at,
    'message', v_message,
    'stack_trace', v_stack,
    'context', v_context
  );
end;
$function$;

revoke all on function public.report_app_error(
  text, text, text, text, text, text, text, text, text, text, text, text, text, jsonb, uuid
) from public;
grant execute on function public.report_app_error(
  text, text, text, text, text, text, text, text, text, text, text, text, text, jsonb, uuid
) to anon, authenticated, service_role;

commit;
