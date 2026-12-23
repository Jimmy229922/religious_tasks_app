begin;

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
    left join public.user_dhikr_gardens g on g.user_id = p.user_id
    where p.contest_id = v_c.id
      and p.status = 'approved'
      and coalesce(g.is_shadow_hidden_by_admin, false) = false
      and coalesce(g.is_permanently_banned, false) = false
      and (g.spam_ban_until is null or g.spam_ban_until <= now());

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
        and coalesce(g.is_permanently_banned, false) = false
        and (g.spam_ban_until is null or g.spam_ban_until <= now())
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
        left join public.user_dhikr_gardens g on g.user_id = p.user_id
        where p.contest_id = v_c.id
          and p.status = 'approved'
          and coalesce(g.is_shadow_hidden_by_admin, false) = false
          and coalesce(g.is_permanently_banned, false) = false
          and (g.spam_ban_until is null or g.spam_ban_until <= now())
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

commit;
