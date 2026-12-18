begin;

alter table public.app_push_schedules
  add column if not exists happiness_jar_enabled boolean not null default true,
  add column if not exists happiness_jar_utc_hhmm text null
    check (happiness_jar_utc_hhmm is null or happiness_jar_utc_hhmm ~ '^[0-2][0-9]:[0-5][0-9]$'),
  add column if not exists last_happiness_jar_sent_date date null;

create index if not exists app_push_schedules_happiness_jar_idx
  on public.app_push_schedules (happiness_jar_utc_hhmm)
  where happiness_jar_enabled = true and happiness_jar_utc_hhmm is not null;

drop function if exists public.upsert_push_schedule(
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
);

create or replace function public.upsert_push_schedule(
  p_token text,
  p_morning_enabled boolean default true,
  p_morning_utc_hhmm text default null,
  p_evening_enabled boolean default true,
  p_evening_utc_hhmm text default null,
  p_surah_mulk_enabled boolean default true,
  p_surah_mulk_utc_hhmm text default null,
  p_auto_fullscreen boolean default false,
  p_floating_dhikr_enabled boolean default true,
  p_floating_dhikr_interval_minutes integer default 15,
  p_floating_dhikr_next_due_at timestamptz default null,
  p_floating_dhikr_quiet_enabled boolean default false,
  p_floating_dhikr_quiet_start_min integer default 1380,
  p_floating_dhikr_quiet_end_min integer default 300,
  p_floating_dhikr_tz_offset_minutes integer default 120,
  p_happiness_jar_enabled boolean default true,
  p_happiness_jar_utc_hhmm text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_clean text := btrim(coalesce(p_token, ''));
  v_uid uuid := auth.uid();
  v_morning text := nullif(btrim(coalesce(p_morning_utc_hhmm, '')), '');
  v_evening text := nullif(btrim(coalesce(p_evening_utc_hhmm, '')), '');
  v_mulk text := nullif(btrim(coalesce(p_surah_mulk_utc_hhmm, '')), '');
  v_jar text := nullif(btrim(coalesce(p_happiness_jar_utc_hhmm, '')), '');
  v_interval integer := greatest(1, least(coalesce(p_floating_dhikr_interval_minutes, 15), 1440));
  v_quiet_start integer := greatest(0, least(coalesce(p_floating_dhikr_quiet_start_min, 1380), 1439));
  v_quiet_end integer := greatest(0, least(coalesce(p_floating_dhikr_quiet_end_min, 300), 1439));
  v_tz_offset integer := greatest(-720, least(coalesce(p_floating_dhikr_tz_offset_minutes, 120), 840));
  v_floating_enabled boolean := coalesce(p_floating_dhikr_enabled, true);
  v_next_due timestamptz := case
    when coalesce(p_floating_dhikr_enabled, true) = false then null
    else coalesce(p_floating_dhikr_next_due_at, now() + make_interval(mins => v_interval))
  end;
begin
  if char_length(v_clean) < 20 or char_length(v_clean) > 512 then
    raise exception 'INVALID_PUSH_TOKEN' using errcode = '22023';
  end if;

  if v_morning is not null and v_morning !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then
    v_morning := null;
  end if;
  if v_evening is not null and v_evening !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then
    v_evening := null;
  end if;
  if v_mulk is not null and v_mulk !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then
    v_mulk := null;
  end if;
  if v_jar is not null and v_jar !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then
    v_jar := null;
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
    happiness_jar_enabled,
    happiness_jar_utc_hhmm,
    updated_at
  )
  values (
    v_clean,
    coalesce(p_morning_enabled, true),
    v_morning,
    coalesce(p_evening_enabled, true),
    v_evening,
    coalesce(p_surah_mulk_enabled, true),
    v_mulk,
    coalesce(p_auto_fullscreen, false),
    v_floating_enabled,
    v_interval,
    v_next_due,
    coalesce(p_floating_dhikr_quiet_enabled, false),
    v_quiet_start,
    v_quiet_end,
    v_tz_offset,
    coalesce(p_happiness_jar_enabled, true),
    v_jar,
    now()
  )
  on conflict (token) do update
  set morning_enabled = excluded.morning_enabled,
      morning_utc_hhmm = excluded.morning_utc_hhmm,
      evening_enabled = excluded.evening_enabled,
      evening_utc_hhmm = excluded.evening_utc_hhmm,
      surah_mulk_enabled = excluded.surah_mulk_enabled,
      surah_mulk_utc_hhmm = excluded.surah_mulk_utc_hhmm,
      auto_fullscreen = excluded.auto_fullscreen,
      last_morning_sent_date = case
        when s.morning_utc_hhmm is distinct from excluded.morning_utc_hhmm then null
        else s.last_morning_sent_date
      end,
      last_evening_sent_date = case
        when s.evening_utc_hhmm is distinct from excluded.evening_utc_hhmm then null
        else s.last_evening_sent_date
      end,
      last_surah_mulk_sent_date = case
        when s.surah_mulk_utc_hhmm is distinct from excluded.surah_mulk_utc_hhmm then null
        else s.last_surah_mulk_sent_date
      end,
      floating_dhikr_enabled = excluded.floating_dhikr_enabled,
      floating_dhikr_interval_minutes = excluded.floating_dhikr_interval_minutes,
      floating_dhikr_next_due_at = excluded.floating_dhikr_next_due_at,
      floating_dhikr_quiet_enabled = excluded.floating_dhikr_quiet_enabled,
      floating_dhikr_quiet_start_min = excluded.floating_dhikr_quiet_start_min,
      floating_dhikr_quiet_end_min = excluded.floating_dhikr_quiet_end_min,
      floating_dhikr_tz_offset_minutes = excluded.floating_dhikr_tz_offset_minutes,
      happiness_jar_enabled = excluded.happiness_jar_enabled,
      happiness_jar_utc_hhmm = excluded.happiness_jar_utc_hhmm,
      last_happiness_jar_sent_date = case
        when s.happiness_jar_utc_hhmm is distinct from excluded.happiness_jar_utc_hhmm then null
        else s.last_happiness_jar_sent_date
      end,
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
  integer,
  boolean,
  text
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
  integer,
  boolean,
  text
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
    where (
      s.floating_dhikr_enabled = true
      and s.floating_dhikr_next_due_at is not null
      and s.floating_dhikr_next_due_at <= v_now
    ) or (
      s.morning_enabled = true
      and s.morning_utc_hhmm = v_hhmm
      and (s.last_morning_sent_date is null or s.last_morning_sent_date < v_today)
    ) or (
      s.evening_enabled = true
      and s.evening_utc_hhmm = v_hhmm
      and (s.last_evening_sent_date is null or s.last_evening_sent_date < v_today)
    ) or (
      s.surah_mulk_enabled = true
      and s.surah_mulk_utc_hhmm = v_hhmm
      and (s.last_surah_mulk_sent_date is null or s.last_surah_mulk_sent_date < v_today)
    ) or (
      s.happiness_jar_enabled = true
      and s.happiness_jar_utc_hhmm = v_hhmm
      and (s.last_happiness_jar_sent_date is null or s.last_happiness_jar_sent_date < v_today)
    )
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
