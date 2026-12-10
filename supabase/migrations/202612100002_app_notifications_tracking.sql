begin;

alter table public.app_notifications
  add column if not exists clicks_count integer not null default 0 check (clicks_count >= 0),
  add column if not exists completions_count integer not null default 0 check (completions_count >= 0);

create or replace function public.track_app_notification_event(
  p_notification_id uuid,
  p_event_type text
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if p_notification_id is null then
    return;
  end if;

  if p_event_type = 'click' then
    update public.app_notifications
    set clicks_count = clicks_count + 1
    where id = p_notification_id
      and is_active = true;
  elsif p_event_type = 'complete' then
    update public.app_notifications
    set completions_count = completions_count + 1
    where id = p_notification_id
      and is_active = true;
  else
    raise exception 'INVALID_EVENT_TYPE' using errcode = '22023';
  end if;
end;
$function$;

revoke all on function public.track_app_notification_event(uuid, text) from public;
grant execute on function public.track_app_notification_event(uuid, text) to anon, authenticated;

commit;
