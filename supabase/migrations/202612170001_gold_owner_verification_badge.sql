begin;

alter table public.community_profiles
  add column if not exists badge_override text not null default 'auto',
  add column if not exists badge_expires_at timestamptz,
  add column if not exists gold_expires_at timestamptz;

alter table public.user_verification_records
  add column if not exists gold_expires_at timestamptz;

do $$
declare
  v_con text;
begin
  for v_con in
    select c.conname
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    where n.nspname = 'public'
      and t.relname = 'community_profiles'
      and c.contype = 'c'
      and pg_get_constraintdef(c.oid) ilike '%badge_override%'
  loop
    execute format('alter table public.community_profiles drop constraint if exists %I', v_con);
  end loop;

  for v_con in
    select c.conname
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    where n.nspname = 'public'
      and t.relname = 'user_verification_records'
      and c.contype = 'c'
      and pg_get_constraintdef(c.oid) ilike '%badge_override%'
  loop
    execute format('alter table public.user_verification_records drop constraint if exists %I', v_con);
  end loop;
end $$;

alter table public.community_profiles
  add constraint community_profiles_badge_override_check
  check (badge_override in ('auto', 'blue', 'gray', 'gold', 'none'));

alter table public.user_verification_records
  add constraint user_verification_records_badge_override_check
  check (badge_override in ('auto', 'blue', 'gray', 'gold', 'none'));

create or replace function public._sync_verification_to_community()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if pg_trigger_depth() > 1 then
    return new;
  end if;

  update public.community_profiles
  set
    badge_override = new.badge_override,
    badge_expires_at = new.badge_expires_at,
    gold_expires_at = new.gold_expires_at,
    updated_at = now()
  where user_id = new.user_id
    and (
      badge_override is distinct from new.badge_override
      or badge_expires_at is distinct from new.badge_expires_at
      or gold_expires_at is distinct from new.gold_expires_at
    );

  return new;
end;
$function$;

drop trigger if exists trg_sync_verification_to_community on public.user_verification_records;
create trigger trg_sync_verification_to_community
  after insert or update of badge_override, badge_expires_at, gold_expires_at
  on public.user_verification_records
  for each row
  execute function public._sync_verification_to_community();

create or replace function public._sync_community_to_verification()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_email text;
begin
  if pg_trigger_depth() > 1 then
    return new;
  end if;

  if exists (
    select 1 from public.user_verification_records where user_id = new.user_id
  ) then
    update public.user_verification_records
    set
      display_name = new.display_name,
      badge_override = new.badge_override,
      badge_expires_at = new.badge_expires_at,
      gold_expires_at = new.gold_expires_at,
      updated_at = now()
    where user_id = new.user_id
      and (
        display_name is distinct from new.display_name
        or badge_override is distinct from new.badge_override
        or badge_expires_at is distinct from new.badge_expires_at
        or gold_expires_at is distinct from new.gold_expires_at
      );
  else
    select lower(email) into v_email from auth.users where id = new.user_id;
    insert into public.user_verification_records (
      user_id,
      email,
      display_name,
      referral_code,
      badge_override,
      badge_expires_at,
      gold_expires_at
    )
    values (
      new.user_id,
      v_email,
      new.display_name,
      public._generate_unique_referral_code(),
      coalesce(new.badge_override, 'auto'),
      new.badge_expires_at,
      new.gold_expires_at
    )
    on conflict (user_id) do nothing;
  end if;

  return new;
end;
$function$;

drop trigger if exists trg_sync_community_to_verification on public.community_profiles;
create trigger trg_sync_community_to_verification
  after insert or update of display_name, badge_override, badge_expires_at, gold_expires_at
  on public.community_profiles
  for each row
  execute function public._sync_community_to_verification();

create or replace function public._compute_effective_badge(
  p_override text,
  p_expires_at timestamptz,
  p_gold_expires_at timestamptz
)
returns text
language sql
stable
set search_path = ''
as $function$
  select case coalesce(p_override, 'auto')
    when 'gold' then
      case
        when p_gold_expires_at is null or p_gold_expires_at > now() then 'gold'
        when p_expires_at is null then 'none'
        when p_expires_at > now() then 'blue'
        else 'gray'
      end
    when 'blue' then 'blue'
    when 'gray' then 'gray'
    when 'none' then 'none'
    else
      case
        when p_expires_at is null then 'none'
        when p_expires_at > now() then 'blue'
        else 'gray'
      end
  end;
$function$;

create or replace function public.ensure_my_verification_profile()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_email text;
  v_name text;
  v_rec public.user_verification_records;
  v_per_badge integer := 5;
  v_days integer := 30;
  v_store_url text := 'https://play.google.com/store/apps/details?id=com.jimmy.religiousapp';
  v_badge_status text;
  v_days_remaining integer := 0;
  v_into_cycle integer := 0;
  v_needed integer := 5;
  v_likes_count integer := 0;
begin
  perform pg_advisory_xact_lock(hashtext('vrf_' || v_uid::text));

  select lower(email) into v_email from auth.users where id = v_uid;
  select display_name into v_name from public.community_profiles where user_id = v_uid;

  select * into v_rec from public.user_verification_records where user_id = v_uid;

  if not found then
    insert into public.user_verification_records (
      user_id,
      email,
      display_name,
      referral_code
    )
    values (
      v_uid,
      v_email,
      v_name,
      public._generate_unique_referral_code()
    )
    returning * into v_rec;
  else
    if v_rec.email is distinct from v_email or
       (v_name is not null and v_rec.display_name is distinct from v_name) then
      update public.user_verification_records
      set
        email = coalesce(v_email, email),
        display_name = coalesce(v_name, display_name),
        updated_at = now()
      where user_id = v_uid
      returning * into v_rec;
    end if;
  end if;

  select count(*)::integer
  into v_likes_count
  from public.community_engagement_likes_ledger
  where user_id = v_uid;

  if v_likes_count >= 10 and not v_rec.like_reward_granted then
    update public.user_verification_records
    set
      like_reward_granted = true,
      like_reward_granted_at = now(),
      badge_expires_at = greatest(coalesce(badge_expires_at, now()), now()) + interval '7 days',
      badge_override = case
        when badge_override = 'gray' then 'auto'
        else badge_override
      end,
      updated_at = now()
    where user_id = v_uid
    returning * into v_rec;
  end if;

  select referrals_per_badge, badge_duration_days, play_store_url
  into v_per_badge, v_days, v_store_url
  from public.referral_settings
  where id = 1;

  v_per_badge := coalesce(v_per_badge, 5);
  v_days := coalesce(v_days, 30);
  v_badge_status := public._compute_effective_badge(
    v_rec.badge_override,
    v_rec.badge_expires_at,
    v_rec.gold_expires_at
  );

  if v_badge_status = 'gold' and v_rec.gold_expires_at is not null and v_rec.gold_expires_at > now() then
    v_days_remaining := greatest(1, ceil(extract(epoch from (v_rec.gold_expires_at - now())) / 86400.0)::integer);
  elsif v_badge_status = 'blue' and v_rec.badge_expires_at is not null and v_rec.badge_expires_at > now() then
    v_days_remaining := greatest(1, ceil(extract(epoch from (v_rec.badge_expires_at - now())) / 86400.0)::integer);
  end if;

  v_into_cycle := mod(v_rec.referrals_count, v_per_badge);
  if (v_badge_status = 'blue' or v_badge_status = 'gold') and v_into_cycle = 0 and v_rec.referrals_count > 0 then
    v_needed := v_per_badge;
  else
    v_needed := v_per_badge - v_into_cycle;
  end if;

  return jsonb_build_object(
    'user_id', v_rec.user_id,
    'email', v_rec.email,
    'display_name', v_rec.display_name,
    'referral_code', v_rec.referral_code,
    'referrals_count', v_rec.referrals_count,
    'referred_by_code', v_rec.referred_by_code,
    'has_redeemed_referral', (v_rec.referred_by_user_id is not null),
    'badge_override', v_rec.badge_override,
    'badge_expires_at', v_rec.badge_expires_at,
    'gold_expires_at', v_rec.gold_expires_at,
    'badge_status', v_badge_status,
    'days_remaining', v_days_remaining,
    'referrals_per_badge', v_per_badge,
    'badge_duration_days', v_days,
    'referrals_into_cycle', v_into_cycle,
    'referrals_needed', v_needed,
    'likes_challenge_count', v_likes_count,
    'likes_challenge_target', 10,
    'likes_challenge_claimed', v_rec.like_reward_granted,
    'likes_challenge_remaining', greatest(0, 10 - v_likes_count),
    'play_store_url', coalesce(v_store_url, 'https://play.google.com/store/apps/details?id=com.jimmy.religiousapp')
  );
end;
$function$;

create or replace function public.get_community_author_badges(p_user_ids uuid[])
returns table (
  user_id uuid,
  badge_status text
)
language sql
stable
security definer
set search_path = ''
as $function$
  select
    uvr.user_id,
    public._compute_effective_badge(
      uvr.badge_override,
      uvr.badge_expires_at,
      uvr.gold_expires_at
    ) as badge_status
  from public.user_verification_records uvr
  where p_user_ids is not null
    and uvr.user_id = any(p_user_ids);
$function$;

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

drop function if exists public._compute_effective_badge(text, timestamptz);

create or replace function public._compute_effective_badge(
  p_override text,
  p_expires_at timestamptz,
  p_gold_expires_at timestamptz default null
)
returns text
language sql
stable
set search_path = ''
as $function$
  select case coalesce(p_override, 'auto')
    when 'gold' then
      case
        when p_gold_expires_at is null or p_gold_expires_at > now() then 'gold'
        when p_expires_at is null then 'none'
        when p_expires_at > now() then 'blue'
        else 'gray'
      end
    when 'blue' then 'blue'
    when 'gray' then 'gray'
    when 'none' then 'none'
    else
      case
        when p_expires_at is null then 'none'
        when p_expires_at > now() then 'blue'
        else 'gray'
      end
  end;
$function$;

revoke all on function public._compute_effective_badge(text, timestamptz, timestamptz) from public;
grant execute on function public._compute_effective_badge(text, timestamptz, timestamptz) to anon, authenticated;

revoke all on function public.ensure_my_verification_profile() from public, anon;
grant execute on function public.ensure_my_verification_profile() to authenticated;

revoke all on function public.get_community_author_badges(uuid[]) from public;
grant execute on function public.get_community_author_badges(uuid[]) to anon, authenticated;

revoke all on function public.get_my_dhikr_garden() from public, anon;
grant execute on function public.get_my_dhikr_garden() to authenticated;

revoke all on function public.fetch_public_dhikr_gardens(text, text, integer, integer) from public;
grant execute on function public.fetch_public_dhikr_gardens(text, text, integer, integer) to anon, authenticated;

revoke all on function public.visit_user_dhikr_garden(uuid) from public;
grant execute on function public.visit_user_dhikr_garden(uuid) to anon, authenticated;

commit;
