begin;

create or replace function public.admin_delete_garden_contest(
  p_contest_id uuid,
  p_delete_awards boolean default true
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_title text;
  v_participants integer := 0;
  v_awards integer := 0;
begin
  perform public._require_service_role();

  select title into v_title
  from public.garden_contests
  where id = p_contest_id;

  if not found then
    return jsonb_build_object('ok', false, 'error', 'NOT_FOUND');
  end if;

  select count(*)::integer into v_participants
  from public.garden_contest_participants
  where contest_id = p_contest_id;

  if coalesce(p_delete_awards, true) then
    delete from public.user_legendary_awards
    where contest_id = p_contest_id;
    get diagnostics v_awards = row_count;
  end if;

  delete from public.garden_contests
  where id = p_contest_id;

  return jsonb_build_object(
    'ok', true,
    'deleted_title', v_title,
    'deleted_participants', v_participants,
    'deleted_awards', v_awards
  );
end;
$$;

revoke all on function public.admin_delete_garden_contest(uuid, boolean) from public, anon, authenticated;
grant execute on function public.admin_delete_garden_contest(uuid, boolean) to service_role;

create or replace function public.admin_clear_cancelled_contests()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_deleted integer := 0;
begin
  perform public._require_service_role();

  delete from public.garden_contests
  where status in ('cancelled', 'draft');
  get diagnostics v_deleted = row_count;

  return jsonb_build_object('ok', true, 'deleted_count', v_deleted);
end;
$$;

revoke all on function public.admin_clear_cancelled_contests() from public, anon, authenticated;
grant execute on function public.admin_clear_cancelled_contests() to service_role;

create or replace function public.admin_delete_contest_participant(
  p_contest_id uuid,
  p_user_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_deleted boolean := false;
begin
  perform public._require_service_role();

  delete from public.garden_contest_participants
  where contest_id = p_contest_id and user_id = p_user_id;
  v_deleted := found;

  if v_deleted then
    update public.garden_contests
    set live_revision = live_revision + 1,
        updated_at = now()
    where id = p_contest_id;
  end if;

  return jsonb_build_object('ok', v_deleted);
end;
$$;

revoke all on function public.admin_delete_contest_participant(uuid, uuid) from public, anon, authenticated;
grant execute on function public.admin_delete_contest_participant(uuid, uuid) to service_role;

create or replace function public.admin_reset_contest_scores(p_contest_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_c public.garden_contests;
  v_count integer := 0;
begin
  perform public._require_service_role();

  select * into v_c
  from public.garden_contests
  where id = p_contest_id
  for update;

  if not found then
    return jsonb_build_object('ok', false, 'error', 'NOT_FOUND');
  end if;

  update public.garden_contest_participants p
  set
    start_value = public._garden_metric_value(p.user_id, v_c.metric_type),
    current_value = public._garden_metric_value(p.user_id, v_c.metric_type),
    net_score = 0,
    snapshot_captured = true,
    snapshot_at = now()
  where p.contest_id = v_c.id;
  get diagnostics v_count = row_count;

  update public.garden_contests
  set live_revision = live_revision + 1,
      updated_at = now()
  where id = v_c.id;

  return jsonb_build_object('ok', true, 'reset_count', v_count);
end;
$$;

revoke all on function public.admin_reset_contest_scores(uuid) from public, anon, authenticated;
grant execute on function public.admin_reset_contest_scores(uuid) to service_role;

create or replace function public.admin_set_contest_participant_score(
  p_contest_id uuid,
  p_user_id uuid,
  p_net_score bigint
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_c public.garden_contests;
  v_current bigint;
  v_score bigint := greatest(0::bigint, coalesce(p_net_score, 0::bigint));
begin
  perform public._require_service_role();

  select * into v_c
  from public.garden_contests
  where id = p_contest_id;

  if not found then
    return jsonb_build_object('ok', false, 'error', 'NOT_FOUND');
  end if;

  v_current := public._garden_metric_value(p_user_id, v_c.metric_type);

  update public.garden_contest_participants
  set
    current_value = v_current,
    start_value = v_current - v_score,
    net_score = v_score,
    snapshot_captured = true,
    snapshot_at = coalesce(snapshot_at, now())
  where contest_id = p_contest_id and user_id = p_user_id;

  if not found then
    return jsonb_build_object('ok', false, 'error', 'PARTICIPANT_NOT_FOUND');
  end if;

  update public.garden_contests
  set live_revision = live_revision + 1,
      updated_at = now()
  where id = p_contest_id;

  return jsonb_build_object('ok', true, 'net_score', v_score);
end;
$$;

revoke all on function public.admin_set_contest_participant_score(uuid, uuid, bigint) from public, anon, authenticated;
grant execute on function public.admin_set_contest_participant_score(uuid, uuid, bigint) to service_role;

commit;
