create table if not exists public.app_push_tokens (
  token text primary key,
  user_id uuid null references auth.users(id) on delete set null,
  platform text not null default 'android',
  updated_at timestamptz not null default now()
);

create index if not exists app_push_tokens_user_id_idx
  on public.app_push_tokens (user_id)
  where user_id is not null;

alter table public.app_push_tokens enable row level security;
alter table public.app_push_tokens force row level security;

revoke all on table public.app_push_tokens from public, anon, authenticated;

create or replace function public.upsert_push_token(
  p_token text,
  p_platform text default 'android'
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_clean text := btrim(coalesce(p_token, ''));
  v_platform text := coalesce(nullif(btrim(p_platform), ''), 'android');
  v_uid uuid := auth.uid();
begin
  if char_length(v_clean) < 20 or char_length(v_clean) > 512 then
    raise exception 'INVALID_PUSH_TOKEN' using errcode = '22023';
  end if;

  insert into public.app_push_tokens (token, user_id, platform, updated_at)
  values (v_clean, v_uid, v_platform, now())
  on conflict (token) do update
  set user_id = excluded.user_id,
      platform = excluded.platform,
      updated_at = now();
end;
$function$;

revoke all on function public.upsert_push_token(text, text) from public;
grant execute on function public.upsert_push_token(text, text) to anon, authenticated;
