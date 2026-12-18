begin;

alter table public.global_challenges
  add column if not exists spam_max_rapid_taps integer not null default 6,
  add column if not exists spam_ban_minutes integer not null default 5,
  add column if not exists short_cooldown_ms integer not null default 1200,
  add column if not exists long_cooldown_ms integer not null default 2000;

do $$
begin
  alter table public.global_challenges
    add constraint chk_global_challenges_spam_max_rapid_taps
    check (spam_max_rapid_taps between 3 and 25);
exception
  when duplicate_object then null;
end $$;

do $$
begin
  alter table public.global_challenges
    add constraint chk_global_challenges_spam_ban_minutes
    check (spam_ban_minutes between 1 and 60);
exception
  when duplicate_object then null;
end $$;

do $$
begin
  alter table public.global_challenges
    add constraint chk_global_challenges_short_cooldown_ms
    check (short_cooldown_ms between 500 and 5000);
exception
  when duplicate_object then null;
end $$;

do $$
begin
  alter table public.global_challenges
    add constraint chk_global_challenges_long_cooldown_ms
    check (long_cooldown_ms between 800 and 8000);
exception
  when duplicate_object then null;
end $$;

alter table public.global_challenge_rate_limits
  add column if not exists display_name text not null default 'ذاكر لله',
  add column if not exists total_contributed bigint not null default 0,
  add column if not exists spam_ban_until timestamptz,
  add column if not exists spam_ban_count integer not null default 0,
  add column if not exists spam_ban_stage integer not null default 0,
  add column if not exists spam_ban_stage_date date,
  add column if not exists is_permanently_banned boolean not null default false,
  add column if not exists last_ban_duration_minutes integer not null default 0,
  add column if not exists last_ban_source text not null default '',
  add column if not exists last_ban_reason text not null default '',
  add column if not exists unbanned_at timestamptz,
  add column if not exists updated_at timestamptz not null default now();

do $$
begin
  alter table public.global_challenge_rate_limits
    add constraint chk_global_challenge_rate_limits_total_contributed
    check (total_contributed >= 0);
exception
  when duplicate_object then null;
end $$;

do $$
begin
  alter table public.global_challenge_rate_limits
    add constraint chk_global_challenge_rate_limits_spam_ban_stage
    check (spam_ban_stage between 0 and 4);
exception
  when duplicate_object then null;
end $$;

do $$
begin
  alter table public.global_challenge_rate_limits
    add constraint chk_global_challenge_rate_limits_last_ban_duration
    check (last_ban_duration_minutes >= 0);
exception
  when duplicate_object then null;
end $$;

create index if not exists idx_global_challenge_rate_limits_ban
  on public.global_challenge_rate_limits (is_permanently_banned, spam_ban_until desc)
  where is_permanently_banned = true or spam_ban_until is not null;

update public.global_challenge_rate_limits rl
set display_name = coalesce(
  nullif(btrim((select cp.display_name from public.community_profiles cp where cp.user_id = rl.user_id)), ''),
  nullif(btrim((select uvr.display_name from public.user_verification_records uvr where uvr.user_id = rl.user_id)), ''),
  nullif(btrim((select g.display_name from public.user_dhikr_gardens g where g.user_id = rl.user_id)), ''),
  'ذاكر لله'
)
where rl.display_name = 'ذاكر لله' or btrim(rl.display_name) = '';

create or replace function public._effective_challenge_ban_stage(
  p_row public.global_challenge_rate_limits
)
returns integer
language sql
stable
set search_path = ''
as $function$
  select case
    when coalesce(p_row.is_permanently_banned, false) then 4
    when coalesce(p_row.spam_ban_stage, 0) in (1, 2) then
      case
        when (p_row.spam_ban_until is not null and p_row.spam_ban_until > now())
          or p_row.spam_ban_stage_date = (now() at time zone 'Africa/Cairo')::date
        then p_row.spam_ban_stage
        else 0
      end
    when coalesce(p_row.spam_ban_stage, 0) = 3 then
      case
        when (p_row.spam_ban_until is not null and p_row.spam_ban_until > now())
          or (p_row.spam_ban_until is not null and now() <= p_row.spam_ban_until + interval '48 hours')
          or (p_row.spam_ban_until is null and coalesce(p_row.updated_at, now()) + interval '48 hours' >= now())
        then 3
        else 0
      end
    else 0
  end;
$function$;

revoke all on function public._effective_challenge_ban_stage(
  public.global_challenge_rate_limits
) from public, anon, authenticated;

create or replace function public._trg_challenge_rate_limits_unban_stamp()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if (old.spam_ban_until is not null or coalesce(old.is_permanently_banned, false))
     and new.spam_ban_until is null
     and not coalesce(new.is_permanently_banned, false) then
    new.unbanned_at := now();
    new.spam_ban_stage := 0;
    new.spam_ban_stage_date := null;
    new.last_ban_duration_minutes := 0;
    new.last_ban_source := '';
  end if;
  return new;
end;
$function$;

drop trigger if exists trg_challenge_rate_limits_unban_stamp on public.global_challenge_rate_limits;
create trigger trg_challenge_rate_limits_unban_stamp
  before update on public.global_challenge_rate_limits
  for each row
  execute function public._trg_challenge_rate_limits_unban_stamp();

create or replace function public._resolve_challenge_display_name(p_uid uuid)
returns text
language sql
stable
set search_path = ''
as $function$
  select coalesce(
    nullif(btrim((select cp.display_name from public.community_profiles cp where cp.user_id = p_uid)), ''),
    nullif(btrim((select uvr.display_name from public.user_verification_records uvr where uvr.user_id = p_uid)), ''),
    nullif(btrim((select g.display_name from public.user_dhikr_gardens g where g.user_id = p_uid)), ''),
    'ذاكر لله'
  );
$function$;

revoke all on function public._resolve_challenge_display_name(uuid) from public, anon, authenticated;

create or replace function public._serialize_challenge_ban_status(
  p_row public.global_challenge_rate_limits,
  p_settings public.global_challenges
)
returns jsonb
language sql
stable
set search_path = ''
as $function$
  select jsonb_build_object(
    'user_id', p_row.user_id,
    'display_name', coalesce(nullif(btrim(p_row.display_name), ''), 'ذاكر لله'),
    'total_contributed', greatest(0, coalesce(p_row.total_contributed, 0)),
    'spam_max_rapid_taps', coalesce(p_settings.spam_max_rapid_taps, 6),
    'spam_ban_minutes', coalesce(p_settings.spam_ban_minutes, 5),
    'short_cooldown_ms', coalesce(p_settings.short_cooldown_ms, 1200),
    'long_cooldown_ms', coalesce(p_settings.long_cooldown_ms, 2000),
    'spam_ban_until', p_row.spam_ban_until,
    'spam_ban_count', coalesce(p_row.spam_ban_count, 0),
    'spam_ban_stage', public._effective_challenge_ban_stage(p_row),
    'is_permanently_banned', coalesce(p_row.is_permanently_banned, false),
    'last_ban_duration_minutes', coalesce(p_row.last_ban_duration_minutes, 0),
    'last_ban_reason', coalesce(p_row.last_ban_reason, ''),
    'unbanned_at', p_row.unbanned_at,
    'server_now', now(),
    'updated_at', p_row.updated_at
  );
$function$;

revoke all on function public._serialize_challenge_ban_status(
  public.global_challenge_rate_limits,
  public.global_challenges
) from public, anon, authenticated;

create or replace function public.get_my_challenge_ban_status()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_name text;
  v_row public.global_challenge_rate_limits;
  v_settings public.global_challenges;
begin
  perform pg_advisory_xact_lock(hashtext('chg_' || v_uid::text));
  v_name := public._resolve_challenge_display_name(v_uid);

  select * into v_row
  from public.global_challenge_rate_limits
  where user_id = v_uid
  for update;

  if not found then
    insert into public.global_challenge_rate_limits (user_id, display_name)
    values (v_uid, v_name)
    returning * into v_row;
  elsif v_row.display_name is distinct from v_name and v_name <> 'ذاكر لله' then
    update public.global_challenge_rate_limits
    set display_name = v_name
    where user_id = v_uid
    returning * into v_row;
  end if;

  select * into v_settings
  from public.global_challenges
  where id = 'tasbih_challenge';

  return public._serialize_challenge_ban_status(v_row, v_settings);
end;
$function$;

revoke all on function public.get_my_challenge_ban_status() from public, anon;
grant execute on function public.get_my_challenge_ban_status() to authenticated;

create or replace function public.report_my_challenge_spam_ban(
  p_reason text default 'الضغط السريع المتكرر في تحدي المليون بالسبحة دون قراءة الذكر'
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_now timestamptz := now();
  v_cairo_today date := (v_now at time zone 'Africa/Cairo')::date;
  v_row public.global_challenge_rate_limits;
  v_settings public.global_challenges;
  v_base_ban_minutes integer := 5;
  v_current_stage integer := 0;
  v_next_stage integer := 1;
  v_ban_minutes integer := 5;
  v_is_perm boolean := false;
  v_ban_until timestamptz;
  v_reason text := left(coalesce(nullif(btrim(p_reason), ''), 'الضغط السريع المتكرر في تحدي المليون بالسبحة دون قراءة الذكر'), 200);
begin
  perform pg_advisory_xact_lock(hashtext('chg_' || v_uid::text));
  perform public.get_my_challenge_ban_status();

  select * into v_row
  from public.global_challenge_rate_limits
  where user_id = v_uid
  for update;

  if coalesce(v_row.is_permanently_banned, false)
     or (v_row.spam_ban_until is not null and v_row.spam_ban_until > v_now) then
    return public.get_my_challenge_ban_status();
  end if;

  select * into v_settings
  from public.global_challenges
  where id = 'tasbih_challenge';

  v_base_ban_minutes := greatest(1, least(60, coalesce(v_settings.spam_ban_minutes, 5)));
  v_current_stage := public._effective_challenge_ban_stage(v_row);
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

  update public.global_challenge_rate_limits
  set
    display_name = public._resolve_challenge_display_name(v_uid),
    spam_ban_until = v_ban_until,
    spam_ban_count = spam_ban_count + 1,
    spam_ban_stage = v_next_stage,
    spam_ban_stage_date = v_cairo_today,
    is_permanently_banned = v_is_perm,
    last_ban_duration_minutes = v_ban_minutes,
    last_ban_source = 'auto_spam',
    last_ban_reason = v_reason,
    updated_at = v_now
  where user_id = v_uid;

  return public.get_my_challenge_ban_status();
end;
$function$;

revoke all on function public.report_my_challenge_spam_ban(text) from public, anon;
grant execute on function public.report_my_challenge_spam_ban(text) to authenticated;

create or replace function public.increment_challenge(amount integer)
returns bigint
language plpgsql
security definer
set search_path = ''
as $function$
declare
  current_user_id uuid := public._require_verified_google_uid();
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
  v_name text;
begin
  if amount is null or amount < 1 or amount > 100 then
    raise exception 'Increment must be between 1 and 100'
      using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtext('chg_' || current_user_id::text));
  v_name := public._resolve_challenge_display_name(current_user_id);

  insert into public.global_challenge_rate_limits (user_id, display_name)
  values (current_user_id, v_name)
  on conflict (user_id) do nothing
  returning user_id into inserted_uid;

  is_new_participant := inserted_uid is not null;

  select *
  into rate_window
  from public.global_challenge_rate_limits
  where user_id = current_user_id
  for update;

  if coalesce(rate_window.is_permanently_banned, false)
     or (rate_window.spam_ban_until is not null and rate_window.spam_ban_until > now()) then
    raise exception 'SPAM_BANNED'
      using errcode = '42501';
  end if;

  if rate_window.window_started_at < now() - interval '1 minute' then
    update public.global_challenge_rate_limits
    set
      display_name = case when v_name <> 'ذاكر لله' then v_name else display_name end,
      window_started_at = now(),
      window_amount = amount,
      total_contributed = total_contributed + amount,
      updated_at = now()
    where user_id = current_user_id;
  elsif rate_window.window_amount + amount <= 300 then
    update public.global_challenge_rate_limits
    set
      display_name = case when v_name <> 'ذاكر لله' then v_name else display_name end,
      window_amount = window_amount + amount,
      total_contributed = total_contributed + amount,
      updated_at = now()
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
