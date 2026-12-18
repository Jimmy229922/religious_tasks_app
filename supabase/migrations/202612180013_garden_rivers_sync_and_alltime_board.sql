begin;

create or replace function public.admin_reconcile_garden_baselines(
  p_uid uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_row public.user_dhikr_gardens;
  v_athkar integer;
  v_next jsonb;
begin
  if p_uid is null then
    return jsonb_build_object('ok', false, 'reason', 'missing_uid');
  end if;

  perform pg_advisory_xact_lock(hashtext('grd_' || p_uid::text));

  select * into v_row
  from public.user_dhikr_gardens
  where user_id = p_uid
  for update;

  if not found then
    return jsonb_build_object('ok', false, 'reason', 'not_found');
  end if;

  v_athkar := greatest(
    0,
    v_row.morning_evening_completions - greatest(0, coalesce(v_row.challenge_rivers_count, 0))
  );

  v_next := public._reconcile_garden_realm_baselines(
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

  if v_next is distinct from coalesce(v_row.realm_baselines, '{}'::jsonb) then
    update public.user_dhikr_gardens
    set realm_baselines = v_next
    where user_id = p_uid;
  end if;

  return jsonb_build_object(
    'ok', true,
    'realm_baselines', v_next
  );
end;
$function$;

revoke all on function public.admin_reconcile_garden_baselines(uuid) from public, anon, authenticated;
grant execute on function public.admin_reconcile_garden_baselines(uuid) to service_role;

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
      case when p.board = 'overall' then (g.palms_count + g.trees_count + g.salawat_roses_count + g.treasures_count + g.palaces_count) end desc nulls last,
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
