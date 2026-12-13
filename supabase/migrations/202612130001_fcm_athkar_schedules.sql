begin;

create table if not exists public.app_push_schedules (
  token text primary key references public.app_push_tokens(token) on delete cascade,
  morning_enabled boolean not null default true,
  morning_utc_hhmm text null check (morning_utc_hhmm is null or morning_utc_hhmm ~ '^[0-2][0-9]:[0-5][0-9]$'),
  evening_enabled boolean not null default true,
  evening_utc_hhmm text null check (evening_utc_hhmm is null or evening_utc_hhmm ~ '^[0-2][0-9]:[0-5][0-9]$'),
  surah_mulk_enabled boolean not null default true,
  surah_mulk_utc_hhmm text null check (surah_mulk_utc_hhmm is null or surah_mulk_utc_hhmm ~ '^[0-2][0-9]:[0-5][0-9]$'),
  auto_fullscreen boolean not null default false,
  last_morning_sent_date date null,
  last_evening_sent_date date null,
  last_surah_mulk_sent_date date null,
  updated_at timestamptz not null default now()
);

create index if not exists app_push_schedules_morning_idx
  on public.app_push_schedules (morning_utc_hhmm)
  where morning_enabled = true and morning_utc_hhmm is not null;

create index if not exists app_push_schedules_evening_idx
  on public.app_push_schedules (evening_utc_hhmm)
  where evening_enabled = true and evening_utc_hhmm is not null;

create index if not exists app_push_schedules_surah_mulk_idx
  on public.app_push_schedules (surah_mulk_utc_hhmm)
  where surah_mulk_enabled = true and surah_mulk_utc_hhmm is not null;

alter table public.app_push_schedules enable row level security;
alter table public.app_push_schedules force row level security;

revoke all on table public.app_push_schedules from public, anon, authenticated;

create or replace function public.upsert_push_schedule(
  p_token text,
  p_morning_enabled boolean default true,
  p_morning_utc_hhmm text default null,
  p_evening_enabled boolean default true,
  p_evening_utc_hhmm text default null,
  p_surah_mulk_enabled boolean default true,
  p_surah_mulk_utc_hhmm text default null,
  p_auto_fullscreen boolean default false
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
      updated_at = now();
end;
$function$;

revoke all on function public.upsert_push_schedule(text, boolean, text, boolean, text, boolean, text, boolean) from public;
grant execute on function public.upsert_push_schedule(text, boolean, text, boolean, text, boolean, text, boolean) to anon, authenticated;

create or replace function public.dispatch_due_athkar_pushes(p_webhook_secret text)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_now_utc timestamp := now() at time zone 'UTC';
  v_hhmm text := to_char(v_now_utc, 'HH24:MI');
  v_today date := v_now_utc::date;
  v_has_due boolean := false;
begin
  select exists(
    select 1
    from public.app_push_schedules s
    where (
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
