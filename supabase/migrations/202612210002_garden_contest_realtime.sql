begin;

alter table public.garden_contests
  add column if not exists live_revision bigint not null default 0;

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'garden_contests'
  ) then
    alter publication supabase_realtime add table public.garden_contests;
  end if;
end
$$;

create or replace function public._bump_contest_revision_on_join()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.garden_contests
  set live_revision = live_revision + 1
  where id = new.contest_id;
  return new;
end;
$$;

drop trigger if exists trg_contest_participant_bump on public.garden_contest_participants;
create trigger trg_contest_participant_bump
  after insert or update of status on public.garden_contest_participants
  for each row
  execute function public._bump_contest_revision_on_join();

create or replace function public._bump_contest_revision_on_garden_score()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.garden_contests c
  set live_revision = c.live_revision + 1
  where c.status = 'active'
    and exists (
      select 1
      from public.garden_contest_participants p
      where p.contest_id = c.id
        and p.user_id = new.user_id
        and p.status = 'approved'
    );
  return new;
end;
$$;

drop trigger if exists trg_garden_score_bump_contest on public.user_dhikr_gardens;
create trigger trg_garden_score_bump_contest
  after update of total_score, palms_count, trees_count, salawat_roses_count, treasures_count, palaces_count, morning_evening_completions
  on public.user_dhikr_gardens
  for each row
  execute function public._bump_contest_revision_on_garden_score();

create or replace function public.admin_edit_garden_contest(
  p_contest_id uuid,
  p_patch jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_c public.garden_contests;
  v_title text;
  v_desc text;
  v_metric text;
  v_min bigint;
  v_reg_hrs integer;
  v_dur_hrs integer;
  v_r1 text;
  v_r2 text;
  v_r3 text;
  v_d1 integer;
  v_d2 integer;
  v_d3 integer;
  v_starts timestamptz;
  v_ends timestamptz;
begin
  perform public._require_service_role();

  select * into v_c
  from public.garden_contests
  where id = p_contest_id
  for update;

  if not found then
    return jsonb_build_object('ok', false, 'error', 'NOT_FOUND');
  end if;

  v_title := coalesce(nullif(trim(p_patch->>'title'), ''), v_c.title);
  v_desc := case when p_patch ? 'description' then coalesce(p_patch->>'description', '') else v_c.description end;
  v_metric := coalesce(nullif(trim(p_patch->>'metric_type'), ''), v_c.metric_type);
  if v_metric not in ('total_score', 'palms', 'trees', 'salawat', 'treasures', 'palaces', 'rivers') then
    return jsonb_build_object('ok', false, 'error', 'INVALID_METRIC');
  end if;
  v_min := greatest(1, coalesce((p_patch->>'min_score_to_win')::bigint, v_c.min_score_to_win));
  v_reg_hrs := greatest(1, least(720, coalesce((p_patch->>'registration_hours')::integer, v_c.registration_hours)));
  v_dur_hrs := greatest(1, least(2160, coalesce((p_patch->>'duration_hours')::integer, v_c.duration_hours)));
  v_r1 := coalesce(nullif(trim(p_patch->>'reward_1_title'), ''), v_c.reward_1_title);
  v_r2 := coalesce(nullif(trim(p_patch->>'reward_2_title'), ''), v_c.reward_2_title);
  v_r3 := coalesce(nullif(trim(p_patch->>'reward_3_title'), ''), v_c.reward_3_title);
  v_d1 := greatest(0, least(3650, coalesce((p_patch->>'reward_1_badge_days')::integer, v_c.reward_1_badge_days)));
  v_d2 := greatest(0, least(3650, coalesce((p_patch->>'reward_2_badge_days')::integer, v_c.reward_2_badge_days)));
  v_d3 := greatest(0, least(3650, coalesce((p_patch->>'reward_3_badge_days')::integer, v_c.reward_3_badge_days)));

  if lower(trim(v_r1)) = lower(trim(v_r2))
     or lower(trim(v_r1)) = lower(trim(v_r3))
     or lower(trim(v_r2)) = lower(trim(v_r3)) then
    return jsonb_build_object('ok', false, 'error', 'DUPLICATE_TITLES');
  end if;

  if exists (
    select 1 from public.user_legendary_awards
    where lower(trim(title_ar)) in (lower(trim(v_r1)), lower(trim(v_r2)), lower(trim(v_r3)))
  ) and v_c.status <> 'rewarded' then
    return jsonb_build_object('ok', false, 'error', 'TITLE_ALREADY_TAKEN');
  end if;

  v_starts := v_c.starts_at;
  v_ends := v_c.ends_at;

  if (p_patch ? 'registration_hours') and v_c.status = 'registration' then
    v_starts := v_c.registration_opens_at + make_interval(hours => v_reg_hrs);
    if v_starts <= now() then
      v_starts := now() + interval '1 hour';
    end if;
    v_ends := v_starts + make_interval(hours => v_dur_hrs);
  elsif (p_patch ? 'duration_hours') and v_c.status in ('registration', 'active') then
    v_ends := v_starts + make_interval(hours => v_dur_hrs);
  end if;

  update public.garden_contests
  set
    title = v_title,
    description = trim(v_desc),
    metric_type = v_metric,
    min_score_to_win = v_min,
    registration_hours = v_reg_hrs,
    duration_hours = v_dur_hrs,
    starts_at = v_starts,
    ends_at = v_ends,
    reward_1_title = v_r1,
    reward_2_title = v_r2,
    reward_3_title = v_r3,
    reward_1_badge_days = v_d1,
    reward_2_badge_days = v_d2,
    reward_3_badge_days = v_d3,
    live_revision = live_revision + 1,
    updated_at = now()
  where id = v_c.id
  returning * into v_c;

  if v_c.status = 'active' and (p_patch ? 'metric_type') then
    update public.garden_contest_participants p
    set
      start_value = public._garden_metric_value(p.user_id, v_c.metric_type),
      current_value = public._garden_metric_value(p.user_id, v_c.metric_type),
      net_score = 0,
      snapshot_captured = true,
      snapshot_at = now()
    where p.contest_id = v_c.id;
  end if;

  return jsonb_build_object('ok', true, 'contest', to_jsonb(v_c));
end;
$$;

revoke all on function public.admin_edit_garden_contest(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.admin_edit_garden_contest(uuid, jsonb) to service_role;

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
        live_revision = live_revision + 1,
        updated_at = now()
    where id = v_c.id
    returning * into v_c;
  elsif p_action = 'end_now' and v_c.status in ('registration', 'active') then
    perform public._sync_garden_contest_state(v_c.id);
    update public.garden_contests
    set status = 'ended', ends_at = now(), live_revision = live_revision + 1, updated_at = now()
    where id = v_c.id
    returning * into v_c;
  elsif p_action = 'reopen' and v_c.status = 'ended' then
    update public.garden_contests
    set status = 'active',
        ends_at = now() + make_interval(hours => greatest(1, coalesce(nullif(p_extra_hours, 0), 24))),
        live_revision = live_revision + 1,
        updated_at = now()
    where id = v_c.id
    returning * into v_c;
  elsif p_action = 'extend_reg' and v_c.status = 'registration' then
    update public.garden_contests
    set starts_at = greatest(starts_at, now()) + make_interval(hours => greatest(1, p_extra_hours)),
        ends_at = greatest(starts_at, now()) + make_interval(hours => greatest(1, p_extra_hours) + greatest(1, v_c.duration_hours)),
        registration_hours = registration_hours + greatest(1, p_extra_hours),
        live_revision = live_revision + 1,
        updated_at = now()
    where id = v_c.id
    returning * into v_c;
  elsif p_action = 'cancel' and v_c.status not in ('rewarded', 'cancelled') then
    update public.garden_contests
    set status = 'cancelled', live_revision = live_revision + 1, updated_at = now()
    where id = v_c.id
    returning * into v_c;
  elsif p_action = 'extend_end' and v_c.status in ('registration', 'active', 'ended') then
    update public.garden_contests
    set ends_at = greatest(ends_at, now()) + make_interval(hours => greatest(1, p_extra_hours)),
        status = case when status = 'ended' then 'active' else status end,
        live_revision = live_revision + 1,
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

create or replace function public.admin_revoke_legendary_award(p_award_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public._require_service_role();
  delete from public.user_legendary_awards where id = p_award_id;
  return jsonb_build_object('ok', found);
end;
$$;

revoke all on function public.admin_revoke_legendary_award(uuid) from public, anon, authenticated;
grant execute on function public.admin_revoke_legendary_award(uuid) to service_role;

commit;
