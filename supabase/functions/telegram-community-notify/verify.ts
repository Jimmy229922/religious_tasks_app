import { callTelegram, escapeHtml, supabaseRest } from './helpers.ts';

export type EffectiveBadgeStatus = 'gold' | 'blue' | 'gray' | 'none';

const GOLD_PRESET_DAYS: Record<string, { days: number | null; label: string }> = {
  gld: { days: null, label: 'دائم (بدون انتهاء)' },
  g7: { days: 7, label: '٧ أيام' },
  g30: { days: 30, label: '٣٠ يوماً' },
  g90: { days: 90, label: '٩٠ يوماً' },
  g365: { days: 365, label: 'سنة (٣٦٥ يوماً)' },
};

const USER_SELECT_FIELDS =
  'user_id,email,display_name,referral_code,referrals_count,badge_override,badge_expires_at,gold_expires_at';

export function computeEffectiveBadgeStatus(
  overrideRaw: unknown,
  expiresRaw: unknown,
  goldExpiresRaw?: unknown,
): EffectiveBadgeStatus {
  const override = String(overrideRaw ?? 'auto');
  if (override === 'gold') {
    if (!goldExpiresRaw) return 'gold';
    const goldExpMs = Date.parse(String(goldExpiresRaw));
    if (!Number.isNaN(goldExpMs) && goldExpMs > Date.now()) {
      return 'gold';
    }
  }
  if (override === 'blue') return 'blue';
  if (override === 'gray') return 'gray';
  if (override === 'none') return 'none';
  if (!expiresRaw) return 'none';
  const expMs = Date.parse(String(expiresRaw));
  if (Number.isNaN(expMs)) return 'none';
  return expMs > Date.now() ? 'blue' : 'gray';
}

export function badgeStatusIcon(status: EffectiveBadgeStatus): string {
  if (status === 'gold') return '👑';
  if (status === 'blue') return '🔵';
  if (status === 'gray') return '⚪';
  return '➖';
}

export function formatBadgeLabel(status: EffectiveBadgeStatus): string {
  if (status === 'gold') return '👑 علامة ذهبية (صاحب البرنامج)';
  if (status === 'blue') return '🔵 علامة زرقاء';
  if (status === 'gray') return '⚪ علامة رصاصي';
  return '➖ بدون علامة';
}

function formatGoldExpiryLabel(override: string, goldExpiresRaw: string): string {
  if (override !== 'gold') return 'غير مفعّلة';
  if (!goldExpiresRaw) return '♾️ دائم (بدون انتهاء)';
  const expMs = Date.parse(goldExpiresRaw);
  if (Number.isNaN(expMs)) return '♾️ دائم (بدون انتهاء)';
  const datePart = new Date(expMs).toISOString().replace('T', ' ').slice(0, 16);
  const diffMs = expMs - Date.now();
  if (diffMs <= 0) {
    return `⌛ منتهية (${datePart} UTC) — يظهر حسب الحالة`;
  }
  if (diffMs < 24 * 3600 * 1000) {
    const hrs = Math.max(1, Math.ceil(diffMs / (3600 * 1000)));
    return `⏳ باقي ${hrs} ساعة (${datePart} UTC)`;
  }
  const days = Math.max(1, Math.ceil(diffMs / (24 * 3600 * 1000)));
  return `⏳ باقي ${days} يوماً (${datePart} UTC)`;
}

function formatCompactGoldTimer(goldExpiresRaw: unknown): string {
  if (!goldExpiresRaw) return '♾️';
  const expMs = Date.parse(String(goldExpiresRaw));
  if (Number.isNaN(expMs)) return '♾️';
  const diffMs = expMs - Date.now();
  if (diffMs <= 0) return '⌛';
  if (diffMs < 24 * 3600 * 1000) {
    return `${Math.max(1, Math.ceil(diffMs / (3600 * 1000)))}س`;
  }
  return `${Math.max(1, Math.ceil(diffMs / (24 * 3600 * 1000)))}ي`;
}

function toAsciiDigits(input: string): string {
  return input
    .replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x0660))
    .replace(/[۰-۹]/g, (d) => String(d.charCodeAt(0) - 0x06f0));
}

function parseCustomDurationText(
  rawText: string,
): { permanent: boolean; durationMs: number | null; labelAr: string } | null {
  const clean = toAsciiDigits(rawText).trim().toLowerCase();
  if (!clean) return null;

  if (
    clean === '0' ||
    /^(دائم|دائمه|دائمة|مفتوح|مفتوحه|مفتوحة|permanent|forever|inf)$/.test(clean)
  ) {
    return {
      permanent: true,
      durationMs: null,
      labelAr: 'دائم (بدون انتهاء)',
    };
  }

  const numMatch = clean.match(/\d+/);
  if (!numMatch) return null;
  const amount = Number.parseInt(numMatch[0], 10);
  if (!Number.isFinite(amount) || amount <= 0) {
    return {
      permanent: true,
      durationMs: null,
      labelAr: 'دائم (بدون انتهاء)',
    };
  }

  if (/ساعة|ساعات|ساعه|hour|hours|hr|hrs|(?:\d|\s)(?:h|س)(?:\s|$)/.test(clean)) {
    const hrs = Math.min(8760, Math.max(1, amount));
    return {
      permanent: false,
      durationMs: hrs * 3600 * 1000,
      labelAr: `${hrs} ساعة`,
    };
  }

  if (/اسبوع|أسبوع|اسابيع|أسابيع|week|weeks|wk|wks|(?:\d|\s)w(?:\s|$)/.test(clean)) {
    const weeks = Math.min(520, Math.max(1, amount));
    return {
      permanent: false,
      durationMs: weeks * 7 * 24 * 3600 * 1000,
      labelAr: `${weeks} أسبوع (${weeks * 7} يوماً)`,
    };
  }

  if (/شهر|شهور|اشهر|أشهر|month|months|mo|(?:\d|\s)m(?:\s|$)/.test(clean)) {
    const months = Math.min(120, Math.max(1, amount));
    return {
      permanent: false,
      durationMs: months * 30 * 24 * 3600 * 1000,
      labelAr: `${months} شهر (${months * 30} يوماً)`,
    };
  }

  if (/سنة|سنه|سنين|سنوات|year|years|yr|yrs|(?:\d|\s)y(?:\s|$)/.test(clean)) {
    const years = Math.min(10, Math.max(1, amount));
    return {
      permanent: false,
      durationMs: years * 365 * 24 * 3600 * 1000,
      labelAr: `${years} سنة (${years * 365} يوماً)`,
    };
  }

  const days = Math.min(3650, Math.max(1, amount));
  return {
    permanent: false,
    durationMs: days * 24 * 3600 * 1000,
    labelAr: `${days} يوماً`,
  };
}

export async function buildVerifyOverviewPayload(
  mode: 'all' | 'gold' = 'all',
): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const nowIso = encodeURIComponent(new Date().toISOString());
  const activeGoldFilter = `badge_override=eq.gold&or=(gold_expires_at.is.null,gold_expires_at.gt.${nowIso})`;

  const [listRes, goldRes] = await Promise.all([
    supabaseRest(
      mode === 'gold'
        ? `user_verification_records?${activeGoldFilter}&order=updated_at.desc&limit=20&select=${USER_SELECT_FIELDS}`
        : `user_verification_records?order=referrals_count.desc,updated_at.desc&limit=8&select=${USER_SELECT_FIELDS}`,
    ),
    supabaseRest(`user_verification_records?${activeGoldFilter}&select=user_id`),
  ]);
  const items = listRes.ok
    ? ((await listRes.json()) as Array<Record<string, unknown>>)
    : [];
  const goldCount = goldRes.ok
    ? ((await goldRes.json()) as Array<Record<string, unknown>>).length
    : 0;

  const lines: string[] =
    mode === 'gold'
      ? [
          '👑 <b>حسابات التوثيق الذهبي النشطة</b>',
          items.length === 0
            ? 'لا يوجد أي حساب مفعّل بالعلامة الذهبية حالياً. ابحث عن حسابك لتفعيلها له.'
            : 'اضغط على أي حساب لإدارة مدته أو سحب العلامة الذهبية منه:',
          '',
        ]
      : [
          '☑️ <b>لوحة إدارة التوثيق والدعوات</b>',
          items.length === 0
            ? 'لا توجد حسابات مسجلة في نظام التوثيق حتى الآن.'
            : 'اضغط على أي مستخدم للتحكم في علامته (ذهبي 👑 / أزرق 🔵 / رصاصي ⚪ / إلغاء):',
          '',
        ];

  const keyboard: Array<Array<Record<string, string>>> = [];

  items.forEach((item, idx) => {
    const uid = String(item.user_id ?? '');
    const email = String(item.email ?? '').trim();
    const name = String(item.display_name ?? '').trim();
    const code = String(item.referral_code ?? '').trim();
    const refs = Number(item.referrals_count ?? 0);
    const eff = computeEffectiveBadgeStatus(
      item.badge_override,
      item.badge_expires_at,
      item.gold_expires_at,
    );
    const icon = badgeStatusIcon(eff);
    const title = name || email || code || uid.slice(0, 8);
    const shortTitle = title.length > 22 ? `${title.slice(0, 22)}...` : title;
    const suffix =
      eff === 'gold' ? ` ${formatCompactGoldTimer(item.gold_expires_at)}` : '';

    lines.push(
      `${idx + 1}. ${icon} <b>${escapeHtml(shortTitle)}</b>${suffix} • 🤝 ${refs} • <code>${escapeHtml(code)}</code>`,
    );
    keyboard.push([
      {
        text: `${icon} ${shortTitle}${suffix} (${refs})`,
        callback_data: `vrf_u:${uid}`,
      },
    ]);
  });

  if (mode === 'gold') {
    keyboard.push([
      { text: '🔍 بحث بالإيميل / الاسم / الكود', callback_data: 'vrf_search:prompt' },
    ]);
    keyboard.push([
      { text: '🔙 رجوع لقائمة التوثيق', callback_data: 'vrf_list:1' },
    ]);
  } else {
    keyboard.push([
      { text: `👑 أصحاب التوثيق الذهبي (${goldCount})`, callback_data: 'vrf_list:gold' },
    ]);
    keyboard.push([
      { text: '🔍 بحث بالإيميل / الاسم / الكود', callback_data: 'vrf_search:prompt' },
    ]);
    keyboard.push([
      { text: '🔄 تحديث القائمة', callback_data: 'vrf_list:1' },
    ]);
  }

  return { text: lines.join('\n'), inlineKeyboard: keyboard };
}

export async function buildUserVerifyCardPayload(userId: string): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
} | null> {
  const res = await supabaseRest(
    `user_verification_records?user_id=eq.${encodeURIComponent(userId)}&select=*&limit=1`,
  );
  const rows = res.ok
    ? ((await res.json()) as Array<Record<string, unknown>>)
    : [];
  if (rows.length === 0) return null;

  const row = rows[0];
  const uid = String(row.user_id ?? '');
  const email = String(row.email ?? 'غير مسجل');
  const name = String(row.display_name ?? 'غير محدد بعد');
  const code = String(row.referral_code ?? '');
  const refs = Number(row.referrals_count ?? 0);
  const override = String(row.badge_override ?? 'auto');
  const expiresRaw = row.badge_expires_at ? String(row.badge_expires_at) : '';
  const goldExpiresRaw = row.gold_expires_at ? String(row.gold_expires_at) : '';
  const eff = computeEffectiveBadgeStatus(override, expiresRaw, goldExpiresRaw);
  const expiresFormatted = expiresRaw
    ? new Date(expiresRaw).toISOString().slice(0, 10)
    : 'غير محدد';

  const overrideLabel =
    override === 'gold'
      ? eff === 'gold'
        ? 'تفعيل حصري (توثيق ذهبي لصاحب البرنامج)'
        : 'انتهت مدة الذهبية (يعرض العلامة حسب الحالة)'
      : override === 'blue'
        ? 'تفعيل يدوي (أزرق دائم)'
        : override === 'gray'
          ? 'تحويل يدوي (رصاصي)'
          : override === 'none'
            ? 'إلغاء يدوي (بدون علامة)'
            : 'تلقائي حسب الدعوات (auto)';

  const lines = [
    '☑️ <b>بطاقة التحكم في توثيق المستخدم</b>',
    '',
    `👤 <b>الاسم:</b> ${escapeHtml(name)}`,
    `📧 <b>الإيميل:</b> <code>${escapeHtml(email)}</code>`,
    `🔑 <b>رمز الدعوة:</b> <code>${escapeHtml(code)}</code>`,
    `🤝 <b>الدعوات المسجلة:</b> ${refs}`,
    `🏷️ <b>الوضع الحالي:</b> ${escapeHtml(overrideLabel)}`,
    `✨ <b>العلامة الظاهرة بالتطبيق:</b> ${formatBadgeLabel(eff)}`,
    ...(override === 'gold' || goldExpiresRaw
      ? [`⏳ <b>مدة الذهبية:</b> ${escapeHtml(formatGoldExpiryLabel(override, goldExpiresRaw))}`]
      : []),
    `📅 <b>تاريخ انتهاء الأزرق التلقائي:</b> ${escapeHtml(expiresFormatted)}`,
    `🆔 <code>${escapeHtml(uid)}</code>`,
  ];

  const inlineKeyboard: Array<Array<Record<string, string>>> = [
    [
      { text: '👑 تفعيل الذهبية / تحديد المدة', callback_data: `vrf_gld:${uid}` },
    ],
    [
      { text: '🔵 أزرق (٣٠ يوم)', callback_data: `vrf_set:${uid}:b30` },
      { text: '💎 أزرق دائم', callback_data: `vrf_set:${uid}:blu` },
    ],
    [
      { text: '⚪ تحويل رصاصي', callback_data: `vrf_set:${uid}:gry` },
      { text: '🚫 إلغاء العلامة', callback_data: `vrf_set:${uid}:non` },
    ],
    [
      { text: '⚙️ تلقائي (auto)', callback_data: `vrf_set:${uid}:aut` },
      { text: '➕ دعوة (+١)', callback_data: `vrf_add:${uid}` },
    ],
    [
      { text: '✉️ إرسال رسالة خاصة لهذا المستخدم', callback_data: `dm_user:${uid}` },
    ],
    [
      { text: '🔙 رجوع لقائمة التوثيق', callback_data: 'vrf_list:1' },
    ],
  ];

  return { text: lines.join('\n'), inlineKeyboard };
}

async function buildGoldDurationPickerPayload(userId: string): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
} | null> {
  const res = await supabaseRest(
    `user_verification_records?user_id=eq.${encodeURIComponent(userId)}&select=${USER_SELECT_FIELDS}&limit=1`,
  );
  const rows = res.ok
    ? ((await res.json()) as Array<Record<string, unknown>>)
    : [];
  if (rows.length === 0) return null;

  const row = rows[0];
  const uid = String(row.user_id ?? '');
  const name = String(row.display_name ?? 'غير محدد بعد');
  const email = String(row.email ?? 'غير مسجل');
  const override = String(row.badge_override ?? 'auto');
  const goldExpiresRaw = row.gold_expires_at ? String(row.gold_expires_at) : '';

  const text = [
    '👑 <b>تحديد مدة التوثيق الذهبي</b>',
    '',
    `👤 <b>المستخدم:</b> ${escapeHtml(name)}`,
    `📧 <b>الإيميل:</b> <code>${escapeHtml(email)}</code>`,
    `⏳ <b>الحالة الذهبية الحالية:</b> ${escapeHtml(formatGoldExpiryLabel(override, goldExpiresRaw))}`,
    '',
    'اختر المدة المطلوبة للشارة الذهبية (وعند انتهائها يعود الحساب تلقائياً لعلامته حسب الحالة):',
  ].join('\n');

  const inlineKeyboard: Array<Array<Record<string, string>>> = [
    [
      { text: '♾️ ذهبي دائم (بدون انتهاء)', callback_data: `vrf_set:${uid}:gld` },
    ],
    [
      { text: '🗓️ ٧ أيام', callback_data: `vrf_set:${uid}:g7` },
      { text: '🗓️ ٣٠ يوماً', callback_data: `vrf_set:${uid}:g30` },
    ],
    [
      { text: '🗓️ ٩٠ يوماً', callback_data: `vrf_set:${uid}:g90` },
      { text: '🗓️ سنة (٣٦٥ يوماً)', callback_data: `vrf_set:${uid}:g365` },
    ],
    [
      { text: '✍️ كتابة مدة مخصصة (أيام / ساعات)', callback_data: `vrf_gc:${uid}` },
    ],
    [
      { text: '🔙 رجوع لبطاقة المستخدم', callback_data: `vrf_u:${uid}` },
    ],
  ];

  return { text, inlineKeyboard };
}

export async function handleVerifySearchReply(
  text: string,
  botToken: string,
  allowedChatId: string,
): Promise<Response> {
  const query = text.replace(/[%*,()]/g, '').trim();
  if (query.length < 2) {
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: '⚠️ يرجى كتابة حرفين على الأقل من الإيميل أو الاسم أو رمز الدعوة.',
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const searchRes = await supabaseRest(
    `user_verification_records?or=(email.ilike.*${encodeURIComponent(query)}*,display_name.ilike.*${encodeURIComponent(query)}*,referral_code.ilike.*${encodeURIComponent(query)}*)&limit=8&select=${USER_SELECT_FIELDS}`,
  );
  const found = searchRes.ok
    ? ((await searchRes.json()) as Array<Record<string, unknown>>)
    : [];
  if (found.length === 0) {
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `🔍 لم يتم العثور على مستخدم مطابق لـ «${escapeHtml(query)}».`,
      parse_mode: 'HTML',
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const kb: Array<Array<Record<string, string>>> = found.map((item) => {
    const uid = String(item.user_id ?? '');
    const title =
      String(item.display_name ?? '').trim() ||
      String(item.email ?? '').trim() ||
      String(item.referral_code ?? '').trim();
    const eff = computeEffectiveBadgeStatus(
      item.badge_override,
      item.badge_expires_at,
      item.gold_expires_at,
    );
    const icon = badgeStatusIcon(eff);
    return [
      {
        text: `${icon} ${title.slice(0, 26)} (${Number(item.referrals_count ?? 0)})`,
        callback_data: `vrf_u:${uid}`,
      },
    ];
  });
  kb.push([{ text: '🔙 قائمة التوثيق', callback_data: 'vrf_list:1' }]);

  await callTelegram(botToken, 'sendMessage', {
    chat_id: allowedChatId,
    text: `🔍 <b>نتائج البحث عن:</b> ${escapeHtml(query)}`,
    parse_mode: 'HTML',
    reply_markup: { inline_keyboard: kb },
  });
  return new Response(JSON.stringify({ ok: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}

async function handleVerifyGoldDurationReply(
  text: string,
  replyText: string,
  botToken: string,
  allowedChatId: string,
): Promise<Response> {
  const match = replyText.match(/#vrf_gold:([0-9a-fA-F-]+)/);
  if (!match) {
    return new Response(JSON.stringify({ ok: true }));
  }
  const uid = match[1];
  const parsed = parseCustomDurationText(text);
  if (!parsed) {
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: '⚠️ صيغة المدة غير مفهومة. اكتب مثلاً: <code>15</code> أو <code>15 يوم</code> أو <code>12 ساعة</code> أو <code>6 شهور</code> أو <code>دائم</code>.',
      parse_mode: 'HTML',
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const goldExpiresAt = parsed.durationMs != null
    ? new Date(Date.now() + parsed.durationMs).toISOString()
    : null;
  const patchRes = await supabaseRest(
    `user_verification_records?user_id=eq.${encodeURIComponent(uid)}`,
    {
      method: 'PATCH',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify({
        badge_override: 'gold',
        gold_expires_at: goldExpiresAt,
        updated_at: new Date().toISOString(),
      }),
    },
  );
  if (!patchRes.ok) {
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: '❌ تعذر حفظ مدة التوثيق الذهبي على الخادم.',
    });
    return new Response(JSON.stringify({ ok: false }), { status: 500 });
  }

  const card = await buildUserVerifyCardPayload(uid);
  await callTelegram(botToken, 'sendMessage', {
    chat_id: allowedChatId,
    text: card
      ? `✅ <b>تم تفعيل التوثيق الذهبي لمدة: ${escapeHtml(parsed.labelAr)} 👑</b>\n\n${card.text}`
      : `✅ تم تفعيل التوثيق الذهبي لمدة: ${escapeHtml(parsed.labelAr)} 👑`,
    parse_mode: 'HTML',
    reply_markup: card ? { inline_keyboard: card.inlineKeyboard } : undefined,
  });
  return new Response(JSON.stringify({ ok: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}

export async function handleVerifyReply(params: {
  text: string;
  replyText: string;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { text, replyText, botToken, allowedChatId } = params;
  if (replyText.includes('#vrf_search')) {
    return handleVerifySearchReply(text, botToken, allowedChatId);
  }
  if (replyText.includes('#vrf_gold:')) {
    return handleVerifyGoldDurationReply(text, replyText, botToken, allowedChatId);
  }
  return new Response(JSON.stringify({ ok: true }));
}

export async function handleVerifyCallback(params: {
  action: string;
  targetId: string;
  callbackId: string;
  messageId: unknown;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { action, targetId, callbackId, messageId, botToken, allowedChatId } =
    params;

  if (action === 'vrf_search') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'اكتب الإيميل أو الاسم أو رمز الدعوة للبحث 🔍',
    });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '🔍 <b>البحث عن مستخدم لإدارة توثيقه</b>',
        'اكتب في الرد على هذه الرسالة جزءاً من الإيميل أو الاسم أو رمز الدعوة (RM-...):',
        '',
        '#vrf_search',
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        force_reply: true,
        selective: true,
        input_field_placeholder: 'example@gmail.com أو RM-...',
      },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'vrf_gc') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'اكتب المدة المطلوبة في الرد ✍️',
    });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '⏳ <b>تحديد مدة مخصصة للتوثيق الذهبي</b>',
        'اكتب في الرد على هذه الرسالة المدة المطلوبة:',
        '• بالأيام: <code>15</code> أو <code>15 يوم</code>',
        '• بالساعات: <code>12 ساعة</code> أو <code>6h</code>',
        '• بالأسابيع/الشهور: <code>2 أسبوع</code> أو <code>6 شهور</code>',
        '• مفتوح للأبد: <code>دائم</code>',
        '',
        `#vrf_gold:${targetId}`,
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        force_reply: true,
        selective: true,
        input_field_placeholder: 'مثال: 15 يوم أو 12 ساعة أو دائم',
      },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'vrf_gld') {
    const picker = await buildGoldDurationPickerPayload(targetId);
    if (!picker) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'المستخدم غير موجود.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'اختر مدة التوثيق الذهبي 👑',
    });
    const method = messageId != null ? 'editMessageText' : 'sendMessage';
    await callTelegram(botToken, method, {
      chat_id: allowedChatId,
      ...(messageId != null ? { message_id: messageId } : {}),
      text: picker.text,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: picker.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'vrf_list') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم التحديث 🔄',
    });
    const mode = targetId === 'gold' ? 'gold' : 'all';
    const panel = await buildVerifyOverviewPayload(mode);
    const method = messageId != null ? 'editMessageText' : 'sendMessage';
    await callTelegram(botToken, method, {
      chat_id: allowedChatId,
      ...(messageId != null ? { message_id: messageId } : {}),
      text: panel.text,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  let cardUid = targetId;
  if (action === 'vrf_set') {
    const lastColon = targetId.lastIndexOf(':');
    cardUid = lastColon > 0 ? targetId.slice(0, lastColon) : targetId;
    const modeCode = lastColon > 0 ? targetId.slice(lastColon + 1) : 'aut';
    const patchBody: Record<string, unknown> = {
      updated_at: new Date().toISOString(),
    };
    let toast = 'تم تحديث التوثيق ✅';
    const goldPreset = GOLD_PRESET_DAYS[modeCode];
    if (goldPreset) {
      patchBody.badge_override = 'gold';
      patchBody.gold_expires_at = goldPreset.days != null
        ? new Date(Date.now() + goldPreset.days * 24 * 60 * 60 * 1000).toISOString()
        : null;
      toast = `تم تفعيل التوثيق الذهبي (${goldPreset.label}) 👑`;
    } else if (modeCode === 'b30') {
      patchBody.badge_override = 'auto';
      patchBody.gold_expires_at = null;
      patchBody.badge_expires_at = new Date(
        Date.now() + 30 * 24 * 60 * 60 * 1000,
      ).toISOString();
      toast = 'تم تفعيل العلامة الزرقاء لمدة ٣٠ يوماً 🔵';
    } else if (modeCode === 'blu') {
      patchBody.badge_override = 'blue';
      patchBody.gold_expires_at = null;
      toast = 'تم تفعيل العلامة الزرقاء الدائمة 💎';
    } else if (modeCode === 'gry') {
      patchBody.badge_override = 'gray';
      patchBody.gold_expires_at = null;
      toast = 'تم تحويل العلامة إلى رصاصي ⚪';
    } else if (modeCode === 'non') {
      patchBody.badge_override = 'none';
      patchBody.gold_expires_at = null;
      toast = 'تم إلغاء العلامة تماماً 🚫';
    } else {
      patchBody.badge_override = 'auto';
      patchBody.gold_expires_at = null;
      toast = 'تمت إعادة التوثيق للوضع التلقائي ⚙️';
    }

    const patchRes = await supabaseRest(
      `user_verification_records?user_id=eq.${encodeURIComponent(cardUid)}`,
      {
        method: 'PATCH',
        headers: { Prefer: 'return=representation' },
        body: JSON.stringify(patchBody),
      },
    );
    if (!patchRes.ok) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تعذر تحديث التوثيق.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: toast,
    });
  } else if (action === 'vrf_add') {
    const curRes = await supabaseRest(
      `user_verification_records?user_id=eq.${encodeURIComponent(cardUid)}&select=referrals_count,badge_expires_at,badge_override&limit=1`,
    );
    const curRows = curRes.ok
      ? ((await curRes.json()) as Array<Record<string, unknown>>)
      : [];
    if (curRows.length > 0) {
      const prevCount = Number(curRows[0].referrals_count ?? 0);
      const nextCount = prevCount + 1;
      const patchBody: Record<string, unknown> = {
        referrals_count: nextCount,
        updated_at: new Date().toISOString(),
      };
      if (nextCount % 5 === 0) {
        const prevExp = curRows[0].badge_expires_at
          ? Date.parse(String(curRows[0].badge_expires_at))
          : 0;
        const baseMs = Math.max(Number.isNaN(prevExp) ? 0 : prevExp, Date.now());
        patchBody.badge_expires_at = new Date(
          baseMs + 30 * 24 * 60 * 60 * 1000,
        ).toISOString();
        if (String(curRows[0].badge_override ?? 'auto') === 'gray') {
          patchBody.badge_override = 'auto';
        }
      }
      await supabaseRest(
        `user_verification_records?user_id=eq.${encodeURIComponent(cardUid)}`,
        {
          method: 'PATCH',
          body: JSON.stringify(patchBody),
        },
      );
    }
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تمت إضافة دعوة (+١) ✅',
    });
  } else {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
  }

  const card = await buildUserVerifyCardPayload(cardUid);
  if (!card) {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'المستخدم غير موجود.',
      show_alert: true,
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const method = messageId != null ? 'editMessageText' : 'sendMessage';
  await callTelegram(botToken, method, {
    chat_id: allowedChatId,
    ...(messageId != null ? { message_id: messageId } : {}),
    text: card.text,
    parse_mode: 'HTML',
    reply_markup: { inline_keyboard: card.inlineKeyboard },
  });
  return new Response(JSON.stringify({ ok: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}
