begin;

alter table public.user_dhikr_gardens
  add column if not exists kahf_completions_count integer not null default 0,
  add column if not exists last_kahf_date date;

do $$
begin
  alter table public.user_dhikr_gardens
    add constraint chk_user_dhikr_gardens_kahf_completions_count
    check (kahf_completions_count >= 0);
exception
  when duplicate_object then null;
end $$;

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
    'challenge_tasbeeh_progress', least(99, greatest(0, coalesce(p_row.challenge_tasbeeh_progress, 0))),
    'challenge_rivers_count', greatest(0, coalesce(p_row.challenge_rivers_count, 0)),
    'kahf_light_expires_at', p_row.kahf_light_expires_at,
    'kahf_completions_count', greatest(0, coalesce(p_row.kahf_completions_count, 0)),
    'night_lanterns_count', p_row.night_lanterns_count,
    'last_rawatib_date', p_row.last_rawatib_date,
    'last_morning_date', p_row.last_morning_date,
    'last_evening_date', p_row.last_evening_date,
    'last_night_date', p_row.last_night_date,
    'last_kahf_date', p_row.last_kahf_date,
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
    'server_today', (now() at time zone 'Africa/Cairo')::date,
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
  v_today date := (now() at time zone 'Africa/Cairo')::date;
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
  v_add_kahf integer := 0;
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
    return public.get_my_dhikr_garden();
  end if;

  v_sum := v_palms + v_trees + v_salawat + v_treasures + v_ikhlas;
  if v_sum > 0 then
    if v_row.last_synced_at is null then
      v_max_allowed := 1000;
    else
      v_elapsed_sec := greatest(1.5, extract(epoch from (now() - v_row.last_synced_at)));
      v_max_allowed := least(5000, ceil(v_elapsed_sec / 0.85)::integer + 20);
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
  if coalesce(p_kahf_done, false) and (v_row.last_kahf_date is null or v_row.last_kahf_date < v_today) then
    v_add_kahf := 1;
  end if;

  v_new_kahf := v_row.kahf_light_expires_at;
  if v_add_kahf > 0 then
    v_new_kahf := greatest(coalesce(v_row.kahf_light_expires_at, now()), now()) + interval '7 days';
  end if;

  v_added_points := v_palms + v_trees + v_salawat + v_treasures +
    ((v_new_palaces_from_ikhlas + v_add_rawatib) * 15) +
    ((v_add_morning + v_add_evening + v_add_night) * 5) +
    (v_add_kahf * 10);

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
    kahf_completions_count = coalesce(kahf_completions_count, 0) + v_add_kahf,
    last_kahf_date = case when v_add_kahf > 0 then v_today else last_kahf_date end,
    night_lanterns_count = night_lanterns_count + v_add_night,
    last_night_date = case when v_add_night > 0 then v_today else last_night_date end,
    total_score = (palms_count + v_palms)
      + (trees_count + v_trees)
      + (salawat_roses_count + v_salawat)
      + (treasures_count + v_treasures)
      + ((palaces_count + v_new_palaces_from_ikhlas + v_add_rawatib) * 15)
      + ((morning_evening_completions + v_add_morning + v_add_evening) * 5)
      + ((night_lanterns_count + v_add_night) * 5)
      + ((coalesce(kahf_completions_count, 0) + v_add_kahf) * 10),
    weekly_points = (case when week_key is distinct from v_cur_week then 0 else weekly_points end) + v_added_points,
    week_key = v_cur_week,
    last_watered_date = case when v_has_activity then v_today else last_watered_date end,
    last_planted_at = case when v_has_activity then now() else last_planted_at end,
    last_synced_at = case when v_sum > 0 then now() else last_synced_at end,
    updated_at = now()
  where user_id = v_uid;

  return public.get_my_dhikr_garden();
end;
$function$;

revoke all on function public.sync_my_dhikr_garden(integer, integer, integer, integer, integer, boolean, boolean, boolean, boolean, boolean) from public, anon;
grant execute on function public.sync_my_dhikr_garden(integer, integer, integer, integer, integer, boolean, boolean, boolean, boolean, boolean) to authenticated;

create or replace function public.increment_challenge(amount integer)
returns bigint
language plpgsql
security definer
set search_path = ''
as $function$
declare
  current_user_id uuid := public._require_verified_google_uid();
  rate_window public.global_challenge_rate_limits%rowtype;
  inserted_uid uuid;
  is_new_participant boolean := false;
  updated_count bigint;
  v_today date := (now() at time zone 'Africa/Cairo')::date;
  v_cur_week text := to_char(now() at time zone 'UTC', 'IYYY-"W"IW');
  v_garden public.user_dhikr_gardens;
  v_new_prog integer := 0;
  v_new_rivers integer := 0;
  v_rem_prog integer := 0;
  v_name text;
begin
  if amount is null or amount < 1 or amount > 100 then
    raise exception 'Increment must be between 1 and 100'
      using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtext('chg_' || current_user_id::text));
  v_name := public._resolve_challenge_display_name(current_user_id);

  insert into public.global_challenge_rate_limits (user_id, display_name)
  values (current_user_id, v_name)
  on conflict (user_id) do nothing
  returning user_id into inserted_uid;

  is_new_participant := inserted_uid is not null;

  select *
  into rate_window
  from public.global_challenge_rate_limits
  where user_id = current_user_id
  for update;

  if coalesce(rate_window.is_permanently_banned, false)
     or (rate_window.spam_ban_until is not null and rate_window.spam_ban_until > now()) then
    raise exception 'SPAM_BANNED'
      using errcode = '42501';
  end if;

  if rate_window.window_started_at < now() - interval '1 minute' then
    update public.global_challenge_rate_limits
    set
      display_name = case when v_name <> 'ذاكر لله' then v_name else display_name end,
      window_started_at = now(),
      window_amount = amount,
      total_contributed = total_contributed + amount,
      updated_at = now()
    where user_id = current_user_id;
  elsif rate_window.window_amount + amount <= 300 then
    update public.global_challenge_rate_limits
    set
      display_name = case when v_name <> 'ذاكر لله' then v_name else display_name end,
      window_amount = window_amount + amount,
      total_contributed = total_contributed + amount,
      updated_at = now()
    where user_id = current_user_id;
  else
    raise exception 'Challenge increment rate exceeded'
      using errcode = '22023';
  end if;

  update public.global_challenges
  set
    count = count + amount,
    participants_count = participants_count + case when is_new_participant then 1 else 0 end
  where id = 'tasbih_challenge'
  returning count into updated_count;

  if updated_count is null then
    raise exception 'Challenge record is missing';
  end if;

  perform pg_advisory_xact_lock(hashtext('grd_' || current_user_id::text));

  select *
  into v_garden
  from public.user_dhikr_gardens
  where user_id = current_user_id
  for update;

  if found
     and coalesce(v_garden.morning_evening_completions, 0) >= 1
     and not coalesce(v_garden.is_permanently_banned, false)
     and (v_garden.spam_ban_until is null or v_garden.spam_ban_until <= now()) then
    v_new_prog := greatest(0, coalesce(v_garden.challenge_tasbeeh_progress, 0)) + amount;
    v_new_rivers := v_new_prog / 100;
    v_rem_prog := mod(v_new_prog, 100);

    update public.user_dhikr_gardens
    set
      challenge_tasbeeh_progress = v_rem_prog,
      challenge_rivers_count = greatest(0, coalesce(challenge_rivers_count, 0)) + v_new_rivers,
      morning_evening_completions = morning_evening_completions + v_new_rivers,
      total_score = total_score + (v_new_rivers * 5),
      weekly_points = (case when week_key is distinct from v_cur_week then 0 else weekly_points end) + (v_new_rivers * 5),
      week_key = v_cur_week,
      last_watered_date = case when v_new_rivers > 0 then v_today else last_watered_date end,
      updated_at = now()
    where user_id = current_user_id;
  end if;

  return updated_count;
end;
$function$;

revoke all on function public.increment_challenge(integer) from public, anon;
grant execute on function public.increment_challenge(integer) to authenticated;

commit;
