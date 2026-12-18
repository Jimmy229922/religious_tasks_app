begin;

alter table public.user_dhikr_gardens
  add column if not exists challenge_tasbeeh_progress integer not null default 0,
  add column if not exists challenge_rivers_count integer not null default 0;

alter table public.user_dhikr_gardens
  drop constraint if exists user_dhikr_gardens_challenge_progress_check;

alter table public.user_dhikr_gardens
  add constraint user_dhikr_gardens_challenge_progress_check
  check (challenge_tasbeeh_progress >= 0 and challenge_tasbeeh_progress < 100);

alter table public.user_dhikr_gardens
  drop constraint if exists user_dhikr_gardens_challenge_rivers_check;

alter table public.user_dhikr_gardens
  add constraint user_dhikr_gardens_challenge_rivers_check
  check (challenge_rivers_count >= 0);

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
    'night_lanterns_count', p_row.night_lanterns_count,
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

create or replace function public.increment_challenge(amount integer)
returns bigint
language plpgsql
security definer
set search_path = ''
as $function$
declare
  current_user_id uuid := auth.uid();
  rate_window public.global_challenge_rate_limits%rowtype;
  inserted_uid uuid;
  is_new_participant boolean := false;
  updated_count bigint;
  v_today date := (now() at time zone 'UTC')::date;
  v_cur_week text := to_char(now() at time zone 'UTC', 'IYYY-"W"IW');
  v_garden public.user_dhikr_gardens;
  v_new_prog integer := 0;
  v_new_rivers integer := 0;
  v_rem_prog integer := 0;
begin
  if current_user_id is null then
    raise exception 'Authentication is required'
      using errcode = '42501';
  end if;

  if not exists (
    select 1
    from auth.users as users
    where users.id = current_user_id
      and users.email_confirmed_at is not null
      and exists (
        select 1
        from auth.identities as identities
        where identities.user_id = current_user_id
          and identities.provider = 'google'
      )
  ) then
    raise exception 'A verified Google identity is required'
      using errcode = '42501';
  end if;

  if amount is null or amount < 1 or amount > 100 then
    raise exception 'Increment must be between 1 and 100'
      using errcode = '22023';
  end if;

  insert into public.global_challenge_rate_limits (user_id)
  values (current_user_id)
  on conflict (user_id) do nothing
  returning user_id into inserted_uid;

  is_new_participant := inserted_uid is not null;

  select *
  into rate_window
  from public.global_challenge_rate_limits
  where user_id = current_user_id
  for update;

  if rate_window.window_started_at < now() - interval '1 minute' then
    update public.global_challenge_rate_limits
    set window_started_at = now(), window_amount = amount
    where user_id = current_user_id;
  elsif rate_window.window_amount + amount <= 300 then
    update public.global_challenge_rate_limits
    set window_amount = window_amount + amount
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
