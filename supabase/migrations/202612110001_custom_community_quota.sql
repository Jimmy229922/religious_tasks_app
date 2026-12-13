alter table public.community_profiles
  add column if not exists monthly_post_limit integer not null default 5;

alter table public.community_profiles
  drop constraint if exists community_profiles_monthly_post_limit_check;

alter table public.community_profiles
  add constraint community_profiles_monthly_post_limit_check
  check (monthly_post_limit >= 0 and monthly_post_limit <= 1000);

create or replace function public.get_my_community_quota()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := public._require_verified_google_uid();
  v_name text;
  v_limit integer := 5;
  v_used integer;
begin
  select display_name, coalesce(monthly_post_limit, 5)
  into v_name, v_limit
  from public.community_profiles
  where user_id = v_uid;

  v_limit := coalesce(v_limit, 5);

  select count(*)::integer
  into v_used
  from public.community_posts
  where author_id = v_uid
    and status in ('pending', 'approved')
    and created_at >= now() - interval '30 days';

  return jsonb_build_object(
    'display_name', v_name,
    'used_posts', v_used,
    'max_posts', v_limit,
    'remaining_posts', greatest(0, v_limit - v_used)
  );
end;
$function$;

revoke all on function public.get_my_community_quota() from public, anon;
grant execute on function public.get_my_community_quota() to authenticated;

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
  v_limit integer := 5;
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

  select display_name, coalesce(monthly_post_limit, 5)
  into v_name, v_limit
  from public.community_profiles
  where user_id = v_uid;

  if v_name is null or char_length(btrim(v_name)) < 2 then
    raise exception 'DISPLAY_NAME_REQUIRED' using errcode = '22023';
  end if;

  v_limit := coalesce(v_limit, 5);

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

  if v_used >= v_limit then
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
