begin;

alter table public.community_posts
  add column if not exists is_pinned boolean not null default false,
  add column if not exists pinned_at timestamptz;

create index if not exists idx_community_posts_feed_pinned
  on public.community_posts (is_pinned desc, pinned_at desc nulls last, approved_at desc)
  where status = 'approved' and deleted_at is null;

create or replace function public._handle_community_post_moderation()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  new.is_pinned := coalesce(new.is_pinned, false);

  if new.deleted_at is not null or new.status = 'rejected' then
    new.is_pinned := false;
    new.pinned_at := null;
  end if;

  if new.status = 'approved' then
    if tg_op = 'INSERT' or old.status is distinct from 'approved' or new.approved_at is null then
      new.approved_at := coalesce(new.approved_at, now());
      new.expires_at := coalesce(new.expires_at, new.approved_at + interval '30 days');
    elsif new.expires_at is null then
      new.expires_at := new.approved_at + interval '30 days';
    end if;
    new.rejection_reason := null;

    if new.is_pinned then
      if tg_op = 'INSERT'
        or old.is_pinned is distinct from true
        or old.status is distinct from 'approved'
        or new.pinned_at is null then
        new.pinned_at := coalesce(new.pinned_at, now());
      end if;
    else
      new.pinned_at := null;
    end if;
  else
    new.approved_at := null;
    new.expires_at := null;
    if not new.is_pinned then
      new.pinned_at := null;
    end if;
  end if;

  return new;
end;
$function$;

commit;
