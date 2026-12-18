begin;

alter table public.user_dhikr_gardens
  add column if not exists spam_ban_stage integer not null default 0,
  add column if not exists spam_ban_stage_date date,
  add column if not exists is_permanently_banned boolean not null default false,
  add column if not exists last_ban_duration_minutes integer not null default 0,
  add column if not exists last_ban_source text not null default '';

do $$
begin
  alter table public.user_dhikr_gardens
    add constraint chk_user_dhikr_gardens_spam_ban_stage
    check (spam_ban_stage between 0 and 4);
exception
  when duplicate_object then null;
end $$;

do $$
begin
  alter table public.user_dhikr_gardens
    add constraint chk_user_dhikr_gardens_last_ban_duration_minutes
    check (last_ban_duration_minutes >= 0);
exception
  when duplicate_object then null;
end $$;

create index if not exists idx_user_dhikr_gardens_perm_or_temp_ban
  on public.user_dhikr_gardens (is_permanently_banned, spam_ban_until desc)
  where is_permanently_banned = true or spam_ban_until is not null;

create or replace function public._effective_garden_ban_stage(
  p_row public.user_dhikr_gardens
)
returns integer
language sql
stable
set search_path = ''
as $function$
  select case
    when coalesce(p_row.is_permanently_banned, false) then 4
    when coalesce(p_row.spam_ban_stage, 0) in (1, 2) then
      case
        when (p_row.spam_ban_until is not null and p_row.spam_ban_until > now())
          or p_row.spam_ban_stage_date = (now() at time zone 'Africa/Cairo')::date
        then p_row.spam_ban_stage
        else 0
      end
    when coalesce(p_row.spam_ban_stage, 0) = 3 then
      case
        when (p_row.spam_ban_until is not null and p_row.spam_ban_until > now())
          or (p_row.spam_ban_until is not null and now() <= p_row.spam_ban_until + interval '48 hours')
          or (p_row.spam_ban_until is null and coalesce(p_row.updated_at, now()) + interval '48 hours' >= now())
        then 3
        else 0
      end
    else 0
  end;
$function$;

revoke all on function public._effective_garden_ban_stage(
  public.user_dhikr_gardens
) from public, anon, authenticated;

create or replace function public._trg_dhikr_garden_unban_stamp()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if (old.spam_ban_until is not null or coalesce(old.is_permanently_banned, false))
     and new.spam_ban_until is null
     and not coalesce(new.is_permanently_banned, false) then
    new.unbanned_at := now();
    new.spam_ban_stage := 0;
    new.spam_ban_stage_date := null;
    new.last_ban_duration_minutes := 0;
    new.last_ban_source := '';
  end if;
  return new;
end;
$function$;

drop trigger if exists trg_dhikr_garden_unban_stamp on public.user_dhikr_gardens;
create trigger trg_dhikr_garden_unban_stamp
  before update on public.user_dhikr_gardens
  for each row
  execute function public._trg_dhikr_garden_unban_stamp();

create or replace function public._serialize_dhikr_garden(
  p_row public.user_dhikr_gardens,
  p_badge_status text,
  p_seasonal_theme text,
  p_short_cooldown_ms integer,
  p_long_cooldown_ms integer,
  p_recent_blessings jsonb default '[]'::jsonb,
  p_already_blessed_today boolean default false
)
returns jsonb
language sql
stable
set search_path = ''
as $function$
  select jsonb_build_object(
    'user_id', p_row.user_id,
    'display_name', p_row.display_name,
    'intention_banner', p_row.intention_banner,
    'is_public', p_row.is_public,
    'badge_status', coalesce(p_badge_status, 'none'),
    'palms_count', p_row.palms_count,
    'trees_count', p_row.trees_count,
    'salawat_roses_count', p_row.salawat_roses_count,
    'treasures_count', p_row.treasures_count,
    'palaces_count', p_row.palaces_count,
    'ikhlas_remainder', p_row.ikhlas_remainder,
    'rawatib_palaces_count', p_row.rawatib_palaces_count,
    'morning_evening_completions', p_row.morning_evening_completions,
    'kahf_light_expires_at', p_row.kahf_light_expires_at,
    'night_lanterns_count', p_row.night_lanterns_count,
    'total_score', p_row.total_score,
    'weekly_points', p_row.weekly_points,
    'week_key', p_row.week_key,
    'blessings_count', p_row.blessings_count,
    'last_watered_date', p_row.last_watered_date,
    'seasonal_theme', coalesce(p_seasonal_theme, 'auto'),
    'short_cooldown_ms', coalesce(p_short_cooldown_ms, 1200),
    'long_cooldown_ms', coalesce(p_long_cooldown_ms, 2000),
    'spam_max_rapid_taps', coalesce((select s.spam_max_rapid_taps from public.garden_settings s where s.id = 1), 6),
    'spam_ban_minutes', coalesce((select s.spam_ban_minutes from public.garden_settings s where s.id = 1), 5),
    'spam_ban_until', p_row.spam_ban_until,
    'spam_ban_count', coalesce(p_row.spam_ban_count, 0),
    'spam_ban_stage', public._effective_garden_ban_stage(p_row),
    'is_permanently_banned', coalesce(p_row.is_permanently_banned, false),
    'last_ban_duration_minutes', coalesce(p_row.last_ban_duration_minutes, 0),
    'last_ban_reason', coalesce(p_row.last_ban_reason, ''),
    'unbanned_at', p_row.unbanned_at,
    'server_now', now(),
    'recent_blessings', coalesce(p_recent_blessings, '[]'::jsonb),
    'already_blessed_today', coalesce(p_already_blessed_today, false),
    'updated_at', p_row.updated_at
  );
$function$;

revoke all on function public._serialize_dhikr_garden(
  public.user_dhikr_gardens,
  text,
  text,
  integer,
  integer,
  jsonb,
  boolean
) from public, anon, authenticated;

create or replace function public.sync_my_dhikr_garden(
  p_palms_delta integer default 0,
  p_trees_delta integer default 0,
  p_salawat_delta integer default 0,
  p_treasures_delta integer default 0,
  p_ikhlas_delta integer default 0,
  p_rawatib_done boolean default false,
  p_morning_done boolean default false,
  p_evening_done boolean default false,
  p_kahf_done boolean default false,
  p_night_done boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_today date := (now() at time zone 'UTC')::date;
  v_cur_week text := to_char(now() at time zone 'UTC', 'IYYY-"W"IW');
  v_row public.user_dhikr_gardens;
  v_palms integer := greatest(0, coalesce(p_palms_delta, 0));
  v_trees integer := greatest(0, coalesce(p_trees_delta, 0));
  v_salawat integer := greatest(0, coalesce(p_salawat_delta, 0));
  v_treasures integer := greatest(0, coalesce(p_treasures_delta, 0));
  v_ikhlas integer := greatest(0, coalesce(p_ikhlas_delta, 0));
  v_sum integer;
  v_elapsed_sec numeric;
  v_max_allowed integer;
  v_scale numeric;
  v_new_ikhlas_total integer;
  v_new_palaces_from_ikhlas integer;
  v_add_rawatib integer := 0;
  v_add_morning integer := 0;
  v_add_evening integer := 0;
  v_add_night integer := 0;
  v_new_kahf timestamptz;
  v_added_points bigint := 0;
  v_has_activity boolean := false;
begin
  perform pg_advisory_xact_lock(hashtext('grd_' || v_uid::text));
  perform public.get_my_dhikr_garden();

  select * into v_row
  from public.user_dhikr_gardens
  where user_id = v_uid
  for update;

  if coalesce(v_row.is_permanently_banned, false)
     or (v_row.spam_ban_until is not null and v_row.spam_ban_until > now()) then
    update public.user_dhikr_gardens
    set
      last_synced_at = now(),
      updated_at = now()
    where user_id = v_uid;
    return public.get_my_dhikr_garden();
  end if;

  v_sum := v_palms + v_trees + v_salawat + v_treasures + v_ikhlas;
  if v_sum > 0 then
    if v_row.last_synced_at is null then
      v_max_allowed := 300;
    else
      v_elapsed_sec := greatest(1.5, extract(epoch from (now() - v_row.last_synced_at)));
      v_max_allowed := least(400, ceil(v_elapsed_sec / 0.85)::integer + 15);
    end if;

    if v_sum > v_max_allowed then
      v_scale := v_max_allowed::numeric / v_sum::numeric;
      v_palms := floor(v_palms * v_scale)::integer;
      v_trees := floor(v_trees * v_scale)::integer;
      v_salawat := floor(v_salawat * v_scale)::integer;
      v_treasures := floor(v_treasures * v_scale)::integer;
      v_ikhlas := floor(v_ikhlas * v_scale)::integer;
    end if;
  end if;

  v_new_ikhlas_total := v_row.ikhlas_remainder + v_ikhlas;
  v_new_palaces_from_ikhlas := v_new_ikhlas_total / 10;

  if coalesce(p_rawatib_done, false) and (v_row.last_rawatib_date is null or v_row.last_rawatib_date < v_today) then
    v_add_rawatib := 1;
  end if;
  if coalesce(p_morning_done, false) and (v_row.last_morning_date is null or v_row.last_morning_date < v_today) then
    v_add_morning := 1;
  end if;
  if coalesce(p_evening_done, false) and (v_row.last_evening_date is null or v_row.last_evening_date < v_today) then
    v_add_evening := 1;
  end if;
  if coalesce(p_night_done, false) and (v_row.last_night_date is null or v_row.last_night_date < v_today) then
    v_add_night := 1;
  end if;

  v_new_kahf := v_row.kahf_light_expires_at;
  if coalesce(p_kahf_done, false) then
    v_new_kahf := greatest(coalesce(v_row.kahf_light_expires_at, now()), now()) + interval '7 days';
  end if;

  v_added_points := v_palms + v_trees + v_salawat + v_treasures +
    ((v_new_palaces_from_ikhlas + v_add_rawatib) * 15) +
    ((v_add_morning + v_add_evening) * 5) +
    (v_add_night * 5) +
    (case when coalesce(p_kahf_done, false) then 10 else 0 end);

  v_has_activity := v_added_points > 0 or v_ikhlas > 0;

  update public.user_dhikr_gardens
  set
    palms_count = palms_count + v_palms,
    trees_count = trees_count + v_trees,
    salawat_roses_count = salawat_roses_count + v_salawat,
    treasures_count = treasures_count + v_treasures,
    palaces_count = palaces_count + v_new_palaces_from_ikhlas + v_add_rawatib,
    ikhlas_remainder = mod(v_new_ikhlas_total, 10),
    rawatib_palaces_count = rawatib_palaces_count + v_add_rawatib,
    last_rawatib_date = case when v_add_rawatib > 0 then v_today else last_rawatib_date end,
    morning_evening_completions = morning_evening_completions + v_add_morning + v_add_evening,
    last_morning_date = case when v_add_morning > 0 then v_today else last_morning_date end,
    last_evening_date = case when v_add_evening > 0 then v_today else last_evening_date end,
    kahf_light_expires_at = v_new_kahf,
    night_lanterns_count = night_lanterns_count + v_add_night,
    last_night_date = case when v_add_night > 0 then v_today else last_night_date end,
    total_score = (palms_count + v_palms)
      + (trees_count + v_trees)
      + (salawat_roses_count + v_salawat)
      + (treasures_count + v_treasures)
      + ((palaces_count + v_new_palaces_from_ikhlas + v_add_rawatib) * 15)
      + ((morning_evening_completions + v_add_morning + v_add_evening) * 5)
      + ((night_lanterns_count + v_add_night) * 5),
    weekly_points = (case when week_key is distinct from v_cur_week then 0 else weekly_points end) + v_added_points,
    week_key = v_cur_week,
    last_watered_date = case when v_has_activity then v_today else last_watered_date end,
    last_planted_at = case when v_has_activity then now() else last_planted_at end,
    last_synced_at = now(),
    updated_at = now()
  where user_id = v_uid;

  return public.get_my_dhikr_garden();
end;
$function$;

create or replace function public.report_my_garden_spam_ban(
  p_reason text default 'الضغط السريع المتكرر قبل قراءة الذكر'
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_now timestamptz := now();
  v_cairo_today date := (v_now at time zone 'Africa/Cairo')::date;
  v_row public.user_dhikr_gardens;
  v_base_ban_minutes integer := 5;
  v_current_stage integer := 0;
  v_next_stage integer := 1;
  v_ban_minutes integer := 5;
  v_is_perm boolean := false;
  v_ban_until timestamptz;
  v_reason text := left(coalesce(nullif(btrim(p_reason), ''), 'الضغط السريع المتكرر قبل قراءة الذكر'), 200);
begin
  perform pg_advisory_xact_lock(hashtext('grd_' || v_uid::text));
  perform public.get_my_dhikr_garden();

  select * into v_row
  from public.user_dhikr_gardens
  where user_id = v_uid
  for update;

  if coalesce(v_row.is_permanently_banned, false)
     or (v_row.spam_ban_until is not null and v_row.spam_ban_until > v_now) then
    return public.get_my_dhikr_garden();
  end if;

  select coalesce(spam_ban_minutes, 5)
  into v_base_ban_minutes
  from public.garden_settings
  where id = 1;

  v_base_ban_minutes := greatest(1, least(60, coalesce(v_base_ban_minutes, 5)));
  v_current_stage := public._effective_garden_ban_stage(v_row);
  v_next_stage := least(4, v_current_stage + 1);

  if v_next_stage = 1 then
    v_ban_minutes := v_base_ban_minutes;
    v_ban_until := v_now + make_interval(mins => v_ban_minutes);
    v_is_perm := false;
  elsif v_next_stage = 2 then
    v_ban_minutes := 60;
    v_ban_until := v_now + interval '60 minutes';
    v_is_perm := false;
  elsif v_next_stage = 3 then
    v_ban_minutes := 1440;
    v_ban_until := v_now + interval '1440 minutes';
    v_is_perm := false;
  else
    v_ban_minutes := 0;
    v_ban_until := null;
    v_is_perm := true;
  end if;

  update public.user_dhikr_gardens
  set
    spam_ban_until = v_ban_until,
    spam_ban_count = spam_ban_count + 1,
    spam_ban_stage = v_next_stage,
    spam_ban_stage_date = v_cairo_today,
    is_permanently_banned = v_is_perm,
    last_ban_duration_minutes = v_ban_minutes,
    last_ban_source = 'auto_spam',
    last_ban_reason = v_reason,
    updated_at = v_now
  where user_id = v_uid;

  return public.get_my_dhikr_garden();
end;
$function$;

revoke all on function public.report_my_garden_spam_ban(text) from public, anon;
grant execute on function public.report_my_garden_spam_ban(text) to authenticated;

commit;
