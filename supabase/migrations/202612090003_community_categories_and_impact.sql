alter table public.community_posts
  add column if not exists category text not null default 'thought';

alter table public.community_posts
  drop constraint if exists community_posts_category_check;

alter table public.community_posts
  add constraint community_posts_category_check
  check (category in ('thought', 'dua', 'ayah'));

drop function if exists public.create_community_post(text);
drop function if exists public.create_community_post(text, text);

create or replace function public.create_community_post(
  p_content text,
  p_category text default 'thought'
)
returns public.community_posts
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_clean text := btrim(coalesce(p_content, ''));
  v_category text := coalesce(nullif(btrim(p_category), ''), 'thought');
  v_name text;
  v_used integer;
  v_last_created timestamptz;
  v_inserted public.community_posts;
begin
  if char_length(v_clean) < 5 or char_length(v_clean) > 600 then
    raise exception 'INVALID_POST_CONTENT' using errcode = '22023';
  end if;

  if v_category not in ('thought', 'dua', 'ayah') then
    raise exception 'INVALID_POST_CATEGORY' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtext(v_uid::text));

  select display_name
  into v_name
  from public.community_profiles
  where user_id = v_uid;

  if v_name is null or char_length(btrim(v_name)) < 2 then
    raise exception 'DISPLAY_NAME_REQUIRED' using errcode = '22023';
  end if;

  select max(created_at)
  into v_last_created
  from public.community_posts
  where author_id = v_uid;

  if v_last_created is not null and v_last_created > now() - interval '20 seconds' then
    raise exception 'POST_COOLDOWN' using errcode = '22023';
  end if;

  select count(*)::integer
  into v_used
  from public.community_posts
  where author_id = v_uid
    and status in ('pending', 'approved')
    and created_at >= now() - interval '30 days';

  if v_used >= 5 then
    raise exception 'MONTHLY_LIMIT_REACHED' using errcode = '22023';
  end if;

  insert into public.community_posts (author_id, author_name, content, category, status)
  values (v_uid, v_name, v_clean, v_category, 'pending')
  returning * into v_inserted;

  return v_inserted;
end;
$function$;

revoke all on function public.create_community_post(text, text) from public, anon;
grant execute on function public.create_community_post(text, text) to authenticated;

create or replace function public.get_my_community_impact()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_posts_count integer := 0;
  v_reactions_count integer := 0;
begin
  if v_uid is null then
    return jsonb_build_object(
      'approved_posts_count', 0,
      'total_reactions_received', 0
    );
  end if;

  select
    count(*)::integer,
    coalesce(sum(likes_count), 0)::integer
  into v_posts_count, v_reactions_count
  from public.community_posts
  where author_id = v_uid
    and status = 'approved'
    and deleted_at is null;

  return jsonb_build_object(
    'approved_posts_count', v_posts_count,
    'total_reactions_received', v_reactions_count
  );
end;
$function$;

revoke all on function public.get_my_community_impact() from public, anon;
grant execute on function public.get_my_community_impact() to authenticated;

alter table public.global_challenges
  add column if not exists participants_count integer not null default 0;

update public.global_challenges
set participants_count = (
  select count(*)::integer
  from public.global_challenge_rate_limits
)
where id = 'tasbih_challenge';

drop function if exists public.increment_challenge(integer);

create function public.increment_challenge(amount integer)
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

  return updated_count;
end;
$function$;

revoke all on function public.increment_challenge(integer) from public, anon;
grant execute on function public.increment_challenge(integer) to authenticated;
