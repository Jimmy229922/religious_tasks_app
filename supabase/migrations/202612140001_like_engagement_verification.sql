begin;

alter table public.user_verification_records
  add column if not exists like_reward_granted boolean not null default false,
  add column if not exists like_reward_granted_at timestamptz;

create table if not exists public.community_engagement_likes_ledger (
  user_id uuid not null references auth.users(id) on delete cascade,
  post_id uuid not null references public.community_posts(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, post_id)
);

create index if not exists idx_community_engagement_likes_user
  on public.community_engagement_likes_ledger (user_id);

alter table public.community_engagement_likes_ledger enable row level security;
alter table public.community_engagement_likes_ledger force row level security;
revoke all on table public.community_engagement_likes_ledger from public, anon, authenticated;

insert into public.user_verification_records (
  user_id,
  email,
  display_name,
  referral_code
)
select distinct
  l.user_id,
  lower(u.email),
  cp.display_name,
  public._generate_unique_referral_code()
from public.community_post_likes l
join auth.users u on u.id = l.user_id
left join public.community_profiles cp on cp.user_id = l.user_id
where u.email_confirmed_at is not null
  and exists (
    select 1 from auth.identities i
    where i.user_id = u.id and i.provider = 'google'
  )
on conflict (user_id) do nothing;

insert into public.community_engagement_likes_ledger (user_id, post_id, created_at)
select
  l.user_id,
  l.post_id,
  l.created_at
from public.community_post_likes l
join public.community_posts p on p.id = l.post_id
where p.author_id <> l.user_id
on conflict (user_id, post_id) do nothing;

do $$
declare
  v_row record;
begin
  for v_row in
    select
      uvr.user_id,
      uvr.badge_expires_at,
      uvr.badge_override
    from public.user_verification_records uvr
    where uvr.like_reward_granted = false
      and (
        select count(*)
        from public.community_engagement_likes_ledger cel
        where cel.user_id = uvr.user_id
      ) >= 10
  loop
    update public.user_verification_records
    set
      like_reward_granted = true,
      like_reward_granted_at = now(),
      badge_expires_at = greatest(coalesce(v_row.badge_expires_at, now()), now()) + interval '7 days',
      badge_override = case
        when v_row.badge_override = 'gray' then 'auto'
        else v_row.badge_override
      end,
      updated_at = now()
    where user_id = v_row.user_id;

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
      'مبارك! هديتك: التوثيق الأزرق ٧ أيام ☑️✨',
      'شكراً لتفاعلك الجميل في خواطر الخير وإتمام ١٠ تفاعلات! تم تفعيل علامة التوثيق الزرقاء لحسابك لمدة ٧ أيام هديةً لك وتظهر الآن بجانب اسمك.',
      'interactive',
      v_row.user_id,
      'open_route',
      'community',
      'عرض خواطر الخير',
      'like_reward:' || v_row.user_id::text,
      'none',
      true,
      now() + interval '15 days'
    );
  end loop;
end;
$$;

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
  v_badge_status := public._compute_effective_badge(v_rec.badge_override, v_rec.badge_expires_at);

  if v_badge_status = 'blue' and v_rec.badge_expires_at is not null and v_rec.badge_expires_at > now() then
    v_days_remaining := greatest(1, ceil(extract(epoch from (v_rec.badge_expires_at - now())) / 86400.0)::integer);
  end if;

  v_into_cycle := mod(v_rec.referrals_count, v_per_badge);
  if v_badge_status = 'blue' and v_into_cycle = 0 and v_rec.referrals_count > 0 then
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

create or replace function public.toggle_community_post_like(p_post_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_post public.community_posts;
  v_liked boolean;
  v_new_count integer;
  v_rec public.user_verification_records;
  v_ledger_count integer := 0;
  v_claimed boolean := false;
  v_just_granted boolean := false;
begin
  select *
  into v_post
  from public.community_posts
  where id = p_post_id
    and deleted_at is null
    and status = 'approved'
    and expires_at is not null
    and expires_at > now()
  for update;

  if not found then
    raise exception 'POST_UNAVAILABLE' using errcode = '22023';
  end if;

  delete from public.community_post_likes
  where post_id = p_post_id
    and user_id = v_uid;

  if found then
    v_liked := false;
    update public.community_posts
    set likes_count = greatest(0, likes_count - 1)
    where id = p_post_id
    returning likes_count into v_new_count;
  else
    v_liked := true;
    insert into public.community_post_likes (post_id, user_id)
    values (p_post_id, v_uid);

    update public.community_posts
    set likes_count = likes_count + 1
    where id = p_post_id
    returning likes_count into v_new_count;
  end if;

  perform pg_advisory_xact_lock(hashtext('vrf_' || v_uid::text));
  perform public.ensure_my_verification_profile();

  if v_liked and v_post.author_id <> v_uid then
    insert into public.community_engagement_likes_ledger (user_id, post_id)
    values (v_uid, p_post_id)
    on conflict (user_id, post_id) do nothing;
  end if;

  select * into v_rec
  from public.user_verification_records
  where user_id = v_uid
  for update;

  select count(*)::integer
  into v_ledger_count
  from public.community_engagement_likes_ledger
  where user_id = v_uid;

  v_claimed := coalesce(v_rec.like_reward_granted, false);

  if v_liked and v_ledger_count >= 10 and not v_claimed then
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

    v_claimed := true;
    v_just_granted := true;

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
      'مبارك! هديتك: التوثيق الأزرق ٧ أيام ☑️✨',
      'أتممت ١٠ تفاعلات (آمين / أعجبني) على خواطر إخوتك! تم تفعيل علامة التوثيق الزرقاء لحسابك لمدة ٧ أيام هديةً لك وتظهر الآن بجانب اسمك.',
      'interactive',
      v_uid,
      'open_route',
      'community',
      'عرض خواطر الخير',
      'like_reward:' || v_uid::text,
      'none',
      true,
      now() + interval '15 days'
    );
  end if;

  return jsonb_build_object(
    'liked', v_liked,
    'likes_count', v_new_count,
    'challenge_count', v_ledger_count,
    'challenge_target', 10,
    'challenge_claimed', v_claimed,
    'challenge_just_granted', v_just_granted
  );
end;
$function$;

revoke all on function public.ensure_my_verification_profile() from public, anon;
grant execute on function public.ensure_my_verification_profile() to authenticated;

revoke all on function public.toggle_community_post_like(uuid) from public, anon;
grant execute on function public.toggle_community_post_like(uuid) to authenticated;

commit;
