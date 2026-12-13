begin;

create table if not exists public.shared_dhikr_circles (
  id uuid primary key default gen_random_uuid(),
  share_code text not null unique,
  title text not null check (char_length(trim(title)) between 3 and 80),
  dhikr_phrase text not null check (char_length(trim(dhikr_phrase)) between 2 and 160),
  intention_text text not null default '' check (char_length(intention_text) <= 120),
  creator_name text not null default 'فاعل خير' check (char_length(trim(creator_name)) between 2 and 40),
  creator_device_id text not null default '',
  creator_user_id uuid references auth.users(id) on delete set null,
  target_count bigint not null default 1000 check (target_count between 33 and 1000000),
  current_count bigint not null default 0 check (current_count >= 0),
  participants_count integer not null default 1 check (participants_count >= 1),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_shared_dhikr_circles_code
  on public.shared_dhikr_circles (share_code);

alter table public.shared_dhikr_circles enable row level security;
alter table public.shared_dhikr_circles force row level security;
revoke all on table public.shared_dhikr_circles from public, anon, authenticated;

create table if not exists public.shared_dhikr_participants (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.shared_dhikr_circles(id) on delete cascade,
  device_id text not null,
  contributed_count bigint not null default 0 check (contributed_count >= 0),
  joined_at timestamptz not null default now(),
  last_contributed_at timestamptz not null default now(),
  unique (circle_id, device_id)
);

create index if not exists idx_shared_dhikr_participants_circle
  on public.shared_dhikr_participants (circle_id);

alter table public.shared_dhikr_participants enable row level security;
alter table public.shared_dhikr_participants force row level security;
revoke all on table public.shared_dhikr_participants from public, anon, authenticated;

create or replace function public._generate_circle_share_code()
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_chars constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_code text := '';
  v_idx integer;
  v_attempt integer := 0;
begin
  loop
    v_attempt := v_attempt + 1;
    v_code := 'ZKR';
    for v_idx in 1..5 loop
      v_code := v_code || substr(v_chars, 1 + floor(random() * length(v_chars))::integer, 1);
    end loop;
    if not exists (select 1 from public.shared_dhikr_circles where share_code = v_code) then
      return v_code;
    end if;
    if v_attempt >= 25 then
      return 'ZKR' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));
    end if;
  end loop;
end;
$$;

create or replace function public._serialize_shared_dhikr_circle(p_row public.shared_dhikr_circles)
returns jsonb
language sql
stable
set search_path = public
as $$
  select jsonb_build_object(
    'id', p_row.id,
    'share_code', p_row.share_code,
    'title', p_row.title,
    'dhikr_phrase', p_row.dhikr_phrase,
    'intention_text', p_row.intention_text,
    'creator_name', p_row.creator_name,
    'target_count', p_row.target_count,
    'current_count', p_row.current_count,
    'participants_count', p_row.participants_count,
    'is_active', p_row.is_active,
    'created_at', p_row.created_at,
    'updated_at', p_row.updated_at
  );
$$;

create or replace function public.create_shared_dhikr_circle(
  p_title text,
  p_dhikr_phrase text,
  p_intention_text text default '',
  p_creator_name text default 'فاعل خير',
  p_target_count bigint default 1000,
  p_device_id text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_title text := trim(coalesce(p_title, ''));
  v_phrase text := trim(coalesce(p_dhikr_phrase, ''));
  v_intention text := trim(coalesce(p_intention_text, ''));
  v_creator text := trim(coalesce(p_creator_name, ''));
  v_device text := trim(coalesce(p_device_id, ''));
  v_target bigint := greatest(33, least(coalesce(p_target_count, 1000), 1000000));
  v_code text;
  v_row public.shared_dhikr_circles;
begin
  if char_length(v_title) < 3 or char_length(v_title) > 80 then
    raise exception 'عنوان الحلقة يجب أن يكون بين ٣ و ٨٠ حرفاً.';
  end if;
  if char_length(v_phrase) < 2 or char_length(v_phrase) > 160 then
    raise exception 'صيغة الذكر يجب أن تكون بين حرفين و ١٦٠ حرفاً.';
  end if;
  if char_length(v_intention) > 120 then
    raise exception 'نص النية أو الإهداء يجب ألا يتجاوز ١٢٠ حرفاً.';
  end if;
  if char_length(v_creator) < 2 then
    v_creator := 'فاعل خير';
  elsif char_length(v_creator) > 40 then
    v_creator := left(v_creator, 40);
  end if;
  if v_device = '' then
    v_device := 'anon-' || gen_random_uuid()::text;
  end if;

  v_code := public._generate_circle_share_code();

  insert into public.shared_dhikr_circles (
    share_code,
    title,
    dhikr_phrase,
    intention_text,
    creator_name,
    creator_device_id,
    creator_user_id,
    target_count,
    current_count,
    participants_count
  ) values (
    v_code,
    v_title,
    v_phrase,
    v_intention,
    v_creator,
    v_device,
    auth.uid(),
    v_target,
    0,
    1
  )
  returning * into v_row;

  insert into public.shared_dhikr_participants (circle_id, device_id, contributed_count)
  values (v_row.id, v_device, 0)
  on conflict (circle_id, device_id) do nothing;

  return public._serialize_shared_dhikr_circle(v_row);
end;
$$;

create or replace function public.get_shared_dhikr_circle(p_share_code text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_code text := upper(regexp_replace(trim(coalesce(p_share_code, '')), '[^A-Za-z0-9]', '', 'g'));
  v_row public.shared_dhikr_circles;
begin
  if char_length(v_code) < 4 then
    raise exception 'يرجى إدخال كود حلقة صحيح.';
  end if;

  select * into v_row
  from public.shared_dhikr_circles
  where share_code = v_code and is_active = true
  limit 1;

  if not found then
    raise exception 'لم يتم العثور على حلقة بهذا الكود.';
  end if;

  return public._serialize_shared_dhikr_circle(v_row);
end;
$$;

create or replace function public.contribute_shared_dhikr_circle(
  p_share_code text,
  p_device_id text default '',
  p_increment integer default 1
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_code text := upper(regexp_replace(trim(coalesce(p_share_code, '')), '[^A-Za-z0-9]', '', 'g'));
  v_device text := trim(coalesce(p_device_id, ''));
  v_inc integer := greatest(1, least(coalesce(p_increment, 1), 100));
  v_row public.shared_dhikr_circles;
  v_is_new_participant boolean := false;
begin
  if char_length(v_code) < 4 then
    raise exception 'كود الحلقة غير صالح.';
  end if;
  if v_device = '' then
    v_device := 'anon-' || gen_random_uuid()::text;
  end if;

  select * into v_row
  from public.shared_dhikr_circles
  where share_code = v_code and is_active = true
  for update;

  if not found then
    raise exception 'لم يتم العثور على هذه الحلقة.';
  end if;

  insert into public.shared_dhikr_participants (circle_id, device_id, contributed_count, last_contributed_at)
  values (v_row.id, v_device, v_inc, now())
  on conflict (circle_id, device_id) do nothing;

  if found then
    v_is_new_participant := true;
  else
    update public.shared_dhikr_participants
    set contributed_count = contributed_count + v_inc,
        last_contributed_at = now()
    where circle_id = v_row.id and device_id = v_device;
  end if;

  update public.shared_dhikr_circles
  set current_count = current_count + v_inc,
      participants_count = participants_count + (case when v_is_new_participant then 1 else 0 end),
      updated_at = now()
  where id = v_row.id
  returning * into v_row;

  return public._serialize_shared_dhikr_circle(v_row);
end;
$$;

revoke all on function public._generate_circle_share_code() from public, anon, authenticated;
revoke all on function public._serialize_shared_dhikr_circle(public.shared_dhikr_circles) from public, anon, authenticated;

grant execute on function public.create_shared_dhikr_circle(text, text, text, text, bigint, text) to anon, authenticated;
grant execute on function public.get_shared_dhikr_circle(text) to anon, authenticated;
grant execute on function public.contribute_shared_dhikr_circle(text, text, integer) to anon, authenticated;

commit;
