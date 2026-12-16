import { callTelegram, escapeHtml, supabaseRest } from './helpers.ts';

const PLATFORM_LABELS: Record<string, string> = {
  youtube: 'يوتيوب ▶️',
  facebook: 'فيسبوك 📘',
  tiktok: 'تيك توك 🎵',
  instagram: 'إنستغرام 📸',
  telegram: 'تليجرام ✈️',
  other: 'رابط مرئي 🔗',
};

const PAGE_SIZE = 6;

export function detectVideoPlatform(rawUrl: string): string {
  try {
    const host = new URL(rawUrl).hostname.toLowerCase();
    if (host.includes('youtube.com') || host.includes('youtu.be')) {
      return 'youtube';
    }
    if (host.includes('tiktok.com')) return 'tiktok';
    if (
      host.includes('facebook.com') ||
      host.includes('fb.watch') ||
      host.includes('fb.com')
    ) {
      return 'facebook';
    }
    if (host.includes('instagram.com') || host.includes('instagr.am')) {
      return 'instagram';
    }
    if (host.includes('t.me') || host.includes('telegram.me')) {
      return 'telegram';
    }
    return 'other';
  } catch (_) {
    return 'other';
  }
}

export function extractYouTubeId(rawUrl: string): string | null {
  try {
    const uri = new URL(rawUrl);
    const host = uri.hostname.toLowerCase();
    if (host.includes('youtu.be')) {
      const id = uri.pathname.replace(/^\/+/, '').split('/')[0] ?? '';
      return /^[A-Za-z0-9_-]{6,20}$/.test(id) ? id : null;
    }
    if (host.includes('youtube.com')) {
      const v = uri.searchParams.get('v') ?? '';
      if (/^[A-Za-z0-9_-]{6,20}$/.test(v)) return v;
      const parts = uri.pathname.split('/').filter((p) => p.length > 0);
      if (
        parts.length >= 2 &&
        (parts[0] === 'shorts' || parts[0] === 'embed' || parts[0] === 'live')
      ) {
        const id = parts[1];
        return /^[A-Za-z0-9_-]{6,20}$/.test(id) ? id : null;
      }
    }
  } catch (_) {}
  return null;
}

function decodeHtmlEntities(input: string): string {
  return input
    .replace(/&#x([0-9a-fA-F]+);/gi, (_, hex) => {
      const cp = Number.parseInt(hex, 16);
      return Number.isFinite(cp) && cp > 0 && cp <= 0x10ffff
        ? String.fromCodePoint(cp)
        : '';
    })
    .replace(/&#([0-9]+);/g, (_, dec) => {
      const cp = Number.parseInt(dec, 10);
      return Number.isFinite(cp) && cp > 0 && cp <= 0x10ffff
        ? String.fromCodePoint(cp)
        : '';
    })
    .replace(/&nbsp;/gi, ' ')
    .replace(/&middot;/gi, '·')
    .replace(/&amp;/g, '&')
    .replace(/&quot;/g, '"')
    .replace(/&apos;/gi, "'")
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/[\u200E\u200F]/g, '')
    .replace(/\s+/g, ' ')
    .trim();
}

function cleanFetchedTitle(raw: string | null, platform: string): string | undefined {
  if (!raw) return undefined;
  let cleaned = raw.trim();
  if (platform === 'facebook') {
    cleaned = cleaned.replace(/\s*\|\s*Facebook\s*$/i, '').trim();
    const parts = cleaned.split('|').map((p) => p.trim()).filter((p) => p.length > 0);
    if (parts.length >= 2 && /(مشاهدة|تفاعل|views|reactions)/i.test(parts[0])) {
      cleaned = parts.slice(1).join(' | ').trim();
    }
  } else if (platform === 'instagram') {
    cleaned = cleaned.replace(/\s*\|\s*Instagram\s*$/i, '').trim();
  }
  const blocked = [
    'facebook',
    'log in to facebook',
    'log into facebook',
    'تسجيل الدخول إلى فيسبوك',
    'instagram',
    'tiktok',
    'watch',
  ];
  if (cleaned.length < 2 || blocked.includes(cleaned.toLowerCase())) {
    return undefined;
  }
  return cleaned.slice(0, 175);
}

function extractMetaContent(html: string, key: string): string | null {
  const patterns = [
    new RegExp(
      `<meta[^>]+(?:property|name)=["']${key}["'][^>]+content=["']([^"']+)["']`,
      'i',
    ),
    new RegExp(
      `<meta[^>]+content=["']([^"']+)["'][^>]+(?:property|name)=["']${key}["']`,
      'i',
    ),
  ];
  for (const re of patterns) {
    const match = html.match(re);
    if (match && match[1]) {
      return decodeHtmlEntities(match[1]);
    }
  }
  return null;
}

async function fetchJsonSafe(url: string): Promise<Record<string, unknown> | null> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 4500);
  try {
    const res = await fetch(url, {
      signal: controller.signal,
      headers: {
        'User-Agent': 'Mozilla/5.0 (compatible; RafiqAlMuslimBot/1.0)',
      },
    });
    if (!res.ok) return null;
    return (await res.json()) as Record<string, unknown>;
  } catch (_) {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

async function fetchVideoAutoMetadata(
  videoUrl: string,
  platform: string,
): Promise<{ title?: string; thumbnailUrl?: string }> {
  const result: { title?: string; thumbnailUrl?: string } = {};
  const ytId = platform === 'youtube' ? extractYouTubeId(videoUrl) : null;

  if (ytId) {
    result.thumbnailUrl = `https://i.ytimg.com/vi/${ytId}/hqdefault.jpg`;
    const ytData = await fetchJsonSafe(
      `https://www.youtube.com/oembed?url=${encodeURIComponent(videoUrl)}&format=json`,
    );
    if (ytData) {
      const title = String(ytData.title ?? '').trim();
      const thumb = String(ytData.thumbnail_url ?? '').trim();
      if (title.length >= 2) result.title = title.slice(0, 175);
      if (thumb.startsWith('https://')) result.thumbnailUrl = thumb;
    }
    return result;
  }

  if (platform === 'tiktok') {
    const ttData = await fetchJsonSafe(
      `https://www.tiktok.com/oembed?url=${encodeURIComponent(videoUrl)}`,
    );
    if (ttData) {
      const title = String(ttData.title ?? '').trim();
      const thumb = String(ttData.thumbnail_url ?? '').trim();
      if (title.length >= 2) result.title = title.slice(0, 175);
      if (thumb.startsWith('https://')) result.thumbnailUrl = thumb;
      if (result.title || result.thumbnailUrl) return result;
    }
  }

  const userAgents =
    platform === 'facebook' || platform === 'instagram'
      ? [
          'facebookexternalhit/1.1 (+http://www.facebook.com/externalhit_uatext.php)',
          'WhatsApp/2.23.20.0',
        ]
      : [
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Safari/537.36',
          'facebookexternalhit/1.1 (+http://www.facebook.com/externalhit_uatext.php)',
        ];

  for (const ua of userAgents) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 5000);
    try {
      const res = await fetch(videoUrl, {
        signal: controller.signal,
        redirect: 'follow',
        headers: {
          'User-Agent': ua,
          Accept: 'text/html,application/xhtml+xml',
          'Accept-Language': 'ar,en;q=0.9',
        },
      });
      if (!res.ok) continue;
      const html = (await res.text()).slice(0, 350000);
      if (!result.thumbnailUrl) {
        const ogImage =
          extractMetaContent(html, 'og:image') ??
          extractMetaContent(html, 'twitter:image');
        if (ogImage && ogImage.startsWith('https://')) {
          result.thumbnailUrl = ogImage;
        }
      }
      if (!result.title) {
        const titleCandidate =
          cleanFetchedTitle(extractMetaContent(html, 'og:title'), platform) ??
          cleanFetchedTitle(extractMetaContent(html, 'twitter:title'), platform) ??
          cleanFetchedTitle(extractMetaContent(html, 'og:description'), platform) ??
          cleanFetchedTitle(extractMetaContent(html, 'description'), platform);
        if (titleCandidate) {
          result.title = titleCandidate;
        }
      }
      if (result.title && result.thumbnailUrl) break;
    } catch (_) {
    } finally {
      clearTimeout(timer);
    }
  }

  return result;
}

async function uploadTelegramPhotoToStorage(
  photos: unknown,
  prefix: string,
  botToken: string,
): Promise<string | null> {
  if (!Array.isArray(photos) || photos.length === 0) return null;
  const sorted = [...photos]
    .filter((p): p is Record<string, unknown> => p != null && typeof p === 'object')
    .sort((a, b) => Number(b.file_size ?? 0) - Number(a.file_size ?? 0));
  const best = sorted[0];
  const fileId = String(best?.file_id ?? '').trim();
  if (!fileId) return null;

  try {
    const fileInfoRes = await callTelegram(botToken, 'getFile', {
      file_id: fileId,
    });
    if (!fileInfoRes.ok) return null;
    const fileInfo = (await fileInfoRes.json()) as Record<string, unknown>;
    const filePath = String(
      ((fileInfo.result ?? {}) as Record<string, unknown>).file_path ?? '',
    ).trim();
    if (!filePath) return null;

    const imgRes = await fetch(
      `https://api.telegram.org/file/bot${botToken}/${filePath}`,
    );
    if (!imgRes.ok) return null;
    const imgBytes = await imgRes.arrayBuffer();
    const ext = filePath.split('.').pop()?.toLowerCase() === 'png' ? 'png' : 'jpg';
    const contentType = ext === 'png' ? 'image/png' : 'image/jpeg';
    const objectName = `${prefix}_${Date.now()}.${ext}`;

    const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
    const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
    const uploadRes = await fetch(
      `${supabaseUrl}/storage/v1/object/creator-media/${objectName}`,
      {
        method: 'POST',
        headers: {
          apikey: serviceKey,
          Authorization: `Bearer ${serviceKey}`,
          'Content-Type': contentType,
          'x-upsert': 'true',
        },
        body: imgBytes,
      },
    );
    if (!uploadRes.ok) return null;
    return `${supabaseUrl}/storage/v1/object/public/creator-media/${objectName}`;
  } catch (_) {
    return null;
  }
}

export async function buildVideosOverviewPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const [creatorsRes, videosRes] = await Promise.all([
    supabaseRest(
      'featured_creators?order=sort_order.asc,created_at.asc&select=id,name,is_active',
    ),
    supabaseRest(
      'creator_videos?order=is_featured.desc,sort_order.asc,created_at.desc&select=id,title,platform,is_active,is_featured,clicks_count',
    ),
  ]);

  const creators = creatorsRes.ok
    ? ((await creatorsRes.json()) as Array<Record<string, unknown>>)
    : [];
  const videos = videosRes.ok
    ? ((await videosRes.json()) as Array<Record<string, unknown>>)
    : [];

  let activeCount = 0;
  let totalClicks = 0;
  for (const v of videos) {
    if (v.is_active === true) activeCount++;
    totalClicks += Number(v.clicks_count ?? 0);
  }

  const primaryCreator = creators.find((c) => c.is_active === true) ?? creators[0];
  const creatorLine = primaryCreator
    ? `👤 <b>منشئ المحتوى النشط:</b> ${escapeHtml(primaryCreator.name ?? '')}`
    : '👤 <b>منشئ المحتوى:</b> لم يُضف بعد (يمكنك إضافته الآن)';

  const lines = [
    '🎬 <b>إدارة قسم المرئيات الدعوية</b>',
    '',
    creatorLine,
    `📹 <b>إجمالي الفيديوهات:</b> ${videos.length} (ظاهر: ${activeCount} • مخفي: ${videos.length - activeCount})`,
    `👁️ <b>إجمالي النقرات/المشاهدات:</b> ${totalClicks}`,
    '',
    'اختر الإجراء المطلوب بالأسفل:',
  ];

  const inlineKeyboard: Array<Array<Record<string, string>>> = [
    [{ text: '➕ إضافة فيديو جديد', callback_data: 'vid_add_prompt:1' }],
    [
      {
        text: `🎬 إدارة الفيديوهات (${videos.length})`,
        callback_data: 'vid_list:0',
      },
      {
        text: `👤 منشئ المحتوى (${creators.length})`,
        callback_data: 'vid_creators:0',
      },
    ],
    [{ text: '🔄 تحديث الإحصائيات', callback_data: 'vid_home:1' }],
  ];

  return { text: lines.join('\n'), inlineKeyboard };
}

async function buildVideoListPayload(page: number): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const safePage = Math.max(0, page);
  const res = await supabaseRest(
    `creator_videos?order=is_featured.desc,sort_order.asc,created_at.desc&limit=${PAGE_SIZE + 1}&offset=${safePage * PAGE_SIZE}&select=id,title,platform,category,is_active,is_featured,clicks_count`,
  );
  const rows = res.ok
    ? ((await res.json()) as Array<Record<string, unknown>>)
    : [];
  const hasMore = rows.length > PAGE_SIZE;
  const items = hasMore ? rows.slice(0, PAGE_SIZE) : rows;

  if (items.length === 0) {
    return {
      text: '🎬 <b>قائمة الفيديوهات</b>\n\nلا توجد فيديوهات مضافة حالياً.',
      inlineKeyboard: [
        [{ text: '➕ إضافة أول فيديو', callback_data: 'vid_add_prompt:1' }],
        [{ text: '🔙 رجوع', callback_data: 'vid_home:1' }],
      ],
    };
  }

  const lines: string[] = [
    `🎬 <b>قائمة الفيديوهات (صفحة ${safePage + 1})</b>`,
    'اختر أي فيديو للتعديل أو التثبيت أو الحذف:',
    '',
  ];
  const kb: Array<Array<Record<string, string>>> = [];

  items.forEach((v, idx) => {
    const id = String(v.id ?? '');
    const rawTitle = String(v.title ?? 'فيديو').trim();
    const shortTitle =
      rawTitle.length > 30 ? `${rawTitle.slice(0, 30)}...` : rawTitle;
    const platform = String(v.platform ?? 'other');
    const pLabel = PLATFORM_LABELS[platform] ?? 'رابط 🔗';
    const activeIcon = v.is_active === true ? '✅' : '🚫';
    const starIcon = v.is_featured === true ? '⭐ ' : '';
    const clicks = Number(v.clicks_count ?? 0);

    lines.push(
      `${safePage * PAGE_SIZE + idx + 1}. ${starIcon}<b>${escapeHtml(shortTitle)}</b> (${pLabel} • ${activeIcon} • 👁️ ${clicks})`,
    );
    kb.push([
      {
        text: `${starIcon}${activeIcon} ${shortTitle}`,
        callback_data: `vid_v:${id}`,
      },
    ]);
  });

  const navRow: Array<Record<string, string>> = [];
  if (safePage > 0) {
    navRow.push({ text: '⬅️ السابق', callback_data: `vid_list:${safePage - 1}` });
  }
  if (hasMore) {
    navRow.push({ text: 'التالي ➡️', callback_data: `vid_list:${safePage + 1}` });
  }
  if (navRow.length > 0) kb.push(navRow);
  kb.push([
    { text: '➕ إضافة فيديو', callback_data: 'vid_add_prompt:1' },
    { text: '🔙 الرئيسية', callback_data: 'vid_home:1' },
  ]);

  return { text: lines.join('\n'), inlineKeyboard: kb };
}

async function buildVideoCardPayload(videoId: string): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
} | null> {
  const res = await supabaseRest(
    `creator_videos?id=eq.${encodeURIComponent(videoId)}&select=id,creator_id,title,description,video_url,platform,thumbnail_url,category,duration_label,is_featured,is_active,clicks_count&limit=1`,
  );
  const rows = res.ok
    ? ((await res.json()) as Array<Record<string, unknown>>)
    : [];
  if (rows.length === 0) return null;

  const v = rows[0];
  const creatorId = v.creator_id ? String(v.creator_id) : '';
  let creatorName = 'عام (بدون منشئ محدد)';
  if (creatorId) {
    const cRes = await supabaseRest(
      `featured_creators?id=eq.${encodeURIComponent(creatorId)}&select=name&limit=1`,
    );
    const cRows = cRes.ok
      ? ((await cRes.json()) as Array<Record<string, unknown>>)
      : [];
    if (cRows.length > 0 && cRows[0].name) {
      creatorName = String(cRows[0].name);
    }
  }

  const title = String(v.title ?? '');
  const desc = String(v.description ?? '').trim();
  const url = String(v.video_url ?? '');
  const platform = String(v.platform ?? 'other');
  const pLabel = PLATFORM_LABELS[platform] ?? 'رابط 🔗';
  const thumb = String(v.thumbnail_url ?? '').trim();
  const cat = String(v.category ?? 'مقاطع قصيرة');
  const dur = String(v.duration_label ?? '').trim();
  const isFeatured = v.is_featured === true;
  const isActive = v.is_active === true;
  const clicks = Number(v.clicks_count ?? 0);

  const lines = [
    `🎬 <b>${escapeHtml(title)}</b>`,
    '',
    `👤 <b>المنشئ:</b> ${escapeHtml(creatorName)}`,
    `🌐 <b>المنصة:</b> ${escapeHtml(pLabel)}`,
    `📂 <b>التصنيف:</b> ${escapeHtml(cat)}${dur ? ` • ⏱️ <b>المدة:</b> ${escapeHtml(dur)}` : ''}`,
    `👁️ <b>المشاهدات/النقرات:</b> ${clicks}`,
    `📌 <b>الحالة:</b> ${isActive ? 'ظاهر للتطبيق ✅' : 'مخفي 🚫'}${isFeatured ? ' • ⭐ مثبّت' : ''}`,
    `🖼️ <b>الصورة المصغرة:</b> ${thumb ? 'متوفرة ✅' : 'تلقائية'}`,
    ...(desc ? [`📝 <b>الوصف:</b> ${escapeHtml(desc)}`] : []),
    `🔗 <b>الرابط:</b> <code>${escapeHtml(url)}</code>`,
  ];

  const inlineKeyboard: Array<Array<Record<string, string>>> = [
    [
      {
        text: isActive ? '🚫 إخفاء من التطبيق' : '✅ إظهار في التطبيق',
        callback_data: `vid_toggle:${videoId}:${isActive ? '0' : '1'}`,
      },
      {
        text: isFeatured ? '☆ إلغاء التثبيت' : '⭐ تثبيت بالأعلى',
        callback_data: `vid_feat:${videoId}:${isFeatured ? '0' : '1'}`,
      },
    ],
    [
      { text: '✏️ العنوان', callback_data: `vid_edit_title:${videoId}` },
      { text: '🔗 الرابط', callback_data: `vid_edit_url:${videoId}` },
    ],
    [
      { text: '🖼️ الصورة المصغرة', callback_data: `vid_edit_thumb:${videoId}` },
      { text: '📂 التصنيف', callback_data: `vid_edit_cat:${videoId}` },
    ],
    [
      { text: '⏱️ المدة', callback_data: `vid_edit_dur:${videoId}` },
      { text: '📝 الوصف', callback_data: `vid_edit_desc:${videoId}` },
    ],
    [
      { text: '👤 تغيير المنشئ', callback_data: `vid_edit_creator:${videoId}` },
      { text: '🔔 إشعار للكل', callback_data: `vid_notify_one:${videoId}` },
    ],
    [
      { text: '🗑️ حذف الفيديو نهائياً', callback_data: `vid_del_confirm:${videoId}` },
      { text: '🔙 قائمة الفيديوهات', callback_data: 'vid_list:0' },
    ],
  ];

  return { text: lines.join('\n'), inlineKeyboard };
}

async function buildCreatorsListPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const res = await supabaseRest(
    'featured_creators?order=sort_order.asc,created_at.asc&select=id,name,title_badge,is_active,is_verified',
  );
  const rows = res.ok
    ? ((await res.json()) as Array<Record<string, unknown>>)
    : [];

  const lines = [
    '👤 <b>إدارة منشئي المحتوى</b>',
    '',
    rows.length === 0
      ? 'لا يوجد منشئ محتوى مسجل بعد. اضغط إضافة بالأسفل لإنشاء ملف منشئ المحتوى:'
      : 'اختر منشئ المحتوى لتعديل بياناته أو روابط حساباته:',
  ];

  const kb: Array<Array<Record<string, string>>> = rows.map((c) => {
    const id = String(c.id ?? '');
    const name = String(c.name ?? 'منشئ محتوى');
    const active = c.is_active === true ? '✅' : '🚫';
    return [{ text: `${active} ${name}`, callback_data: `vid_cr:${id}` }];
  });

  kb.push([{ text: '➕ إضافة منشئ محتوى جديد', callback_data: 'vid_cr_add:1' }]);
  kb.push([{ text: '🔙 رجوع', callback_data: 'vid_home:1' }]);

  return { text: lines.join('\n'), inlineKeyboard: kb };
}

async function buildCreatorCardPayload(creatorId: string): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
} | null> {
  const res = await supabaseRest(
    `featured_creators?id=eq.${encodeURIComponent(creatorId)}&select=*&limit=1`,
  );
  const rows = res.ok
    ? ((await res.json()) as Array<Record<string, unknown>>)
    : [];
  if (rows.length === 0) return null;

  const c = rows[0];
  const isActive = c.is_active === true;
  const links: string[] = [];
  if (c.youtube_url) links.push('يوتيوب');
  if (c.facebook_url) links.push('فيسبوك');
  if (c.tiktok_url) links.push('تيك توك');
  if (c.instagram_url) links.push('إنستغرام');
  if (c.telegram_url) links.push('تليجرام');
  if (c.website_url) links.push('الموقع الرسمي');

  const lines = [
    `👤 <b>${escapeHtml(c.name ?? '')}</b>`,
    `🏷️ <b>الصفة:</b> ${escapeHtml(c.title_badge ?? '')}`,
    `📌 <b>الحالة:</b> ${isActive ? 'ظاهر ✅' : 'مخفي 🚫'}`,
    `🖼️ <b>الصورة الشخصية:</b> ${c.avatar_url ? 'موجودة ✅' : 'غير محددة'}`,
    `🔗 <b>المنصات المربوطة:</b> ${links.length > 0 ? links.join(' • ') : 'لا توجد روابط بعد'}`,
    ...(c.bio ? [`📝 <b>النبذة:</b> ${escapeHtml(c.bio)}`] : []),
  ];

  const kb: Array<Array<Record<string, string>>> = [
    [
      {
        text: isActive ? '🚫 إخفاء المنشئ' : '✅ إظهار المنشئ',
        callback_data: `vid_cr_toggle:${creatorId}:${isActive ? '0' : '1'}`,
      },
    ],
    [
      { text: '✏️ الاسم والصفة', callback_data: `vid_cr_name:${creatorId}` },
      { text: '📝 النبذة', callback_data: `vid_cr_bio:${creatorId}` },
    ],
    [
      { text: '🖼️ الصورة الشخصية', callback_data: `vid_cr_avatar:${creatorId}` },
      { text: '🔗 روابط القنوات', callback_data: `vid_cr_links:${creatorId}` },
    ],
    [
      { text: '🗑️ حذف المنشئ', callback_data: `vid_cr_del_confirm:${creatorId}` },
      { text: '🔙 قائمة المنشئين', callback_data: 'vid_creators:0' },
    ],
  ];

  return { text: lines.join('\n'), inlineKeyboard: kb };
}

async function editOrSend(
  botToken: string,
  allowedChatId: string,
  messageId: unknown,
  payload: { text: string; inlineKeyboard: Array<Array<Record<string, string>>> },
): Promise<void> {
  const method = messageId != null ? 'editMessageText' : 'sendMessage';
  await callTelegram(botToken, method, {
    chat_id: allowedChatId,
    ...(messageId != null ? { message_id: messageId } : {}),
    text: payload.text,
    parse_mode: 'HTML',
    reply_markup: { inline_keyboard: payload.inlineKeyboard },
  });
}

async function sendForceReply(
  botToken: string,
  allowedChatId: string,
  text: string,
  placeholder: string,
): Promise<void> {
  await callTelegram(botToken, 'sendMessage', {
    chat_id: allowedChatId,
    text,
    parse_mode: 'HTML',
    reply_markup: {
      force_reply: true,
      selective: true,
      input_field_placeholder: placeholder,
    },
  });
}

export async function handleVideosCallback(params: {
  action: string;
  targetId: string;
  callbackId: string;
  messageId: unknown;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { action, targetId, callbackId, messageId, botToken, allowedChatId } = params;

  if (action === 'vid_home') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم التحديث ✅',
    });
    const payload = await buildVideosOverviewPayload();
    await editOrSend(botToken, allowedChatId, messageId, payload);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'vid_list') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    const page = Number.parseInt(targetId, 10) || 0;
    const payload = await buildVideoListPayload(page);
    await editOrSend(botToken, allowedChatId, messageId, payload);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'vid_v') {
    const payload = await buildVideoCardPayload(targetId);
    if (!payload) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'الفيديو غير موجود أو تم حذفه.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    await editOrSend(botToken, allowedChatId, messageId, payload);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'vid_add_prompt') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    await sendForceReply(
      botToken,
      allowedChatId,
      [
        '➕ <b>إضافة فيديو جديد للتطبيق</b>',
        '',
        'ابعت رسالة في الرد فيها الرابط (ويمكنك إضافة باقي البيانات في سطور أو تبعت الرابط لوحده والنظام يجلب العنوان والصورة تلقائياً):',
        '• السطر ١: رابط الفيديو (<code>https://...</code>)',
        '• السطر ٢ (اختياري): عنوان الفيديو',
        '• السطر ٣ (اختياري): التصنيف (مثلاً: مقاطع قصيرة)',
        '• السطر ٤ (اختياري): المدة (مثلاً: ٠٢:٣٠) أو رابط صورة مصغرة',
        '<i>ملاحظة: تقدر كمان تبعت صورة مرفقة بالرسالة كصورة مصغرة مخصصة!</i>',
        '',
        '#vid_add',
      ].join('\n'),
      'https://youtube.com/... ثم العنوان في سطر جديد',
    );
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'vid_toggle' || action === 'vid_feat') {
    const sep = targetId.lastIndexOf(':');
    const vidId = sep > 0 ? targetId.slice(0, sep) : targetId;
    const flag = sep > 0 ? targetId.slice(sep + 1) === '1' : true;
    const patch = action === 'vid_toggle'
      ? { is_active: flag, updated_at: new Date().toISOString() }
      : { is_featured: flag, updated_at: new Date().toISOString() };
    const res = await supabaseRest(
      `creator_videos?id=eq.${encodeURIComponent(vidId)}`,
      {
        method: 'PATCH',
        body: JSON.stringify(patch),
      },
    );
    if (!res.ok) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تعذر التحديث.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم التحديث بنجاح ✅',
    });
    const payload = await buildVideoCardPayload(vidId);
    if (payload) await editOrSend(botToken, allowedChatId, messageId, payload);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'vid_del_confirm') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    await editOrSend(botToken, allowedChatId, messageId, {
      text: '⚠️ <b>تأكيد حذف الفيديو نهائياً</b>\nهل أنت متأكد من حذف هذا الفيديو من Supabase والتطبيق؟',
      inlineKeyboard: [
        [
          { text: '🗑️ نعم، احذف نهائياً', callback_data: `vid_del:${targetId}` },
          { text: '❌ إلغاء', callback_data: `vid_v:${targetId}` },
        ],
      ],
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'vid_del') {
    const res = await supabaseRest(
      `creator_videos?id=eq.${encodeURIComponent(targetId)}`,
      { method: 'DELETE' },
    );
    if (!res.ok) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تعذر الحذف.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم حذف الفيديو نهائياً 🗑️',
    });
    const payload = await buildVideoListPayload(0);
    await editOrSend(botToken, allowedChatId, messageId, payload);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'vid_notify_one') {
    const vRes = await supabaseRest(
      `creator_videos?id=eq.${encodeURIComponent(targetId)}&select=id,title,category&limit=1`,
    );
    const vRows = vRes.ok ? ((await vRes.json()) as Array<Record<string, unknown>>) : [];
    if (vRows.length === 0) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'الفيديو غير موجود.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const video = vRows[0];
    const expiresAt = new Date(Date.now() + 15 * 24 * 60 * 60 * 1000).toISOString();
    const createRes = await supabaseRest('app_notifications', {
      method: 'POST',
      body: JSON.stringify({
        title: '🎬 مقطع دعوي جديد لك الآن',
        body: `${String(video.title ?? '')} (${String(video.category ?? 'مرئيات دعوية')}) — شاهده الآن ✨`,
        kind: 'interactive',
        action_type: 'open_route',
        action_target: 'videos',
        action_label: 'مشاهدة الفيديو الآن',
        response_status: 'none',
        is_active: true,
        expires_at: expiresAt,
      }),
    });
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: createRes.ok ? 'تم إرسال الإشعار لجميع المستخدمين 🔔' : 'تعذر إرسال الإشعار.',
      show_alert: !createRes.ok,
    });
    return new Response(JSON.stringify({ ok: createRes.ok }));
  }

  if (
    action === 'vid_edit_title' ||
    action === 'vid_edit_url' ||
    action === 'vid_edit_thumb' ||
    action === 'vid_edit_cat' ||
    action === 'vid_edit_dur' ||
    action === 'vid_edit_desc'
  ) {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    const promptConfig: Record<string, { title: string; tag: string; hint: string }> = {
      vid_edit_title: {
        title: '✏️ اكتب العنوان الجديد للفيديو:',
        tag: `#vid_etitle:${targetId}`,
        hint: 'اكتب العنوان الجديد...',
      },
      vid_edit_url: {
        title: '🔗 ابعت الرابط الجديد للفيديو (<code>https://...</code>):',
        tag: `#vid_eurl:${targetId}`,
        hint: 'https://...',
      },
      vid_edit_thumb: {
        title: '🖼️ ابعت صورة مباشرة أو رابط الصورة المصغرة الجديدة (أو اكتب <code>auto</code> لجلبها تلقائياً):',
        tag: `#vid_ethumb:${targetId}`,
        hint: 'ارفق صورة أو ابعت https://... أو auto',
      },
      vid_edit_cat: {
        title: '📂 اكتب اسم التصنيف الجديد (مثلاً: مقاطع قصيرة، خواطر وتدبر، تلاوات، مواعظ):',
        tag: `#vid_ecat:${targetId}`,
        hint: 'اكتب اسم التصنيف...',
      },
      vid_edit_dur: {
        title: '⏱️ اكتب مدة الفيديو (مثلاً: ٠٣:٤٥) أو اكتب <code>-</code> لإخفائها:',
        tag: `#vid_edur:${targetId}`,
        hint: '03:45',
      },
      vid_edit_desc: {
        title: '📝 اكتب الوصف المختصر للفيديو (أو اكتب <code>-</code> لمسحه):',
        tag: `#vid_edesc:${targetId}`,
        hint: 'اكتب وصف الفيديو...',
      },
    };
    const cfg = promptConfig[action];
    await sendForceReply(
      botToken,
      allowedChatId,
      `${cfg.title}\n\n${cfg.tag}`,
      cfg.hint,
    );
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'vid_edit_creator') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    const cRes = await supabaseRest(
      'featured_creators?order=sort_order.asc,created_at.asc&select=id,name,is_active',
    );
    const creators = cRes.ok
      ? ((await cRes.json()) as Array<Record<string, unknown>>)
      : [];
    const kb: Array<Array<Record<string, string>>> = creators.map((c) => {
      const cid = String(c.id ?? '');
      const cname = String(c.name ?? 'منشئ محتوى');
      const activeBadge = c.is_active === true ? '✅' : '🚫';
      return [
        {
          text: `${activeBadge} ${cname}`,
          callback_data: `vid_sc:${targetId}:${cid.slice(0, 8)}`,
        },
      ];
    });
    kb.push([
      {
        text: '🌐 عام (بدون منشئ محدد)',
        callback_data: `vid_sc:${targetId}:none`,
      },
    ]);
    kb.push([{ text: '🔙 رجوع للفيديو', callback_data: `vid_v:${targetId}` }]);
    await editOrSend(botToken, allowedChatId, messageId, {
      text: '👤 <b>اختيار منشئ المحتوى لهذا الفيديو</b>\nاختر المنشئ المطلوب ربط الفيديو به:',
      inlineKeyboard: kb,
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'vid_sc') {
    const sep = targetId.lastIndexOf(':');
    const vidId = sep > 0 ? targetId.slice(0, sep) : targetId;
    const creatorKey = sep > 0 ? targetId.slice(sep + 1) : 'none';
    let nextCreatorId: string | null = null;
    if (creatorKey !== 'none') {
      const cRes = await supabaseRest('featured_creators?select=id');
      const creators = cRes.ok
        ? ((await cRes.json()) as Array<Record<string, unknown>>)
        : [];
      const matched = creators.find((c) =>
        String(c.id ?? '').startsWith(creatorKey),
      );
      if (matched?.id) {
        nextCreatorId = String(matched.id);
      }
    }
    const res = await supabaseRest(
      `creator_videos?id=eq.${encodeURIComponent(vidId)}`,
      {
        method: 'PATCH',
        body: JSON.stringify({
          creator_id: nextCreatorId,
          updated_at: new Date().toISOString(),
        }),
      },
    );
    if (!res.ok) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تعذر تحديث منشئ الفيديو.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم تحديث منشئ الفيديو ✅',
    });
    const payload = await buildVideoCardPayload(vidId);
    if (payload) await editOrSend(botToken, allowedChatId, messageId, payload);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'vid_creators') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    const payload = await buildCreatorsListPayload();
    await editOrSend(botToken, allowedChatId, messageId, payload);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'vid_cr_add') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    await sendForceReply(
      botToken,
      allowedChatId,
      [
        '👤 <b>إضافة منشئ محتوى جديد</b>',
        '',
        'اكتب في الرد:',
        '• السطر ١: الاسم (مثلاً: الشيخ فلان الفلاني)',
        '• السطر ٢ (اختياري): الصفة (مثلاً: داعية إسلامي)',
        '• السطر ٣ (اختياري): النبذة التعريفية',
        '<i>يمكنك إرفاق صورته الشخصية مع الرسالة!</i>',
        '',
        '#vid_cr_add',
      ].join('\n'),
      'الاسم في السطر الأول...',
    );
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'vid_cr') {
    const payload = await buildCreatorCardPayload(targetId);
    if (!payload) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'غير موجود.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    await editOrSend(botToken, allowedChatId, messageId, payload);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'vid_cr_toggle') {
    const sep = targetId.lastIndexOf(':');
    const creatorId = sep > 0 ? targetId.slice(0, sep) : targetId;
    const flag = sep > 0 ? targetId.slice(sep + 1) === '1' : true;
    await supabaseRest(
      `featured_creators?id=eq.${encodeURIComponent(creatorId)}`,
      {
        method: 'PATCH',
        body: JSON.stringify({ is_active: flag, updated_at: new Date().toISOString() }),
      },
    );
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم التحديث ✅',
    });
    const payload = await buildCreatorCardPayload(creatorId);
    if (payload) await editOrSend(botToken, allowedChatId, messageId, payload);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (
    action === 'vid_cr_name' ||
    action === 'vid_cr_bio' ||
    action === 'vid_cr_avatar' ||
    action === 'vid_cr_links'
  ) {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    if (action === 'vid_cr_name') {
      await sendForceReply(
        botToken,
        allowedChatId,
        `✏️ اكتب الاسم والصفة (الاسم في السطر ١، الصفة اختيارية في السطر ٢):\n\n#vid_cr_name:${targetId}`,
        'الاسم ثم الصفة...',
      );
    } else if (action === 'vid_cr_bio') {
      await sendForceReply(
        botToken,
        allowedChatId,
        `📝 اكتب النبذة التعريفية لمنشئ المحتوى:\n\n#vid_cr_bio:${targetId}`,
        'نبذة قصيرة...',
      );
    } else if (action === 'vid_cr_avatar') {
      await sendForceReply(
        botToken,
        allowedChatId,
        `🖼️ ارفق صورة منشئ المحتوى أو ابعت رابطها (<code>https://...</code>):\n\n#vid_cr_avatar:${targetId}`,
        'صورة أو رابط https://...',
      );
    } else {
      await sendForceReply(
        botToken,
        allowedChatId,
        [
          '🔗 <b>ابعت روابط حسابات منشئ المحتوى</b> (كل رابط في سطر، وسيتم التعرف على كل منصة تلقائياً):',
          '• يوتيوب / فيسبوك / تيك توك / إنستغرام / تليجرام / أو رابط موقع رسمي (<code>https://...</code>)',
          '• (أو اكتب <code>-</code> لمسح جميع الروابط)',
          '',
          `#vid_cr_links:${targetId}`,
        ].join('\n'),
        'https://youtube.com/... أو https://...',
      );
    }
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'vid_cr_del_confirm') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    await editOrSend(botToken, allowedChatId, messageId, {
      text: '⚠️ <b>حذف منشئ المحتوى</b>\nاختر طريقة الحذف المطلوبة:',
      inlineKeyboard: [
        [
          {
            text: '🗑️ حذف المنشئ فقط (وترك فيديوهاته عامة)',
            callback_data: `vid_cr_del:${targetId}:keep`,
          },
        ],
        [
          {
            text: '🗑️🔥 حذف المنشئ وكل فيديوهاته نهائياً',
            callback_data: `vid_cr_del:${targetId}:all`,
          },
        ],
        [{ text: '❌ إلغاء', callback_data: `vid_cr:${targetId}` }],
      ],
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'vid_cr_del') {
    const sep = targetId.lastIndexOf(':');
    const creatorId = sep > 0 ? targetId.slice(0, sep) : targetId;
    const mode = sep > 0 ? targetId.slice(sep + 1) : 'keep';

    if (mode === 'all') {
      await supabaseRest(
        `creator_videos?creator_id=eq.${encodeURIComponent(creatorId)}`,
        { method: 'DELETE' },
      );
    } else {
      await supabaseRest(
        `creator_videos?creator_id=eq.${encodeURIComponent(creatorId)}`,
        {
          method: 'PATCH',
          body: JSON.stringify({
            creator_id: null,
            updated_at: new Date().toISOString(),
          }),
        },
      );
    }

    const delRes = await supabaseRest(
      `featured_creators?id=eq.${encodeURIComponent(creatorId)}`,
      { method: 'DELETE' },
    );
    if (!delRes.ok) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تعذر حذف منشئ المحتوى.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: mode === 'all'
        ? 'تم حذف المنشئ وكل فيديوهاته 🗑️'
        : 'تم حذف المنشئ وإبقاء فيديوهاته عامة 🗑️',
    });
    const payload = await buildCreatorsListPayload();
    await editOrSend(botToken, allowedChatId, messageId, payload);
    return new Response(JSON.stringify({ ok: true }));
  }

  return new Response(JSON.stringify({ ok: true }));
}

export async function handleVideosReply(params: {
  text: string;
  replyText: string;
  message: Record<string, unknown>;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { text, replyText, message, botToken, allowedChatId } = params;
  const photos = message.photo;

  if (replyText.includes('#vid_add')) {
    const lines = text
      .split(/\r?\n/)
      .map((l) => l.trim())
      .filter((l) => l.length > 0);
    const urlLine = lines.find((l) => l.startsWith('https://')) ?? '';
    if (!urlLine) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ يرجى وضع رابط الفيديو يبدأ بـ <code>https://</code> في أول سطر.',
        parse_mode: 'HTML',
      });
      return new Response(JSON.stringify({ ok: true }));
    }

    const platform = detectVideoPlatform(urlLine);
    const autoMeta = await fetchVideoAutoMetadata(urlLine, platform);
    const otherLines = lines.filter((l) => l !== urlLine);

    let uploadedThumb = await uploadTelegramPhotoToStorage(
      photos,
      'thumb',
      botToken,
    );
    let customThumb: string | undefined;
    let durationLabel = '';
    const textFields: string[] = [];

    for (const line of otherLines) {
      if (line.startsWith('https://')) {
        customThumb = line;
      } else if (/^[\d٠-٩]{1,2}:[\d٠-٩]{2}(?::[\d٠-٩]{2})?$/.test(line)) {
        durationLabel = line;
      } else {
        textFields.push(line);
      }
    }

    const title = (textFields[0] ?? autoMeta.title ?? 'مقطع دعوي مميز').slice(0, 175);
    const category = (textFields[1] ?? 'مقاطع قصيرة').slice(0, 60);
    const thumbnailUrl = uploadedThumb ?? customThumb ?? autoMeta.thumbnailUrl ?? null;

    const creatorsRes = await supabaseRest(
      'featured_creators?is_active=eq.true&order=sort_order.asc,created_at.asc&select=id&limit=1',
    );
    const creatorRows = creatorsRes.ok
      ? ((await creatorsRes.json()) as Array<Record<string, unknown>>)
      : [];
    const creatorId = creatorRows[0]?.id ? String(creatorRows[0].id) : null;

    const insertRes = await supabaseRest('creator_videos', {
      method: 'POST',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify({
        creator_id: creatorId,
        title,
        video_url: urlLine,
        platform,
        thumbnail_url: thumbnailUrl,
        category,
        duration_label: durationLabel,
        is_active: true,
      }),
    });

    if (!insertRes.ok) {
      const errText = await insertRes.text();
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: `❌ تعذر إضافة الفيديو:\n<code>${escapeHtml(errText)}</code>`,
        parse_mode: 'HTML',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }

    const inserted = (await insertRes.json()) as Array<Record<string, unknown>>;
    const newId = String(inserted[0]?.id ?? '');
    const card = newId ? await buildVideoCardPayload(newId) : null;
    const thumbHint = !thumbnailUrl && platform !== 'youtube'
      ? `\n\n💡 <i>تنبيه: منصة ${escapeHtml(PLATFORM_LABELS[platform] ?? 'الرابط')} لا توفّر صورة مصغرة تلقائياً — اضغط «🖼️ الصورة المصغرة» بالأسفل لإرسال صورة الغلاف وحفظها مباشرة.</i>`
      : '';
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: card
        ? `✅ <b>تمت إضافة الفيديو بنجاح ونشره في التطبيق!</b>\n\n${card.text}${thumbHint}`
        : '✅ تمت إضافة الفيديو بنجاح!',
      parse_mode: 'HTML',
      reply_markup: card ? { inline_keyboard: card.inlineKeyboard } : undefined,
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const editMatch = replyText.match(
    /#(vid_etitle|vid_eurl|vid_ethumb|vid_ecat|vid_edur|vid_edesc):([0-9a-fA-F-]+)/,
  );
  if (editMatch) {
    const tag = editMatch[1];
    const videoId = editMatch[2];
    const patch: Record<string, unknown> = { updated_at: new Date().toISOString() };

    if (tag === 'vid_etitle') {
      if (text.length < 2) return new Response(JSON.stringify({ ok: true }));
      patch.title = text.slice(0, 175);
    } else if (tag === 'vid_eurl') {
      if (!text.startsWith('https://')) {
        await callTelegram(botToken, 'sendMessage', {
          chat_id: allowedChatId,
          text: '⚠️ يجب أن يبدأ الرابط بـ https://',
        });
        return new Response(JSON.stringify({ ok: true }));
      }
      const platform = detectVideoPlatform(text);
      patch.video_url = text;
      patch.platform = platform;
    } else if (tag === 'vid_ethumb') {
      const uploaded = await uploadTelegramPhotoToStorage(photos, 'thumb', botToken);
      if (uploaded) {
        patch.thumbnail_url = uploaded;
      } else if (text.toLowerCase() === 'auto') {
        const vRes = await supabaseRest(
          `creator_videos?id=eq.${encodeURIComponent(videoId)}&select=video_url,platform&limit=1`,
        );
        const vRows = vRes.ok ? ((await vRes.json()) as Array<Record<string, unknown>>) : [];
        if (vRows.length > 0) {
          const meta = await fetchVideoAutoMetadata(
            String(vRows[0].video_url ?? ''),
            String(vRows[0].platform ?? 'other'),
          );
          patch.thumbnail_url = meta.thumbnailUrl ?? null;
        }
      } else if (text.startsWith('https://')) {
        patch.thumbnail_url = text;
      } else {
        await callTelegram(botToken, 'sendMessage', {
          chat_id: allowedChatId,
          text: '⚠️ يرجى إرفاق صورة أو كتابة رابط يبدأ بـ https:// أو auto.',
        });
        return new Response(JSON.stringify({ ok: true }));
      }
    } else if (tag === 'vid_ecat') {
      if (text.length < 2) return new Response(JSON.stringify({ ok: true }));
      patch.category = text.slice(0, 60);
    } else if (tag === 'vid_edur') {
      patch.duration_label = text === '-' ? '' : text.slice(0, 20);
    } else if (tag === 'vid_edesc') {
      patch.description = text === '-' ? '' : text.slice(0, 400);
    }

    const res = await supabaseRest(
      `creator_videos?id=eq.${encodeURIComponent(videoId)}`,
      {
        method: 'PATCH',
        body: JSON.stringify(patch),
      },
    );
    if (!res.ok) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '❌ تعذر حفظ التعديل في Supabase.',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    const card = await buildVideoCardPayload(videoId);
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: card ? `✅ <b>تم حفظ التعديل!</b>\n\n${card.text}` : '✅ تم الحفظ!',
      parse_mode: 'HTML',
      reply_markup: card ? { inline_keyboard: card.inlineKeyboard } : undefined,
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  if (replyText.includes('#vid_cr_add')) {
    const lines = text
      .split(/\r?\n/)
      .map((l) => l.trim())
      .filter((l) => l.length > 0);
    const name = (lines[0] ?? '').slice(0, 100);
    if (name.length < 2) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ يرجى كتابة اسم منشئ المحتوى.',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const uploadedAvatar = await uploadTelegramPhotoToStorage(
      photos,
      'avatar',
      botToken,
    );
    const insertRes = await supabaseRest('featured_creators', {
      method: 'POST',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify({
        name,
        title_badge: (lines[1] ?? 'داعية ومنشئ محتوى').slice(0, 80),
        bio: (lines.slice(2).join('\n') ?? '').slice(0, 300),
        avatar_url: uploadedAvatar,
        is_verified: true,
        is_active: true,
      }),
    });
    if (!insertRes.ok) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '❌ تعذر إضافة منشئ المحتوى.',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    const inserted = (await insertRes.json()) as Array<Record<string, unknown>>;
    const crId = String(inserted[0]?.id ?? '');
    const card = crId ? await buildCreatorCardPayload(crId) : null;
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: card
        ? `✅ <b>تمت إضافة منشئ المحتوى!</b>\n\n${card.text}`
        : '✅ تمت إضافة منشئ المحتوى!',
      parse_mode: 'HTML',
      reply_markup: card ? { inline_keyboard: card.inlineKeyboard } : undefined,
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const crEditMatch = replyText.match(
    /#(vid_cr_name|vid_cr_bio|vid_cr_avatar|vid_cr_links):([0-9a-fA-F-]+)/,
  );
  if (crEditMatch) {
    const tag = crEditMatch[1];
    const creatorId = crEditMatch[2];
    const patch: Record<string, unknown> = { updated_at: new Date().toISOString() };

    if (tag === 'vid_cr_name') {
      const lines = text
        .split(/\r?\n/)
        .map((l) => l.trim())
        .filter((l) => l.length > 0);
      if (lines[0]) patch.name = lines[0].slice(0, 100);
      if (lines[1]) patch.title_badge = lines[1].slice(0, 80);
    } else if (tag === 'vid_cr_bio') {
      patch.bio = text === '-' ? '' : text.slice(0, 350);
    } else if (tag === 'vid_cr_avatar') {
      const uploaded = await uploadTelegramPhotoToStorage(
        photos,
        'avatar',
        botToken,
      );
      if (uploaded) {
        patch.avatar_url = uploaded;
      } else if (text.startsWith('https://')) {
        patch.avatar_url = text;
      } else {
        await callTelegram(botToken, 'sendMessage', {
          chat_id: allowedChatId,
          text: '⚠️ ارفق صورة أو اكتب رابط https://...',
        });
        return new Response(JSON.stringify({ ok: true }));
      }
    } else if (tag === 'vid_cr_links') {
      if (text.trim() === '-') {
        patch.youtube_url = null;
        patch.facebook_url = null;
        patch.tiktok_url = null;
        patch.instagram_url = null;
        patch.telegram_url = null;
        patch.website_url = null;
      } else {
        const lines = text
          .split(/\r?\n/)
          .map((l) => l.trim())
          .filter((l) => l.startsWith('https://'));
        for (const link of lines) {
          const plat = detectVideoPlatform(link);
          if (plat === 'youtube') patch.youtube_url = link;
          else if (plat === 'facebook') patch.facebook_url = link;
          else if (plat === 'tiktok') patch.tiktok_url = link;
          else if (plat === 'instagram') patch.instagram_url = link;
          else if (plat === 'telegram') patch.telegram_url = link;
          else patch.website_url = link;
        }
      }
    }

    await supabaseRest(
      `featured_creators?id=eq.${encodeURIComponent(creatorId)}`,
      {
        method: 'PATCH',
        body: JSON.stringify(patch),
      },
    );
    const card = await buildCreatorCardPayload(creatorId);
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: card ? `✅ <b>تم تحديث بيانات المنشئ!</b>\n\n${card.text}` : '✅ تم التحديث!',
      parse_mode: 'HTML',
      reply_markup: card ? { inline_keyboard: card.inlineKeyboard } : undefined,
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  return new Response(JSON.stringify({ ok: true }));
}
