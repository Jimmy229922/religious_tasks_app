begin;

create table if not exists public.garden_contests (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 3 and 120),
  description text not null default '' check (char_length(description) <= 500),
  metric_type text not null default 'total_score' check (metric_type in ('total_score', 'palms', 'trees', 'salawat', 'treasures', 'palaces', 'rivers')),
  min_score_to_win bigint not null default 20 check (min_score_to_win >= 1),
  registration_hours integer not null default 24 check (registration_hours between 1 and 720),
  duration_hours integer not null default 168 check (duration_hours between 1 and 2160),
  status text not null default 'registration' check (status in ('draft', 'registration', 'active', 'ended', 'rewarded', 'cancelled')),
  registration_opens_at timestamptz not null default now(),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  reward_1_title text not null check (char_length(trim(reward_1_title)) between 2 and 80),
  reward_1_badge_days integer not null default 30 check (reward_1_badge_days between 0 and 3650),
  reward_2_title text not null check (char_length(trim(reward_2_title)) between 2 and 80),
  reward_2_badge_days integer not null default 15 check (reward_2_badge_days between 0 and 3650),
  reward_3_title text not null check (char_length(trim(reward_3_title)) between 2 and 80),
  reward_3_badge_days integer not null default 7 check (reward_3_badge_days between 0 and 3650),
  rewarded_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_garden_contests_status_dates
  on public.garden_contests (status, starts_at desc, ends_at desc);

alter table public.garden_contests enable row level security;
alter table public.garden_contests force row level security;
revoke all on table public.garden_contests from public, anon, authenticated;
grant select on table public.garden_contests to anon, authenticated;

drop policy if exists garden_contests_public_read on public.garden_contests;
create policy garden_contests_public_read
  on public.garden_contests
  for select
  to anon, authenticated
  using (status <> 'draft');

create table if not exists public.garden_contest_participants (
  contest_id uuid not null references public.garden_contests(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  display_name text not null default 'ذاكر لله',
  email text,
  status text not null default 'approved' check (status in ('approved', 'disqualified')),
  joined_at timestamptz not null default now(),
  snapshot_captured boolean not null default false,
  snapshot_at timestamptz,
  start_value bigint not null default 0,
  current_value bigint not null default 0,
  net_score bigint not null default 0,
  primary key (contest_id, user_id)
);

create index if not exists idx_garden_contest_participants_rank
  on public.garden_contest_participants (contest_id, status, net_score desc, joined_at asc);

alter table public.garden_contest_participants enable row level security;
alter table public.garden_contest_participants force row level security;
revoke all on table public.garden_contest_participants from public, anon, authenticated;

create table if not exists public.user_legendary_awards (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  contest_id uuid references public.garden_contests(id) on delete set null,
  contest_title text not null default '',
  title_ar text not null unique,
  rank integer not null check (rank in (1, 2, 3)),
  frame_style text not null default 'gold' check (frame_style in ('gold', 'diamond', 'bronze')),
  badge_days_awarded integer not null default 0 check (badge_days_awarded >= 0),
  is_featured boolean not null default false,
  awarded_at timestamptz not null default now()
);

create index if not exists idx_user_legendary_awards_user
  on public.user_legendary_awards (user_id, is_featured desc, rank asc, awarded_at desc);

alter table public.user_legendary_awards enable row level security;
alter table public.user_legendary_awards force row level security;
revoke all on table public.user_legendary_awards from public, anon, authenticated;
grant select on table public.user_legendary_awards to anon, authenticated;

drop policy if exists user_legendary_awards_public_read on public.user_legendary_awards;
create policy user_legendary_awards_public_read
  on public.user_legendary_awards
  for select
  to anon, authenticated
  using (true);

create table if not exists public.garden_contest_winners (
  contest_id uuid not null references public.garden_contests(id) on delete cascade,
  rank integer not null check (rank in (1, 2, 3)),
  user_id uuid not null references auth.users(id) on delete cascade,
  display_name text not null,
  net_score bigint not null default 0,
  award_id uuid references public.user_legendary_awards(id) on delete set null,
  title_ar text not null,
  badge_days integer not null default 0,
  frame_style text not null default 'gold',
  rewarded_at timestamptz not null default now(),
  primary key (contest_id, rank),
  unique (contest_id, user_id)
);

alter table public.garden_contest_winners enable row level security;
alter table public.garden_contest_winners force row level security;
revoke all on table public.garden_contest_winners from public, anon, authenticated;
grant select on table public.garden_contest_winners to anon, authenticated;

drop policy if exists garden_contest_winners_public_read on public.garden_contest_winners;
create policy garden_contest_winners_public_read
  on public.garden_contest_winners
  for select
  to anon, authenticated
  using (true);

create or replace function public._garden_metric_value(
  p_user_id uuid,
  p_metric_type text
)
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (
      select case p_metric_type
        when 'palms' then g.palms_count
        when 'trees' then g.trees_count
        when 'salawat' then g.salawat_roses_count
        when 'treasures' then g.treasures_count
        when 'palaces' then g.palaces_count
        when 'rivers' then g.morning_evening_completions::bigint
        else g.total_score
      end
      from public.user_dhikr_gardens g
      where g.user_id = p_user_id
    ),
    0::bigint
  );
$$;

create or replace function public._sync_garden_contest_state(p_contest_id uuid)
returns public.garden_contests
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_c public.garden_contests;
begin
  select * into v_c
  from public.garden_contests
  where id = p_contest_id
  for update;

  if not found then
    return null;
  end if;

  if v_c.status = 'registration' and now() >= v_c.starts_at then
    update public.garden_contest_participants p
    set
      start_value = public._garden_metric_value(p.user_id, v_c.metric_type),
      current_value = public._garden_metric_value(p.user_id, v_c.metric_type),
      net_score = 0,
      snapshot_captured = true,
      snapshot_at = now()
    where p.contest_id = v_c.id
      and p.snapshot_captured = false;

    update public.garden_contests
    set status = case when now() >= ends_at then 'ended' else 'active' end,
        updated_at = now()
    where id = v_c.id
    returning * into v_c;
  elsif v_c.status = 'active' then
    update public.garden_contest_participants p
    set
      start_value = case when p.snapshot_captured then p.start_value else public._garden_metric_value(p.user_id, v_c.metric_type) end,
      snapshot_at = case when p.snapshot_captured then p.snapshot_at else now() end,
      snapshot_captured = true,
      current_value = public._garden_metric_value(p.user_id, v_c.metric_type),
      net_score = greatest(
        0::bigint,
        public._garden_metric_value(p.user_id, v_c.metric_type) -
          (case when p.snapshot_captured then p.start_value else public._garden_metric_value(p.user_id, v_c.metric_type) end)
      )
    where p.contest_id = v_c.id;

    if now() >= v_c.ends_at then
      update public.garden_contests
      set status = 'ended', updated_at = now()
      where id = v_c.id
      returning * into v_c;
    end if;
  end if;

  return v_c;
end;
$$;

create or replace function public.get_garden_contest_overview()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_contest_id uuid;
  v_c public.garden_contests;
  v_my jsonb := null;
  v_board jsonb := '[]'::jsonb;
  v_hof jsonb := '[]'::jsonb;
  v_total_participants integer := 0;
  v_my_rank integer := null;
begin
  select id into v_contest_id
  from public.garden_contests
  where status in ('active', 'registration', 'ended', 'rewarded')
  order by
    case status
      when 'active' then 1
      when 'registration' then 2
      when 'ended' then 3
      else 4
    end,
    starts_at desc
  limit 1;

  if v_contest_id is not null then
    v_c := public._sync_garden_contest_state(v_contest_id);

    select count(*)::integer into v_total_participants
    from public.garden_contest_participants p
    where p.contest_id = v_c.id
      and p.status = 'approved';

    with ranked as (
      select
        p.user_id,
        p.display_name,
        p.net_score,
        p.joined_at,
        row_number() over (order by p.net_score desc, p.joined_at asc)::integer as rnk,
        public._compute_effective_badge(
          vr.badge_override,
          vr.badge_expires_at,
          vr.gold_expires_at
        ) as badge_status
      from public.garden_contest_participants p
      left join public.user_verification_records vr on vr.user_id = p.user_id
      left join public.user_dhikr_gardens g on g.user_id = p.user_id
      where p.contest_id = v_c.id
        and p.status = 'approved'
        and coalesce(g.is_shadow_hidden_by_admin, false) = false
    )
    select coalesce(
      jsonb_agg(
        jsonb_build_object(
          'rank', r.rnk,
          'user_id', r.user_id,
          'display_name', r.display_name,
          'net_score', r.net_score,
          'badge_status', coalesce(r.badge_status, 'none'),
          'is_me', (v_uid is not null and r.user_id = v_uid),
          'meets_min', (r.net_score >= v_c.min_score_to_win),
          'featured_award', (
            select jsonb_build_object(
              'id', a.id,
              'title_ar', a.title_ar,
              'rank', a.rank,
              'frame_style', a.frame_style
            )
            from public.user_legendary_awards a
            where a.user_id = r.user_id
            order by a.is_featured desc, a.rank asc, a.awarded_at desc
            limit 1
          )
        )
        order by r.rnk asc
      ),
      '[]'::jsonb
    )
    into v_board
    from ranked r
    where r.rnk <= 25;

    if v_uid is not null then
      with ranked_me as (
        select
          p.user_id,
          p.status,
          p.net_score,
          p.joined_at,
          row_number() over (order by p.net_score desc, p.joined_at asc)::integer as rnk
        from public.garden_contest_participants p
        where p.contest_id = v_c.id
          and p.status = 'approved'
      )
      select rnk into v_my_rank from ranked_me where user_id = v_uid;

      select jsonb_build_object(
        'status', p.status,
        'net_score', p.net_score,
        'joined_at', p.joined_at,
        'rank', v_my_rank,
        'meets_min', (p.net_score >= v_c.min_score_to_win)
      )
      into v_my
      from public.garden_contest_participants p
      where p.contest_id = v_c.id and p.user_id = v_uid;
    end if;
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'contest_id', w.contest_id,
        'contest_title', coalesce(c.title, ''),
        'rank', w.rank,
        'user_id', w.user_id,
        'display_name', w.display_name,
        'net_score', w.net_score,
        'title_ar', w.title_ar,
        'badge_days', w.badge_days,
        'frame_style', w.frame_style,
        'rewarded_at', w.rewarded_at
      )
      order by w.rewarded_at desc, w.rank asc
    ),
    '[]'::jsonb
  )
  into v_hof
  from (
    select *
    from public.garden_contest_winners
    order by rewarded_at desc, rank asc
    limit 18
  ) w
  left join public.garden_contests c on c.id = w.contest_id;

  return jsonb_build_object(
    'ok', true,
    'contest', case
      when v_c.id is null then null
      else jsonb_build_object(
        'id', v_c.id,
        'title', v_c.title,
        'description', v_c.description,
        'metric_type', v_c.metric_type,
        'min_score_to_win', v_c.min_score_to_win,
        'registration_hours', v_c.registration_hours,
        'duration_hours', v_c.duration_hours,
        'status', v_c.status,
        'registration_opens_at', v_c.registration_opens_at,
        'starts_at', v_c.starts_at,
        'ends_at', v_c.ends_at,
        'reward_1_title', v_c.reward_1_title,
        'reward_1_badge_days', v_c.reward_1_badge_days,
        'reward_2_title', v_c.reward_2_title,
        'reward_2_badge_days', v_c.reward_2_badge_days,
        'reward_3_title', v_c.reward_3_title,
        'reward_3_badge_days', v_c.reward_3_badge_days,
        'participants_count', v_total_participants,
        'rewarded_at', v_c.rewarded_at
      )
    end,
    'my_entry', v_my,
    'leaderboard', v_board,
    'hall_of_fame', v_hof,
    'server_time', now()
  );
end;
$$;

revoke all on function public.get_garden_contest_overview() from public;
grant execute on function public.get_garden_contest_overview() to anon, authenticated;

create or replace function public.join_garden_contest(p_contest_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_email text;
  v_name text;
  v_c public.garden_contests;
  v_metric bigint;
  v_existing public.garden_contest_participants;
  v_is_banned boolean := false;
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED';
  end if;

  select u.email, coalesce(nullif(trim(g.display_name), ''), nullif(trim(cp.display_name), ''), nullif(trim(u.raw_user_meta_data->>'full_name'), ''), 'ذاكر لله')
  into v_email, v_name
  from auth.users u
  left join public.user_dhikr_gardens g on g.user_id = u.id
  left join public.community_profiles cp on cp.user_id = u.id
  where u.id = v_uid;

  if coalesce(trim(v_email), '') = '' then
    raise exception 'EMAIL_REQUIRED';
  end if;

  v_c := public._sync_garden_contest_state(p_contest_id);
  if v_c.id is null then
    raise exception 'CONTEST_NOT_FOUND';
  end if;

  if v_c.status not in ('registration', 'active') then
    raise exception 'CONTEST_CLOSED';
  end if;

  select coalesce(g.is_permanently_banned, false) or (g.spam_ban_until is not null and g.spam_ban_until > now())
  into v_is_banned
  from public.user_dhikr_gardens g
  where g.user_id = v_uid;

  if coalesce(v_is_banned, false) then
    raise exception 'USER_BANNED';
  end if;

  select * into v_existing
  from public.garden_contest_participants
  where contest_id = v_c.id and user_id = v_uid;

  if found then
    if v_existing.status = 'disqualified' then
      raise exception 'USER_DISQUALIFIED';
    end if;
    return jsonb_build_object(
      'ok', true,
      'already_joined', true,
      'status', v_existing.status,
      'net_score', v_existing.net_score
    );
  end if;

  v_metric := public._garden_metric_value(v_uid, v_c.metric_type);

  insert into public.garden_contest_participants (
    contest_id,
    user_id,
    display_name,
    email,
    status,
    snapshot_captured,
    snapshot_at,
    start_value,
    current_value,
    net_score
  ) values (
    v_c.id,
    v_uid,
    v_name,
    v_email,
    'approved',
    (v_c.status = 'active'),
    case when v_c.status = 'active' then now() else null end,
    v_metric,
    v_metric,
    0
  );

  return jsonb_build_object(
    'ok', true,
    'already_joined', false,
    'contest_id', v_c.id,
    'contest_title', v_c.title,
    'display_name', v_name,
    'status', 'approved',
    'starts_at', v_c.starts_at
  );
end;
$$;

revoke all on function public.join_garden_contest(uuid) from public, anon;
grant execute on function public.join_garden_contest(uuid) to authenticated;

create or replace function public.get_user_legendary_awards(p_user_ids uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    jsonb_object_agg(
      sub.user_id::text,
      jsonb_build_object(
        'id', sub.id,
        'title_ar', sub.title_ar,
        'rank', sub.rank,
        'frame_style', sub.frame_style,
        'contest_title', sub.contest_title
      )
    ),
    '{}'::jsonb
  )
  from (
    select distinct on (a.user_id)
      a.user_id,
      a.id,
      a.title_ar,
      a.rank,
      a.frame_style,
      a.contest_title
    from public.user_legendary_awards a
    where a.user_id = any(p_user_ids)
    order by a.user_id, a.is_featured desc, a.rank asc, a.awarded_at desc
  ) sub;
$$;

revoke all on function public.get_user_legendary_awards(uuid[]) from public;
grant execute on function public.get_user_legendary_awards(uuid[]) to anon, authenticated;

create or replace function public.get_garden_owner_awards(p_owner_user_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', a.id,
        'contest_id', a.contest_id,
        'contest_title', a.contest_title,
        'title_ar', a.title_ar,
        'rank', a.rank,
        'frame_style', a.frame_style,
        'badge_days_awarded', a.badge_days_awarded,
        'is_featured', a.is_featured,
        'awarded_at', a.awarded_at
      )
      order by a.is_featured desc, a.rank asc, a.awarded_at desc
    ),
    '[]'::jsonb
  )
  from public.user_legendary_awards a
  where a.user_id = p_owner_user_id;
$$;

revoke all on function public.get_garden_owner_awards(uuid) from public;
grant execute on function public.get_garden_owner_awards(uuid) to anon, authenticated;

create or replace function public.set_featured_legendary_award(p_award_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED';
  end if;

  if not exists (
    select 1 from public.user_legendary_awards
    where id = p_award_id and user_id = v_uid
  ) then
    raise exception 'AWARD_NOT_FOUND';
  end if;

  update public.user_legendary_awards
  set is_featured = (id = p_award_id)
  where user_id = v_uid;

  return jsonb_build_object('ok', true);
end;
$$;

revoke all on function public.set_featured_legendary_award(uuid) from public, anon;
grant execute on function public.set_featured_legendary_award(uuid) to authenticated;

create or replace function public._require_service_role()
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_claims_raw text := current_setting('request.jwt.claims', true);
  v_role text := coalesce(
    nullif(current_setting('request.jwt.claim.role', true), ''),
    case
      when v_claims_raw is not null and v_claims_raw <> ''
        then v_claims_raw::jsonb ->> 'role'
      else null
    end,
    auth.role(),
    ''
  );
begin
  if v_role <> 'service_role' then
    raise exception 'FORBIDDEN';
  end if;
end;
$$;

create or replace function public.admin_create_garden_contest(
  p_title text,
  p_description text,
  p_metric_type text,
  p_min_score bigint,
  p_registration_hours integer,
  p_duration_hours integer,
  p_reward_1_title text,
  p_reward_1_days integer,
  p_reward_2_title text,
  p_reward_2_days integer,
  p_reward_3_title text,
  p_reward_3_days integer
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.garden_contests;
  v_starts timestamptz;
  v_ends timestamptz;
begin
  perform public._require_service_role();

  if exists (
    select 1 from public.user_legendary_awards
    where lower(trim(title_ar)) in (
      lower(trim(p_reward_1_title)),
      lower(trim(p_reward_2_title)),
      lower(trim(p_reward_3_title))
    )
  ) then
    return jsonb_build_object('ok', false, 'error', 'TITLE_ALREADY_TAKEN');
  end if;

  if lower(trim(p_reward_1_title)) = lower(trim(p_reward_2_title))
     or lower(trim(p_reward_1_title)) = lower(trim(p_reward_3_title))
     or lower(trim(p_reward_2_title)) = lower(trim(p_reward_3_title)) then
    return jsonb_build_object('ok', false, 'error', 'DUPLICATE_TITLES');
  end if;

  v_starts := now() + make_interval(hours => greatest(1, p_registration_hours));
  v_ends := v_starts + make_interval(hours => greatest(1, p_duration_hours));

  insert into public.garden_contests (
    title,
    description,
    metric_type,
    min_score_to_win,
    registration_hours,
    duration_hours,
    status,
    registration_opens_at,
    starts_at,
    ends_at,
    reward_1_title,
    reward_1_badge_days,
    reward_2_title,
    reward_2_badge_days,
    reward_3_title,
    reward_3_badge_days
  ) values (
    trim(p_title),
    trim(coalesce(p_description, '')),
    p_metric_type,
    greatest(1, p_min_score),
    greatest(1, p_registration_hours),
    greatest(1, p_duration_hours),
    'registration',
    now(),
    v_starts,
    v_ends,
    trim(p_reward_1_title),
    greatest(0, p_reward_1_days),
    trim(p_reward_2_title),
    greatest(0, p_reward_2_days),
    trim(p_reward_3_title),
    greatest(0, p_reward_3_days)
  ) returning * into v_row;

  return jsonb_build_object('ok', true, 'contest', to_jsonb(v_row));
end;
$$;

revoke all on function public.admin_create_garden_contest(text, text, text, bigint, integer, integer, text, integer, text, integer, text, integer) from public, anon, authenticated;
grant execute on function public.admin_create_garden_contest(text, text, text, bigint, integer, integer, text, integer, text, integer, text, integer) to service_role;

create or replace function public.admin_get_garden_contest_detail(p_contest_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_c public.garden_contests;
  v_top jsonb;
  v_total integer;
  v_disq integer;
begin
  perform public._require_service_role();
  v_c := public._sync_garden_contest_state(p_contest_id);
  if v_c.id is null then
    return jsonb_build_object('ok', false, 'error', 'NOT_FOUND');
  end if;

  select count(*)::integer into v_total
  from public.garden_contest_participants
  where contest_id = v_c.id and status = 'approved';

  select count(*)::integer into v_disq
  from public.garden_contest_participants
  where contest_id = v_c.id and status = 'disqualified';

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'user_id', p.user_id,
        'display_name', p.display_name,
        'email', p.email,
        'status', p.status,
        'net_score', p.net_score,
        'joined_at', p.joined_at,
        'is_banned', (coalesce(g.is_permanently_banned, false) or (g.spam_ban_until is not null and g.spam_ban_until > now())),
        'is_shadow_hidden', coalesce(g.is_shadow_hidden_by_admin, false)
      )
      order by
        case p.status when 'approved' then 0 else 1 end,
        p.net_score desc,
        p.joined_at asc
    ),
    '[]'::jsonb
  )
  into v_top
  from (
    select * from public.garden_contest_participants
    where contest_id = v_c.id
    order by
      case status when 'approved' then 0 else 1 end,
      net_score desc,
      joined_at asc
    limit 20
  ) p
  left join public.user_dhikr_gardens g on g.user_id = p.user_id;

  return jsonb_build_object(
    'ok', true,
    'contest', to_jsonb(v_c),
    'approved_count', v_total,
    'disqualified_count', v_disq,
    'participants', v_top
  );
end;
$$;

revoke all on function public.admin_get_garden_contest_detail(uuid) from public, anon, authenticated;
grant execute on function public.admin_get_garden_contest_detail(uuid) to service_role;

create or replace function public.admin_update_garden_contest_status(
  p_contest_id uuid,
  p_action text,
  p_extra_hours integer default 0
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_c public.garden_contests;
begin
  perform public._require_service_role();
  select * into v_c from public.garden_contests where id = p_contest_id for update;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'NOT_FOUND');
  end if;

  if p_action = 'start_now' and v_c.status = 'registration' then
    update public.garden_contest_participants p
    set
      start_value = public._garden_metric_value(p.user_id, v_c.metric_type),
      current_value = public._garden_metric_value(p.user_id, v_c.metric_type),
      net_score = 0,
      snapshot_captured = true,
      snapshot_at = now()
    where p.contest_id = v_c.id;

    update public.garden_contests
    set status = 'active',
        starts_at = now(),
        ends_at = now() + make_interval(hours => greatest(1, v_c.duration_hours)),
        updated_at = now()
    where id = v_c.id
    returning * into v_c;
  elsif p_action = 'end_now' and v_c.status in ('registration', 'active') then
    perform public._sync_garden_contest_state(v_c.id);
    update public.garden_contests
    set status = 'ended', ends_at = now(), updated_at = now()
    where id = v_c.id
    returning * into v_c;
  elsif p_action = 'cancel' and v_c.status not in ('rewarded', 'cancelled') then
    update public.garden_contests
    set status = 'cancelled', updated_at = now()
    where id = v_c.id
    returning * into v_c;
  elsif p_action = 'extend_end' and v_c.status in ('registration', 'active', 'ended') then
    update public.garden_contests
    set ends_at = greatest(ends_at, now()) + make_interval(hours => greatest(1, p_extra_hours)),
        status = case when status = 'ended' then 'active' else status end,
        updated_at = now()
    where id = v_c.id
    returning * into v_c;
  else
    return jsonb_build_object('ok', false, 'error', 'INVALID_ACTION');
  end if;

  return jsonb_build_object('ok', true, 'contest', to_jsonb(v_c));
end;
$$;

revoke all on function public.admin_update_garden_contest_status(uuid, text, integer) from public, anon, authenticated;
grant execute on function public.admin_update_garden_contest_status(uuid, text, integer) to service_role;

create or replace function public.admin_set_contest_participant_status(
  p_contest_id uuid,
  p_user_id uuid,
  p_status text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public._require_service_role();
  if p_status not in ('approved', 'disqualified') then
    return jsonb_build_object('ok', false, 'error', 'INVALID_STATUS');
  end if;

  update public.garden_contest_participants
  set status = p_status
  where contest_id = p_contest_id and user_id = p_user_id;

  return jsonb_build_object('ok', found);
end;
$$;

revoke all on function public.admin_set_contest_participant_status(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.admin_set_contest_participant_status(uuid, uuid, text) to service_role;

create or replace function public.admin_finalize_garden_contest(p_contest_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_c public.garden_contests;
  v_rec record;
  v_rank integer := 0;
  v_title text;
  v_days integer;
  v_frame text;
  v_award_id uuid;
  v_new_expiry timestamptz;
  v_winners jsonb := '[]'::jsonb;
  v_has_featured boolean;
begin
  perform public._require_service_role();
  v_c := public._sync_garden_contest_state(p_contest_id);
  if v_c.id is null then
    return jsonb_build_object('ok', false, 'error', 'NOT_FOUND');
  end if;

  if v_c.status = 'rewarded' then
    return jsonb_build_object('ok', false, 'error', 'ALREADY_REWARDED');
  end if;

  if v_c.status = 'cancelled' then
    return jsonb_build_object('ok', false, 'error', 'CANCELLED');
  end if;

  for v_rec in
    select
      p.user_id,
      p.display_name,
      p.net_score
    from public.garden_contest_participants p
    left join public.user_dhikr_gardens g on g.user_id = p.user_id
    where p.contest_id = v_c.id
      and p.status = 'approved'
      and p.net_score >= v_c.min_score_to_win
      and coalesce(g.is_permanently_banned, false) = false
      and (g.spam_ban_until is null or g.spam_ban_until <= now())
      and coalesce(g.is_shadow_hidden_by_admin, false) = false
    order by p.net_score desc, p.joined_at asc
    limit 3
  loop
    v_rank := v_rank + 1;
    v_title := case v_rank
      when 1 then v_c.reward_1_title
      when 2 then v_c.reward_2_title
      else v_c.reward_3_title
    end;
    v_days := case v_rank
      when 1 then v_c.reward_1_badge_days
      when 2 then v_c.reward_2_badge_days
      else v_c.reward_3_badge_days
    end;
    v_frame := case v_rank
      when 1 then 'gold'
      when 2 then 'diamond'
      else 'bronze'
    end;

    select exists (
      select 1 from public.user_legendary_awards
      where user_id = v_rec.user_id and is_featured = true
    ) into v_has_featured;

    insert into public.user_legendary_awards (
      user_id,
      contest_id,
      contest_title,
      title_ar,
      rank,
      frame_style,
      badge_days_awarded,
      is_featured
    ) values (
      v_rec.user_id,
      v_c.id,
      v_c.title,
      v_title,
      v_rank,
      v_frame,
      v_days,
      not v_has_featured
    ) returning id into v_award_id;

    if v_days > 0 then
      select greatest(coalesce(badge_expires_at, now()), now()) + make_interval(days => v_days)
      into v_new_expiry
      from public.user_verification_records
      where user_id = v_rec.user_id;

      if v_new_expiry is null then
        v_new_expiry := now() + make_interval(days => v_days);
      end if;

      update public.user_verification_records
      set
        badge_expires_at = v_new_expiry,
        badge_override = case when badge_override = 'gold' then 'gold' else 'auto' end,
        updated_at = now()
      where user_id = v_rec.user_id;

      if not found then
        insert into public.user_verification_records (
          user_id,
          display_name,
          referral_code,
          badge_override,
          badge_expires_at
        ) values (
          v_rec.user_id,
          v_rec.display_name,
          upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)),
          'auto',
          v_new_expiry
        )
        on conflict (user_id) do update
        set
          badge_expires_at = greatest(coalesce(public.user_verification_records.badge_expires_at, now()), now()) + make_interval(days => v_days),
          badge_override = case when public.user_verification_records.badge_override = 'gold' then 'gold' else 'auto' end,
          updated_at = now();
      end if;

      update public.community_profiles
      set
        badge_expires_at = v_new_expiry,
        badge_override = case when badge_override = 'gold' then 'gold' else 'auto' end,
        updated_at = now()
      where user_id = v_rec.user_id;
    end if;

    insert into public.garden_contest_winners (
      contest_id,
      rank,
      user_id,
      display_name,
      net_score,
      award_id,
      title_ar,
      badge_days,
      frame_style
    ) values (
      v_c.id,
      v_rank,
      v_rec.user_id,
      v_rec.display_name,
      v_rec.net_score,
      v_award_id,
      v_title,
      v_days,
      v_frame
    );

    v_winners := v_winners || jsonb_build_array(
      jsonb_build_object(
        'rank', v_rank,
        'user_id', v_rec.user_id,
        'display_name', v_rec.display_name,
        'net_score', v_rec.net_score,
        'title_ar', v_title,
        'badge_days', v_days,
        'frame_style', v_frame
      )
    );
  end loop;

  update public.garden_contests
  set status = 'rewarded',
      rewarded_at = now(),
      updated_at = now()
  where id = v_c.id;

  return jsonb_build_object(
    'ok', true,
    'contest_title', v_c.title,
    'winners_count', v_rank,
    'winners', v_winners
  );
end;
$$;

revoke all on function public.admin_finalize_garden_contest(uuid) from public, anon, authenticated;
grant execute on function public.admin_finalize_garden_contest(uuid) to service_role;

commit;
