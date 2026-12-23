begin;

alter table public.garden_contests
  add column if not exists reminder_24h_sent_at timestamptz,
  add column if not exists reminder_1h_sent_at timestamptz;

create table if not exists public.garden_contest_certificates (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  contest_id uuid references public.garden_contests(id) on delete cascade,
  contest_title text not null default '',
  net_score bigint not null default 0,
  rank integer not null default 0,
  badge_title_ar text not null default 'مشارك متميز',
  awarded_at timestamptz not null default now(),
  unique (contest_id, user_id)
);

create index if not exists idx_garden_contest_certificates_user
  on public.garden_contest_certificates (user_id, awarded_at desc);

alter table public.garden_contest_certificates enable row level security;
alter table public.garden_contest_certificates force row level security;
revoke all on table public.garden_contest_certificates from public, anon, authenticated;
grant select on table public.garden_contest_certificates to anon, authenticated;

drop policy if exists garden_contest_certificates_public_read on public.garden_contest_certificates;
create policy garden_contest_certificates_public_read
  on public.garden_contest_certificates
  for select
  to anon, authenticated
  using (true);

create or replace function public.get_my_contest_certificates()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', c.id,
        'contest_id', c.contest_id,
        'contest_title', c.contest_title,
        'net_score', c.net_score,
        'rank', c.rank,
        'badge_title_ar', c.badge_title_ar,
        'awarded_at', c.awarded_at
      )
      order by c.awarded_at desc
    ),
    '[]'::jsonb
  )
  from public.garden_contest_certificates c
  where auth.uid() is not null
    and c.user_id = auth.uid();
$$;

revoke all on function public.get_my_contest_certificates() from public, anon;
grant execute on function public.get_my_contest_certificates() to authenticated;

create or replace function public.dispatch_garden_contest_reminders()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_c public.garden_contests;
  v_window text;
  v_time_label text;
  v_third_score bigint := 0;
  v_sent_total integer := 0;
  v_rec record;
  v_body text;
  v_gap bigint;
begin
  perform public._require_service_role();

  for v_c in
    select *
    from public.garden_contests
    where status = 'active'
      and ends_at > now()
      and (
        (ends_at - now() <= interval '1 hour' and reminder_1h_sent_at is null)
        or (ends_at - now() <= interval '24 hours' and reminder_24h_sent_at is null)
      )
  loop
    v_c := public._sync_garden_contest_state(v_c.id);
    if v_c.status <> 'active' then
      continue;
    end if;

    if (v_c.ends_at - now()) <= interval '1 hour' and v_c.reminder_1h_sent_at is null then
      v_window := '1h';
      v_time_label := 'باقي أقل من ساعة';
    elsif (v_c.ends_at - now()) <= interval '24 hours' and v_c.reminder_24h_sent_at is null then
      v_window := '24h';
      v_time_label := 'باقي أقل من ٢٤ ساعة';
    else
      continue;
    end if;

    select coalesce(sub.net_score, 0::bigint) into v_third_score
    from (
      select
        p.net_score,
        row_number() over (order by p.net_score desc, p.joined_at asc) as rnk
      from public.garden_contest_participants p
      left join public.user_dhikr_gardens g on g.user_id = p.user_id
      where p.contest_id = v_c.id
        and p.status = 'approved'
        and coalesce(g.is_shadow_hidden_by_admin, false) = false
        and coalesce(g.is_permanently_banned, false) = false
        and (g.spam_ban_until is null or g.spam_ban_until <= now())
    ) sub
    where sub.rnk = 3;

    for v_rec in
      select
        p.user_id,
        p.net_score,
        row_number() over (order by p.net_score desc, p.joined_at asc)::integer as rnk
      from public.garden_contest_participants p
      left join public.user_dhikr_gardens g on g.user_id = p.user_id
      where p.contest_id = v_c.id
        and p.status = 'approved'
        and coalesce(g.is_shadow_hidden_by_admin, false) = false
        and coalesce(g.is_permanently_banned, false) = false
        and (g.spam_ban_until is null or g.spam_ban_until <= now())
    loop
      if v_rec.rnk = 1 then
        v_body := format(
          '%s وتنتهي «%s»! أنت في الصدارة الآن (+%s نقطة) — حافظ على القمة 👑',
          v_time_label,
          v_c.title,
          v_rec.net_score
        );
      elsif v_rec.rnk <= 3 then
        v_body := format(
          '%s وتنتهي «%s»! أنت في المركز %s (+%s نقطة) على منصة التتويج — واصل الذكر ✨',
          v_time_label,
          v_c.title,
          v_rec.rnk,
          v_rec.net_score
        );
      else
        v_gap := greatest(1::bigint, v_third_score - v_rec.net_score + 1);
        v_body := format(
          '%s وتنتهي «%s»! أنت في المركز %s وبفارق +%s نقطة عن منصة التتويج 🏁',
          v_time_label,
          v_c.title,
          v_rec.rnk,
          v_gap
        );
      end if;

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
      ) values (
        format('⏰ %s على نهاية المسابقة!', v_time_label),
        v_body,
        'interactive',
        v_rec.user_id,
        'open_route',
        'garden_contest',
        'افتح المسابقة',
        format('contest_rem:%s:%s', v_c.id::text, v_window),
        'none',
        true,
        v_c.ends_at + interval '6 hours'
      );
      v_sent_total := v_sent_total + 1;
    end loop;

    if v_window = '1h' then
      update public.garden_contests
      set reminder_1h_sent_at = now(), updated_at = now()
      where id = v_c.id;
    else
      update public.garden_contests
      set reminder_24h_sent_at = now(), updated_at = now()
      where id = v_c.id;
    end if;
  end loop;

  return jsonb_build_object('ok', true, 'sent_count', v_sent_total);
end;
$$;

revoke all on function public.dispatch_garden_contest_reminders() from public, anon, authenticated;
grant execute on function public.dispatch_garden_contest_reminders() to service_role;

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
  v_certs_count integer := 0;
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

  for v_rec in
    select
      p.user_id,
      p.net_score,
      row_number() over (order by p.net_score desc, p.joined_at asc)::integer as rnk
    from public.garden_contest_participants p
    left join public.user_dhikr_gardens g on g.user_id = p.user_id
    where p.contest_id = v_c.id
      and p.status = 'approved'
      and p.net_score >= v_c.min_score_to_win
      and coalesce(g.is_permanently_banned, false) = false
      and (g.spam_ban_until is null or g.spam_ban_until <= now())
      and coalesce(g.is_shadow_hidden_by_admin, false) = false
    order by p.net_score desc, p.joined_at asc
  loop
    insert into public.garden_contest_certificates (
      user_id,
      contest_id,
      contest_title,
      net_score,
      rank,
      badge_title_ar
    ) values (
      v_rec.user_id,
      v_c.id,
      v_c.title,
      v_rec.net_score,
      v_rec.rnk,
      case when v_rec.rnk <= 3 then 'بطل منصة التتويج' else 'مشارك متميز أتمّ التحدي' end
    )
    on conflict (contest_id, user_id) do nothing;

    if found then
      v_certs_count := v_certs_count + 1;
      if v_rec.rnk > 3 then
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
        ) values (
          '📜 مبارك! حصلت على شهادة إتمام التحدي',
          format('أتممت الحد الأدنى في «%s» بالمركز %s (+%s نقطة) وأُضيفت الشهادة إلى قسم ألقابي ✨', v_c.title, v_rec.rnk, v_rec.net_score),
          'interactive',
          v_rec.user_id,
          'open_route',
          'garden_contest',
          'عرض الشهادة',
          format('contest_cert:%s:%s', v_c.id::text, v_rec.user_id::text),
          'none',
          true,
          now() + interval '15 days'
        );
      end if;
    end if;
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
    'certificates_count', v_certs_count,
    'winners', v_winners
  );
end;
$$;

revoke all on function public.admin_finalize_garden_contest(uuid) from public, anon, authenticated;
grant execute on function public.admin_finalize_garden_contest(uuid) to service_role;

commit;
