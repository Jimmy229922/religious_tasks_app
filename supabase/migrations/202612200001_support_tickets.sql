begin;

create table if not exists public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  short_id text not null unique default lower(left(replace(gen_random_uuid()::text, '-', ''), 8)),
  user_id uuid not null references auth.users(id) on delete cascade,
  user_name text not null default 'مستخدم',
  user_email text not null default '',
  category text not null check (category in ('suggestion', 'bug', 'question')),
  subject text not null check (char_length(btrim(subject)) between 3 and 120),
  message text not null check (char_length(btrim(message)) between 10 and 1500),
  app_version text not null default '',
  device_model text not null default '',
  os_version text not null default '',
  status text not null default 'pending' check (status in ('pending', 'replied', 'closed')),
  admin_reply text,
  replied_at timestamptz,
  closed_at timestamptz,
  telegram_message_id bigint,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists idx_support_tickets_one_open_per_user
  on public.support_tickets (user_id)
  where status = 'pending';

create index if not exists idx_support_tickets_user_created
  on public.support_tickets (user_id, created_at desc);

create index if not exists idx_support_tickets_status_created
  on public.support_tickets (status, created_at desc);

alter table public.support_tickets enable row level security;
alter table public.support_tickets force row level security;
revoke all on table public.support_tickets from public, anon, authenticated;
grant select on table public.support_tickets to authenticated;

drop policy if exists support_tickets_read_own on public.support_tickets;
create policy support_tickets_read_own
  on public.support_tickets
  for select
  to authenticated
  using (user_id = (select auth.uid()));

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'support_tickets'
  ) then
    alter publication supabase_realtime add table public.support_tickets;
  end if;
end
$$;

create or replace function public.submit_support_ticket(
  p_category text,
  p_subject text,
  p_message text,
  p_app_version text default '',
  p_device_model text default '',
  p_os_version text default '',
  p_verified_user_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_claims_raw text := nullif(current_setting('request.jwt.claims', true), '');
  v_role text := coalesce(
    nullif(current_setting('request.jwt.claim.role', true), ''),
    case
      when v_claims_raw is not null and left(btrim(v_claims_raw), 1) = '{'
        then nullif((v_claims_raw::jsonb ->> 'role'), '')
      else null
    end,
    nullif(auth.role(), ''),
    ''
  );
  v_uid uuid;
  v_category text := lower(btrim(coalesce(p_category, '')));
  v_subject text := left(btrim(coalesce(p_subject, '')), 120);
  v_message text := left(btrim(coalesce(p_message, '')), 1500);
  v_app_version text := left(btrim(coalesce(p_app_version, '')), 48);
  v_device_model text := left(btrim(coalesce(p_device_model, '')), 80);
  v_os_version text := left(btrim(coalesce(p_os_version, '')), 64);
  v_user_email text := '';
  v_user_name text := '';
  v_inserted public.support_tickets;
begin
  if v_role = 'service_role' then
    v_uid := p_verified_user_id;
    if v_uid is null then
      raise exception 'AUTH_REQUIRED' using errcode = '42501';
    end if;
    if not exists (
      select 1
      from auth.users as u
      where u.id = v_uid
        and u.email_confirmed_at is not null
        and exists (
          select 1
          from auth.identities as i
          where i.user_id = v_uid
            and i.provider = 'google'
        )
    ) then
      raise exception 'GOOGLE_IDENTITY_REQUIRED' using errcode = '42501';
    end if;
  else
    v_uid := public._require_verified_google_uid();
  end if;

  if v_category not in ('suggestion', 'bug', 'question') then
    raise exception 'INVALID_SUPPORT_CATEGORY' using errcode = '22023';
  end if;

  if char_length(v_subject) < 3 or char_length(v_subject) > 120 then
    raise exception 'INVALID_SUPPORT_SUBJECT' using errcode = '22023';
  end if;

  if char_length(v_message) < 10 or char_length(v_message) > 1500 then
    raise exception 'INVALID_SUPPORT_MESSAGE' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtext('support:' || v_uid::text));

  if exists (
    select 1
    from public.support_tickets
    where user_id = v_uid
      and status = 'pending'
  ) then
    raise exception 'OPEN_TICKET_EXISTS' using errcode = '23505';
  end if;

  select
    coalesce(u.email, ''),
    coalesce(
      nullif(btrim(cp.display_name), ''),
      nullif(btrim(vr.display_name), ''),
      nullif(btrim(u.raw_user_meta_data ->> 'full_name'), ''),
      nullif(btrim(u.raw_user_meta_data ->> 'name'), ''),
      'مستخدم'
    )
  into v_user_email, v_user_name
  from auth.users as u
  left join public.community_profiles as cp on cp.user_id = u.id
  left join public.user_verification_records as vr on vr.user_id = u.id
  where u.id = v_uid;

  insert into public.support_tickets (
    user_id,
    user_name,
    user_email,
    category,
    subject,
    message,
    app_version,
    device_model,
    os_version,
    status
  )
  values (
    v_uid,
    left(coalesce(nullif(v_user_name, ''), 'مستخدم'), 80),
    left(coalesce(v_user_email, ''), 160),
    v_category,
    v_subject,
    v_message,
    v_app_version,
    v_device_model,
    v_os_version,
    'pending'
  )
  returning * into v_inserted;

  return jsonb_build_object(
    'id', v_inserted.id,
    'short_id', v_inserted.short_id,
    'user_id', v_inserted.user_id,
    'user_name', v_inserted.user_name,
    'user_email', v_inserted.user_email,
    'category', v_inserted.category,
    'subject', v_inserted.subject,
    'message', v_inserted.message,
    'app_version', v_inserted.app_version,
    'device_model', v_inserted.device_model,
    'os_version', v_inserted.os_version,
    'status', v_inserted.status,
    'admin_reply', v_inserted.admin_reply,
    'replied_at', v_inserted.replied_at,
    'closed_at', v_inserted.closed_at,
    'created_at', v_inserted.created_at,
    'updated_at', v_inserted.updated_at
  );
end;
$function$;

revoke all on function public.submit_support_ticket(
  text, text, text, text, text, text, uuid
) from public, anon;
grant execute on function public.submit_support_ticket(
  text, text, text, text, text, text, uuid
) to authenticated, service_role;

commit;
