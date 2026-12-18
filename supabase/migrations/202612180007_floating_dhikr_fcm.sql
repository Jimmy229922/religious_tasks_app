begin;

alter table public.app_push_schedules
  add column if not exists floating_dhikr_enabled boolean not null default false,
  add column if not exists floating_dhikr_interval_minutes integer not null default 15
    check (floating_dhikr_interval_minutes >= 1 and floating_dhikr_interval_minutes <= 1440),
  add column if not exists floating_dhikr_next_due_at timestamptz null,
  add column if not exists floating_dhikr_quiet_enabled boolean not null default false,
  add column if not exists floating_dhikr_quiet_start_min integer not null default 1380
    check (floating_dhikr_quiet_start_min >= 0 and floating_dhikr_quiet_start_min <= 1439),
  add column if not exists floating_dhikr_quiet_end_min integer not null default 300
    check (floating_dhikr_quiet_end_min >= 0 and floating_dhikr_quiet_end_min <= 1439),
  add column if not exists floating_dhikr_tz_offset_minutes integer not null default 120
    check (floating_dhikr_tz_offset_minutes >= -720 and floating_dhikr_tz_offset_minutes <= 840);

create index if not exists app_push_schedules_floating_dhikr_due_idx
  on public.app_push_schedules (floating_dhikr_next_due_at)
  where floating_dhikr_enabled = true and floating_dhikr_next_due_at is not null;

drop function if exists public.upsert_push_schedule(
  text,
  boolean,
  text,
  boolean,
  text,
  boolean,
  text,
  boolean
);

create or replace function public.upsert_push_schedule(
  p_token text,
  p_morning_enabled boolean default false,
  p_morning_utc_hhmm text default null,
  p_evening_enabled boolean default false,
  p_evening_utc_hhmm text default null,
  p_surah_mulk_enabled boolean default false,
  p_surah_mulk_utc_hhmm text default null,
  p_auto_fullscreen boolean default false,
  p_floating_dhikr_enabled boolean default false,
  p_floating_dhikr_interval_minutes integer default 15,
  p_floating_dhikr_next_due_at timestamptz default null,
  p_floating_dhikr_quiet_enabled boolean default false,
  p_floating_dhikr_quiet_start_min integer default 1380,
  p_floating_dhikr_quiet_end_min integer default 300,
  p_floating_dhikr_tz_offset_minutes integer default 120
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_clean text := btrim(coalesce(p_token, ''));
  v_uid uuid := auth.uid();
  v_interval integer := greatest(1, least(coalesce(p_floating_dhikr_interval_minutes, 15), 1440));
  v_quiet_start integer := greatest(0, least(coalesce(p_floating_dhikr_quiet_start_min, 1380), 1439));
  v_quiet_end integer := greatest(0, least(coalesce(p_floating_dhikr_quiet_end_min, 300), 1439));
  v_tz_offset integer := greatest(-720, least(coalesce(p_floating_dhikr_tz_offset_minutes, 120), 840));
  v_floating_enabled boolean := coalesce(p_floating_dhikr_enabled, false);
  v_next_due timestamptz := case
    when coalesce(p_floating_dhikr_enabled, false) = false then null
    else coalesce(p_floating_dhikr_next_due_at, now() + make_interval(mins => v_interval))
  end;
begin
  if char_length(v_clean) < 20 or char_length(v_clean) > 512 then
    raise exception 'INVALID_PUSH_TOKEN' using errcode = '22023';
  end if;

  insert into public.app_push_tokens (token, user_id, platform, updated_at)
  values (v_clean, v_uid, 'android', now())
  on conflict (token) do update
  set user_id = coalesce(excluded.user_id, public.app_push_tokens.user_id),
      updated_at = now();

  insert into public.app_push_schedules as s (
    token,
    morning_enabled,
    morning_utc_hhmm,
    evening_enabled,
    evening_utc_hhmm,
    surah_mulk_enabled,
    surah_mulk_utc_hhmm,
    auto_fullscreen,
    floating_dhikr_enabled,
    floating_dhikr_interval_minutes,
    floating_dhikr_next_due_at,
    floating_dhikr_quiet_enabled,
    floating_dhikr_quiet_start_min,
    floating_dhikr_quiet_end_min,
    floating_dhikr_tz_offset_minutes,
    updated_at
  )
  values (
    v_clean,
    false,
    null,
    false,
    null,
    false,
    null,
    false,
    v_floating_enabled,
    v_interval,
    v_next_due,
    coalesce(p_floating_dhikr_quiet_enabled, false),
    v_quiet_start,
    v_quiet_end,
    v_tz_offset,
    now()
  )
  on conflict (token) do update
  set morning_enabled = false,
      morning_utc_hhmm = null,
      evening_enabled = false,
      evening_utc_hhmm = null,
      surah_mulk_enabled = false,
      surah_mulk_utc_hhmm = null,
      auto_fullscreen = false,
      last_morning_sent_date = null,
      last_evening_sent_date = null,
      last_surah_mulk_sent_date = null,
      floating_dhikr_enabled = excluded.floating_dhikr_enabled,
      floating_dhikr_interval_minutes = excluded.floating_dhikr_interval_minutes,
      floating_dhikr_next_due_at = excluded.floating_dhikr_next_due_at,
      floating_dhikr_quiet_enabled = excluded.floating_dhikr_quiet_enabled,
      floating_dhikr_quiet_start_min = excluded.floating_dhikr_quiet_start_min,
      floating_dhikr_quiet_end_min = excluded.floating_dhikr_quiet_end_min,
      floating_dhikr_tz_offset_minutes = excluded.floating_dhikr_tz_offset_minutes,
      updated_at = now();
end;
$function$;

revoke all on function public.upsert_push_schedule(
  text,
  boolean,
  text,
  boolean,
  text,
  boolean,
  text,
  boolean,
  boolean,
  integer,
  timestamptz,
  boolean,
  integer,
  integer,
  integer
) from public;

grant execute on function public.upsert_push_schedule(
  text,
  boolean,
  text,
  boolean,
  text,
  boolean,
  text,
  boolean,
  boolean,
  integer,
  timestamptz,
  boolean,
  integer,
  integer,
  integer
) to anon, authenticated;

create or replace function public.dispatch_due_athkar_pushes(p_webhook_secret text)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_now timestamptz := now();
  v_now_utc timestamp := v_now at time zone 'UTC';
  v_hhmm text := to_char(v_now_utc, 'HH24:MI');
  v_today date := v_now_utc::date;
  v_has_due boolean := false;
begin
  select exists(
    select 1
    from public.app_push_schedules s
    where s.floating_dhikr_enabled = true
      and s.floating_dhikr_next_due_at is not null
      and s.floating_dhikr_next_due_at <= v_now
  ) into v_has_due;

  if not v_has_due then
    return;
  end if;

  perform net.http_post(
    url := 'https://kqjqqaqucsbwvlaourqy.supabase.co/functions/v1/telegram-community-notify',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-webhook-secret', coalesce(p_webhook_secret, '')
    ),
    body := jsonb_build_object(
      'cron_type', 'athkar_due_dispatch',
      'utc_hhmm', v_hhmm,
      'utc_date', v_today::text
    )
  );
end;
$function$;

revoke all on function public.dispatch_due_athkar_pushes(text) from public, anon, authenticated;

commit;
