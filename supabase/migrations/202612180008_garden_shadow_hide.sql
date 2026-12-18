begin;

alter table public.user_dhikr_gardens
  add column if not exists is_shadow_hidden_by_admin boolean not null default false;

create index if not exists idx_user_dhikr_gardens_shadow_hidden
  on public.user_dhikr_gardens (updated_at desc)
  where is_shadow_hidden_by_admin = true;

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
      'kahf_light_expires_at', g.kahf_light_expires_at,
      'night_lanterns_count', g.night_lanterns_count,
      'total_score', g.total_score,
      'weekly_points', case when g.week_key = p.cur_week then g.weekly_points else 0 end,
      'blessings_count', g.blessings_count,
      'last_watered_date', g.last_watered_date,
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

create or replace function public.visit_user_dhikr_garden(p_owner_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_viewer uuid := auth.uid();
  v_today date := (now() at time zone 'UTC')::date;
  v_row public.user_dhikr_gardens;
  v_badge text := 'none';
  v_season text := 'auto';
  v_short_ms integer := 1200;
  v_long_ms integer := 2000;
  v_blessings jsonb := '[]'::jsonb;
  v_already_blessed boolean := false;
begin
  select * into v_row
  from public.user_dhikr_gardens
  where user_id = p_owner_id;

  if not found then
    raise exception 'GARDEN_NOT_FOUND' using errcode = '22023';
  end if;

  if (not v_row.is_public or v_row.is_hidden_by_admin or coalesce(v_row.is_shadow_hidden_by_admin, false))
     and (v_viewer is distinct from p_owner_id) then
    raise exception 'GARDEN_PRIVATE' using errcode = '42501';
  end if;

  select public._compute_effective_badge(badge_override, badge_expires_at, gold_expires_at)
  into v_badge
  from public.user_verification_records
  where user_id = p_owner_id;

  select seasonal_theme, short_cooldown_ms, long_cooldown_ms
  into v_season, v_short_ms, v_long_ms
  from public.garden_settings
  where id = 1;

  if v_viewer is not null then
    select exists (
      select 1
      from public.garden_blessings
      where garden_owner_id = p_owner_id
        and sender_user_id = v_viewer
        and blessed_date = v_today
    ) into v_already_blessed;
  end if;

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
    where garden_owner_id = p_owner_id
    order by created_at desc
    limit 8
  ) sub;

  return public._serialize_dhikr_garden(
    v_row,
    coalesce(v_badge, 'none'),
    coalesce(v_season, 'auto'),
    coalesce(v_short_ms, 1200),
    coalesce(v_long_ms, 2000),
    v_blessings,
    v_already_blessed
  );
end;
$function$;

create or replace function public.bless_user_dhikr_garden(
  p_owner_id uuid,
  p_dua_key text default 'baraka'
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_today date := (now() at time zone 'UTC')::date;
  v_dua text := coalesce(nullif(btrim(p_dua_key), ''), 'baraka');
  v_sender_name text;
  v_owner public.user_dhikr_gardens;
  v_new_count integer;
begin
  if v_uid = p_owner_id then
    raise exception 'SELF_BLESS_NOT_ALLOWED' using errcode = '22023';
  end if;

  if v_dua not in ('baraka', 'mizan', 'nur', 'firdaws') then
    v_dua := 'baraka';
  end if;

  select * into v_owner
  from public.user_dhikr_gardens
  where user_id = p_owner_id
    and is_public = true
    and is_hidden_by_admin = false
    and coalesce(is_shadow_hidden_by_admin, false) = false
  for update;

  if not found then
    raise exception 'GARDEN_NOT_FOUND' using errcode = '22023';
  end if;

  select coalesce(
    nullif(btrim(cp.display_name), ''),
    nullif(btrim(gd.display_name), ''),
    'أخ في الله'
  )
  into v_sender_name
  from (select v_uid as uid) s
  left join public.community_profiles cp on cp.user_id = s.uid
  left join public.user_dhikr_gardens gd on gd.user_id = s.uid;

  insert into public.garden_blessings (
    garden_owner_id,
    sender_user_id,
    sender_name,
    dua_key,
    blessed_date
  )
  values (
    p_owner_id,
    v_uid,
    coalesce(v_sender_name, 'أخ في الله'),
    v_dua,
    v_today
  )
  on conflict (garden_owner_id, sender_user_id, blessed_date) do nothing;

  if not found then
    raise exception 'ALREADY_BLESSED_TODAY' using errcode = '22023';
  end if;

  update public.user_dhikr_gardens
  set
    blessings_count = blessings_count + 1,
    updated_at = now()
  where user_id = p_owner_id
  returning blessings_count into v_new_count;

  if v_new_count in (1, 5, 10, 25, 50, 100) then
    insert into public.app_notifications (
      title,
      body,
      kind,
      target_user_id,
      action_type,
      action_target,
      action_label,
      edit_note,
      response_status,
      is_active,
      expires_at
    )
    values (
      'وصلت سُقيا دعاء لبستانك 💧🤲',
      format('دعا لك أخوك (%s) في بستان الذكر وبلغت مباركات بستانك %s دعوة طيبة 🤍', coalesce(v_sender_name, 'أخ في الله'), v_new_count),
      'interactive',
      p_owner_id,
      'open_route',
      'dhikr_garden',
      'زيارة بستاني',
      'garden_bless:' || p_owner_id::text || ':' || v_new_count::text,
      'none',
      true,
      now() + interval '15 days'
    );
  end if;

  return public.visit_user_dhikr_garden(p_owner_id);
end;
$function$;

revoke all on function public.fetch_public_dhikr_gardens(text, text, integer, integer) from public;
grant execute on function public.fetch_public_dhikr_gardens(text, text, integer, integer) to anon, authenticated;

revoke all on function public.visit_user_dhikr_garden(uuid) from public;
grant execute on function public.visit_user_dhikr_garden(uuid) to anon, authenticated;

revoke all on function public.bless_user_dhikr_garden(uuid, text) from public, anon;
grant execute on function public.bless_user_dhikr_garden(uuid, text) to authenticated;

commit;
