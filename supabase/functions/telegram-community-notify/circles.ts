import {
  buildNextBanTierHint,
  callTelegram,
  escapeHtml,
  formatBanStageLabel,
  formatCairoTimestamp,
  formatRemainingBan,
  getCairoTodayDate,
  supabaseRest,
} from './helpers.ts';

const USERS_PAGE_SIZE = 10;

export async function notifyCircleBanToTelegram(params: {
  record: Record<string, unknown>;
  botToken: string;
  chatId: string;
}): Promise<void> {
  const { record, botToken, chatId } = params;
  const shortId = String(record.short_id ?? '');
  const deviceId = String(record.device_id ?? '');
  if (!shortId || !deviceId) return;

  const isPerm = record.is_permanently_banned === true;
  const stage = Number(record.spam_ban_stage ?? (isPerm ? 4 : 1));
  const durationMins = Number(
    record.last_ban_duration_minutes ?? (stage === 3 ? 1440 : stage === 2 ? 60 : 5),
  );
  const rem = formatRemainingBan(record.spam_ban_until, isPerm);
  if (!rem) return;

  const name = String(record.display_name ?? 'مشارك في الحلقات').trim() || 'مشارك في الحلقات';
  const email = String(record.email ?? '').trim();
  const count = Number(record.spam_ban_count ?? 1);
  const reason =
    String(record.last_ban_reason ?? '').trim() ||
    'الضغط السريع المتكرر في حلقات الصدقة الجارية دون قراءة الذكر';
  const stageLabel = formatBanStageLabel(stage, isPerm, durationMins);
  const untilLabel = isPerm
    ? 'دائم — لا يُفك إلا من الإدارة 🛑'
    : formatCairoTimestamp(record.spam_ban_until);
  const nextTierHint = buildNextBanTierHint(stage, isPerm);

  const text = [
    isPerm
      ? '🛑 <b>تنبيه حظر دائم في حلقات الصدقة الجارية والذكر!</b>'
      : '🚨 <b>إشعار حظر تلقائي في حلقات الصدقة الجارية والذكر</b>',
    '',
    `👤 <b>المشارك:</b> ${escapeHtml(name)}`,
    email ? `📧 <b>البريد:</b> <code>${escapeHtml(email)}</code>` : '',
    `📱 <b>الجهاز:</b> <code>${escapeHtml(deviceId)}</code>`,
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
      { text: '🔓 فك حظر الحلقات وتصفيره', callback_data: `crc_unban:${shortId}` },
      { text: '👤 بطاقة المشارك', callback_data: `crc_u:${shortId}` },
    ],
  ];

  if (!isPerm) {
    keyboard.push([
      { text: '🛑 تحويل لحظر دائم', callback_data: `crc_ban_perm:${shortId}` },
      { text: '🚫 قائمة محظوري الحلقات', callback_data: 'crc_banned:1' },
    ]);
  } else {
    keyboard.push([
      { text: '🚫 قائمة محظوري الحلقات', callback_data: 'crc_banned:1' },
      { text: '📿 لوحة الحلقات', callback_data: 'crc_list:1' },
    ]);
  }

  await callTelegram(botToken, 'sendMessage', {
    chat_id: chatId,
    text,
    parse_mode: 'HTML',
    reply_markup: { inline_keyboard: keyboard },
  });
}

export async function buildCirclesOverviewPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const nowIso = new Date().toISOString();
  const [settingsRes, circlesRes, usersRes, bannedRes] = await Promise.all([
    supabaseRest(
      'shared_dhikr_circle_settings?id=eq.1&select=spam_max_rapid_taps,spam_ban_minutes,cooldown_ms&limit=1',
    ),
    supabaseRest(
      'shared_dhikr_circles?is_active=eq.true&select=id,current_count',
    ),
    supabaseRest(
      'shared_dhikr_circle_bans?order=total_contributed.desc,updated_at.desc&limit=6&select=short_id,device_id,display_name,total_contributed,spam_ban_until,is_permanently_banned',
    ),
    supabaseRest(
      `shared_dhikr_circle_bans?or=(is_permanently_banned.eq.true,spam_ban_until.gt.${encodeURIComponent(nowIso)})&select=short_id`,
    ),
  ]);

  const settingsRows = settingsRes.ok
    ? ((await settingsRes.json()) as Array<Record<string, unknown>>)
    : [];
  const s = settingsRows[0] ?? {};
  const maxRapid = Number(s.spam_max_rapid_taps ?? 6);
  const banMins = Number(s.spam_ban_minutes ?? 5);
  const cooldownMs = Number(s.cooldown_ms ?? 1200);

  const circles = circlesRes.ok
    ? ((await circlesRes.json()) as Array<Record<string, unknown>>)
    : [];
  const totalCirclesCount = circles.reduce(
    (sum, r) => sum + Number(r.current_count ?? 0),
    0,
  );

  const users = usersRes.ok
    ? ((await usersRes.json()) as Array<Record<string, unknown>>)
    : [];
  const bannedRows = bannedRes.ok
    ? ((await bannedRes.json()) as Array<Record<string, unknown>>)
    : [];

  const lines: string[] = [
    '📿 <b>لوحة إدارة حلقات الصدقة الجارية والذكر</b>',
    '',
    `🕌 <b>الحلقات النشطة:</b> <b>${circles.length}</b>`,
    `🤲 <b>إجمالي التسبيحات بالحلقات:</b> <b>${totalCirclesCount.toLocaleString('en-US')}</b>`,
    `🚫 <b>المحظورون حالياً:</b> <b>${bannedRows.length}</b>`,
    `🛡️ <b>الحماية:</b> حظر <b>${banMins}</b> د بعد <b>${maxRapid}</b> ضغطات سريعة | مهلة <b>${cooldownMs}ms</b>`,
    '',
    '<b>🏆 أعلى المشاركين بالحلقات:</b>',
  ];

  const kb: Array<Array<Record<string, string>>> = [
    [
      { text: `🚫 المحظورون الآن (${bannedRows.length})`, callback_data: 'crc_banned:1' },
      { text: '👥 كل المشاركين', callback_data: 'crc_uall:0' },
    ],
    [
      { text: '🔍 بحث عن مشارك', callback_data: 'crc_search:1' },
      { text: '⚙️ إعدادات الحماية والحظر', callback_data: 'crc_cfg:1' },
    ],
  ];

  if (users.length === 0) {
    lines.push('لا يوجد مشاركون مسجلون بعد.');
  } else {
    users.forEach((u, idx) => {
      const sid = String(u.short_id ?? '');
      const name = String(u.display_name ?? 'مشارك في الحلقات').trim() || 'مشارك في الحلقات';
      const contrib = Number(u.total_contributed ?? 0);
      const isPerm = u.is_permanently_banned === true;
      const rem = formatRemainingBan(u.spam_ban_until, isPerm);
      const banMark = isPerm ? ' 🛑[دائم]' : (rem ? ` ⛔[${rem}]` : '');
      lines.push(`${idx + 1}. <b>${escapeHtml(name)}</b> — 📿 ${contrib}${banMark}`);
      kb.push([
        {
          text: `${isPerm ? '🛑 ' : (rem ? '⛔ ' : '👤 ')}${idx + 1}. ${name.slice(0, 22)} (${contrib})`,
          callback_data: `crc_u:${sid}`,
        },
      ]);
    });
  }

  kb.push([{ text: '🔄 تحديث القائمة', callback_data: 'crc_list:1' }]);
  return { text: lines.join('\n'), inlineKeyboard: kb };
}

export async function buildCirclesAllUsersPayload(page = 0): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const safePage = Math.max(0, page);
  const offset = safePage * USERS_PAGE_SIZE;
  const res = await supabaseRest(
    `shared_dhikr_circle_bans?order=total_contributed.desc,updated_at.desc&limit=${USERS_PAGE_SIZE + 1}&offset=${offset}&select=short_id,display_name,total_contributed,spam_ban_until,is_permanently_banned`,
  );
  const rawRows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
  const hasNext = rawRows.length > USERS_PAGE_SIZE;
  const rows = rawRows.slice(0, USERS_PAGE_SIZE);

  const lines: string[] = [
    `👥 <b>مشاركو حلقات الصدقة الجارية (صفحة ${safePage + 1})</b>`,
    '',
    rows.length === 0
      ? 'لا يوجد مشاركون في هذه الصفحة.'
      : 'اضغط على أي مشارك لفتح بطاقته وإدارة حظره:',
  ];

  const kb: Array<Array<Record<string, string>>> = rows.map((r) => {
    const sid = String(r.short_id ?? '');
    const name = String(r.display_name ?? 'مشارك').trim() || 'مشارك';
    const isPerm = r.is_permanently_banned === true;
    const rem = formatRemainingBan(r.spam_ban_until, isPerm);
    const icon = isPerm ? '🛑' : (rem ? '⛔' : '📿');
    const contrib = Number(r.total_contributed ?? 0);
    return [
      {
        text: `${icon} ${name.slice(0, 22)} (📿${contrib})`,
        callback_data: `crc_u:${sid}`,
      },
    ];
  });

  const navRow: Array<Record<string, string>> = [];
  if (safePage > 0) {
    navRow.push({ text: '⬅️ السابق', callback_data: `crc_uall:${safePage - 1}` });
  }
  if (hasNext) {
    navRow.push({ text: 'التالي ➡️', callback_data: `crc_uall:${safePage + 1}` });
  }
  if (navRow.length > 0) {
    kb.push(navRow);
  }
  kb.push([
    { text: '🔍 بحث عن مشارك', callback_data: 'crc_search:1' },
    { text: '🔙 لوحة الحلقات', callback_data: 'crc_list:1' },
  ]);

  return { text: lines.join('\n'), inlineKeyboard: kb };
}

export async function buildCirclesBannedListPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const nowIso = new Date().toISOString();
  const res = await supabaseRest(
    `shared_dhikr_circle_bans?or=(is_permanently_banned.eq.true,spam_ban_until.gt.${encodeURIComponent(nowIso)})&order=is_permanently_banned.desc,spam_ban_until.desc&limit=20&select=short_id,device_id,display_name,spam_ban_until,spam_ban_count,spam_ban_stage,is_permanently_banned,last_ban_reason`,
  );
  const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];

  const lines: string[] = [
    '🚫 <b>المحظورون حالياً في حلقات الصدقة الجارية والذكر</b>',
    '',
  ];
  const kb: Array<Array<Record<string, string>>> = [];

  if (rows.length === 0) {
    lines.push('✅ لا يوجد أي مشارك محظور حالياً.');
  } else {
    for (const r of rows) {
      const sid = String(r.short_id ?? '');
      const name = String(r.display_name ?? 'مشارك').trim() || 'مشارك';
      const isPerm = r.is_permanently_banned === true;
      const rem = formatRemainingBan(r.spam_ban_until, isPerm) ?? 'منتهي';
      const count = Number(r.spam_ban_count ?? 0);
      const stage = Number(r.spam_ban_stage ?? (isPerm ? 4 : 1));
      const reason = String(r.last_ban_reason ?? '').trim();
      lines.push(
        isPerm
          ? `• 🛑 <b>${escapeHtml(name)}</b> — <b>حظر دائم</b> (مرحلة ${stage}/4 | مرات: ${count})`
          : `• ⛔ <b>${escapeHtml(name)}</b> — متبقي: <b>${escapeHtml(rem)}</b> (مرحلة ${stage}/4 | مرات: ${count})`,
      );
      if (reason) {
        lines.push(`  📝 ${escapeHtml(reason)}`);
      }
      kb.push([
        {
          text: isPerm
            ? `🔓 فك الدائم: ${name.slice(0, 16)}`
            : `🔓 فك حظر: ${name.slice(0, 14)} (${rem})`,
          callback_data: `crc_unban_list:${sid}`,
        },
        { text: '👤 تفاصيل', callback_data: `crc_u:${sid}` },
      ]);
    }
  }

  kb.push([
    { text: '🔄 تحديث المحظورين', callback_data: 'crc_banned:1' },
    { text: '🔙 لوحة الحلقات', callback_data: 'crc_list:1' },
  ]);

  return { text: lines.join('\n'), inlineKeyboard: kb };
}

export async function buildCirclesProtectionConfigPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const res = await supabaseRest(
    'shared_dhikr_circle_settings?id=eq.1&select=spam_max_rapid_taps,spam_ban_minutes,cooldown_ms&limit=1',
  );
  const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
  const s = rows[0] ?? {};
  const maxRapid = Number(s.spam_max_rapid_taps ?? 6);
  const banMins = Number(s.spam_ban_minutes ?? 5);
  const cooldownMs = Number(s.cooldown_ms ?? 1200);

  const text = [
    '⚙️ <b>إعدادات حماية النقر السريع في حلقات الصدقة الجارية والذكر</b>',
    '',
    `👆 <b>حد الضغطات السريعة الموجب للحظر (خلال ١٠ ثوانٍ):</b> <b>${maxRapid}</b> ضغطات`,
    `⏱️ <b>مدة الحظر المبدئي:</b> <b>${banMins}</b> دقائق`,
    `⏳ <b>مهلة الانتظار بين كل ضغطة:</b> <b>${cooldownMs}ms</b>`,
    '',
    'اختر القيم مباشرة من الأزرار أو اضغط إدخال مخصص:',
  ].join('\n');

  const tapOptions = [4, 5, 6, 8, 10];
  const minOptions = [3, 5, 10, 15, 30];
  const cooldownOptions = [800, 1000, 1200, 1500, 2000];

  const kb: Array<Array<Record<string, string>>> = [
    tapOptions.map((n) => ({
      text: `${n === maxRapid ? '✅ ' : ''}${n} ضغطات`,
      callback_data: `crc_set_taps:${n}`,
    })),
    minOptions.map((m) => ({
      text: `${m === banMins ? '✅ ' : ''}${m} د`,
      callback_data: `crc_set_mins:${m}`,
    })),
    cooldownOptions.map((ms) => ({
      text: `${ms === cooldownMs ? '✅ ' : ''}${(ms / 1000).toFixed(1)} ث`,
      callback_data: `crc_set_cd:${ms}`,
    })),
    [{ text: '✏️ إدخال عدد ضغطات ومدة مخصصة', callback_data: 'crc_cfg_custom:1' }],
    [{ text: '🔙 لوحة الحلقات', callback_data: 'crc_list:1' }],
  ];

  return { text, inlineKeyboard: kb };
}

export async function buildCircleUserCardPayload(shortId: string): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
} | null> {
  const res = await supabaseRest(
    `shared_dhikr_circle_bans?short_id=eq.${encodeURIComponent(shortId)}&select=short_id,device_id,user_id,display_name,email,total_contributed,spam_ban_until,spam_ban_count,spam_ban_stage,is_permanently_banned,last_ban_duration_minutes,last_ban_reason&limit=1`,
  );
  const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
  if (rows.length === 0) return null;

  const r = rows[0];
  const sid = String(r.short_id ?? '');
  const deviceId = String(r.device_id ?? '');
  const email = String(r.email ?? '').trim();
  const isPerm = r.is_permanently_banned === true;
  const remBan = formatRemainingBan(r.spam_ban_until, isPerm);
  const isBanned = isPerm || remBan !== null;
  const banCount = Number(r.spam_ban_count ?? 0);
  const banStage = Number(r.spam_ban_stage ?? (isPerm ? 4 : 0));
  const lastDurMins = Number(r.last_ban_duration_minutes ?? 0);
  const banReason = String(r.last_ban_reason ?? '').trim();

  const banStatusLine = isPerm
    ? '🛑 <b>حالة الحظر بالحلقات:</b> <b>حظر دائم (لا يُفك إلا من الإدارة)</b>'
    : (isBanned
        ? `⛔ <b>حالة الحظر بالحلقات:</b> محظور مؤقتاً (متبقي <b>${escapeHtml(remBan)}</b>)`
        : '✅ <b>حالة الحظر بالحلقات:</b> غير محظور');

  const text = [
    '📿 <b>تفاصيل مشارك في حلقات الصدقة الجارية والذكر</b>',
    '',
    `👤 <b>الاسم:</b> ${escapeHtml(r.display_name ?? 'مشارك في الحلقات')}`,
    email ? `📧 <b>البريد:</b> <code>${escapeHtml(email)}</code>` : '',
    `📱 <b>الجهاز:</b> <code>${escapeHtml(deviceId)}</code>`,
    `📿 <b>إجمالي مشاركته بالحلقات:</b> <b>${Number(r.total_contributed ?? 0)}</b>`,
    banStatusLine,
    `📊 <b>درجة التصعيد:</b> ${escapeHtml(formatBanStageLabel(banStage, isPerm, lastDurMins))}`,
    `🔢 <b>مرات الحظر:</b> ${banCount}`,
    banReason ? `📝 <b>آخر سبب حظر:</b> ${escapeHtml(banReason)}` : '',
  ]
    .filter(Boolean)
    .join('\n');

  const targetUid = String(r.user_id ?? '').trim();
  const kb: Array<Array<Record<string, string>>> = [
    ...(isBanned
      ? [[{ text: '🔓 فك الحظر وتصفير المخالفات', callback_data: `crc_unban:${sid}` }]]
      : []),
    ...(targetUid
      ? [[{ text: '✉️ إرسال رسالة خاصة لهذا المستخدم', callback_data: `dm_user:${targetUid}` }]]
      : []),
    [
      { text: '⛔ حظر 5 د', callback_data: `crc_ban:${sid}:5` },
      { text: '⛔ حظر 60 د', callback_data: `crc_ban:${sid}:60` },
      { text: '⛔ حظر 24 س', callback_data: `crc_ban:${sid}:1440` },
    ],
    [
      { text: '✏️ حظر بمدة مخصصة', callback_data: `crc_ban_ask:${sid}` },
      ...(!isPerm
        ? [{ text: '🛑 حظر دائم', callback_data: `crc_ban_perm:${sid}` }]
        : []),
    ],
    [
      { text: '🔙 لوحة الحلقات', callback_data: 'crc_list:1' },
      { text: '👥 كل المشاركين', callback_data: 'crc_uall:0' },
    ],
  ];

  return { text, inlineKeyboard: kb };
}

async function applyCircleAdminBan(
  shortId: string,
  minutes: number,
  reason: string,
  permanent = false,
): Promise<void> {
  const safeMins = permanent ? 0 : Math.max(1, Math.min(1440, Math.round(minutes)));
  const banUntilIso = permanent ? null : new Date(Date.now() + safeMins * 60_000).toISOString();
  const stage = permanent ? 4 : (safeMins >= 1440 ? 3 : (safeMins >= 60 ? 2 : 1));
  const cairoToday = getCairoTodayDate();
  const res = await supabaseRest(
    `shared_dhikr_circle_bans?short_id=eq.${encodeURIComponent(shortId)}&select=spam_ban_count&limit=1`,
  );
  const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
  const prevCount = Number(rows[0]?.spam_ban_count ?? 0);
  await supabaseRest(`shared_dhikr_circle_bans?short_id=eq.${encodeURIComponent(shortId)}`, {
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

async function applyCircleAdminUnban(shortId: string): Promise<void> {
  const nowIso = new Date().toISOString();
  await supabaseRest(`shared_dhikr_circle_bans?short_id=eq.${encodeURIComponent(shortId)}`, {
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

export async function handleCirclesCallback(params: {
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
    if (messageId != null) {
      const editRes = await callTelegram(botToken, 'editMessageText', {
        chat_id: allowedChatId,
        message_id: messageId,
        text,
        parse_mode: 'HTML',
        reply_markup: { inline_keyboard: inlineKeyboard },
      });
      if (editRes.ok) return;
    }
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: inlineKeyboard },
    });
  };

  if (action === 'crc_list') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    const panel = await buildCirclesOverviewPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'crc_uall') {
    const page = Number(targetId) || 0;
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    const panel = await buildCirclesAllUsersPayload(page);
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'crc_banned') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    const panel = await buildCirclesBannedListPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'crc_cfg') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    const panel = await buildCirclesProtectionConfigPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'crc_set_taps' || action === 'crc_set_mins' || action === 'crc_set_cd') {
    const num = Number(targetId);
    const patchBody: Record<string, unknown> = {};
    if (action === 'crc_set_taps' && num >= 3 && num <= 25) {
      patchBody.spam_max_rapid_taps = num;
    } else if (action === 'crc_set_mins' && num >= 1 && num <= 60) {
      patchBody.spam_ban_minutes = num;
    } else if (action === 'crc_set_cd' && num >= 500 && num <= 5000) {
      patchBody.cooldown_ms = num;
    }
    if (Object.keys(patchBody).length > 0) {
      await supabaseRest('shared_dhikr_circle_settings?id=eq.1', {
        method: 'PATCH',
        body: JSON.stringify(patchBody),
      });
    }
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم تحديث إعدادات حماية الحلقات ✅',
    });
    const panel = await buildCirclesProtectionConfigPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'crc_cfg_custom') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '⚙️ <b>ضبط حد الضغطات ومدة الحظر في حلقات الصدقة الجارية</b>',
        'اكتب في الرد رقمين بينهما مسافة:',
        '<code>عدد_الضغطات مدة_الحظر_بالدقائق</code>',
        'مثال: <code>6 5</code> (عدد الضغطات من ٣ إلى ٢٥، والدقائق من ١ إلى ٦٠)',
        '',
        '#crc_cfg_custom',
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        force_reply: true,
        selective: true,
        input_field_placeholder: '6 5',
      },
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'crc_search') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '🔍 <b>بحث عن مشارك في حلقات الصدقة الجارية</b>',
        'اكتب جزءاً من الاسم أو البريد أو معرف الجهاز:',
        '',
        '#crc_search',
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        force_reply: true,
        selective: true,
        input_field_placeholder: 'الاسم أو الإيميل أو الجهاز...',
      },
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'crc_ban_ask') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '⛔ <b>حظر مشارك في حلقات الصدقة الجارية بمدة مخصصة</b>',
        'اكتب عدد الدقائق في السطر الأول، والسبب (اختياري) في السطر الثاني:',
        '<code>15</code>',
        '<code>التكرار السريع في التسبيح</code>',
        '',
        `#crc_ban_mins:${targetId}`,
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        force_reply: true,
        selective: true,
        input_field_placeholder: 'عدد الدقائق ثم السبب...',
      },
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'crc_unban_list') {
    await applyCircleAdminUnban(targetId);
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم فك حظر المشارك بنجاح 🔓✅',
    });
    const panel = await buildCirclesBannedListPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  let cardShortId = targetId;
  let toastText = '';
  if (action === 'crc_unban') {
    await applyCircleAdminUnban(cardShortId);
    toastText = 'تم فك حظر الحلقات وتصفير المخالفات 🔓✅';
  } else if (action === 'crc_ban_perm') {
    await applyCircleAdminBan(
      cardShortId,
      0,
      'حظر إداري دائم في حلقات الصدقة الجارية بسبب تكرار مخالفة آداب الذكر',
      true,
    );
    toastText = 'تم تطبيق الحظر الدائم في الحلقات 🛑';
  } else if (action === 'crc_ban') {
    const lastColon = targetId.lastIndexOf(':');
    cardShortId = lastColon > 0 ? targetId.slice(0, lastColon) : targetId;
    const mins = lastColon > 0 ? Number(targetId.slice(lastColon + 1)) || 5 : 5;
    await applyCircleAdminBan(
      cardShortId,
      mins,
      'حظر إداري مؤقت في حلقات الصدقة الجارية بسبب عدم الالتزام بآداب الذكر',
    );
    toastText = `تم حظر المشارك من الحلقات لمدة ${mins} دقائق ⛔`;
  }

  await callTelegram(botToken, 'answerCallbackQuery', {
    callback_query_id: callbackId,
    ...(toastText ? { text: toastText } : {}),
  });

  const card = await buildCircleUserCardPayload(cardShortId);
  if (card) {
    await sendOrEdit(card.text, card.inlineKeyboard);
  }
  return new Response(JSON.stringify({ ok: true }));
}

export async function handleCirclesReply(params: {
  text: string;
  replyText: string;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { text, replyText, botToken, allowedChatId } = params;

  if (replyText.includes('#crc_search')) {
    const q = text.trim();
    if (q.length < 2) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ اكتب حرفين على الأقل للبحث.',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const enc = encodeURIComponent(q);
    const res = await supabaseRest(
      `shared_dhikr_circle_bans?or=(display_name.ilike.*${enc}*,email.ilike.*${enc}*,device_id.ilike.*${enc}*)&order=total_contributed.desc&limit=10&select=short_id,display_name,total_contributed,spam_ban_until,is_permanently_banned`,
    );
    const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
    if (rows.length === 0) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: `❌ لم يُعثر على مشارك يطابق: <code>${escapeHtml(q)}</code>`,
        parse_mode: 'HTML',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const kb: Array<Array<Record<string, string>>> = rows.map((r) => {
      const sid = String(r.short_id ?? '');
      const name = String(r.display_name ?? 'مشارك').trim() || 'مشارك';
      const isPerm = r.is_permanently_banned === true;
      const rem = formatRemainingBan(r.spam_ban_until, isPerm);
      const icon = isPerm ? '🛑 (دائم)' : (rem ? `⛔ (${rem})` : '📿');
      return [
        {
          text: `${icon} ${name.slice(0, 22)} (📿${Number(r.total_contributed ?? 0)})`,
          callback_data: `crc_u:${sid}`,
        },
      ];
    });
    kb.push([{ text: '🔙 لوحة الحلقات', callback_data: 'crc_list:1' }]);
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `🔍 <b>نتائج البحث في الحلقات عن:</b> ${escapeHtml(q)}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: kb },
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const banMatch = replyText.match(/#crc_ban_mins:([0-9a-fA-F-]+)/);
  if (banMatch) {
    const sid = banMatch[1];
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
      'حظر إداري مؤقت في حلقات الصدقة الجارية والذكر';
    await applyCircleAdminBan(sid, mins, reason);
    const card = await buildCircleUserCardPayload(sid);
    if (card) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: `✅ <b>تم حظر المشارك في الحلقات لمدة ${Math.round(mins)} دقائق</b>\n\n${card.text}`,
        parse_mode: 'HTML',
        reply_markup: { inline_keyboard: card.inlineKeyboard },
      });
    }
    return new Response(JSON.stringify({ ok: true }));
  }

  if (replyText.includes('#crc_cfg_custom')) {
    const parts = text.trim().split(/[\s,]+/);
    const taps = Number(parts[0]);
    const mins = Number(parts[1] ?? '5');
    if (
      !Number.isFinite(taps) ||
      taps < 3 ||
      taps > 25 ||
      !Number.isFinite(mins) ||
      mins < 1 ||
      mins > 60
    ) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ صيغة غير صحيحة. اكتب مثال: <code>6 5</code> (عدد الضغطات من ٣ إلى ٢٥، والدقائق من ١ إلى ٦٠).',
        parse_mode: 'HTML',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    await supabaseRest('shared_dhikr_circle_settings?id=eq.1', {
      method: 'PATCH',
      body: JSON.stringify({
        spam_max_rapid_taps: Math.round(taps),
        spam_ban_minutes: Math.round(mins),
      }),
    });
    const panel = await buildCirclesProtectionConfigPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `✅ <b>تم حفظ إعدادات حماية الحلقات بنجاح</b>\n\n${panel.text}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  return new Response(JSON.stringify({ ok: true }));
}
