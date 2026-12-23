begin;

create table if not exists public.app_notification_events (
  notification_id uuid not null references public.app_notifications(id) on delete cascade,
  event_type text not null check (event_type in ('click', 'complete')),
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (notification_id, event_type, user_id)
);

alter table public.app_notification_events enable row level security;
alter table public.app_notification_events force row level security;
revoke all on table public.app_notification_events from public, anon, authenticated;

create or replace function public.track_app_notification_event(
  p_notification_id uuid,
  p_event_type text
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_inserted integer := 0;
begin
  if p_notification_id is null then
    return;
  end if;

  if p_event_type not in ('click', 'complete') then
    raise exception 'INVALID_EVENT_TYPE' using errcode = '22023';
  end if;

  if not exists (
    select 1
    from public.app_notifications
    where id = p_notification_id
      and is_active = true
  ) then
    return;
  end if;

  if v_uid is not null then
    insert into public.app_notification_events (notification_id, event_type, user_id)
    values (p_notification_id, p_event_type, v_uid)
    on conflict do nothing;
    get diagnostics v_inserted = row_count;
    if v_inserted = 0 then
      return;
    end if;
  end if;

  if p_event_type = 'click' then
    update public.app_notifications
    set clicks_count = clicks_count + 1
    where id = p_notification_id
      and is_active = true;
  else
    update public.app_notifications
    set completions_count = completions_count + 1
    where id = p_notification_id
      and is_active = true;
  end if;
end;
$function$;

revoke all on function public.track_app_notification_event(uuid, text) from public;
grant execute on function public.track_app_notification_event(uuid, text) to anon, authenticated;

commit;
