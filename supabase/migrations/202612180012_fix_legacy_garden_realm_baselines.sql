begin;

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
    49,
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
      49,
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

update public.user_dhikr_gardens g
set
  realm_baselines = public._build_legacy_garden_realm_baselines(
    g.palms_count,
    g.trees_count,
    g.salawat_roses_count,
    g.treasures_count,
    g.palaces_count,
    g.rawatib_palaces_count,
    greatest(0, g.morning_evening_completions - greatest(0, coalesce(g.challenge_rivers_count, 0))),
    g.night_lanterns_count,
    g.total_score
  )
where least(
  49,
  (greatest(g.palms_count, 0) / 60)::integer,
  (greatest(g.trees_count, 0) / 50)::integer,
  (greatest(g.salawat_roses_count, 0) / 80)::integer,
  (greatest(g.treasures_count, 0) / 40)::integer,
  (greatest(g.palaces_count, 0) / 25)::integer
) >= 1
and (
  coalesce(g.realm_baselines, '{}'::jsonb) = '{}'::jsonb
  or coalesce((
    select max((k)::integer)
    from jsonb_object_keys(coalesce(g.realm_baselines, '{}'::jsonb)) as k
    where k ~ '^\d+$'
  ), 1) < (
    least(
      49,
      (greatest(g.palms_count, 0) / 60)::integer,
      (greatest(g.trees_count, 0) / 50)::integer,
      (greatest(g.salawat_roses_count, 0) / 80)::integer,
      (greatest(g.treasures_count, 0) / 40)::integer,
      (greatest(g.palaces_count, 0) / 25)::integer
    ) + 1
  )
);

create or replace function public.fetch_public_dhikr_gardens(
  p_board text default 'weekly',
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
      coalesce(nullif(btrim(p_board), ''), 'weekly') as board,
      btrim(coalesce(p_search, '')) as q,
      greatest(1, least(coalesce(p_limit, 30), 60)) as lim,
      greatest(0, coalesce(p_offset, 0)) as off,
      to_char(now() at time zone 'UTC', 'IYYY-"W"IW') as cur_week
  )
  select coalesce(jsonb_agg(item), '[]'::jsonb)
  from (
    select jsonb_build_object(
      'user_id', g.user_id,
      'display_name', g.display_name,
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
    left join public.user_verification_records uvr on uvr.user_id = g.user_id
    where g.is_public = true
      and g.is_hidden_by_admin = false
      and (coalesce(g.is_shadow_hidden_by_admin, false) = false or g.user_id = p.viewer_uid)
      and g.total_score > 0
      and (p.q = '' or g.display_name ilike '%' || p.q || '%')
    order by
      case when p.board = 'weekly' then (case when g.week_key = p.cur_week then g.weekly_points else 0 end) end desc nulls last,
      case when p.board = 'palaces' then g.palaces_count end desc nulls last,
      case when p.board = 'recent' then extract(epoch from g.updated_at) end desc nulls last,
      g.total_score desc,
      g.updated_at desc
    limit (select lim from params)
    offset (select off from params)
  ) rows;
$function$;

revoke all on function public.fetch_public_dhikr_gardens(text, text, integer, integer) from public, anon;
grant execute on function public.fetch_public_dhikr_gardens(text, text, integer, integer) to authenticated;

commit;
