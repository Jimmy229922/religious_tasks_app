begin;

create table if not exists public.app_seasonal_campaigns (
  id text primary key,
  is_active boolean not null default true,
  starts_at timestamptz not null,
  expires_at timestamptz not null,
  hijri_title text not null,
  gregorian_date text not null,
  night_note text not null default '',
  verse_text text not null default '',
  verse_source text not null default '',
  share_caption text not null,
  image_url text,
  views_count integer not null default 0 check (views_count >= 0),
  shares_count integer not null default 0 check (shares_count >= 0),
  created_at timestamptz not null default now()
);

alter table public.app_seasonal_campaigns
  add column if not exists views_count integer not null default 0 check (views_count >= 0),
  add column if not exists shares_count integer not null default 0 check (shares_count >= 0);

alter table public.app_seasonal_campaigns enable row level security;
alter table public.app_seasonal_campaigns force row level security;
revoke all on table public.app_seasonal_campaigns from public, anon, authenticated;
grant select on table public.app_seasonal_campaigns to anon, authenticated;

drop policy if exists app_seasonal_campaigns_read_active on public.app_seasonal_campaigns;
create policy app_seasonal_campaigns_read_active
  on public.app_seasonal_campaigns
  for select
  to anon, authenticated
  using (
    is_active = true
    and now() >= starts_at
    and now() <= expires_at
  );

insert into public.app_seasonal_campaigns (
  id,
  is_active,
  starts_at,
  expires_at,
  hijri_title,
  gregorian_date,
  night_note,
  verse_text,
  verse_source,
  share_caption,
  image_url
) values (
  'rajab_1448_night_1',
  true,
  '2026-12-09T00:00:00+02:00',
  '2026-12-09T23:59:59+02:00',
  '١ رجب ١٤٤٨ هـ',
  'الخميس ١٠ ديسمبر ٢٠٢٦ م',
  'اللهم بارك لنا في رجب',
  '',
  '',
  E'🌙 تبدأ الليلة أول ليلة من شهر رجب المبارك (١ رجب ١٤٤٨ هـ) من مغرب الأربعاء ٩ ديسمبر حتى فجر الخميس ١٠ ديسمبر.\n\n📖 قال الله تعالى: ﴿ إِنَّ عِدَّةَ الشُّهُورِ عِندَ اللَّهِ اثْنَا عَشَرَ شَهْرًا فِي كِتَابِ اللَّهِ يَوْمَ خَلَقَ السَّمَاوَاتِ وَالْأَرْضَ مِنْهَا أَرْبَعَةٌ حُرُمٌ ۚ ذَٰلِكَ الدِّينُ الْقَيِّمُ ۚ فَلَا تَظْلِمُوا فِيهِنَّ أَنفُسَكُمْ ﴾ [سورة التوبة: ٣٦]\n\n✨ شهر رجب من الأشهر الحُرُم؛ فالذنب فيه أعظم حرمة، والأجر والعمل الصالح فيه عظيم، فاغتنموه بالدعاء والذكر والاستغفار وصلة الرحم وتلاوة القرآن.\n\n🤲 اللهم بارك لنا في رجب وشعبان وبلّغنا رمضان لا فاقدين ولا مفقودين.\n\n🌿 الدال على الخير كفاعله — عبر تطبيق رفيق المسلم',
  null
)
on conflict (id) do update set
  is_active = excluded.is_active,
  starts_at = excluded.starts_at,
  expires_at = excluded.expires_at,
  hijri_title = excluded.hijri_title,
  gregorian_date = excluded.gregorian_date,
  night_note = excluded.night_note,
  verse_text = excluded.verse_text,
  verse_source = excluded.verse_source,
  share_caption = excluded.share_caption,
  image_url = excluded.image_url;

create or replace function public.track_seasonal_campaign_event(
  p_campaign_id text,
  p_event_type text
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if p_campaign_id is null or char_length(btrim(p_campaign_id)) = 0 then
    return;
  end if;

  if p_event_type = 'view' then
    update public.app_seasonal_campaigns
    set views_count = views_count + 1
    where id = p_campaign_id
      and is_active = true;
  elsif p_event_type = 'share' then
    update public.app_seasonal_campaigns
    set shares_count = shares_count + 1
    where id = p_campaign_id
      and is_active = true;
  else
    raise exception 'INVALID_EVENT_TYPE' using errcode = '22023';
  end if;
end;
$function$;

revoke all on function public.track_seasonal_campaign_event(text, text) from public;
grant execute on function public.track_seasonal_campaign_event(text, text) to anon, authenticated;

commit;
