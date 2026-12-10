begin;

alter table public.app_notifications
  alter column expires_at set default (now() + interval '15 days');

update public.app_notifications
set expires_at = created_at + interval '15 days'
where expires_at is null;

commit;
