begin;

create table if not exists public.referral_settings (
  id integer primary key default 1 check (id = 1),
  referrals_per_badge integer not null default 5 check (referrals_per_badge between 1 and 100),
  badge_duration_days integer not null default 30 check (badge_duration_days between 1 and 3650),
  play_store_url text not null default 'https://play.google.com/store/apps/details?id=com.jimmy.religiousapp',
  updated_at timestamptz not null default now()
);

insert into public.referral_settings (id, referrals_per_badge, badge_duration_days, play_store_url)
values (
  1,
  5,
  30,
  'https://play.google.com/store/apps/details?id=com.jimmy.religiousapp'
)
on conflict (id) do nothing;

alter table public.referral_settings enable row level security;
alter table public.referral_settings force row level security;
revoke all on table public.referral_settings from public, anon, authenticated;
grant select on table public.referral_settings to anon, authenticated;

drop policy if exists referral_settings_public_read on public.referral_settings;
create policy referral_settings_public_read
  on public.referral_settings
  for select
  to anon, authenticated
  using (true);

alter table public.community_profiles
  add column if not exists badge_override text not null default 'auto',
  add column if not exists badge_expires_at timestamptz;

alter table public.community_profiles
  drop constraint if exists community_profiles_badge_override_check;

alter table public.community_profiles
  add constraint community_profiles_badge_override_check
  check (badge_override in ('auto', 'blue', 'gray', 'none'));

create table if not exists public.user_verification_records (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text,
  display_name text,
  referral_code text not null unique,
  referred_by_user_id uuid references auth.users(id) on delete set null,
  referred_by_code text,
  referred_at timestamptz,
  referrals_count integer not null default 0 check (referrals_count >= 0),
  badge_override text not null default 'auto' check (badge_override in ('auto', 'blue', 'gray', 'none')),
  badge_expires_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_user_verification_records_email
  on public.user_verification_records (lower(email));

create index if not exists idx_user_verification_records_ref_code
  on public.user_verification_records (referral_code);

alter table public.user_verification_records enable row level security;
alter table public.user_verification_records force row level security;
revoke all on table public.user_verification_records from public, anon, authenticated;

create table if not exists public.user_referrals (
  id uuid primary key default gen_random_uuid(),
  referrer_user_id uuid not null references auth.users(id) on delete cascade,
  referred_user_id uuid not null unique references auth.users(id) on delete cascade,
  referral_code_used text not null,
  device_hash text,
  created_at timestamptz not null default now()
);

create index if not exists idx_user_referrals_referrer
  on public.user_referrals (referrer_user_id, created_at desc);

create unique index if not exists idx_user_referrals_device_hash
  on public.user_referrals (device_hash)
  where device_hash is not null;

alter table public.user_referrals enable row level security;
alter table public.user_referrals force row level security;
revoke all on table public.user_referrals from public, anon, authenticated;

create or replace function public._compute_effective_badge(
  p_override text,
  p_expires_at timestamptz
)
returns text
language sql
stable
set search_path = ''
as $function$
  select case coalesce(p_override, 'auto')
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

revoke all on function public._compute_effective_badge(text, timestamptz) from public;
grant execute on function public._compute_effective_badge(text, timestamptz) to anon, authenticated;

create or replace function public._generate_unique_referral_code()
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_candidate text;
  v_i integer;
  v_pos integer;
begin
  for attempt in 1..25 loop
    v_candidate := 'RM-';
    for v_i in 1..6 loop
      v_pos := 1 + floor(random() * 32)::integer;
      if v_pos > 32 then
        v_pos := 32;
      end if;
      v_candidate := v_candidate || substr(v_alphabet, v_pos, 1);
    end loop;

    if not exists (
      select 1
      from public.user_verification_records
      where referral_code = v_candidate
    ) then
      return v_candidate;
    end if;
  end loop;

  return 'RM-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));
end;
$function$;

revoke all on function public._generate_unique_referral_code() from public, anon, authenticated;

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
    updated_at = now()
  where user_id = new.user_id
    and (
      badge_override is distinct from new.badge_override
      or badge_expires_at is distinct from new.badge_expires_at
    );

  return new;
end;
$function$;

drop trigger if exists trg_sync_verification_to_community on public.user_verification_records;
create trigger trg_sync_verification_to_community
  after insert or update of badge_override, badge_expires_at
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
      updated_at = now()
    where user_id = new.user_id
      and (
        display_name is distinct from new.display_name
        or badge_override is distinct from new.badge_override
        or badge_expires_at is distinct from new.badge_expires_at
      );
  else
    select lower(email) into v_email from auth.users where id = new.user_id;
    insert into public.user_verification_records (
      user_id,
      email,
      display_name,
      referral_code,
      badge_override,
      badge_expires_at
    )
    values (
      new.user_id,
      v_email,
      new.display_name,
      public._generate_unique_referral_code(),
      coalesce(new.badge_override, 'auto'),
      new.badge_expires_at
    )
    on conflict (user_id) do nothing;
  end if;

  return new;
end;
$function$;

drop trigger if exists trg_sync_community_to_verification on public.community_profiles;
create trigger trg_sync_community_to_verification
  after insert or update of display_name, badge_override, badge_expires_at
  on public.community_profiles
  for each row
  execute function public._sync_community_to_verification();

insert into public.user_verification_records (
  user_id,
  email,
  display_name,
  referral_code,
  badge_override,
  badge_expires_at
)
select
  u.id,
  lower(u.email),
  cp.display_name,
  public._generate_unique_referral_code(),
  coalesce(cp.badge_override, 'auto'),
  cp.badge_expires_at
from auth.users u
left join public.community_profiles cp on cp.user_id = u.id
where u.email_confirmed_at is not null
  and exists (
    select 1 from auth.identities i
    where i.user_id = u.id and i.provider = 'google'
  )
on conflict (user_id) do nothing;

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
    'play_store_url', coalesce(v_store_url, 'https://play.google.com/store/apps/details?id=com.jimmy.religiousapp')
  );
end;
$function$;

revoke all on function public.ensure_my_verification_profile() from public, anon;
grant execute on function public.ensure_my_verification_profile() to authenticated;

create or replace function public.redeem_referral_code(
  p_code text,
  p_device_id text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_code text := upper(regexp_replace(btrim(coalesce(p_code, '')), '\s+', '', 'g'));
  v_clean_dev text := btrim(coalesce(p_device_id, ''));
  v_dev_hash text;
  v_caller public.user_verification_records;
  v_referrer public.user_verification_records;
  v_per_badge integer := 5;
  v_days integer := 30;
  v_new_count integer;
  v_new_expires timestamptz;
  v_milestone_reached boolean := false;
  v_in_cycle integer;
  v_notif_title text;
  v_notif_body text;
  v_notif_tag text;
begin
  if char_length(v_code) < 4 or char_length(v_code) > 24 then
    raise exception 'INVALID_REFERRAL_CODE' using errcode = '22023';
  end if;

  if v_code not like 'RM-%' and char_length(v_code) = 6 then
    v_code := 'RM-' || v_code;
  end if;

  perform pg_advisory_xact_lock(hashtext('vrf_' || v_uid::text));

  perform public.ensure_my_verification_profile();

  select * into v_caller
  from public.user_verification_records
  where user_id = v_uid
  for update;

  if v_caller.referred_by_user_id is not null then
    raise exception 'REFERRAL_ALREADY_USED' using errcode = '22023';
  end if;

  select * into v_referrer
  from public.user_verification_records
  where referral_code = v_code
  for update;

  if not found then
    raise exception 'INVALID_REFERRAL_CODE' using errcode = '22023';
  end if;

  if v_referrer.user_id = v_uid then
    raise exception 'SELF_REFERRAL_NOT_ALLOWED' using errcode = '22023';
  end if;

  if v_referrer.referred_by_user_id = v_uid then
    raise exception 'CIRCULAR_REFERRAL_NOT_ALLOWED' using errcode = '22023';
  end if;

  if char_length(v_clean_dev) >= 4 then
    v_dev_hash := encode(sha256(convert_to('rafiq_device_v1:' || v_clean_dev, 'UTF8')), 'hex');
    if exists (
      select 1 from public.user_referrals where device_hash = v_dev_hash
    ) then
      raise exception 'DEVICE_ALREADY_REFERRED' using errcode = '22023';
    end if;
  end if;

  select referrals_per_badge, badge_duration_days
  into v_per_badge, v_days
  from public.referral_settings
  where id = 1;

  v_per_badge := coalesce(v_per_badge, 5);
  v_days := coalesce(v_days, 30);

  insert into public.user_referrals (
    referrer_user_id,
    referred_user_id,
    referral_code_used,
    device_hash
  )
  values (
    v_referrer.user_id,
    v_uid,
    v_code,
    v_dev_hash
  );

  update public.user_verification_records
  set
    referred_by_user_id = v_referrer.user_id,
    referred_by_code = v_code,
    referred_at = now(),
    updated_at = now()
  where user_id = v_uid;

  v_new_count := v_referrer.referrals_count + 1;
  v_new_expires := v_referrer.badge_expires_at;

  if mod(v_new_count, v_per_badge) = 0 then
    v_milestone_reached := true;
    v_new_expires := greatest(coalesce(v_referrer.badge_expires_at, now()), now()) + make_interval(days => v_days);
  end if;

  update public.user_verification_records
  set
    referrals_count = v_new_count,
    badge_expires_at = v_new_expires,
    badge_override = case
      when v_milestone_reached and badge_override = 'gray' then 'auto'
      else badge_override
    end,
    updated_at = now()
  where user_id = v_referrer.user_id
  returning * into v_referrer;

  v_in_cycle := mod(v_new_count, v_per_badge);
  if v_milestone_reached then
    v_notif_title := 'مبارك! حصلت على علامة التوثيق الزرقاء ☑️✨';
    v_notif_body := format(
      'أتممت %s دعوات بنجاح! تم تفعيل علامة التوثيق الزرقاء لحسابك لمدة %s يوماً وتظهر الآن بجانب اسمك في خواطر الخير.',
      v_per_badge,
      v_days
    );
    v_notif_tag := 'referral_milestone:' || v_referrer.user_id::text || ':' || v_new_count::text;
  else
    v_notif_title := 'انضم صديق جديد برمز دعوتك 🤝✨';
    v_notif_body := format(
      'تم احتساب دعوة جديدة لك بنجاح (%s/%s). متبقٍ %s للحصول على علامة التوثيق الزرقاء لمدة %s يوماً.',
      v_in_cycle,
      v_per_badge,
      case
        when (v_per_badge - v_in_cycle) = 1 then 'دعوة واحدة'
        when (v_per_badge - v_in_cycle) = 2 then 'دعوتان'
        else (v_per_badge - v_in_cycle)::text || ' دعوات'
      end,
      v_days
    );
    v_notif_tag := 'referral_progress:' || v_referrer.user_id::text || ':' || v_new_count::text;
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
  )
  values (
    v_notif_title,
    v_notif_body,
    'interactive',
    v_referrer.user_id,
    'open_route',
    'settings_account',
    'عرض التوثيق والدعوات',
    v_notif_tag,
    'none',
    true,
    now() + interval '15 days'
  );

  return public.ensure_my_verification_profile();
end;
$function$;

revoke all on function public.redeem_referral_code(text, text) from public, anon;
grant execute on function public.redeem_referral_code(text, text) to authenticated;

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
    public._compute_effective_badge(uvr.badge_override, uvr.badge_expires_at) as badge_status
  from public.user_verification_records uvr
  where p_user_ids is not null
    and uvr.user_id = any(p_user_ids);
$function$;

revoke all on function public.get_community_author_badges(uuid[]) from public;
grant execute on function public.get_community_author_badges(uuid[]) to anon, authenticated;

commit;
