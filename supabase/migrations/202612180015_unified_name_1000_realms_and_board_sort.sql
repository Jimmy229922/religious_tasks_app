begin;

create or replace function public._propagate_unified_display_name(
  p_uid uuid,
  p_name text
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_clean text := regexp_replace(btrim(coalesce(p_name, '')), '\s+', ' ', 'g');
begin
  if p_uid is null or char_length(v_clean) < 2 or char_length(v_clean) > 35 then
    return;
  end if;

  update public.user_verification_records
  set
    display_name = v_clean,
    updated_at = now()
  where user_id = p_uid
    and display_name is distinct from v_clean;

  update public.user_dhikr_gardens
  set
    display_name = v_clean,
    updated_at = now()
  where user_id = p_uid
    and display_name is distinct from v_clean;

  update public.community_posts
  set author_name = v_clean
  where author_id = p_uid
    and deleted_at is null
    and author_name is distinct from v_clean;

  update public.garden_blessings
  set sender_name = v_clean
  where sender_user_id = p_uid
    and sender_name is distinct from v_clean;

  update public.global_challenge_rate_limits
  set
    display_name = v_clean,
    updated_at = now()
  where user_id = p_uid
    and display_name is distinct from v_clean;

  update public.shared_dhikr_circle_bans
  set
    display_name = v_clean,
    updated_at = now()
  where user_id = p_uid
    and display_name is distinct from v_clean;

  update public.shared_dhikr_circles
  set
    creator_name = v_clean,
    updated_at = now()
  where creator_user_id = p_uid
    and creator_name is distinct from v_clean;
end;
$function$;

revoke all on function public._propagate_unified_display_name(uuid, text) from public, anon, authenticated;

create or replace function public._trg_propagate_community_display_name()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if pg_trigger_depth() > 1 then
    return new;
  end if;

  perform public._propagate_unified_display_name(new.user_id, new.display_name);
  return new;
end;
$function$;

drop trigger if exists trg_propagate_community_display_name on public.community_profiles;
create trigger trg_propagate_community_display_name
  after insert or update of display_name
  on public.community_profiles
  for each row
  execute function public._trg_propagate_community_display_name();

create or replace function public.upsert_community_display_name(p_name text)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_clean text := regexp_replace(btrim(coalesce(p_name, '')), '\s+', ' ', 'g');
begin
  if char_length(v_clean) < 2 or char_length(v_clean) > 35 then
    raise exception 'INVALID_DISPLAY_NAME' using errcode = '22023';
  end if;

  insert into public.community_profiles (user_id, display_name)
  values (v_uid, v_clean)
  on conflict (user_id)
  do update set
    display_name = excluded.display_name,
    updated_at = now();

  perform public._propagate_unified_display_name(v_uid, v_clean);

  return v_clean;
end;
$function$;

revoke all on function public.upsert_community_display_name(text) from public, anon;
grant execute on function public.upsert_community_display_name(text) to authenticated;

create or replace function public.update_my_garden_preferences(
  p_is_public boolean,
  p_intention_banner text default '',
  p_display_name text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_intention text := left(btrim(coalesce(p_intention_banner, '')), 120);
  v_input_name text := regexp_replace(btrim(coalesce(p_display_name, '')), '\s+', ' ', 'g');
  v_community_name text;
begin
  perform pg_advisory_xact_lock(hashtext('grd_' || v_uid::text));
  perform public.get_my_dhikr_garden();

  select nullif(regexp_replace(btrim(coalesce(display_name, '')), '\s+', ' ', 'g'), '')
  into v_community_name
  from public.community_profiles
  where user_id = v_uid;

  if v_community_name is null and char_length(v_input_name) between 2 and 35 then
    insert into public.community_profiles (user_id, display_name)
    values (v_uid, v_input_name)
    on conflict (user_id) do nothing;

    select nullif(regexp_replace(btrim(coalesce(display_name, '')), '\s+', ' ', 'g'), '')
    into v_community_name
    from public.community_profiles
    where user_id = v_uid;
  end if;

  update public.user_dhikr_gardens
  set
    is_public = coalesce(p_is_public, true),
    intention_banner = v_intention,
    display_name = case
      when v_community_name is not null and char_length(v_community_name) between 2 and 35
        then v_community_name
      else display_name
    end,
    updated_at = now()
  where user_id = v_uid;

  return public.get_my_dhikr_garden();
end;
$function$;

revoke all on function public.update_my_garden_preferences(boolean, text, text) from public, anon;
grant execute on function public.update_my_garden_preferences(boolean, text, text) to authenticated;

create or replace function public.get_my_dhikr_garden()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_cur_week text := to_char(now() at time zone 'UTC', 'IYYY-"W"IW');
  v_name text;
  v_row public.user_dhikr_gardens;
  v_badge text := 'none';
  v_season text := 'auto';
  v_short_ms integer := 1200;
  v_long_ms integer := 2000;
  v_blessings jsonb := '[]'::jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('grd_' || v_uid::text));

  select nullif(regexp_replace(btrim(coalesce(display_name, '')), '\s+', ' ', 'g'), '')
  into v_name
  from public.community_profiles
  where user_id = v_uid;

  v_name := coalesce(v_name, 'ذاكر لله');

  select * into v_row
  from public.user_dhikr_gardens
  where user_id = v_uid
  for update;

  if not found then
    insert into public.user_dhikr_gardens (
      user_id,
      display_name,
      week_key
    )
    values (
      v_uid,
      v_name,
      v_cur_week
    )
    returning * into v_row;
  elsif v_row.week_key is distinct from v_cur_week
     or (v_name <> 'ذاكر لله' and v_row.display_name is distinct from v_name) then
    update public.user_dhikr_gardens
    set
      display_name = case
        when v_name <> 'ذاكر لله' and display_name is distinct from v_name then v_name
        else display_name
      end,
      weekly_points = case when week_key is distinct from v_cur_week then 0 else weekly_points end,
      week_key = v_cur_week,
      updated_at = now()
    where user_id = v_uid
    returning * into v_row;
  end if;

  select public._compute_effective_badge(badge_override, badge_expires_at, gold_expires_at)
  into v_badge
  from public.user_verification_records
  where user_id = v_uid;

  select seasonal_theme, short_cooldown_ms, long_cooldown_ms
  into v_season, v_short_ms, v_long_ms
  from public.garden_settings
  where id = 1;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'sender_name', sub.sender_name,
        'dua_key', sub.dua_key,
        'created_at', sub.created_at
      )
      order by sub.created_at desc
    ),
    '[]'::jsonb
  )
  into v_blessings
  from (
    select sender_name, dua_key, created_at
    from public.garden_blessings
    where garden_owner_id = v_uid
    order by created_at desc
    limit 10
  ) sub;

  return public._serialize_dhikr_garden(
    v_row,
    coalesce(v_badge, 'none'),
    coalesce(v_season, 'auto'),
    coalesce(v_short_ms, 1200),
    coalesce(v_long_ms, 2000),
    v_blessings,
    false
  );
end;
$function$;

revoke all on function public.get_my_dhikr_garden() from public, anon;
grant execute on function public.get_my_dhikr_garden() to authenticated;

do $$
declare
  v_rec record;
begin
  for v_rec in
    select user_id, display_name
    from public.community_profiles
    where char_length(btrim(coalesce(display_name, ''))) >= 2
  loop
    perform public._propagate_unified_display_name(v_rec.user_id, v_rec.display_name);
  end loop;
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

  for v_r in 2..999 loop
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

create or replace function public._build_legacy_garden_realm_baselines(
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
  v_completed integer;
  v_out jsonb := '{}'::jsonb;
  v_r integer;
  v_off integer;
begin
  v_completed := least(
    999,
    (greatest(coalesce(p_palms, 0), 0) / 60)::integer,
    (greatest(coalesce(p_trees, 0), 0) / 50)::integer,
    (greatest(coalesce(p_roses, 0), 0) / 80)::integer,
    (greatest(coalesce(p_treasures, 0), 0) / 40)::integer,
    (greatest(coalesce(p_palaces, 0), 0) / 25)::integer
  );

  if v_completed < 1 then
    return '{}'::jsonb;
  end if;

  for v_r in 2..(v_completed + 1) loop
    v_off := v_r - 1;
    v_out := jsonb_set(
      v_out,
      array[v_r::text],
      jsonb_build_object(
        'palms', least(greatest(coalesce(p_palms, 0), 0), v_off::bigint * 60),
        'trees', least(greatest(coalesce(p_trees, 0), 0), v_off::bigint * 50),
        'roses', least(greatest(coalesce(p_roses, 0), 0), v_off::bigint * 80),
        'treasures', least(greatest(coalesce(p_treasures, 0), 0), v_off::bigint * 40),
        'palaces', least(greatest(coalesce(p_palaces, 0), 0), v_off::bigint * 25),
        'rawatib', least(greatest(coalesce(p_rawatib, 0), 0), v_off::bigint * 25),
        'morning_evening', least(greatest(coalesce(p_athkar, 0), 0), v_off * 6),
        'night', least(greatest(coalesce(p_night, 0), 0), v_off * 4),
        'score', least(greatest(coalesce(p_score, 0), 0), v_off::bigint * 1000)
      )
    );
  end loop;

  return v_out;
end;
$function$;

revoke all on function public._build_legacy_garden_realm_baselines(
  bigint, bigint, bigint, bigint, bigint, bigint, integer, integer, bigint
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
  v_legacy_completed integer;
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

  if v_res = '{}'::jsonb then
    v_legacy_completed := least(
      999,
      (greatest(coalesce(p_palms, 0), 0) / 60)::integer,
      (greatest(coalesce(p_trees, 0), 0) / 50)::integer,
      (greatest(coalesce(p_roses, 0), 0) / 80)::integer,
      (greatest(coalesce(p_treasures, 0), 0) / 40)::integer,
      (greatest(coalesce(p_palaces, 0), 0) / 25)::integer
    );
    if v_legacy_completed >= 2 then
      return public._build_legacy_garden_realm_baselines(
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
    end if;
  end if;

  for v_r in 1..999 loop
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
      v_k := v_r + 1;
      while v_res ? (v_k::text) loop
        v_res := v_res - (v_k::text);
        v_k := v_k + 1;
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

  for v_r in 2..999 loop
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

create or replace function public.fetch_public_dhikr_gardens(
  p_board text default 'all_time',
  p_search text default '',
  p_limit integer default 30,
  p_offset integer default 0
)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $function$
  with params as (
    select
      auth.uid() as viewer_uid,
      coalesce(nullif(btrim(p_board), ''), 'all_time') as board,
      btrim(coalesce(p_search, '')) as q,
      greatest(1, least(coalesce(p_limit, 30), 60)) as lim,
      greatest(0, coalesce(p_offset, 0)) as off,
      to_char(now() at time zone 'UTC', 'IYYY-"W"IW') as cur_week
  )
  select coalesce(jsonb_agg(item), '[]'::jsonb)
  from (
    select jsonb_build_object(
      'user_id', g.user_id,
      'display_name', coalesce(nullif(btrim(cp.display_name), ''), g.display_name),
      'intention_banner', g.intention_banner,
      'badge_status', coalesce(
        public._compute_effective_badge(
          uvr.badge_override,
          uvr.badge_expires_at,
          uvr.gold_expires_at
        ),
        'none'
      ),
      'palms_count', g.palms_count,
      'trees_count', g.trees_count,
      'salawat_roses_count', g.salawat_roses_count,
      'treasures_count', g.treasures_count,
      'palaces_count', g.palaces_count,
      'morning_evening_completions', g.morning_evening_completions,
      'challenge_rivers_count', greatest(0, coalesce(g.challenge_rivers_count, 0)),
      'kahf_light_expires_at', g.kahf_light_expires_at,
      'night_lanterns_count', g.night_lanterns_count,
      'total_score', g.total_score,
      'weekly_points', case when g.week_key = p.cur_week then g.weekly_points else 0 end,
      'blessings_count', g.blessings_count,
      'last_watered_date', g.last_watered_date,
      'realm_baselines', coalesce(g.realm_baselines, '{}'::jsonb),
      'updated_at', g.updated_at
    ) as item
    from public.user_dhikr_gardens g
    cross join params p
    left join public.community_profiles cp on cp.user_id = g.user_id
    left join public.user_verification_records uvr on uvr.user_id = g.user_id
    where g.is_public = true
      and g.is_hidden_by_admin = false
      and (coalesce(g.is_shadow_hidden_by_admin, false) = false or g.user_id = p.viewer_uid)
      and g.total_score > 0
      and (p.board <> 'weekly' or (g.week_key = p.cur_week and g.weekly_points > 0))
      and (p.board <> 'palaces' or g.palaces_count > 0)
      and (
        p.board <> 'overall'
        or (g.palms_count + g.trees_count + g.salawat_roses_count + g.treasures_count + g.palaces_count) > 0
      )
      and (
        p.q = ''
        or coalesce(nullif(btrim(cp.display_name), ''), g.display_name) ilike '%' || p.q || '%'
      )
    order by
      case when p.board = 'weekly' then g.weekly_points end desc nulls last,
      case when p.board = 'overall' then (g.palms_count + g.trees_count + g.salawat_roses_count + g.treasures_count + g.palaces_count) end desc nulls last,
      case when p.board = 'palaces' then g.palaces_count end desc nulls last,
      case when p.board = 'recent' then extract(epoch from coalesce(g.last_planted_at, g.updated_at)) end desc nulls last,
      g.total_score desc,
      coalesce(g.last_planted_at, g.updated_at) desc
    limit (select lim from params)
    offset (select off from params)
  ) rows;
$function$;

revoke all on function public.fetch_public_dhikr_gardens(text, text, integer, integer) from public, anon;
grant execute on function public.fetch_public_dhikr_gardens(text, text, integer, integer) to authenticated;

commit;
