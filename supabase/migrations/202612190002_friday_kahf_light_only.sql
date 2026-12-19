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
  v_cairo_now timestamp := now() at time zone 'Africa/Cairo';
  v_today date := v_cairo_now::date;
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
  v_new_palms bigint;
  v_new_trees bigint;
  v_new_salawat bigint;
  v_new_treasures bigint;
  v_new_palaces bigint;
  v_new_rawatib bigint;
  v_new_me integer;
  v_new_night integer;
  v_new_kahf_count integer;
  v_new_score bigint;
  v_new_baselines jsonb;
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
    if extract(dow from v_cairo_now) = 4 and v_cairo_now::time >= time '16:30' then
      v_new_kahf := ((date_trunc('day', v_cairo_now) + interval '1 day') + interval '18 hours 30 minutes') at time zone 'Africa/Cairo';
    elsif extract(dow from v_cairo_now) = 5 and v_cairo_now::time < time '19:30' then
      v_new_kahf := (date_trunc('day', v_cairo_now) + interval '18 hours 30 minutes') at time zone 'Africa/Cairo';
    else
      v_new_kahf := null;
    end if;
  end if;

  v_added_points := v_palms + v_trees + v_salawat + v_treasures +
    ((v_new_palaces_from_ikhlas + v_add_rawatib) * 15) +
    ((v_add_morning + v_add_evening + v_add_night) * 5) +
    (v_add_kahf * 10);

  v_has_activity := v_added_points > 0 or v_ikhlas > 0;

  v_new_palms := v_row.palms_count + v_palms;
  v_new_trees := v_row.trees_count + v_trees;
  v_new_salawat := v_row.salawat_roses_count + v_salawat;
  v_new_treasures := v_row.treasures_count + v_treasures;
  v_new_palaces := v_row.palaces_count + v_new_palaces_from_ikhlas + v_add_rawatib;
  v_new_rawatib := v_row.rawatib_palaces_count + v_add_rawatib;
  v_new_me := v_row.morning_evening_completions + v_add_morning + v_add_evening;
  v_new_night := v_row.night_lanterns_count + v_add_night;
  v_new_kahf_count := coalesce(v_row.kahf_completions_count, 0) + v_add_kahf;
  v_new_score := v_new_palms + v_new_trees + v_new_salawat + v_new_treasures
    + (v_new_palaces * 15) + (v_new_me * 5) + (v_new_night * 5) + (v_new_kahf_count * 10);

  v_new_baselines := public._reconcile_garden_realm_baselines(
    v_row.realm_baselines,
    v_new_palms,
    v_new_trees,
    v_new_salawat,
    v_new_treasures,
    v_new_palaces,
    v_new_rawatib,
    greatest(0, v_new_me - greatest(0, coalesce(v_row.challenge_rivers_count, 0))),
    v_new_night,
    v_new_score
  );

  update public.user_dhikr_gardens
  set
    palms_count = v_new_palms,
    trees_count = v_new_trees,
    salawat_roses_count = v_new_salawat,
    treasures_count = v_new_treasures,
    palaces_count = v_new_palaces,
    ikhlas_remainder = mod(v_new_ikhlas_total, 10),
    rawatib_palaces_count = v_new_rawatib,
    last_rawatib_date = case when v_add_rawatib > 0 then v_today else last_rawatib_date end,
    morning_evening_completions = v_new_me,
    last_morning_date = case when v_add_morning > 0 then v_today else last_morning_date end,
    last_evening_date = case when v_add_evening > 0 then v_today else last_evening_date end,
    kahf_light_expires_at = v_new_kahf,
    kahf_completions_count = v_new_kahf_count,
    last_kahf_date = case when v_add_kahf > 0 then v_today else last_kahf_date end,
    night_lanterns_count = v_new_night,
    last_night_date = case when v_add_night > 0 then v_today else last_night_date end,
    total_score = v_new_score,
    weekly_points = (case when week_key is distinct from v_cur_week then 0 else weekly_points end) + v_added_points,
    week_key = v_cur_week,
    last_watered_date = case when v_has_activity then v_today else last_watered_date end,
    last_planted_at = case when v_has_activity then now() else last_planted_at end,
    last_synced_at = case when v_sum > 0 then now() else last_synced_at end,
    realm_baselines = v_new_baselines,
    updated_at = now()
  where user_id = v_uid;

  return public.get_my_dhikr_garden();
end;
$function$;

revoke all on function public.sync_my_dhikr_garden(integer, integer, integer, integer, integer, boolean, boolean, boolean, boolean, boolean) from public, anon;
grant execute on function public.sync_my_dhikr_garden(integer, integer, integer, integer, integer, boolean, boolean, boolean, boolean, boolean) to authenticated;
