begin;

alter table public.user_dhikr_gardens
  add column if not exists kahf_completions_count integer not null default 0,
  add column if not exists last_kahf_date date,
  add column if not exists realm_baselines jsonb not null default '{}'::jsonb;

do $$
begin
  alter table public.user_dhikr_gardens
    add constraint chk_user_dhikr_gardens_kahf_completions_count
    check (kahf_completions_count >= 0);
exception
  when duplicate_object then null;
end $$;

create or replace function public._sanitize_garden_realm_baselines(
  p_raw jsonb,
  p_palms bigint,
  p_trees bigint,
  p_roses bigint,
  p_treasures bigint,
  p_palaces bigint,
  p_rawatib bigint,
  p_athkar integer,
  p_night integer,
  p_score bigint
)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $function$
declare
  v_out jsonb := '{}'::jsonb;
  v_r integer;
  v_item jsonb;
  v_palms bigint;
  v_trees bigint;
  v_roses bigint;
  v_treasures bigint;
  v_palaces bigint;
  v_rawatib bigint;
  v_athkar integer;
  v_night integer;
  v_score bigint;
begin
  if p_raw is null or jsonb_typeof(p_raw) <> 'object' then
    return '{}'::jsonb;
  end if;

  for v_r in 2..49 loop
    v_item := p_raw -> (v_r::text);
    if v_item is null or jsonb_typeof(v_item) <> 'object' then
      exit;
    end if;

    v_palms := least(greatest(coalesce((v_item ->> 'palms')::bigint, 0), 0), greatest(p_palms, 0));
    v_trees := least(greatest(coalesce((v_item ->> 'trees')::bigint, 0), 0), greatest(p_trees, 0));
    v_roses := least(greatest(coalesce((v_item ->> 'roses')::bigint, 0), 0), greatest(p_roses, 0));
    v_treasures := least(greatest(coalesce((v_item ->> 'treasures')::bigint, 0), 0), greatest(p_treasures, 0));
    v_palaces := least(greatest(coalesce((v_item ->> 'palaces')::bigint, 0), 0), greatest(p_palaces, 0));
    v_rawatib := least(greatest(coalesce((v_item ->> 'rawatib')::bigint, 0), 0), greatest(p_rawatib, 0));
    v_athkar := least(greatest(coalesce((v_item ->> 'morning_evening')::integer, 0), 0), greatest(p_athkar, 0));
    v_night := least(greatest(coalesce((v_item ->> 'night')::integer, 0), 0), greatest(p_night, 0));
    v_score := least(greatest(coalesce((v_item ->> 'score')::bigint, 0), 0), greatest(p_score, 0));

    v_out := jsonb_set(
      v_out,
      array[v_r::text],
      jsonb_build_object(
        'palms', v_palms,
        'trees', v_trees,
        'roses', v_roses,
        'treasures', v_treasures,
        'palaces', v_palaces,
        'rawatib', v_rawatib,
        'morning_evening', v_athkar,
        'night', v_night,
        'score', v_score
      )
    );
  end loop;

  return v_out;
end;
$function$;

revoke all on function public._sanitize_garden_realm_baselines(
  jsonb, bigint, bigint, bigint, bigint, bigint, bigint, integer, integer, bigint
) from public, anon, authenticated;

create or replace function public._reconcile_garden_realm_baselines(
  p_existing jsonb,
  p_palms bigint,
  p_trees bigint,
  p_roses bigint,
  p_treasures bigint,
  p_palaces bigint,
  p_rawatib bigint,
  p_athkar integer,
  p_night integer,
  p_score bigint
)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $function$
declare
  v_res jsonb;
  v_r integer;
  v_prev jsonb;
  v_p_low bigint := 0;
  v_t_low bigint := 0;
  v_r_low bigint := 0;
  v_tr_low bigint := 0;
  v_pl_low bigint := 0;
  v_is_complete boolean;
  v_next_key text;
  v_k integer;
begin
  v_res := public._sanitize_garden_realm_baselines(
    p_existing,
    p_palms,
    p_trees,
    p_roses,
    p_treasures,
    p_palaces,
    p_rawatib,
    p_athkar,
    p_night,
    p_score
  );

  for v_r in 1..49 loop
    if v_r = 1 then
      v_p_low := 0;
      v_t_low := 0;
      v_r_low := 0;
      v_tr_low := 0;
      v_pl_low := 0;
    else
      if not (v_res ? (v_r::text)) then
        exit;
      end if;
      v_prev := v_res -> (v_r::text);
      v_p_low := coalesce((v_prev ->> 'palms')::bigint, 0);
      v_t_low := coalesce((v_prev ->> 'trees')::bigint, 0);
      v_r_low := coalesce((v_prev ->> 'roses')::bigint, 0);
      v_tr_low := coalesce((v_prev ->> 'treasures')::bigint, 0);
      v_pl_low := coalesce((v_prev ->> 'palaces')::bigint, 0);
    end if;

    v_is_complete :=
      (p_palms - v_p_low) >= 60 and
      (p_trees - v_t_low) >= 50 and
      (p_roses - v_r_low) >= 80 and
      (p_treasures - v_tr_low) >= 40 and
      (p_palaces - v_pl_low) >= 25;

    v_next_key := (v_r + 1)::text;
    if v_is_complete then
      if not (v_res ? v_next_key) then
        v_res := jsonb_set(
          v_res,
          array[v_next_key],
          jsonb_build_object(
            'palms', p_palms,
            'trees', p_trees,
            'roses', p_roses,
            'treasures', p_treasures,
            'palaces', p_palaces,
            'rawatib', p_rawatib,
            'morning_evening', p_athkar,
            'night', p_night,
            'score', p_score
          )
        );
      end if;
    else
      for v_k in (v_r + 1)..49 loop
        v_res := v_res - (v_k::text);
      end loop;
      exit;
    end if;
  end loop;

  return v_res;
end;
$function$;

revoke all on function public._reconcile_garden_realm_baselines(
  jsonb, bigint, bigint, bigint, bigint, bigint, bigint, integer, integer, bigint
) from public, anon, authenticated;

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
    'realm_baselines', coalesce(p_row.realm_baselines, '{}'::jsonb),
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

create or replace function public.sync_my_realm_baselines(
  p_realm_baselines jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_row public.user_dhikr_gardens;
  v_athkar integer;
  v_srv jsonb;
  v_cli jsonb;
  v_merged jsonb := '{}'::jsonb;
  v_r integer;
  v_k text;
  v_s jsonb;
  v_c jsonb;
  v_final jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('grd_' || v_uid::text));
  perform public.get_my_dhikr_garden();

  select * into v_row
  from public.user_dhikr_gardens
  where user_id = v_uid
  for update;

  v_athkar := greatest(0, v_row.morning_evening_completions - greatest(0, coalesce(v_row.challenge_rivers_count, 0)));

  v_srv := public._sanitize_garden_realm_baselines(
    v_row.realm_baselines,
    v_row.palms_count,
    v_row.trees_count,
    v_row.salawat_roses_count,
    v_row.treasures_count,
    v_row.palaces_count,
    v_row.rawatib_palaces_count,
    v_athkar,
    v_row.night_lanterns_count,
    v_row.total_score
  );

  v_cli := public._sanitize_garden_realm_baselines(
    p_realm_baselines,
    v_row.palms_count,
    v_row.trees_count,
    v_row.salawat_roses_count,
    v_row.treasures_count,
    v_row.palaces_count,
    v_row.rawatib_palaces_count,
    v_athkar,
    v_row.night_lanterns_count,
    v_row.total_score
  );

  for v_r in 2..49 loop
    v_k := v_r::text;
    v_s := v_srv -> v_k;
    v_c := v_cli -> v_k;
    if v_s is null and v_c is null then
      exit;
    end if;
    if v_s is null then
      v_merged := jsonb_set(v_merged, array[v_k], v_c);
    elsif v_c is null then
      v_merged := jsonb_set(v_merged, array[v_k], v_s);
    else
      v_merged := jsonb_set(
        v_merged,
        array[v_k],
        jsonb_build_object(
          'palms', least((v_s ->> 'palms')::bigint, (v_c ->> 'palms')::bigint),
          'trees', least((v_s ->> 'trees')::bigint, (v_c ->> 'trees')::bigint),
          'roses', least((v_s ->> 'roses')::bigint, (v_c ->> 'roses')::bigint),
          'treasures', least((v_s ->> 'treasures')::bigint, (v_c ->> 'treasures')::bigint),
          'palaces', least((v_s ->> 'palaces')::bigint, (v_c ->> 'palaces')::bigint),
          'rawatib', least((v_s ->> 'rawatib')::bigint, (v_c ->> 'rawatib')::bigint),
          'morning_evening', least((v_s ->> 'morning_evening')::integer, (v_c ->> 'morning_evening')::integer),
          'night', least((v_s ->> 'night')::integer, (v_c ->> 'night')::integer),
          'score', least((v_s ->> 'score')::bigint, (v_c ->> 'score')::bigint)
        )
      );
    end if;
  end loop;

  v_final := public._reconcile_garden_realm_baselines(
    v_merged,
    v_row.palms_count,
    v_row.trees_count,
    v_row.salawat_roses_count,
    v_row.treasures_count,
    v_row.palaces_count,
    v_row.rawatib_palaces_count,
    v_athkar,
    v_row.night_lanterns_count,
    v_row.total_score
  );

  if v_final is distinct from coalesce(v_row.realm_baselines, '{}'::jsonb) then
    update public.user_dhikr_gardens
    set realm_baselines = v_final
    where user_id = v_uid;
  end if;

  return public.get_my_dhikr_garden();
end;
$function$;

revoke all on function public.sync_my_realm_baselines(jsonb) from public, anon;
grant execute on function public.sync_my_realm_baselines(jsonb) to authenticated;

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
    v_new_kahf := greatest(coalesce(v_row.kahf_light_expires_at, now()), now()) + interval '7 days';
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

create table if not exists public.shared_dhikr_circle_settings (
  id integer primary key default 1 check (id = 1),
  spam_max_rapid_taps integer not null default 6 check (spam_max_rapid_taps between 3 and 25),
  spam_ban_minutes integer not null default 5 check (spam_ban_minutes between 1 and 60),
  cooldown_ms integer not null default 1200 check (cooldown_ms between 500 and 5000),
  updated_at timestamptz not null default now()
);

insert into public.shared_dhikr_circle_settings (id, spam_max_rapid_taps, spam_ban_minutes, cooldown_ms)
values (1, 6, 5, 1200)
on conflict (id) do nothing;

alter table public.shared_dhikr_circle_settings enable row level security;
alter table public.shared_dhikr_circle_settings force row level security;
revoke all on table public.shared_dhikr_circle_settings from public, anon, authenticated;
grant select on table public.shared_dhikr_circle_settings to anon, authenticated;

drop policy if exists shared_dhikr_circle_settings_public_read on public.shared_dhikr_circle_settings;
create policy shared_dhikr_circle_settings_public_read
  on public.shared_dhikr_circle_settings
  for select
  to anon, authenticated
  using (true);

create table if not exists public.shared_dhikr_circle_bans (
  device_id text primary key check (char_length(btrim(device_id)) >= 4),
  short_id uuid not null unique default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete set null,
  display_name text not null default 'مشارك في الحلقات',
  email text not null default '',
  total_contributed bigint not null default 0 check (total_contributed >= 0),
  window_started_at timestamptz not null default now(),
  window_amount integer not null default 0 check (window_amount >= 0),
  spam_ban_until timestamptz,
  spam_ban_count integer not null default 0 check (spam_ban_count >= 0),
  spam_ban_stage integer not null default 0 check (spam_ban_stage between 0 and 4),
  spam_ban_stage_date date,
  is_permanently_banned boolean not null default false,
  last_ban_duration_minutes integer not null default 0 check (last_ban_duration_minutes >= 0),
  last_ban_source text not null default '',
  last_ban_reason text not null default '',
  unbanned_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_shared_dhikr_circle_bans_active
  on public.shared_dhikr_circle_bans (is_permanently_banned, spam_ban_until desc)
  where is_permanently_banned = true or spam_ban_until is not null;

  create index if not exists idx_shared_dhikr_circle_bans_short_id
  on public.shared_dhikr_circle_bans (short_id);

alter table public.shared_dhikr_circle_bans enable row level security;
alter table public.shared_dhikr_circle_bans force row level security;
revoke all on table public.shared_dhikr_circle_bans from public, anon, authenticated;

create table if not exists public.shared_dhikr_circle_ban_events (
  id uuid primary key default gen_random_uuid(),
  short_id uuid not null,
  device_id text not null,
  user_id uuid references auth.users(id) on delete set null,
  display_name text not null default 'مشارك في الحلقات',
  email text not null default '',
  spam_ban_until timestamptz,
  spam_ban_count integer not null default 1,
  spam_ban_stage integer not null default 1,
  is_permanently_banned boolean not null default false,
  last_ban_duration_minutes integer not null default 0,
  last_ban_source text not null default 'auto_spam',
  last_ban_reason text not null default '',
  created_at timestamptz not null default now()
);

alter table public.shared_dhikr_circle_ban_events enable row level security;
alter table public.shared_dhikr_circle_ban_events force row level security;
revoke all on table public.shared_dhikr_circle_ban_events from public, anon, authenticated;

create or replace function public._effective_shared_circle_ban_stage(
  p_row public.shared_dhikr_circle_bans
)
returns integer
language plpgsql
stable
set search_path = ''
as $function$
declare
  v_now timestamptz := now();
  v_cairo_today date := (v_now at time zone 'Africa/Cairo')::date;
begin
  if coalesce(p_row.is_permanently_banned, false) then
    return 4;
  end if;

  if p_row.spam_ban_until is not null and p_row.spam_ban_until > v_now then
    return greatest(1, least(3, coalesce(p_row.spam_ban_stage, 1)));
  end if;

  if coalesce(p_row.spam_ban_stage, 0) > 0 then
    if p_row.spam_ban_stage_date is not null and p_row.spam_ban_stage_date < v_cairo_today then
      return 0;
    end if;
    return greatest(0, least(3, p_row.spam_ban_stage));
  end if;

  return 0;
end;
$function$;

revoke all on function public._effective_shared_circle_ban_stage(public.shared_dhikr_circle_bans) from public, anon, authenticated;

create or replace function public._trg_shared_circle_bans_unban_stamp()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if (old.spam_ban_until is not null and new.spam_ban_until is null)
     or (coalesce(old.is_permanently_banned, false) = true and coalesce(new.is_permanently_banned, false) = false) then
    new.unbanned_at := now();
  end if;
  return new;
end;
$function$;

drop trigger if exists trg_shared_circle_bans_unban_stamp on public.shared_dhikr_circle_bans;
create trigger trg_shared_circle_bans_unban_stamp
  before update on public.shared_dhikr_circle_bans
  for each row
  execute function public._trg_shared_circle_bans_unban_stamp();

create or replace function public._resolve_shared_circle_actor(p_device_id text)
returns table(user_id uuid, display_name text, email text)
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_name text;
  v_email text := '';
begin
  if v_uid is not null then
    select coalesce(u.email, '')
    into v_email
    from auth.users u
    where u.id = v_uid
    limit 1;

    select coalesce(
      nullif(btrim((select cp.display_name from public.community_profiles cp where cp.user_id = v_uid)), ''),
      nullif(btrim((select uvr.display_name from public.user_verification_records uvr where uvr.user_id = v_uid)), ''),
      nullif(btrim((select g.display_name from public.user_dhikr_gardens g where g.user_id = v_uid)), ''),
      nullif(btrim((select c.creator_name from public.shared_dhikr_circles c where c.creator_user_id = v_uid order by c.created_at desc limit 1)), ''),
      nullif(split_part(v_email, '@', 1), ''),
      'ذاكر لله'
    ) into v_name;

    return query select v_uid, coalesce(v_name, 'ذاكر لله'), coalesce(v_email, '');
    return;
  end if;

  select nullif(btrim(c.creator_name), '')
  into v_name
  from public.shared_dhikr_circles c
  where c.creator_device_id = p_device_id
  order by c.created_at desc
  limit 1;

  return query select null::uuid, coalesce(v_name, 'مشارك (' || left(p_device_id, 8) || ')'), '';
end;
$function$;

revoke all on function public._resolve_shared_circle_actor(text) from public, anon, authenticated;

create or replace function public._serialize_shared_circle_ban_status(
  p_row public.shared_dhikr_circle_bans,
  p_settings public.shared_dhikr_circle_settings
)
returns jsonb
language sql
stable
set search_path = ''
as $function$
  select jsonb_build_object(
    'device_id', p_row.device_id,
    'spam_ban_until', p_row.spam_ban_until,
    'spam_ban_count', coalesce(p_row.spam_ban_count, 0),
    'spam_ban_stage', public._effective_shared_circle_ban_stage(p_row),
    'is_permanently_banned', coalesce(p_row.is_permanently_banned, false),
    'last_ban_duration_minutes', coalesce(p_row.last_ban_duration_minutes, 0),
    'last_ban_reason', coalesce(p_row.last_ban_reason, ''),
    'unbanned_at', p_row.unbanned_at,
    'server_now', now(),
    'spam_max_rapid_taps', least(25, greatest(3, coalesce(p_settings.spam_max_rapid_taps, 6))),
    'spam_ban_minutes', least(60, greatest(1, coalesce(p_settings.spam_ban_minutes, 5))),
    'short_cooldown_ms', least(5000, greatest(500, coalesce(p_settings.cooldown_ms, 1200))),
    'long_cooldown_ms', greatest(2000, least(8000, coalesce(p_settings.cooldown_ms, 1200)))
  );
$function$;

revoke all on function public._serialize_shared_circle_ban_status(
  public.shared_dhikr_circle_bans,
  public.shared_dhikr_circle_settings
) from public, anon, authenticated;

create or replace function public._ensure_shared_circle_ban_row(p_device_id text)
returns public.shared_dhikr_circle_bans
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_now timestamptz := now();
  v_cairo_today date := (v_now at time zone 'Africa/Cairo')::date;
  v_actor record;
  v_row public.shared_dhikr_circle_bans;
begin
  select * into v_actor from public._resolve_shared_circle_actor(p_device_id);

  insert into public.shared_dhikr_circle_bans (
    device_id,
    user_id,
    display_name,
    email
  )
  values (
    p_device_id,
    v_actor.user_id,
    coalesce(v_actor.display_name, 'مشارك في الحلقات'),
    coalesce(v_actor.email, '')
  )
  on conflict (device_id) do nothing;

  select * into v_row
  from public.shared_dhikr_circle_bans
  where device_id = p_device_id
  for update;

  if (v_row.user_id is null and v_actor.user_id is not null)
     or (v_actor.display_name is not null and v_actor.display_name <> '' and not (v_actor.display_name like 'مشارك (%') and v_row.display_name like 'مشارك (%')
     or (v_row.email = '' and v_actor.email <> '') then
    update public.shared_dhikr_circle_bans
    set
      user_id = coalesce(user_id, v_actor.user_id),
      display_name = case
        when v_actor.display_name is not null and v_actor.display_name <> '' and not (v_actor.display_name like 'مشارك (%')
          then v_actor.display_name
        else display_name
      end,
      email = case when email = '' and v_actor.email <> '' then v_actor.email else email end,
      updated_at = v_now
    where device_id = p_device_id
    returning * into v_row;
  end if;

  if not coalesce(v_row.is_permanently_banned, false)
     and v_row.spam_ban_until is not null
     and v_row.spam_ban_until <= v_now then
    update public.shared_dhikr_circle_bans
    set
      spam_ban_until = null,
      last_ban_duration_minutes = 0,
      spam_ban_stage = case
        when spam_ban_stage_date is not null and spam_ban_stage_date < v_cairo_today then 0
        else spam_ban_stage
      end,
      spam_ban_stage_date = case
        when spam_ban_stage_date is not null and spam_ban_stage_date < v_cairo_today then null
        else spam_ban_stage_date
      end,
      updated_at = v_now
    where device_id = p_device_id
    returning * into v_row;
  elsif not coalesce(v_row.is_permanently_banned, false)
        and v_row.spam_ban_until is null
        and coalesce(v_row.spam_ban_stage, 0) > 0
        and v_row.spam_ban_stage_date is not null
        and v_row.spam_ban_stage_date < v_cairo_today then
    update public.shared_dhikr_circle_bans
    set
      spam_ban_stage = 0,
      spam_ban_stage_date = null,
      updated_at = v_now
    where device_id = p_device_id
    returning * into v_row;
  end if;

  return v_row;
end;
$function$;

revoke all on function public._ensure_shared_circle_ban_row(text) from public, anon, authenticated;

create or replace function public.get_shared_circle_ban_status(
  p_device_id text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_device text := left(btrim(coalesce(p_device_id, '')), 120);
  v_settings public.shared_dhikr_circle_settings;
  v_row public.shared_dhikr_circle_bans;
begin
  select * into v_settings
  from public.shared_dhikr_circle_settings
  where id = 1;

  if char_length(v_device) < 4 then
    return jsonb_build_object(
      'spam_ban_until', null,
      'spam_ban_count', 0,
      'spam_ban_stage', 0,
      'is_permanently_banned', false,
      'last_ban_duration_minutes', 0,
      'last_ban_reason', '',
      'unbanned_at', null,
      'server_now', now(),
      'spam_max_rapid_taps', least(25, greatest(3, coalesce(v_settings.spam_max_rapid_taps, 6))),
      'spam_ban_minutes', least(60, greatest(1, coalesce(v_settings.spam_ban_minutes, 5))),
      'short_cooldown_ms', least(5000, greatest(500, coalesce(v_settings.cooldown_ms, 1200))),
      'long_cooldown_ms', greatest(2000, least(8000, coalesce(v_settings.cooldown_ms, 1200)))
    );
  end if;

  perform pg_advisory_xact_lock(hashtext('sfc_' || v_device));
  v_row := public._ensure_shared_circle_ban_row(v_device);
  return public._serialize_shared_circle_ban_status(v_row, v_settings);
end;
$function$;

revoke all on function public.get_shared_circle_ban_status(text) from public, anon, authenticated;
grant execute on function public.get_shared_circle_ban_status(text) to anon, authenticated;

create or replace function public.report_shared_circle_spam_ban(
  p_device_id text default '',
  p_reason text default 'الضغط السريع المتكرر في حلقات الصدقة الجارية دون قراءة الذكر'
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_device text := left(btrim(coalesce(p_device_id, '')), 120);
  v_now timestamptz := now();
  v_cairo_today date := (v_now at time zone 'Africa/Cairo')::date;
  v_settings public.shared_dhikr_circle_settings;
  v_row public.shared_dhikr_circle_bans;
  v_base_ban_minutes integer := 5;
  v_current_stage integer := 0;
  v_next_stage integer := 1;
  v_ban_minutes integer := 5;
  v_is_perm boolean := false;
  v_ban_until timestamptz;
  v_reason text := left(coalesce(nullif(btrim(p_reason), ''), 'الضغط السريع المتكرر في حلقات الصدقة الجارية دون قراءة الذكر'), 200);
begin
  if char_length(v_device) < 4 then
    raise exception 'معرف الجهاز غير صالح.' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtext('sfc_' || v_device));
  select * into v_settings
  from public.shared_dhikr_circle_settings
  where id = 1;

  v_row := public._ensure_shared_circle_ban_row(v_device);

  if coalesce(v_row.is_permanently_banned, false)
     or (v_row.spam_ban_until is not null and v_row.spam_ban_until > v_now) then
    return public._serialize_shared_circle_ban_status(v_row, v_settings);
  end if;

  v_base_ban_minutes := greatest(1, least(60, coalesce(v_settings.spam_ban_minutes, 5)));
  v_current_stage := public._effective_shared_circle_ban_stage(v_row);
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

  update public.shared_dhikr_circle_bans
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
  where device_id = v_device
  returning * into v_row;

  insert into public.shared_dhikr_circle_ban_events (
    short_id,
    device_id,
    user_id,
    display_name,
    email,
    spam_ban_until,
    spam_ban_count,
    spam_ban_stage,
    is_permanently_banned,
    last_ban_duration_minutes,
    last_ban_source,
    last_ban_reason
  )
  values (
    v_row.short_id,
    v_row.device_id,
    v_row.user_id,
    v_row.display_name,
    v_row.email,
    v_row.spam_ban_until,
    v_row.spam_ban_count,
    v_row.spam_ban_stage,
    v_row.is_permanently_banned,
    v_row.last_ban_duration_minutes,
    v_row.last_ban_source,
    v_row.last_ban_reason
  );

  return public._serialize_shared_circle_ban_status(v_row, v_settings);
end;
$function$;

revoke all on function public.report_shared_circle_spam_ban(text, text) from public, anon, authenticated;
grant execute on function public.report_shared_circle_spam_ban(text, text) to anon, authenticated;

create or replace function public.contribute_shared_dhikr_circle(
  p_share_code text,
  p_device_id text default '',
  p_increment integer default 1
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_code text := upper(regexp_replace(btrim(coalesce(p_share_code, '')), '[^A-Za-z0-9]', '', 'g'));
  v_device text := left(btrim(coalesce(p_device_id, '')), 120);
  v_inc integer := greatest(1, least(coalesce(p_increment, 1), 100));
  v_now timestamptz := now();
  v_row public.shared_dhikr_circles;
  v_ban public.shared_dhikr_circle_bans;
  v_is_new_participant boolean := false;
begin
  if char_length(v_code) < 4 then
    raise exception 'كود الحلقة غير صالح.';
  end if;
  if v_device = '' or char_length(v_device) < 4 then
    v_device := 'anon-' || gen_random_uuid()::text;
  end if;

  perform pg_advisory_xact_lock(hashtext('sfc_' || v_device));
  v_ban := public._ensure_shared_circle_ban_row(v_device);

  if coalesce(v_ban.is_permanently_banned, false)
     or (v_ban.spam_ban_until is not null and v_ban.spam_ban_until > v_now) then
    raise exception 'SPAM_BANNED' using errcode = '42501';
  end if;

  if v_ban.window_started_at < v_now - interval '1 minute' then
    update public.shared_dhikr_circle_bans
    set
      window_started_at = v_now,
      window_amount = v_inc,
      total_contributed = total_contributed + v_inc,
      updated_at = v_now
    where device_id = v_device;
  elsif v_ban.window_amount + v_inc <= 120 then
    update public.shared_dhikr_circle_bans
    set
      window_amount = window_amount + v_inc,
      total_contributed = total_contributed + v_inc,
      updated_at = v_now
    where device_id = v_device;
  else
    raise exception 'Circle increment rate exceeded' using errcode = '22023';
  end if;

  select * into v_row
  from public.shared_dhikr_circles
  where share_code = v_code and is_active = true
  for update;

  if not found then
    raise exception 'لم يتم العثور على هذه الحلقة.';
  end if;

  insert into public.shared_dhikr_participants (circle_id, device_id, contributed_count, last_contributed_at)
  values (v_row.id, v_device, v_inc, v_now)
  on conflict (circle_id, device_id) do nothing;

  if found then
    v_is_new_participant := true;
  else
    update public.shared_dhikr_participants
    set contributed_count = contributed_count + v_inc,
        last_contributed_at = v_now
    where circle_id = v_row.id and device_id = v_device;
  end if;

  update public.shared_dhikr_circles
  set current_count = current_count + v_inc,
      participants_count = participants_count + (case when v_is_new_participant then 1 else 0 end),
      updated_at = v_now
  where id = v_row.id
  returning * into v_row;

  return public._serialize_shared_dhikr_circle(v_row);
end;
$function$;

revoke all on function public.contribute_shared_dhikr_circle(text, text, integer) from public, anon, authenticated;
grant execute on function public.contribute_shared_dhikr_circle(text, text, integer) to anon, authenticated;

commit;
