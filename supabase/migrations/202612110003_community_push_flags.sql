begin;

alter table public.community_posts
  add column if not exists approval_push_sent boolean not null default false,
  add column if not exists notified_likes_milestone integer not null default 0;

commit;
