begin;

create table if not exists public.garden_settings (
  id integer primary key default 1 check (id = 1),
  seasonal_theme text not null default 'auto' check (seasonal_theme in ('auto', 'normal', 'ramadan', 'dhul_hijjah', 'friday')),
  short_cooldown_ms integer not null default 1200 check (short_cooldown_ms between 600 and 5000),
  long_cooldown_ms integer not null default 2000 check (long_cooldown_ms between 800 and 8000),
  updated_at timestamptz not null default now()
);

insert into public.garden_settings (id, seasonal_theme, short_cooldown_ms, long_cooldown_ms)
values (1, 'auto', 1200, 2000)
on conflict (id) do nothing;

alter table public.garden_settings enable row level security;
alter table public.garden_settings force row level security;
revoke all on table public.garden_settings from public, anon, authenticated;
grant select on table public.garden_settings to anon, authenticated;

drop policy if exists garden_settings_public_read on public.garden_settings;
create policy garden_settings_public_read
  on public.garden_settings
  for select
  to anon, authenticated
  using (true);

create table if not exists public.user_dhikr_gardens (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'ذاكر لله',
  intention_banner text not null default '' check (char_length(intention_banner) <= 120),
  is_public boolean not null default true,
  is_hidden_by_admin boolean not null default false,
  palms_count bigint not null default 0 check (palms_count >= 0),
  trees_count bigint not null default 0 check (trees_count >= 0),
  salawat_roses_count bigint not null default 0 check (salawat_roses_count >= 0),
  treasures_count bigint not null default 0 check (treasures_count >= 0),
  palaces_count bigint not null default 0 check (palaces_count >= 0),
  ikhlas_remainder integer not null default 0 check (ikhlas_remainder between 0 and 9),
  rawatib_palaces_count bigint not null default 0 check (rawatib_palaces_count >= 0),
  last_rawatib_date date,
  morning_evening_completions integer not null default 0 check (morning_evening_completions >= 0),
  last_morning_date date,
  last_evening_date date,
  kahf_light_expires_at timestamptz,
  night_lanterns_count integer not null default 0 check (night_lanterns_count >= 0),
  last_night_date date,
  total_score bigint not null default 0 check (total_score >= 0),
  weekly_points bigint not null default 0 check (weekly_points >= 0),
  week_key text not null default to_char(now() at time zone 'UTC', 'IYYY-"W"IW'),
  blessings_count integer not null default 0 check (blessings_count >= 0),
  last_watered_date date,
  last_planted_at timestamptz,
  last_synced_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.user_dhikr_gardens add column if not exists last_planted_at timestamptz;

create index if not exists idx_user_dhikr_gardens_weekly
  on public.user_dhikr_gardens (weekly_points desc, total_score desc)
  where is_public = true and is_hidden_by_admin = false;

create index if not exists idx_user_dhikr_gardens_overall
  on public.user_dhikr_gardens (total_score desc)
  where is_public = true and is_hidden_by_admin = false;

create index if not exists idx_user_dhikr_gardens_palaces
  on public.user_dhikr_gardens (palaces_count desc, total_score desc)
  where is_public = true and is_hidden_by_admin = false;

create index if not exists idx_user_dhikr_gardens_recent
  on public.user_dhikr_gardens (updated_at desc)
  where is_public = true and is_hidden_by_admin = false;

alter table public.user_dhikr_gardens enable row level security;
alter table public.user_dhikr_gardens force row level security;
revoke all on table public.user_dhikr_gardens from public, anon, authenticated;

create table if not exists public.garden_blessings (
  id uuid primary key default gen_random_uuid(),
  garden_owner_id uuid not null references public.user_dhikr_gardens(user_id) on delete cascade,
  sender_user_id uuid not null references auth.users(id) on delete cascade,
  sender_name text not null default 'أخ في الله',
  dua_key text not null check (dua_key in ('baraka', 'mizan', 'nur', 'firdaws')),
  blessed_date date not null default (now() at time zone 'UTC')::date,
  created_at timestamptz not null default now(),
  unique (garden_owner_id, sender_user_id, blessed_date)
);

create index if not exists idx_garden_blessings_owner
  on public.garden_blessings (garden_owner_id, created_at desc);

alter table public.garden_blessings enable row level security;
alter table public.garden_blessings force row level security;
revoke all on table public.garden_blessings from public, anon, authenticated;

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

  select display_name into v_name
  from public.community_profiles
  where user_id = v_uid;

  v_name := coalesce(nullif(btrim(v_name), ''), 'ذاكر لله');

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
  elsif v_row.week_key is distinct from v_cur_week or (v_name <> 'ذاكر لله' and v_row.display_name = 'ذاكر لله') then
    update public.user_dhikr_gardens
    set
      display_name = case when v_name <> 'ذاكر لله' and display_name = 'ذاكر لله' then v_name else display_name end,
      weekly_points = case when week_key is distinct from v_cur_week then 0 else weekly_points end,
      week_key = v_cur_week,
      updated_at = now()
    where user_id = v_uid
    returning * into v_row;
  end if;

  select public._compute_effective_badge(badge_override, badge_expires_at)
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
  v_name text := regexp_replace(btrim(coalesce(p_display_name, '')), '\s+', ' ', 'g');
begin
  perform pg_advisory_xact_lock(hashtext('grd_' || v_uid::text));
  perform public.get_my_dhikr_garden();

  if char_length(v_name) between 2 and 35 then
    update public.user_dhikr_gardens
    set
      is_public = coalesce(p_is_public, true),
      intention_banner = v_intention,
      display_name = v_name,
      updated_at = now()
    where user_id = v_uid;

    insert into public.community_profiles (user_id, display_name)
    values (v_uid, v_name)
    on conflict (user_id)
    do update set
      display_name = excluded.display_name,
      updated_at = now();
  else
    update public.user_dhikr_gardens
    set
      is_public = coalesce(p_is_public, true),
      intention_banner = v_intention,
      updated_at = now()
    where user_id = v_uid;
  end if;

  return public.get_my_dhikr_garden();
end;
$function$;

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
      'badge_status', coalesce(public._compute_effective_badge(uvr.badge_override, uvr.badge_expires_at), 'none'),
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

  if (not v_row.is_public or v_row.is_hidden_by_admin) and (v_viewer is distinct from p_owner_id) then
    raise exception 'GARDEN_PRIVATE' using errcode = '42501';
  end if;

  select public._compute_effective_badge(badge_override, badge_expires_at)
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

revoke all on function public.get_my_dhikr_garden() from public, anon;
grant execute on function public.get_my_dhikr_garden() to authenticated;

revoke all on function public.sync_my_dhikr_garden(integer, integer, integer, integer, integer, boolean, boolean, boolean, boolean, boolean) from public, anon;
grant execute on function public.sync_my_dhikr_garden(integer, integer, integer, integer, integer, boolean, boolean, boolean, boolean, boolean) to authenticated;

revoke all on function public.update_my_garden_preferences(boolean, text, text) from public, anon;
grant execute on function public.update_my_garden_preferences(boolean, text, text) to authenticated;

revoke all on function public.fetch_public_dhikr_gardens(text, text, integer, integer) from public;
grant execute on function public.fetch_public_dhikr_gardens(text, text, integer, integer) to anon, authenticated;

revoke all on function public.visit_user_dhikr_garden(uuid) from public;
grant execute on function public.visit_user_dhikr_garden(uuid) to anon, authenticated;

revoke all on function public.bless_user_dhikr_garden(uuid, text) from public, anon;
grant execute on function public.bless_user_dhikr_garden(uuid, text) to authenticated;

commit;
