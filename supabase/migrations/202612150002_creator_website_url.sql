begin;

alter table public.featured_creators
  add column if not exists website_url text;

commit;
