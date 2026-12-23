import {
  buildNextBanTierHint,
  callTelegram,
  escapeHtml,
  fetchUserEmailById,
  formatBanStageLabel,
  formatCairoTimestamp,
  formatRemainingBan,
  getCairoTodayDate,
  supabaseRest,
} from './helpers.ts';

const SEASON_LABELS: Record<string, string> = {
  auto: 'تلقائي حسب التقويم',
  normal: 'الوضع العادي',
  ramadan: '🌙 زينة رمضان',
  dhul_hijjah: '🕋 زينة عشر ذي الحجة',
  friday: '🕌 نور يوم الجمعة',
};

const USERS_PAGE_SIZE = 8;

export async function notifyGardenBanToTelegram(params: {
  record: Record<string, unknown>;
  botToken: string;
  chatId: string;
}): Promise<void> {
  const { record, botToken, chatId } = params;
  const uid = String(record.user_id ?? '');
  if (!uid) return;

  const isPerm = record.is_permanently_banned === true;
  const stage = Number(record.spam_ban_stage ?? (isPerm ? 4 : 1));
  const durationMins = Number(record.last_ban_duration_minutes ?? (stage === 3 ? 1440 : stage === 2 ? 60 : 5));
  const rem = formatRemainingBan(record.spam_ban_until, isPerm);
  if (!rem) return;

  const name = String(record.display_name ?? 'ذاكر لله').trim() || 'ذاكر لله';
  const email = await fetchUserEmailById(uid);
  const count = Number(record.spam_ban_count ?? 1);
  const reason = String(record.last_ban_reason ?? '').trim() || 'الضغط السريع المتكرر دون قراءة الذكر';
  const stageLabel = formatBanStageLabel(stage, isPerm, durationMins);
  const untilLabel = isPerm ? 'دائم — لا يُفك إلا من الإدارة 🛑' : formatCairoTimestamp(record.spam_ban_until);
  const nextTierHint = buildNextBanTierHint(stage, isPerm);

  const text = [
    isPerm
      ? '🛑 <b>تنبيه حظر دائم في بستان الذكر!</b>'
      : '🚨 <b>إشعار حظر تلقائي في بستان الذكر</b>',
    '',
    `👤 <b>المستخدم:</b> ${escapeHtml(name)}`,
    email ? `📧 <b>البريد:</b> <code>${escapeHtml(email)}</code>` : '',
    `🆔 <code>${escapeHtml(uid)}</code>`,
    `📊 <b>الدرجة:</b> ${escapeHtml(stageLabel)}`,
    isPerm
      ? `⏳ <b>المدة:</b> ${escapeHtml(untilLabel)}`
      : `⏳ <b>ينتهي في (بتوقيت مصر):</b> ${escapeHtml(untilLabel || rem)}`,
    `🔢 <b>إجمالي مرات الحظر:</b> ${count}`,
    `📝 <b>السبب:</b> ${escapeHtml(reason)}`,
    '',
    nextTierHint,
  ]
    .filter(Boolean)
    .join('\n');

  const keyboard: Array<Array<Record<string, string>>> = [
    [
      { text: '🔓 فك الحظر وتصفير المخالفات', callback_data: `grd_unban:${uid}` },
      { text: '👤 فتح بطاقة المستخدم', callback_data: `grd_u:${uid}` },
    ],
  ];

  if (!isPerm) {
    keyboard.push([
      { text: '🛑 تحويل لحظر دائم', callback_data: `grd_ban_perm:${uid}` },
      { text: '🚫 قائمة المحظورين', callback_data: 'grd_banned:1' },
    ]);
  } else {
    keyboard.push([
      { text: '🚫 قائمة المحظورين', callback_data: 'grd_banned:1' },
      { text: '🌴 لوحة البستان', callback_data: 'grd_list:1' },
    ]);
  }

  await callTelegram(botToken, 'sendMessage', {
    chat_id: chatId,
    text,
    parse_mode: 'HTML',
    reply_markup: { inline_keyboard: keyboard },
  });
}

function hasActiveKahf(expiresRaw: unknown): boolean {
  if (!expiresRaw) return false;
  const ms = Date.parse(String(expiresRaw));
  const diff = ms - Date.now();
  return Number.isFinite(ms) && diff > 0 && diff <= 26 * 3_600_000;
}

function resolveFridayKahfExpiryIso(): string {
  const now = new Date();
  const cairoParts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Africa/Cairo',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    weekday: 'short',
    hour: '2-digit',
    hour12: false,
  }).formatToParts(now);
  const part = (type: string) =>
    cairoParts.find((p) => p.type === type)?.value ?? '';
  const weekday = part('weekday');
  const hour = Number(part('hour') || '0');
  const y = part('year');
  const m = part('month');
  const d = part('day');
  const baseDate = new Date(`${y}-${m}-${d}T18:30:00+02:00`);
  if (weekday === 'Thu' && hour >= 16) {
    return new Date(baseDate.getTime() + 86_400_000).toISOString();
  }
  if (weekday === 'Fri' && hour < 20) {
    return baseDate.toISOString();
  }
  return new Date(now.getTime() + 24 * 3_600_000).toISOString();
}

export async function buildGardenOverviewPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const nowIso = new Date().toISOString();
  const [settingsRes, gardensRes, bannedRes, shadowRes] = await Promise.all([
    supabaseRest(
      'garden_settings?id=eq.1&select=seasonal_theme,short_cooldown_ms,long_cooldown_ms,spam_max_rapid_taps,spam_ban_minutes&limit=1',
    ),
    supabaseRest(
      'user_dhikr_gardens?order=total_score.desc&limit=6&select=user_id,display_name,palms_count,trees_count,salawat_roses_count,treasures_count,palaces_count,total_score,is_public,is_hidden_by_admin,is_shadow_hidden_by_admin,spam_ban_until,is_permanently_banned',
    ),
    supabaseRest(
      `user_dhikr_gardens?or=(is_permanently_banned.eq.true,spam_ban_until.gt.${encodeURIComponent(nowIso)})&select=user_id`,
    ),
    supabaseRest(
      'user_dhikr_gardens?is_shadow_hidden_by_admin=eq.true&select=user_id',
    ),
  ]);

  const settingsRows = settingsRes.ok
    ? ((await settingsRes.json()) as Array<Record<string, unknown>>)
    : [];
  const settings = settingsRows[0] ?? {};
  const season = String(settings.seasonal_theme ?? 'auto');
  const maxRapid = Number(settings.spam_max_rapid_taps ?? 6);
  const banMins = Number(settings.spam_ban_minutes ?? 5);

  const gardens = gardensRes.ok
    ? ((await gardensRes.json()) as Array<Record<string, unknown>>)
    : [];
  const bannedRows = bannedRes.ok
    ? ((await bannedRes.json()) as Array<Record<string, unknown>>)
    : [];
  const shadowRows = shadowRes.ok
    ? ((await shadowRes.json()) as Array<Record<string, unknown>>)
    : [];

  let sumPalms = 0;
  let sumPalaces = 0;
  let sumTotal = 0;
  for (const g of gardens) {
    sumPalms += Number(g.palms_count ?? 0);
    sumPalaces += Number(g.palaces_count ?? 0);
    sumTotal += Number(g.total_score ?? 0);
  }

  const lines: string[] = [
    '🌴 <b>إدارة وإحصائيات بستان الذكر</b>',
    '',
    `🎨 <b>الموسم النشط:</b> ${escapeHtml(SEASON_LABELS[season] ?? season)}`,
    `🛡️ <b>حماية النقر السريع:</b> عند <b>${maxRapid}</b> ضغطات سريعة | تصعيد: <b>${banMins}د ← ١س ← ١ي ← دائم 🛑</b>`,
    `🚫 <b>المحظورون حالياً:</b> <b>${bannedRows.length}</b> | 🥷 <b>المخفيون عن الآخرين:</b> <b>${shadowRows.length}</b>`,
    `👥 <b>أعلى البساتين:</b> ${gardens.length} • 🌴 نخيل: ${sumPalms} • 🏰 قصور: ${sumPalaces} • ✨ نقاط: ${sumTotal}`,
    '',
    'اختر مستخدماً لإدارة بستانه بالكامل أو ابحث بالاسم/المعرف:',
  ];

  const kb: Array<Array<Record<string, string>>> = [
    [
      { text: '🔄 تلقائي', callback_data: 'grd_season:auto' },
      { text: '🌙 رمضان', callback_data: 'grd_season:ramadan' },
      { text: '🕋 ذو الحجة', callback_data: 'grd_season:dhul_hijjah' },
    ],
    [
      {
        text: `🚫 المحظورون مؤقتاً (${bannedRows.length})`,
        callback_data: 'grd_banned:1',
      },
      {
        text: `🥷 المخفيون عن الآخرين (${shadowRows.length})`,
        callback_data: 'grd_shadowed:1',
      },
    ],
    [
      {
        text: `⚙️ ضبط الحماية (${maxRapid} / ${banMins}د)`,
        callback_data: 'grd_cfg:1',
      },
    ],
    [
      { text: '👥 قائمة كل المستخدمين', callback_data: 'grd_uall:0' },
      { text: '🔍 بحث بالاسم / المعرف', callback_data: 'grd_search:1' },
    ],
  ];

  for (const g of gardens) {
    const uid = String(g.user_id ?? '');
    const name = String(g.display_name ?? 'ذاكر لله').trim() || 'ذاكر لله';
    const hidden = g.is_hidden_by_admin === true;
    const shadowHidden = g.is_shadow_hidden_by_admin === true;
    const isPerm = g.is_permanently_banned === true;
    const isBanned = isPerm || formatRemainingBan(g.spam_ban_until, isPerm) !== null;
    const score = Number(g.total_score ?? 0);
    const palaces = Number(g.palaces_count ?? 0);
    const icon = isPerm ? '🛑' : (isBanned ? '⛔' : (hidden ? '🚫' : (shadowHidden ? '🥷' : (g.is_public === true ? '🌴' : '🔒'))));
    kb.push([
      {
        text: `${icon} ${name.slice(0, 22)} (✨${score} | 🏰${palaces})`,
        callback_data: `grd_u:${uid}`,
      },
    ]);
  }

  kb.push([{ text: '🔄 تحديث القائمة', callback_data: 'grd_list:1' }]);
  return { text: lines.join('\n'), inlineKeyboard: kb };
}

export async function buildGardenAllUsersPayload(page = 0): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const safePage = Math.max(0, page);
  const offset = safePage * USERS_PAGE_SIZE;
  const res = await supabaseRest(
    `user_dhikr_gardens?order=updated_at.desc&limit=${USERS_PAGE_SIZE + 1}&offset=${offset}&select=user_id,display_name,palaces_count,total_score,spam_ban_until,is_permanently_banned,is_hidden_by_admin,is_shadow_hidden_by_admin,is_public`,
  );
  const rawRows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
  const hasNext = rawRows.length > USERS_PAGE_SIZE;
  const rows = rawRows.slice(0, USERS_PAGE_SIZE);

  const lines: string[] = [
    `👥 <b>جميع مستخدمي بستان الذكر (صفحة ${safePage + 1})</b>`,
    '',
    rows.length === 0
      ? 'لا يوجد مستخدمون مسجلون في هذه الصفحة.'
      : 'اضغط على أي مستخدم لفتح لوحة التحكم الكاملة في بستانه:',
  ];

  const kb: Array<Array<Record<string, string>>> = rows.map((g) => {
    const uid = String(g.user_id ?? '');
    const name = String(g.display_name ?? 'ذاكر لله').trim() || 'ذاكر لله';
    const isPerm = g.is_permanently_banned === true;
    const isBanned = isPerm || formatRemainingBan(g.spam_ban_until, isPerm) !== null;
    const hidden = g.is_hidden_by_admin === true;
    const shadowHidden = g.is_shadow_hidden_by_admin === true;
    const icon = isPerm ? '🛑' : (isBanned ? '⛔' : (hidden ? '🚫' : (shadowHidden ? '🥷' : (g.is_public === true ? '🌴' : '🔒'))));
    const score = Number(g.total_score ?? 0);
    const palaces = Number(g.palaces_count ?? 0);
    return [
      {
        text: `${icon} ${name.slice(0, 22)} (✨${score} | 🏰${palaces})`,
        callback_data: `grd_u:${uid}`,
      },
    ];
  });

  const navRow: Array<Record<string, string>> = [];
  if (safePage > 0) {
    navRow.push({ text: '⬅️ السابق', callback_data: `grd_uall:${safePage - 1}` });
  }
  if (hasNext) {
    navRow.push({ text: 'التالي ➡️', callback_data: `grd_uall:${safePage + 1}` });
  }
  if (navRow.length > 0) {
    kb.push(navRow);
  }
  kb.push([
    { text: '🔍 بحث بالاسم / المعرف', callback_data: 'grd_search:1' },
    { text: '🔙 القائمة الرئيسية', callback_data: 'grd_list:1' },
  ]);

  return { text: lines.join('\n'), inlineKeyboard: kb };
}

export async function buildGardenShadowHiddenListPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const res = await supabaseRest(
    'user_dhikr_gardens?is_shadow_hidden_by_admin=eq.true&order=updated_at.desc&limit=20&select=user_id,display_name,palaces_count,total_score,is_public',
  );
  const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];

  const lines: string[] = [
    '🥷 <b>قائمة المخفيين عن الآخرين (يظهر لهم فقط)</b>',
    '',
    rows.length === 0
      ? '✅ لا يوجد أي مستخدم مخفي صامتاً حالياً.'
      : 'هؤلاء المستخدمون يرون أنفسهم وبساتينهم في بستان الذاكرين بشكل طبيعي، بينما لا يراهم أي مستخدم آخر:',
  ];

  const kb: Array<Array<Record<string, string>>> = [];
  for (const r of rows) {
    const uid = String(r.user_id ?? '');
    const name = String(r.display_name ?? 'ذاكر لله').trim() || 'ذاكر لله';
    const score = Number(r.total_score ?? 0);
    const palaces = Number(r.palaces_count ?? 0);
    lines.push(`• 🥷 <b>${escapeHtml(name)}</b> (✨${score} | 🏰${palaces})`);
    kb.push([
      {
        text: `✅ إظهاره للجميع: ${name.slice(0, 16)}`,
        callback_data: `grd_shadow_list:${uid}`,
      },
      {
        text: '👤 تفاصيل',
        callback_data: `grd_u:${uid}`,
      },
    ]);
  }

  kb.push([
    { text: '🔄 تحديث القائمة', callback_data: 'grd_shadowed:1' },
    { text: '🔙 رجوع لبستان الذكر', callback_data: 'grd_list:1' },
  ]);

  return { text: lines.join('\n'), inlineKeyboard: kb };
}

export async function buildGardenBannedListPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const nowIso = new Date().toISOString();
  const res = await supabaseRest(
    `user_dhikr_gardens?or=(is_permanently_banned.eq.true,spam_ban_until.gt.${encodeURIComponent(nowIso)})&order=is_permanently_banned.desc,spam_ban_until.desc&limit=20&select=user_id,display_name,spam_ban_until,spam_ban_count,spam_ban_stage,is_permanently_banned,last_ban_duration_minutes,last_ban_reason`,
  );
  const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];

  const lines: string[] = [
    '🚫 <b>قائمة المحظورين حالياً في بستان الذكر</b>',
    '',
  ];

  const kb: Array<Array<Record<string, string>>> = [];

  if (rows.length === 0) {
    lines.push('✅ لا يوجد أي مستخدم محظور في بستان الذكر حالياً.');
  } else {
    for (const r of rows) {
      const uid = String(r.user_id ?? '');
      const name = String(r.display_name ?? 'ذاكر لله').trim() || 'ذاكر لله';
      const isPerm = r.is_permanently_banned === true;
      const rem = formatRemainingBan(r.spam_ban_until, isPerm) ?? 'منتهي';
      const count = Number(r.spam_ban_count ?? 0);
      const stage = Number(r.spam_ban_stage ?? (isPerm ? 4 : 1));
      const reason = String(r.last_ban_reason ?? '').trim();
      lines.push(
        isPerm
          ? `• 🛑 <b>${escapeHtml(name)}</b> — <b>حظر دائم</b> (مرحلة ${stage}/4 | مرات الحظر: ${count})`
          : `• ⛔ <b>${escapeHtml(name)}</b> — متبقي: <b>${escapeHtml(rem)}</b> (مرحلة ${stage}/4 | مرات الحظر: ${count})`,
      );
      if (reason) {
        lines.push(`  📝 ${escapeHtml(reason)}`);
      }
      kb.push([
        {
          text: isPerm
            ? `🔓 فك الدائم: ${name.slice(0, 16)}`
            : `🔓 فك حظر: ${name.slice(0, 14)} (${rem})`,
          callback_data: `grd_unban_list:${uid}`,
        },
        {
          text: '👤 تفاصيل',
          callback_data: `grd_u:${uid}`,
        },
      ]);
    }
  }

  kb.push([
    { text: '🔄 تحديث المحظورين', callback_data: 'grd_banned:1' },
    { text: '🔙 رجوع لبستان الذكر', callback_data: 'grd_list:1' },
  ]);

  return { text: lines.join('\n'), inlineKeyboard: kb };
}

export async function buildGardenProtectionConfigPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const res = await supabaseRest(
    'garden_settings?id=eq.1&select=spam_max_rapid_taps,spam_ban_minutes,short_cooldown_ms,long_cooldown_ms&limit=1',
  );
  const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
  const s = rows[0] ?? {};
  const maxRapid = Number(s.spam_max_rapid_taps ?? 6);
  const banMins = Number(s.spam_ban_minutes ?? 5);
  const shortMs = Number(s.short_cooldown_ms ?? 1200);
  const longMs = Number(s.long_cooldown_ms ?? 2000);

  const text = [
    '⚙️ <b>إعدادات حماية النقر السريع في بستان الذكر</b>',
    '',
    `👆 <b>حد الضغطات السريعة الموجب للحظر (خلال ١٠ ثوانٍ):</b> <b>${maxRapid}</b> ضغطات`,
    `⏱️ <b>مدة الحظر التلقائي:</b> <b>${banMins}</b> دقائق`,
    `⏳ <b>مهلة الذكر الحالية:</b> قصير ${shortMs}ms | طويل ${longMs}ms`,
    '',
    'اختر القيم مباشرة من الأزرار أو اضغط إدخال مخصص:',
  ].join('\n');

  const tapOptions = [4, 5, 6, 8, 10];
  const minOptions = [3, 5, 10, 15, 30];

  const kb: Array<Array<Record<string, string>>> = [
    tapOptions.map((n) => ({
      text: `${n === maxRapid ? '✅ ' : ''}${n} ضغطات`,
      callback_data: `grd_set_taps:${n}`,
    })),
    minOptions.map((m) => ({
      text: `${m === banMins ? '✅ ' : ''}${m} د`,
      callback_data: `grd_set_mins:${m}`,
    })),
    [{ text: '✏️ إدخال عدد ضغطات ومدة مخصصة', callback_data: 'grd_cfg_custom:1' }],
    [{ text: '🔙 رجوع لبستان الذكر', callback_data: 'grd_list:1' }],
  ];

  return { text, inlineKeyboard: kb };
}

export async function buildGardenUserCardPayload(userId: string): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
} | null> {
  const res = await supabaseRest(
    `user_dhikr_gardens?user_id=eq.${encodeURIComponent(userId)}&select=user_id,display_name,intention_banner,palms_count,trees_count,salawat_roses_count,treasures_count,palaces_count,rawatib_palaces_count,morning_evening_completions,night_lanterns_count,kahf_light_expires_at,blessings_count,total_score,weekly_points,is_public,is_hidden_by_admin,is_shadow_hidden_by_admin,spam_ban_until,spam_ban_count,spam_ban_stage,is_permanently_banned,last_ban_duration_minutes,last_ban_reason&limit=1`,
  );
  const rows = res.ok
    ? ((await res.json()) as Array<Record<string, unknown>>)
    : [];
  if (rows.length === 0) return null;

  const g = rows[0];
  const uid = String(g.user_id ?? '');
  const email = await fetchUserEmailById(uid);
  const hidden = g.is_hidden_by_admin === true;
  const shadowHidden = g.is_shadow_hidden_by_admin === true;
  const intention = String(g.intention_banner ?? '').trim();
  const isPerm = g.is_permanently_banned === true;
  const remBan = formatRemainingBan(g.spam_ban_until, isPerm);
  const isBanned = isPerm || remBan !== null;
  const banCount = Number(g.spam_ban_count ?? 0);
  const banStage = Number(g.spam_ban_stage ?? (isPerm ? 4 : 0));
  const lastDurMins = Number(g.last_ban_duration_minutes ?? 0);
  const banReason = String(g.last_ban_reason ?? '').trim();
  const kahfOn = hasActiveKahf(g.kahf_light_expires_at);

  const banStatusLine = isPerm
    ? '🛑 <b>حالة الحظر:</b> <b>حظر دائم (لا يُفك إلا من الإدارة)</b>'
    : (isBanned
        ? `⛔ <b>حالة الحظر:</b> محظور مؤقتاً (متبقي <b>${escapeHtml(remBan)}</b>)`
        : '✅ <b>حالة الحظر:</b> غير محظور');

  const text = [
    '🌴 <b>تفاصيل بستان مستخدم</b>',
    '',
    `👤 <b>الاسم:</b> ${escapeHtml(g.display_name ?? 'ذاكر لله')}`,
    email ? `📧 <b>البريد:</b> <code>${escapeHtml(email)}</code>` : '',
    `🆔 <code>${escapeHtml(uid)}</code>`,
    intention ? `🤍 <b>النية:</b> ${escapeHtml(intention)}` : '🤍 <b>النية:</b> غير محددة',
    `🌴 النخيل: <b>${Number(g.palms_count ?? 0)}</b> | 🌳 الأشجار: <b>${Number(g.trees_count ?? 0)}</b>`,
    `🌸 الورود: <b>${Number(g.salawat_roses_count ?? 0)}</b> | 💎 الكنوز: <b>${Number(g.treasures_count ?? 0)}</b>`,
    `🏰 القصور: <b>${Number(g.palaces_count ?? 0)}</b> (رواتب: ${Number(g.rawatib_palaces_count ?? 0)})`,
    `💧 النهر: <b>${Number(g.morning_evening_completions ?? 0)}</b> | 🏮 فوانيس: <b>${Number(g.night_lanterns_count ?? 0)}</b> | 🌧️ الغيث: <b>${Number(g.blessings_count ?? 0)}</b>`,
    `🕌 نور الكهف: <b>${kahfOn ? 'مضيء ✨' : 'غير مفعل'}</b> | ✨ النقاط: <b>${Number(g.total_score ?? 0)}</b> (أسبوعي: ${Number(g.weekly_points ?? 0)})`,
    `👁️ <b>الظهور:</b> ${hidden ? 'مخفي كلياً عن الجميع 🚫' : (shadowHidden ? 'مخفي عن الآخرين (يظهر له فقط 🥷)' : (g.is_public === true ? 'ظاهر للجميع ✅' : 'خاص 🔒'))}`,
    banStatusLine,
    `📊 <b>درجة التصعيد الحالية:</b> ${escapeHtml(formatBanStageLabel(banStage, isPerm, lastDurMins))}`,
    `🔢 <b>إجمالي مرات الحظر السابقة:</b> ${banCount}`,
    banReason ? `📝 <b>آخر سبب حظر:</b> ${escapeHtml(banReason)}` : '',
  ]
    .filter(Boolean)
    .join('\n');

  const banRow: Array<Record<string, string>> = isBanned
    ? [
        { text: '🔓 فك الحظر وتصفير المرحلة', callback_data: `grd_unban:${uid}` },
        isPerm
          ? { text: '⏱️ تخفيف لـ ١٥ د', callback_data: `grd_ban:${uid}:15` }
          : { text: '🛑 تحويل لحظر دائم', callback_data: `grd_ban_perm:${uid}` },
      ]
    : [
        { text: '⛔ ٥ د', callback_data: `grd_ban:${uid}:5` },
        { text: '⛔ ساعة', callback_data: `grd_ban:${uid}:60` },
        { text: '⛔ يوم', callback_data: `grd_ban:${uid}:1440` },
        { text: '🛑 دائم', callback_data: `grd_ban_perm:${uid}` },
      ];

  return {
    text,
    inlineKeyboard: [
      [{ text: '🎛️ تعديل عناصر البستان (شجر / قصور / نخل / ...)', callback_data: `grd_ed:${uid}` }],
      banRow,
      [{ text: '✏️ حظر بمدة مخصصة وسبب', callback_data: `grd_ban_ask:${uid}` }],
      [
        shadowHidden
          ? { text: '✅ إلغاء الإخفاء الصامت وإظهاره للجميع', callback_data: `grd_shadow:${uid}:0` }
          : { text: '🥷 إخفاء عن الآخرين (يظهر له فقط)', callback_data: `grd_shadow:${uid}:1` },
      ],
      [
        hidden
          ? { text: '✅ إلغاء الإخفاء وإظهاره', callback_data: `grd_hide:${uid}:0` }
          : { text: '🚫 إخفاء البستان من المعرض', callback_data: `grd_hide:${uid}:1` },
      ],
      [{ text: '✉️ إرسال رسالة خاصة لهذا المستخدم', callback_data: `dm_user:${uid}` }],
      [
        { text: '👥 كل المستخدمين', callback_data: 'grd_uall:0' },
        { text: '🔙 القائمة الرئيسية', callback_data: 'grd_list:1' },
      ],
    ],
  };
}

export async function buildGardenEditElementsPayload(userId: string): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
} | null> {
  const res = await supabaseRest(
    `user_dhikr_gardens?user_id=eq.${encodeURIComponent(userId)}&select=user_id,display_name,palms_count,trees_count,salawat_roses_count,treasures_count,palaces_count,rawatib_palaces_count,morning_evening_completions,night_lanterns_count,kahf_light_expires_at,blessings_count,total_score,weekly_points&limit=1`,
  );
  const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
  if (rows.length === 0) return null;
  const g = rows[0];
  const uid = String(g.user_id ?? '');
  const kahfOn = hasActiveKahf(g.kahf_light_expires_at);

  const text = [
    `🎛️ <b>التحكم الكامل في بستان:</b> ${escapeHtml(g.display_name ?? 'ذاكر لله')}`,
    '',
    `🌴 النخيل: <b>${Number(g.palms_count ?? 0)}</b>  |  🌳 الأشجار: <b>${Number(g.trees_count ?? 0)}</b>`,
    `🌸 الورود: <b>${Number(g.salawat_roses_count ?? 0)}</b>  |  💎 الكنوز: <b>${Number(g.treasures_count ?? 0)}</b>`,
    `🏰 القصور: <b>${Number(g.palaces_count ?? 0)}</b>  |  🕌 الرواتب: <b>${Number(g.rawatib_palaces_count ?? 0)}</b>`,
    `💧 النهر (الأذكار): <b>${Number(g.morning_evening_completions ?? 0)}</b>  |  🏮 الفوانيس: <b>${Number(g.night_lanterns_count ?? 0)}</b>`,
    `🌧️ الغيث: <b>${Number(g.blessings_count ?? 0)}</b>  |  ✨ نور الكهف: <b>${kahfOn ? 'مفعل' : 'متوقف'}</b>`,
    `🏆 النقاط الكلية: <b>${Number(g.total_score ?? 0)}</b>  |  📅 الأسبوع: <b>${Number(g.weekly_points ?? 0)}</b>`,
    '',
    'اختر الزيادة (+) أو الإنقاص (-) أو اكتب أي رقم مخصص:',
  ].join('\n');

  return {
    text,
    inlineKeyboard: [
      [
        { text: '🌴 +10 نخل', callback_data: `grd_q:${uid}:p+10` },
        { text: '🌴 -10 نخل', callback_data: `grd_q:${uid}:p-10` },
        { text: '🌳 +10 شجر', callback_data: `grd_q:${uid}:t+10` },
        { text: '🌳 -10 شجر', callback_data: `grd_q:${uid}:t-10` },
      ],
      [
        { text: '🌸 +10 ورد', callback_data: `grd_q:${uid}:r+10` },
        { text: '🌸 -10 ورد', callback_data: `grd_q:${uid}:r-10` },
        { text: '💎 +10 كنز', callback_data: `grd_q:${uid}:c+10` },
        { text: '💎 -10 كنز', callback_data: `grd_q:${uid}:c-10` },
      ],
      [
        { text: '🏰 +5 قصور', callback_data: `grd_q:${uid}:a+5` },
        { text: '🏰 -5 قصور', callback_data: `grd_q:${uid}:a-5` },
        { text: '💧 +1 نهر', callback_data: `grd_q:${uid}:m+1` },
        { text: '💧 -1 نهر', callback_data: `grd_q:${uid}:m-1` },
      ],
      [
        { text: '🏮 +1 فانوس', callback_data: `grd_q:${uid}:n+1` },
        { text: '🏮 -1 فانوس', callback_data: `grd_q:${uid}:n-1` },
        { text: '🌧️ +1 غيث', callback_data: `grd_q:${uid}:b+1` },
        { text: '🌧️ -1 غيث', callback_data: `grd_q:${uid}:b-1` },
      ],
      [
        kahfOn
          ? { text: '🌑 إطفاء نور الجمعة', callback_data: `grd_q:${uid}:k0` }
          : { text: '✨ تفعيل نور الجمعة', callback_data: `grd_q:${uid}:k+7` },
        { text: '🌿 إتمام روضة (+60/50/80/40/25)', callback_data: `grd_q:${uid}:full` },
      ],
      [
        { text: '✏️ إدخال أرقام مخصصة كتابةً', callback_data: `grd_custom:${uid}` },
        { text: '🧹 تصفير البستان', callback_data: `grd_zero_ask:${uid}` },
      ],
      [{ text: '🔙 رجوع لبطاقة المستخدم', callback_data: `grd_u:${uid}` }],
    ],
  };
}

interface GardenElementPatch {
  palmsDelta?: number;
  palmsSet?: number;
  treesDelta?: number;
  treesSet?: number;
  rosesDelta?: number;
  rosesSet?: number;
  treasuresDelta?: number;
  treasuresSet?: number;
  palacesDelta?: number;
  palacesSet?: number;
  rawatibDelta?: number;
  rawatibSet?: number;
  morningDelta?: number;
  morningSet?: number;
  nightDelta?: number;
  nightSet?: number;
  blessingsDelta?: number;
  blessingsSet?: number;
  kahfDays?: number;
  resetAll?: boolean;
}

const clampCount = (v: number) => Math.max(0, Math.min(999_999_999, Math.round(v)));

async function applyGardenElementPatch(
  userId: string,
  patch: GardenElementPatch,
): Promise<boolean> {
  const res = await supabaseRest(
    `user_dhikr_gardens?user_id=eq.${encodeURIComponent(userId)}&select=palms_count,trees_count,salawat_roses_count,treasures_count,palaces_count,rawatib_palaces_count,morning_evening_completions,challenge_rivers_count,challenge_tasbeeh_progress,night_lanterns_count,kahf_completions_count,blessings_count,kahf_light_expires_at,total_score,weekly_points,last_watered_date&limit=1`,
  );
  const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
  if (rows.length === 0) return false;
  const cur = rows[0];

  let nextPalms = Number(cur.palms_count ?? 0);
  let nextTrees = Number(cur.trees_count ?? 0);
  let nextRoses = Number(cur.salawat_roses_count ?? 0);
  let nextTreasures = Number(cur.treasures_count ?? 0);
  let nextPalaces = Number(cur.palaces_count ?? 0);
  let nextRawatib = Number(cur.rawatib_palaces_count ?? 0);
  let nextMorning = Number(cur.morning_evening_completions ?? 0);
  let nextNight = Number(cur.night_lanterns_count ?? 0);
  let nextBlessings = Number(cur.blessings_count ?? 0);
  let nextKahf = cur.kahf_light_expires_at ? String(cur.kahf_light_expires_at) : null;
  let nextChallengeRivers = Number(cur.challenge_rivers_count ?? 0);
  let nextChallengeProg = Number(cur.challenge_tasbeeh_progress ?? 0);
  let nextKahfCount = Number(cur.kahf_completions_count ?? 0);

  if (patch.resetAll) {
    nextPalms = 0;
    nextTrees = 0;
    nextRoses = 0;
    nextTreasures = 0;
    nextPalaces = 0;
    nextRawatib = 0;
    nextMorning = 0;
    nextNight = 0;
    nextBlessings = 0;
    nextKahf = null;
    nextChallengeRivers = 0;
    nextChallengeProg = 0;
    nextKahfCount = 0;
  } else {
    if (patch.palmsSet !== undefined) nextPalms = patch.palmsSet;
    if (patch.palmsDelta !== undefined) nextPalms += patch.palmsDelta;
    if (patch.treesSet !== undefined) nextTrees = patch.treesSet;
    if (patch.treesDelta !== undefined) nextTrees += patch.treesDelta;
    if (patch.rosesSet !== undefined) nextRoses = patch.rosesSet;
    if (patch.rosesDelta !== undefined) nextRoses += patch.rosesDelta;
    if (patch.treasuresSet !== undefined) nextTreasures = patch.treasuresSet;
    if (patch.treasuresDelta !== undefined) nextTreasures += patch.treasuresDelta;
    if (patch.palacesSet !== undefined) nextPalaces = patch.palacesSet;
    if (patch.palacesDelta !== undefined) nextPalaces += patch.palacesDelta;
    if (patch.rawatibSet !== undefined) nextRawatib = patch.rawatibSet;
    if (patch.rawatibDelta !== undefined) nextRawatib += patch.rawatibDelta;
    if (patch.morningSet !== undefined) nextMorning = patch.morningSet;
    if (patch.morningDelta !== undefined) nextMorning += patch.morningDelta;
    if (patch.nightSet !== undefined) nextNight = patch.nightSet;
    if (patch.nightDelta !== undefined) nextNight += patch.nightDelta;
    if (patch.blessingsSet !== undefined) nextBlessings = patch.blessingsSet;
    if (patch.blessingsDelta !== undefined) nextBlessings += patch.blessingsDelta;
    if (patch.kahfDays !== undefined) {
      nextKahf = patch.kahfDays > 0
        ? (patch.kahfDays === 1
            ? resolveFridayKahfExpiryIso()
            : new Date(Date.now() + patch.kahfDays * 86_400_000).toISOString())
        : null;
    }
  }

  nextPalms = clampCount(nextPalms);
  nextTrees = clampCount(nextTrees);
  nextRoses = clampCount(nextRoses);
  nextTreasures = clampCount(nextTreasures);
  nextPalaces = clampCount(nextPalaces);
  nextRawatib = clampCount(nextRawatib);
  nextMorning = clampCount(nextMorning);
  nextNight = clampCount(nextNight);
  nextBlessings = clampCount(nextBlessings);
  nextChallengeRivers = Math.min(clampCount(nextChallengeRivers), nextMorning);

  const prevTotal = Number(cur.total_score ?? 0);
  const prevWeekly = Number(cur.weekly_points ?? 0);
  const nextTotal =
    nextPalms +
    nextTrees +
    nextRoses +
    nextTreasures +
    nextPalaces * 15 +
    nextMorning * 5 +
    nextNight * 5 +
    nextKahfCount * 10;
  const nextWeekly = patch.resetAll
    ? 0
    : Math.max(0, prevWeekly + (nextTotal - prevTotal));
  const nowIso = new Date().toISOString();
  const todayDate = nowIso.slice(0, 10);

  const patchBody: Record<string, unknown> = {
    palms_count: nextPalms,
    trees_count: nextTrees,
    salawat_roses_count: nextRoses,
    treasures_count: nextTreasures,
    palaces_count: nextPalaces,
    rawatib_palaces_count: nextRawatib,
    morning_evening_completions: nextMorning,
    challenge_rivers_count: nextChallengeRivers,
    challenge_tasbeeh_progress: nextChallengeProg,
    night_lanterns_count: nextNight,
    kahf_completions_count: nextKahfCount,
    blessings_count: nextBlessings,
    kahf_light_expires_at: nextKahf,
    total_score: nextTotal,
    weekly_points: nextWeekly,
    last_watered_date: nextTotal > prevTotal ? todayDate : cur.last_watered_date,
    last_synced_at: nowIso,
    updated_at: nowIso,
  };
  if (patch.resetAll) {
    patchBody.realm_baselines = {};
  }

  const updateRes = await supabaseRest(
    `user_dhikr_gardens?user_id=eq.${encodeURIComponent(userId)}`,
    {
      method: 'PATCH',
      body: JSON.stringify(patchBody),
    },
  );
  if (!updateRes.ok) return false;

  if (!patch.resetAll) {
    try {
      await supabaseRest('rpc/admin_reconcile_garden_baselines', {
        method: 'POST',
        body: JSON.stringify({ p_uid: userId }),
      });
    } catch (_) {}
  }
  return true;
}

async function applyAdminBan(
  userId: string,
  minutes: number,
  reason: string,
  permanent = false,
): Promise<void> {
  const safeMins = permanent ? 0 : Math.max(1, Math.min(1440, Math.round(minutes)));
  const banUntilIso = permanent ? null : new Date(Date.now() + safeMins * 60_000).toISOString();
  const stage = permanent
    ? 4
    : (safeMins >= 1440 ? 3 : (safeMins >= 60 ? 2 : 1));
  const cairoToday = getCairoTodayDate();
  const res = await supabaseRest(
    `user_dhikr_gardens?user_id=eq.${encodeURIComponent(userId)}&select=spam_ban_count&limit=1`,
  );
  const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
  const prevCount = Number(rows[0]?.spam_ban_count ?? 0);
  await supabaseRest(`user_dhikr_gardens?user_id=eq.${encodeURIComponent(userId)}`, {
    method: 'PATCH',
    body: JSON.stringify({
      spam_ban_until: banUntilIso,
      spam_ban_count: prevCount + 1,
      spam_ban_stage: stage,
      spam_ban_stage_date: cairoToday,
      is_permanently_banned: permanent,
      last_ban_duration_minutes: safeMins,
      last_ban_source: 'admin',
      last_ban_reason: reason.slice(0, 200),
      updated_at: new Date().toISOString(),
    }),
  });
}

async function applyAdminUnban(userId: string): Promise<void> {
  const nowIso = new Date().toISOString();
  await supabaseRest(`user_dhikr_gardens?user_id=eq.${encodeURIComponent(userId)}`, {
    method: 'PATCH',
    body: JSON.stringify({
      spam_ban_until: null,
      is_permanently_banned: false,
      spam_ban_stage: 0,
      spam_ban_stage_date: null,
      last_ban_duration_minutes: 0,
      last_ban_source: '',
      unbanned_at: nowIso,
      updated_at: nowIso,
    }),
  });
}

function parseQuickOp(op: string): { patch: GardenElementPatch; toast: string } | null {
  if (op === 'full') {
    return {
      patch: {
        palmsDelta: 60,
        treesDelta: 50,
        rosesDelta: 80,
        treasuresDelta: 40,
        palacesDelta: 25,
      },
      toast: 'تمت إضافة عناصر روضة كاملة بنجاح 🌿✨',
    };
  }
  if (op === 'k+7') {
    return { patch: { kahfDays: 1 }, toast: 'تم تفعيل نور الجمعة حتى مغرب الجمعة ✨' };
  }
  if (op === 'k0') {
    return { patch: { kahfDays: 0 }, toast: 'تم إيقاف نور الجمعة 🌑' };
  }
  const m = op.match(/^([ptracmnb])([+-]\d+)$/);
  if (!m) return null;
  const kind = m[1];
  const delta = Number(m[2]);
  if (!Number.isFinite(delta)) return null;
  const label = delta >= 0 ? `+${delta}` : `${delta}`;
  switch (kind) {
    case 'p':
      return { patch: { palmsDelta: delta }, toast: `تم تعديل النخل (${label}) 🌴` };
    case 't':
      return { patch: { treesDelta: delta }, toast: `تم تعديل الشجر (${label}) 🌳` };
    case 'r':
      return { patch: { rosesDelta: delta }, toast: `تم تعديل الورود (${label}) 🌸` };
    case 'c':
      return { patch: { treasuresDelta: delta }, toast: `تم تعديل الكنوز (${label}) 💎` };
    case 'a':
      return { patch: { palacesDelta: delta }, toast: `تم تعديل القصور (${label}) 🏰` };
    case 'm':
      return { patch: { morningDelta: delta }, toast: `تم تعديل النهر (${label}) 💧` };
    case 'n':
      return { patch: { nightDelta: delta }, toast: `تم تعديل الفوانيس (${label}) 🏮` };
    case 'b':
      return { patch: { blessingsDelta: delta }, toast: `تم تعديل الغيث (${label}) 🌧️` };
    default:
      return null;
  }
}

export async function handleGardenCallback(params: {
  action: string;
  targetId: string;
  callbackId: string;
  messageId: unknown;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { action, targetId, callbackId, messageId, botToken, allowedChatId } = params;
  const sendOrEdit = async (
    text: string,
    inlineKeyboard: Array<Array<Record<string, string>>>,
  ) => {
    const method = messageId != null ? 'editMessageText' : 'sendMessage';
    await callTelegram(botToken, method, {
      chat_id: allowedChatId,
      ...(messageId != null ? { message_id: messageId } : {}),
      text,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: inlineKeyboard },
    });
  };

  if (action === 'grd_list') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم التحديث ✓',
    });
    const panel = await buildGardenOverviewPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'grd_uall') {
    const page = Number(targetId) || 0;
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    const panel = await buildGardenAllUsersPayload(page);
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'grd_banned') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم تحديث قائمة المحظورين ✓',
    });
    const panel = await buildGardenBannedListPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'grd_shadowed') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم تحديث قائمة المخفيين عن الآخرين ✓',
    });
    const panel = await buildGardenShadowHiddenListPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'grd_shadow_list') {
    await supabaseRest(`user_dhikr_gardens?user_id=eq.${encodeURIComponent(targetId)}`, {
      method: 'PATCH',
      body: JSON.stringify({
        is_shadow_hidden_by_admin: false,
        updated_at: new Date().toISOString(),
      }),
    });
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم إظهار البستان للجميع ✅',
    });
    const panel = await buildGardenShadowHiddenListPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'grd_cfg') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    const panel = await buildGardenProtectionConfigPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'grd_ed') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    const panel = await buildGardenEditElementsPayload(targetId);
    if (panel) {
      await sendOrEdit(panel.text, panel.inlineKeyboard);
    }
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'grd_q') {
    const lastColon = targetId.lastIndexOf(':');
    const uid = lastColon > 0 ? targetId.slice(0, lastColon) : '';
    const op = lastColon > 0 ? targetId.slice(lastColon + 1) : '';
    const parsed = parseQuickOp(op);
    if (!uid || !parsed) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'إجراء غير صالح.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const ok = await applyGardenElementPatch(uid, parsed.patch);
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: ok ? parsed.toast : 'تعذر تحديث البستان الآن.',
      show_alert: !ok,
    });
    const panel = await buildGardenEditElementsPayload(uid);
    if (panel) {
      await sendOrEdit(panel.text, panel.inlineKeyboard);
    }
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'grd_zero_ask') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    await sendOrEdit(
      '⚠️ <b>تأكيد تصفير البستان بالكامل</b>\n\nهل أنت متأكد من تصفير جميع النخيل والأشجار والورود والكنوز والقصور والنهر والغيث والنقاط لهذا المستخدم؟ لا يمكن التراجع عن هذه الخطوة.',
      [
        [
          { text: '✅ نعم، صفّر البستان', callback_data: `grd_zero_ok:${targetId}` },
          { text: '❌ تراجع', callback_data: `grd_ed:${targetId}` },
        ],
      ],
    );
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'grd_zero_ok') {
    const ok = await applyGardenElementPatch(targetId, { resetAll: true });
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: ok ? 'تم تصفير البستان بالكامل ✓' : 'تعذر تصفير البستان.',
      show_alert: !ok,
    });
    const panel = await buildGardenEditElementsPayload(targetId);
    if (panel) {
      await sendOrEdit(panel.text, panel.inlineKeyboard);
    }
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'grd_custom') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '✏️ <b>تعديل عناصر البستان بالأرقام المخصصة</b>',
        'اكتب سطراً أو أكثر بصيغة <code>العنصر +رقم</code> أو <code>-رقم</code> أو <code>=رقم</code> للتعيين المباشر:',
        '',
        '• <code>نخل +50</code>  أو  <code>نخل =120</code>',
        '• <code>شجر +30</code>  أو  <code>شجر -10</code>',
        '• <code>ورد +40</code>  |  <code>كنوز +20</code>  |  <code>قصور +15</code>',
        '• <code>رواتب +2</code>  |  <code>نهر +3</code>  |  <code>فوانيس +2</code>',
        '• <code>غيث +5</code>   |  <code>كهف 7</code> (أيام أو 0 للإطفاء)',
        '',
        `#grd_custom:${targetId}`,
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        force_reply: true,
        selective: true,
        input_field_placeholder: 'نخل +50 ثم شجر +30 ثم قصور =25',
      },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'grd_set_taps' || action === 'grd_set_mins') {
    const num = Number(targetId);
    const patchBody: Record<string, unknown> = {
      updated_at: new Date().toISOString(),
    };
    if (action === 'grd_set_taps' && num >= 3 && num <= 25) {
      patchBody.spam_max_rapid_taps = num;
    } else if (action === 'grd_set_mins' && num >= 1 && num <= 1440) {
      patchBody.spam_ban_minutes = num;
    }
    await supabaseRest('garden_settings?id=eq.1', {
      method: 'PATCH',
      body: JSON.stringify(patchBody),
    });
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم تحديث إعدادات الحماية ✅',
    });
    const panel = await buildGardenProtectionConfigPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'grd_cfg_custom') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '⚙️ <b>ضبط حد الضغطات ومدة الحظر يدوياً</b>',
        'اكتب في الرد رقمين بينهما مسافة:',
        '<code>عدد_الضغطات مدة_الحظر_بالدقائق</code>',
        'مثال: <code>6 5</code> (يعني حظر عند ٦ ضغطات سريعة لمدة ٥ دقائق)',
        '',
        '#grd_cfg_custom',
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        force_reply: true,
        selective: true,
        input_field_placeholder: '6 5',
      },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'grd_search') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '🔍 <b>بحث عن مستخدم في بستان الذكر</b>',
        'اكتب جزءاً من اسم المستخدم أو الـ User UUID للوصول لبستانه وإدارة عناصره وحظره:',
        '',
        '#grd_search',
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        force_reply: true,
        selective: true,
        input_field_placeholder: 'اسم المستخدم أو المعرف...',
      },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'grd_ban_ask') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '⛔ <b>حظر مستخدم بمدة مخصصة</b>',
        'اكتب عدد الدقائق في السطر الأول، والسبب (اختياري) في السطر الثاني:',
        'مثال:',
        '<code>10</code>',
        '<code>التكرار السريع بدون قراءة</code>',
        '',
        `#grd_ban_mins:${targetId}`,
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        force_reply: true,
        selective: true,
        input_field_placeholder: 'عدد الدقائق ثم السبب...',
      },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'grd_season') {
    const allowed = ['auto', 'normal', 'ramadan', 'dhul_hijjah', 'friday'];
    const nextSeason = allowed.includes(targetId) ? targetId : 'auto';
    await supabaseRest('garden_settings?id=eq.1', {
      method: 'PATCH',
      body: JSON.stringify({
        seasonal_theme: nextSeason,
        updated_at: new Date().toISOString(),
      }),
    });
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: `تم تغيير الموسم إلى: ${SEASON_LABELS[nextSeason] ?? nextSeason} ✓`,
    });
    const panel = await buildGardenOverviewPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'grd_unban_list') {
    await applyAdminUnban(targetId);
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم فك الحظر عن المستخدم بنجاح 🔓✅',
    });
    const panel = await buildGardenBannedListPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  let cardUid = targetId;
  let toastText = '';
  if (action === 'grd_hide') {
    const lastColon = targetId.lastIndexOf(':');
    cardUid = lastColon > 0 ? targetId.slice(0, lastColon) : targetId;
    const hideFlag = lastColon > 0 ? targetId.slice(lastColon + 1) === '1' : true;
    await supabaseRest(`user_dhikr_gardens?user_id=eq.${encodeURIComponent(cardUid)}`, {
      method: 'PATCH',
      body: JSON.stringify({
        is_hidden_by_admin: hideFlag,
        ...(hideFlag ? { is_shadow_hidden_by_admin: false } : {}),
        updated_at: new Date().toISOString(),
      }),
    });
    toastText = hideFlag ? 'تم إخفاء البستان من المعرض العام 🚫' : 'تم إعادة إظهار البستان ✅';
  } else if (action === 'grd_shadow') {
    const lastColon = targetId.lastIndexOf(':');
    cardUid = lastColon > 0 ? targetId.slice(0, lastColon) : targetId;
    const shadowFlag = lastColon > 0 ? targetId.slice(lastColon + 1) === '1' : true;
    await supabaseRest(`user_dhikr_gardens?user_id=eq.${encodeURIComponent(cardUid)}`, {
      method: 'PATCH',
      body: JSON.stringify({
        is_shadow_hidden_by_admin: shadowFlag,
        ...(shadowFlag ? { is_hidden_by_admin: false } : {}),
        updated_at: new Date().toISOString(),
      }),
    });
    toastText = shadowFlag
      ? 'تم إخفاء البستان عن الآخرين (يظهر له فقط 🥷)'
      : 'تم إعادة إظهار البستان للجميع ✅';
  } else if (action === 'grd_unban') {
    cardUid = targetId;
    await applyAdminUnban(cardUid);
    toastText = 'تم فك الحظر وتصفير المخالفات فوراً 🔓✅';
  } else if (action === 'grd_ban_perm') {
    cardUid = targetId;
    await applyAdminBan(
      cardUid,
      0,
      'حظر إداري دائم بسبب تكرار مخالفة آداب الذكر',
      true,
    );
    toastText = 'تم تطبيق الحظر الدائم على المستخدم 🛑';
  } else if (action === 'grd_ban') {
    const lastColon = targetId.lastIndexOf(':');
    cardUid = lastColon > 0 ? targetId.slice(0, lastColon) : targetId;
    const mins = lastColon > 0 ? Number(targetId.slice(lastColon + 1)) || 5 : 5;
    await applyAdminBan(
      cardUid,
      mins,
      'حظر إداري مؤقت بسبب عدم الالتزام بآداب الذكر',
    );
    toastText = `تم حظر المستخدم لمدة ${mins} دقائق ⛔`;
  }

  await callTelegram(botToken, 'answerCallbackQuery', {
    callback_query_id: callbackId,
    ...(toastText ? { text: toastText } : {}),
  });

  const card = await buildGardenUserCardPayload(cardUid);
  if (!card) {
    return new Response(JSON.stringify({ ok: true }));
  }
  await sendOrEdit(card.text, card.inlineKeyboard);
  return new Response(JSON.stringify({ ok: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}

function parseCustomElementsText(rawText: string): GardenElementPatch | null {
  const lines = rawText
    .split('\n')
    .map((l) => l.trim())
    .filter(Boolean);
  if (lines.length === 0) return null;

  const patch: GardenElementPatch = {};
  let appliedCount = 0;

  for (const line of lines) {
    const match = line.match(/^([^\d+=-]+)\s*([+=-]?)\s*(-?\d+)$/);
    if (!match) continue;
    const key = match[1].trim().toLowerCase();
    const op = match[2];
    const num = Number(match[3]);
    if (!Number.isFinite(num)) continue;

    const isSet = op === '=';
    const val = op === '-' ? -Math.abs(num) : num;

    if (/(نخل|palm|^p$)/.test(key)) {
      if (isSet) patch.palmsSet = val;
      else patch.palmsDelta = (patch.palmsDelta ?? 0) + val;
      appliedCount++;
    } else if (/(شجر|اشجار|أشجار|شجل|tree|^t$)/.test(key)) {
      if (isSet) patch.treesSet = val;
      else patch.treesDelta = (patch.treesDelta ?? 0) + val;
      appliedCount++;
    } else if (/(ورد|ورود|صلاة|صلوات|rose|salawat|^r$)/.test(key)) {
      if (isSet) patch.rosesSet = val;
      else patch.rosesDelta = (patch.rosesDelta ?? 0) + val;
      appliedCount++;
    } else if (/(كنز|كنوز|treasure|^c$)/.test(key)) {
      if (isSet) patch.treasuresSet = val;
      else patch.treasuresDelta = (patch.treasuresDelta ?? 0) + val;
      appliedCount++;
    } else if (/(قصر|قصور|palace|^a$)/.test(key)) {
      if (isSet) patch.palacesSet = val;
      else patch.palacesDelta = (patch.palacesDelta ?? 0) + val;
      appliedCount++;
    } else if (/(رواتب|rawatib)/.test(key)) {
      if (isSet) patch.rawatibSet = val;
      else patch.rawatibDelta = (patch.rawatibDelta ?? 0) + val;
      appliedCount++;
    } else if (/(نهر|صباح|مساء|اذكار|أذكار|river|^m$)/.test(key)) {
      if (isSet) patch.morningSet = val;
      else patch.morningDelta = (patch.morningDelta ?? 0) + val;
      appliedCount++;
    } else if (/(فانوس|فوانيس|قيام|lantern|^n$)/.test(key)) {
      if (isSet) patch.nightSet = val;
      else patch.nightDelta = (patch.nightDelta ?? 0) + val;
      appliedCount++;
    } else if (/(غيث|مطر|مباركات|دعاء|bless|^b$)/.test(key)) {
      if (isSet) patch.blessingsSet = val;
      else patch.blessingsDelta = (patch.blessingsDelta ?? 0) + val;
      appliedCount++;
    } else if (/(كهف|kahf|^k$)/.test(key)) {
      patch.kahfDays = Math.max(0, val);
      appliedCount++;
    }
  }

  return appliedCount > 0 ? patch : null;
}

export async function handleGardenReply(params: {
  text: string;
  replyText: string;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { text, replyText, botToken, allowedChatId } = params;

  const customMatch = replyText.match(/#grd_custom:([0-9a-fA-F-]+)/);
  if (customMatch) {
    const uid = customMatch[1];
    const patch = parseCustomElementsText(text);
    if (!patch) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ لم يتم التعرف على الصيغة. اكتب مثال:\n<code>نخل +50</code>\n<code>شجر -10</code>\n<code>قصور =25</code>',
        parse_mode: 'HTML',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const ok = await applyGardenElementPatch(uid, patch);
    const panel = await buildGardenEditElementsPayload(uid);
    if (ok && panel) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: `✅ <b>تم تطبيق التعديلات بنجاح</b>\n\n${panel.text}`,
        parse_mode: 'HTML',
        reply_markup: { inline_keyboard: panel.inlineKeyboard },
      });
    } else {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ تعذر تحديث البستان الآن، تأكد من وجود المستخدم.',
      });
    }
    return new Response(JSON.stringify({ ok: true }));
  }

  if (replyText.includes('#grd_search')) {
    const q = text.trim();
    if (q.length < 2) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ يرجى إدخال حرفين على الأقل للبحث.',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const isUuid = /^[0-9a-fA-F-]{8,36}$/.test(q);
    const query = isUuid
      ? `user_dhikr_gardens?or=(user_id.eq.${encodeURIComponent(q)},display_name.ilike.*${encodeURIComponent(q)}*)&limit=10&select=user_id,display_name,total_score,spam_ban_until,is_permanently_banned,is_hidden_by_admin,is_shadow_hidden_by_admin,is_public`
      : `user_dhikr_gardens?display_name=ilike.*${encodeURIComponent(q)}*&order=total_score.desc&limit=10&select=user_id,display_name,total_score,spam_ban_until,is_permanently_banned,is_hidden_by_admin,is_shadow_hidden_by_admin,is_public`;

    const res = await supabaseRest(query);
    const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
    if (rows.length === 0) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: `لم يتم العثور على مستخدم يطابق «${escapeHtml(q)}».`,
        parse_mode: 'HTML',
        reply_markup: {
          inline_keyboard: [[{ text: '🔙 رجوع لبستان الذكر', callback_data: 'grd_list:1' }]],
        },
      });
      return new Response(JSON.stringify({ ok: true }));
    }

    const kb: Array<Array<Record<string, string>>> = rows.map((r) => {
      const uid = String(r.user_id ?? '');
      const name = String(r.display_name ?? 'ذاكر لله').trim() || 'ذاكر لله';
      const isPerm = r.is_permanently_banned === true;
      const rem = formatRemainingBan(r.spam_ban_until, isPerm);
      const hidden = r.is_hidden_by_admin === true;
      const shadowHidden = r.is_shadow_hidden_by_admin === true;
      const icon = isPerm
        ? '🛑 (دائم)'
        : (rem ? `⛔ (${rem})` : (hidden ? '🚫' : (shadowHidden ? '🥷' : (r.is_public === true ? '🌴' : '🔒'))));
      return [
        {
          text: `${icon} ${name.slice(0, 22)} (✨${Number(r.total_score ?? 0)})`,
          callback_data: `grd_u:${uid}`,
        },
      ];
    });
    kb.push([{ text: '🔙 رجوع لبستان الذكر', callback_data: 'grd_list:1' }]);
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `🔍 <b>نتائج البحث عن:</b> ${escapeHtml(q)}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: kb },
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const banMatch = replyText.match(/#grd_ban_mins:([0-9a-fA-F-]+)/);
  if (banMatch) {
    const uid = banMatch[1];
    const lines = text.split('\n').map((l) => l.trim()).filter(Boolean);
    const mins = Number(lines[0] ?? '0');
    if (!Number.isFinite(mins) || mins < 1 || mins > 1440) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ يرجى كتابة رقم دقائق صحيح بين ١ و ١٤٤٠.',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const reason =
      lines.slice(1).join(' ').trim() ||
      'حظر إداري مؤقت بسبب تكرار الضغط السريع بدون قراءة الذكر';
    await applyAdminBan(uid, mins, reason);
    const card = await buildGardenUserCardPayload(uid);
    if (card) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: `✅ <b>تم حظر المستخدم لمدة ${Math.round(mins)} دقائق</b>\n\n${card.text}`,
        parse_mode: 'HTML',
        reply_markup: { inline_keyboard: card.inlineKeyboard },
      });
    }
    return new Response(JSON.stringify({ ok: true }));
  }

  if (replyText.includes('#grd_cfg_custom')) {
    const parts = text.trim().split(/[\s,]+/);
    const taps = Number(parts[0]);
    const mins = Number(parts[1] ?? '5');
    if (
      !Number.isFinite(taps) ||
      taps < 3 ||
      taps > 25 ||
      !Number.isFinite(mins) ||
      mins < 1 ||
      mins > 1440
    ) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ صيغة غير صحيحة. اكتب مثال: <code>6 5</code> (عدد الضغطات من ٣ إلى ٢٥، والدقائق من ١ إلى ١٤٤٠).',
        parse_mode: 'HTML',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    await supabaseRest('garden_settings?id=eq.1', {
      method: 'PATCH',
      body: JSON.stringify({
        spam_max_rapid_taps: Math.round(taps),
        spam_ban_minutes: Math.round(mins),
        updated_at: new Date().toISOString(),
      }),
    });
    const panel = await buildGardenProtectionConfigPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `✅ <b>تم حفظ الإعدادات الجديدة بنجاح</b>\n\n${panel.text}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  return new Response(JSON.stringify({ ok: true }));
}
