begin;

create or replace function public._auto_disqualify_banned_from_contests()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_is_banned boolean := coalesce(new.is_permanently_banned, false)
    or (new.spam_ban_until is not null and new.spam_ban_until > now());
  v_affected_ids uuid[];
begin
  if not v_is_banned then
    return new;
  end if;

  with updated as (
    update public.garden_contest_participants p
    set status = 'disqualified'
    from public.garden_contests c
    where p.contest_id = c.id
      and p.user_id = new.user_id
      and p.status = 'approved'
      and c.status in ('registration', 'active')
    returning p.contest_id
  )
  select array_agg(distinct contest_id) into v_affected_ids
  from updated;

  if v_affected_ids is not null and array_length(v_affected_ids, 1) > 0 then
    update public.garden_contests
    set live_revision = live_revision + 1,
        updated_at = now()
    where id = any(v_affected_ids);
  end if;

  return new;
end;
$$;

drop trigger if exists trg_garden_ban_dq_contest on public.user_dhikr_gardens;
create trigger trg_garden_ban_dq_contest
  after update of spam_ban_until, is_permanently_banned
  on public.user_dhikr_gardens
  for each row
  execute function public._auto_disqualify_banned_from_contests();

commit;
