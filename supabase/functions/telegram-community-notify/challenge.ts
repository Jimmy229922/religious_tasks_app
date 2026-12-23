import {
  buildNextBanTierHint,
  callTelegram,
  escapeHtml,
  fetchUserEmailById,
  formatBanStageLabel,
  formatCairoTimestamp,
  formatRemainingBan,
  getCairoTodayDate,
  resolveUserIdsByQuery,
  supabaseRest,
} from './helpers.ts';

const USERS_PAGE_SIZE = 8;

export async function notifyChallengeBanToTelegram(params: {
  record: Record<string, unknown>;
  botToken: string;
  chatId: string;
}): Promise<void> {
  const { record, botToken, chatId } = params;
  const uid = String(record.user_id ?? '');
  if (!uid) return;

  const isPerm = record.is_permanently_banned === true;
  const stage = Number(record.spam_ban_stage ?? (isPerm ? 4 : 1));
  const durationMins = Number(
    record.last_ban_duration_minutes ?? (stage === 3 ? 1440 : stage === 2 ? 60 : 5),
  );
  const rem = formatRemainingBan(record.spam_ban_until, isPerm);
  if (!rem) return;

  const name = String(record.display_name ?? 'ذاكر لله').trim() || 'ذاكر لله';
  const email = await fetchUserEmailById(uid);
  const count = Number(record.spam_ban_count ?? 1);
  const reason =
    String(record.last_ban_reason ?? '').trim() ||
    'الضغط السريع المتكرر في تحدي المليون بالسبحة دون قراءة الذكر';
  const stageLabel = formatBanStageLabel(stage, isPerm, durationMins);
  const untilLabel = isPerm
    ? 'دائم — لا يُفك إلا من الإدارة 🛑'
    : formatCairoTimestamp(record.spam_ban_until);
  const nextTierHint = buildNextBanTierHint(stage, isPerm);

  const text = [
    isPerm
      ? '🛑 <b>تنبيه حظر دائم في تحدي المليون (السبحة)!</b>'
      : '🚨 <b>إشعار حظر تلقائي في تحدي المليون (السبحة)</b>',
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
      { text: '🔓 فك حظر التحدي وتصفيره', callback_data: `chg_unban:${uid}` },
      { text: '👤 بطاقة المستخدم', callback_data: `chg_u:${uid}` },
    ],
  ];

  if (!isPerm) {
    keyboard.push([
      { text: '🛑 تحويل لحظر دائم', callback_data: `chg_ban_perm:${uid}` },
      { text: '🚫 قائمة محظوري التحدي', callback_data: 'chg_banned:1' },
    ]);
  } else {
    keyboard.push([
      { text: '🚫 قائمة محظوري التحدي', callback_data: 'chg_banned:1' },
      { text: '📿 لوحة تحدي المليون', callback_data: 'chg_list:1' },
    ]);
  }

  await callTelegram(botToken, 'sendMessage', {
    chat_id: chatId,
    text,
    parse_mode: 'HTML',
    reply_markup: { inline_keyboard: keyboard },
  });
}

export async function buildChallengeOverviewPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const nowIso = new Date().toISOString();
  const [challengeRes, usersRes, bannedRes] = await Promise.all([
    supabaseRest(
      'global_challenges?id=eq.tasbih_challenge&select=count,participants_count,spam_max_rapid_taps,spam_ban_minutes,short_cooldown_ms,long_cooldown_ms&limit=1',
    ),
    supabaseRest(
      'global_challenge_rate_limits?order=total_contributed.desc,updated_at.desc&limit=6&select=user_id,display_name,total_contributed,spam_ban_until,is_permanently_banned',
    ),
    supabaseRest(
      `global_challenge_rate_limits?or=(is_permanently_banned.eq.true,spam_ban_until.gt.${encodeURIComponent(nowIso)})&select=user_id`,
    ),
  ]);

  const chRows = challengeRes.ok
    ? ((await challengeRes.json()) as Array<Record<string, unknown>>)
    : [];
  const c = chRows[0] ?? {};
  const totalCount = Number(c.count ?? 0);
  const participants = Number(c.participants_count ?? 0);
  const maxRapid = Number(c.spam_max_rapid_taps ?? 6);
  const banMins = Number(c.spam_ban_minutes ?? 5);

  const users = usersRes.ok
    ? ((await usersRes.json()) as Array<Record<string, unknown>>)
    : [];
  const bannedRows = bannedRes.ok
    ? ((await bannedRes.json()) as Array<Record<string, unknown>>)
    : [];

  const lines: string[] = [
    '📿 <b>إدارة تحدي المليون (السبحة الإلكترونية)</b>',
    '',
    `✨ <b>إجمالي التسبيحات:</b> <b>${totalCount.toLocaleString('en-US')}</b> / 1,000,000`,
    `👥 <b>عدد المشاركين:</b> <b>${participants}</b>`,
    `🚫 <b>المحظورون حالياً في التحدي:</b> <b>${bannedRows.length}</b>`,
    `🛡️ <b>حماية التحدي:</b> حظر <b>${banMins}</b> د بعد <b>${maxRapid}</b> ضغطات سريعة`,
    '',
    '🏅 <b>أبرز المشاركين:</b>',
  ];

  const kb: Array<Array<Record<string, string>>> = [
    [
      { text: '👥 كل المشاركين', callback_data: 'chg_uall:0' },
      { text: '🔍 بحث بالاسم / الإيميل', callback_data: 'chg_search:1' },
    ],
    [
      { text: `🚫 المحظورون الآن (${bannedRows.length})`, callback_data: 'chg_banned:1' },
      { text: '⚙️ إعدادات الحماية', callback_data: 'chg_cfg:1' },
    ],
  ];

  if (users.length === 0) {
    lines.push('لا يوجد مشاركون مسجلون بعد.');
  } else {
    users.forEach((u, idx) => {
      const uid = String(u.user_id ?? '');
      const name = String(u.display_name ?? 'ذاكر لله').trim() || 'ذاكر لله';
      const contrib = Number(u.total_contributed ?? 0);
      const isPerm = u.is_permanently_banned === true;
      const rem = formatRemainingBan(u.spam_ban_until, isPerm);
      const banMark = isPerm ? ' 🛑[دائم]' : (rem ? ` ⛔[${rem}]` : '');
      lines.push(`${idx + 1}. <b>${escapeHtml(name)}</b> — 📿 ${contrib}${banMark}`);
      kb.push([
        {
          text: `${isPerm ? '🛑 ' : (rem ? '⛔ ' : '📿 ')}${name.slice(0, 22)} (${contrib})`,
          callback_data: `chg_u:${uid}`,
        },
      ]);
    });
  }

  kb.push([{ text: '🔄 تحديث القائمة', callback_data: 'chg_list:1' }]);
  return { text: lines.join('\n'), inlineKeyboard: kb };
}

export async function buildChallengeAllUsersPayload(page = 0): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const safePage = Math.max(0, page);
  const offset = safePage * USERS_PAGE_SIZE;
  const res = await supabaseRest(
    `global_challenge_rate_limits?order=total_contributed.desc,updated_at.desc&limit=${USERS_PAGE_SIZE + 1}&offset=${offset}&select=user_id,display_name,total_contributed,spam_ban_until,is_permanently_banned`,
  );
  const rawRows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
  const hasNext = rawRows.length > USERS_PAGE_SIZE;
  const rows = rawRows.slice(0, USERS_PAGE_SIZE);

  const lines: string[] = [
    `👥 <b>مشاركو تحدي المليون (صفحة ${safePage + 1})</b>`,
    '',
    rows.length === 0
      ? 'لا يوجد مشاركون في هذه الصفحة.'
      : 'اضغط على أي مستخدم لفتح بطاقته وإدارة حظره في التحدي:',
  ];

  const kb: Array<Array<Record<string, string>>> = rows.map((r) => {
    const uid = String(r.user_id ?? '');
    const name = String(r.display_name ?? 'ذاكر لله').trim() || 'ذاكر لله';
    const isPerm = r.is_permanently_banned === true;
    const rem = formatRemainingBan(r.spam_ban_until, isPerm);
    const icon = isPerm ? '🛑' : (rem ? '⛔' : '📿');
    const contrib = Number(r.total_contributed ?? 0);
    return [
      {
        text: `${icon} ${name.slice(0, 22)} (📿${contrib})`,
        callback_data: `chg_u:${uid}`,
      },
    ];
  });

  const navRow: Array<Record<string, string>> = [];
  if (safePage > 0) {
    navRow.push({ text: '⬅️ السابق', callback_data: `chg_uall:${safePage - 1}` });
  }
  if (hasNext) {
    navRow.push({ text: 'التالي ➡️', callback_data: `chg_uall:${safePage + 1}` });
  }
  if (navRow.length > 0) {
    kb.push(navRow);
  }
  kb.push([
    { text: '🔍 بحث بالاسم / الإيميل', callback_data: 'chg_search:1' },
    { text: '🔙 لوحة التحدي', callback_data: 'chg_list:1' },
  ]);

  return { text: lines.join('\n'), inlineKeyboard: kb };
}

export async function buildChallengeBannedListPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const nowIso = new Date().toISOString();
  const res = await supabaseRest(
    `global_challenge_rate_limits?or=(is_permanently_banned.eq.true,spam_ban_until.gt.${encodeURIComponent(nowIso)})&order=is_permanently_banned.desc,spam_ban_until.desc&limit=20&select=user_id,display_name,spam_ban_until,spam_ban_count,spam_ban_stage,is_permanently_banned,last_ban_reason`,
  );
  const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];

  const lines: string[] = [
    '🚫 <b>المحظورون حالياً في تحدي المليون (السبحة)</b>',
    '',
  ];
  const kb: Array<Array<Record<string, string>>> = [];

  if (rows.length === 0) {
    lines.push('✅ لا يوجد أي مستخدم محظور في تحدي المليون حالياً.');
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
          callback_data: `chg_unban_list:${uid}`,
        },
        { text: '👤 تفاصيل', callback_data: `chg_u:${uid}` },
      ]);
    }
  }

  kb.push([
    { text: '🔄 تحديث المحظورين', callback_data: 'chg_banned:1' },
    { text: '🔙 لوحة التحدي', callback_data: 'chg_list:1' },
  ]);

  return { text: lines.join('\n'), inlineKeyboard: kb };
}

export async function buildChallengeProtectionConfigPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const res = await supabaseRest(
    'global_challenges?id=eq.tasbih_challenge&select=spam_max_rapid_taps,spam_ban_minutes,short_cooldown_ms,long_cooldown_ms&limit=1',
  );
  const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
  const s = rows[0] ?? {};
  const maxRapid = Number(s.spam_max_rapid_taps ?? 6);
  const banMins = Number(s.spam_ban_minutes ?? 5);
  const shortMs = Number(s.short_cooldown_ms ?? 1200);
  const longMs = Number(s.long_cooldown_ms ?? 2000);

  const text = [
    '⚙️ <b>إعدادات حماية النقر السريع في تحدي المليون (السبحة)</b>',
    '',
    `👆 <b>حد الضغطات السريعة الموجب للحظر (خلال ١٠ ثوانٍ):</b> <b>${maxRapid}</b> ضغطات`,
    `⏱️ <b>مدة الحظر التلقائي:</b> <b>${banMins}</b> دقائق`,
    `⏳ <b>مهلة التسبيح الحالية:</b> قصير ${shortMs}ms | طويل ${longMs}ms`,
    '',
    'اختر القيم مباشرة من الأزرار أو اضغط إدخال مخصص:',
  ].join('\n');

  const tapOptions = [4, 5, 6, 8, 10];
  const minOptions = [3, 5, 10, 15, 30];

  const kb: Array<Array<Record<string, string>>> = [
    tapOptions.map((n) => ({
      text: `${n === maxRapid ? '✅ ' : ''}${n} ضغطات`,
      callback_data: `chg_set_taps:${n}`,
    })),
    minOptions.map((m) => ({
      text: `${m === banMins ? '✅ ' : ''}${m} د`,
      callback_data: `chg_set_mins:${m}`,
    })),
    [{ text: '✏️ إدخال عدد ضغطات ومدة مخصصة', callback_data: 'chg_cfg_custom:1' }],
    [{ text: '🔙 لوحة التحدي', callback_data: 'chg_list:1' }],
  ];

  return { text, inlineKeyboard: kb };
}

export async function buildChallengeUserCardPayload(userId: string): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
} | null> {
  const res = await supabaseRest(
    `global_challenge_rate_limits?user_id=eq.${encodeURIComponent(userId)}&select=user_id,display_name,total_contributed,spam_ban_until,spam_ban_count,spam_ban_stage,is_permanently_banned,last_ban_duration_minutes,last_ban_reason&limit=1`,
  );
  const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
  if (rows.length === 0) return null;

  const r = rows[0];
  const uid = String(r.user_id ?? '');
  const email = await fetchUserEmailById(uid);
  const isPerm = r.is_permanently_banned === true;
  const remBan = formatRemainingBan(r.spam_ban_until, isPerm);
  const isBanned = isPerm || remBan !== null;
  const banCount = Number(r.spam_ban_count ?? 0);
  const banStage = Number(r.spam_ban_stage ?? (isPerm ? 4 : 0));
  const lastDurMins = Number(r.last_ban_duration_minutes ?? 0);
  const banReason = String(r.last_ban_reason ?? '').trim();

  const banStatusLine = isPerm
    ? '🛑 <b>حالة حظر التحدي:</b> <b>حظر دائم (لا يُفك إلا من الإدارة)</b>'
    : (isBanned
        ? `⛔ <b>حالة حظر التحدي:</b> محظور مؤقتاً (متبقي <b>${escapeHtml(remBan)}</b>)`
        : '✅ <b>حالة حظر التحدي:</b> غير محظور');

  const text = [
    '📿 <b>تفاصيل مشارك في تحدي المليون</b>',
    '',
    `👤 <b>الاسم:</b> ${escapeHtml(r.display_name ?? 'ذاكر لله')}`,
    email ? `📧 <b>البريد:</b> <code>${escapeHtml(email)}</code>` : '',
    `🆔 <code>${escapeHtml(uid)}</code>`,
    `📿 <b>إجمالي تسبيحه بالتحدي:</b> <b>${Number(r.total_contributed ?? 0)}</b>`,
    banStatusLine,
    `📊 <b>درجة التصعيد بالتحدي:</b> ${escapeHtml(formatBanStageLabel(banStage, isPerm, lastDurMins))}`,
    `🔢 <b>مرات الحظر بالتحدي:</b> ${banCount}`,
    banReason ? `📝 <b>آخر سبب حظر:</b> ${escapeHtml(banReason)}` : '',
  ]
    .filter(Boolean)
    .join('\n');

  const kb: Array<Array<Record<string, string>>> = [
    isBanned
      ? [
          { text: '🔓 فك الحظر وتصفير المخالفات', callback_data: `chg_unban:${uid}` },
          ...(isPerm ? [] : [{ text: '🛑 تحويل لحظر دائم', callback_data: `chg_ban_perm:${uid}` }]),
        ]
      : [
          { text: '⛔ ٥ د', callback_data: `chg_ban:${uid}:5` },
          { text: '⛔ ساعة', callback_data: `chg_ban:${uid}:60` },
          { text: '⛔ يوم', callback_data: `chg_ban:${uid}:1440` },
          { text: '🛑 دائم', callback_data: `chg_ban_perm:${uid}` },
        ],
    [
      { text: '✏️ حظر بمدة مخصصة وسبب', callback_data: `chg_ban_ask:${uid}` },
    ],
    [
      { text: '✉️ إرسال رسالة خاصة لهذا المستخدم', callback_data: `dm_user:${uid}` },
    ],
    [
      { text: '🔙 لوحة التحدي', callback_data: 'chg_list:1' },
      { text: '👥 كل المشاركين', callback_data: 'chg_uall:0' },
    ],
  ];

  return { text, inlineKeyboard: kb };
}

async function applyChallengeAdminBan(
  userId: string,
  minutes: number,
  reason: string,
  permanent = false,
): Promise<void> {
  const safeMins = permanent ? 0 : Math.max(1, Math.min(1440, Math.round(minutes)));
  const banUntilIso = permanent ? null : new Date(Date.now() + safeMins * 60_000).toISOString();
  const stage = permanent ? 4 : (safeMins >= 1440 ? 3 : (safeMins >= 60 ? 2 : 1));
  const cairoToday = getCairoTodayDate();
  const res = await supabaseRest(
    `global_challenge_rate_limits?user_id=eq.${encodeURIComponent(userId)}&select=spam_ban_count&limit=1`,
  );
  const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
  const prevCount = Number(rows[0]?.spam_ban_count ?? 0);
  await supabaseRest(`global_challenge_rate_limits?user_id=eq.${encodeURIComponent(userId)}`, {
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

async function applyChallengeAdminUnban(userId: string): Promise<void> {
  const nowIso = new Date().toISOString();
  await supabaseRest(`global_challenge_rate_limits?user_id=eq.${encodeURIComponent(userId)}`, {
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

export async function handleChallengeCallback(params: {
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

  if (action === 'chg_list') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    const panel = await buildChallengeOverviewPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'chg_uall') {
    const page = Number(targetId) || 0;
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    const panel = await buildChallengeAllUsersPayload(page);
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'chg_banned') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    const panel = await buildChallengeBannedListPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'chg_cfg') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    const panel = await buildChallengeProtectionConfigPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'chg_set_taps' || action === 'chg_set_mins') {
    const num = Number(targetId);
    const patchBody: Record<string, unknown> = {};
    if (action === 'chg_set_taps' && num >= 3 && num <= 25) {
      patchBody.spam_max_rapid_taps = num;
    } else if (action === 'chg_set_mins' && num >= 1 && num <= 60) {
      patchBody.spam_ban_minutes = num;
    }
    if (Object.keys(patchBody).length > 0) {
      await supabaseRest('global_challenges?id=eq.tasbih_challenge', {
        method: 'PATCH',
        body: JSON.stringify(patchBody),
      });
    }
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم تحديث إعدادات حماية التحدي ✅',
    });
    const panel = await buildChallengeProtectionConfigPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'chg_cfg_custom') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '⚙️ <b>ضبط حد الضغطات ومدة الحظر في تحدي المليون</b>',
        'اكتب في الرد رقمين بينهما مسافة:',
        '<code>عدد_الضغطات مدة_الحظر_بالدقائق</code>',
        'مثال: <code>6 5</code> (عدد الضغطات من ٣ إلى ٢٥، والدقائق من ١ إلى ٦٠)',
        '',
        '#chg_cfg_custom',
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

  if (action === 'chg_search') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '🔍 <b>بحث عن مشارك في تحدي المليون</b>',
        'اكتب جزءاً من الاسم أو البريد (Gmail) أو الـ User UUID:',
        '',
        '#chg_search',
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        force_reply: true,
        selective: true,
        input_field_placeholder: 'الاسم أو الإيميل أو المعرف...',
      },
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'chg_ban_ask') {
    await callTelegram(botToken, 'answerCallbackQuery', { callback_query_id: callbackId });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '⛔ <b>حظر مشارك في تحدي المليون بمدة مخصصة</b>',
        'اكتب عدد الدقائق في السطر الأول، والسبب (اختياري) في السطر الثاني:',
        '<code>15</code>',
        '<code>التكرار السريع في السبحة</code>',
        '',
        `#chg_ban_mins:${targetId}`,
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

  if (action === 'chg_unban_list') {
    await applyChallengeAdminUnban(targetId);
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم فك حظر التحدي بنجاح 🔓✅',
    });
    const panel = await buildChallengeBannedListPayload();
    await sendOrEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  let cardUid = targetId;
  let toastText = '';
  if (action === 'chg_unban') {
    await applyChallengeAdminUnban(cardUid);
    toastText = 'تم فك حظر تحدي المليون وتصفير المخالفات 🔓✅';
  } else if (action === 'chg_ban_perm') {
    await applyChallengeAdminBan(
      cardUid,
      0,
      'حظر إداري دائم في تحدي المليون بسبب تكرار مخالفة آداب الذكر',
      true,
    );
    toastText = 'تم تطبيق الحظر الدائم في تحدي المليون 🛑';
  } else if (action === 'chg_ban') {
    const lastColon = targetId.lastIndexOf(':');
    cardUid = lastColon > 0 ? targetId.slice(0, lastColon) : targetId;
    const mins = lastColon > 0 ? Number(targetId.slice(lastColon + 1)) || 5 : 5;
    await applyChallengeAdminBan(
      cardUid,
      mins,
      'حظر إداري مؤقت في تحدي المليون بسبب عدم الالتزام بآداب الذكر',
    );
    toastText = `تم حظر المستخدم من التحدي لمدة ${mins} دقائق ⛔`;
  }

  await callTelegram(botToken, 'answerCallbackQuery', {
    callback_query_id: callbackId,
    ...(toastText ? { text: toastText } : {}),
  });

  const card = await buildChallengeUserCardPayload(cardUid);
  if (card) {
    await sendOrEdit(card.text, card.inlineKeyboard);
  }
  return new Response(JSON.stringify({ ok: true }));
}

export async function handleChallengeReply(params: {
  text: string;
  replyText: string;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { text, replyText, botToken, allowedChatId } = params;

  if (replyText.includes('#chg_search')) {
    const q = text.trim();
    if (q.length < 2) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ اكتب حرفين على الأقل للبحث.',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const isUuid = /^[0-9a-fA-F-]{32,36}$/.test(q);
    const matchedUids = isUuid ? [] : await resolveUserIdsByQuery(q);
    const orParts = [
      ...(isUuid ? [`user_id.eq.${encodeURIComponent(q)}`] : []),
      `display_name.ilike.*${encodeURIComponent(q)}*`,
      ...matchedUids.map((id) => `user_id.eq.${encodeURIComponent(id)}`),
    ];
    const res = await supabaseRest(
      `global_challenge_rate_limits?or=(${orParts.join(',')})&order=total_contributed.desc&limit=10&select=user_id,display_name,total_contributed,spam_ban_until,is_permanently_banned`,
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
      const uid = String(r.user_id ?? '');
      const name = String(r.display_name ?? 'ذاكر لله').trim() || 'ذاكر لله';
      const isPerm = r.is_permanently_banned === true;
      const rem = formatRemainingBan(r.spam_ban_until, isPerm);
      const icon = isPerm ? '🛑 (دائم)' : (rem ? `⛔ (${rem})` : '📿');
      return [
        {
          text: `${icon} ${name.slice(0, 22)} (📿${Number(r.total_contributed ?? 0)})`,
          callback_data: `chg_u:${uid}`,
        },
      ];
    });
    kb.push([{ text: '🔙 لوحة التحدي', callback_data: 'chg_list:1' }]);
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `🔍 <b>نتائج البحث في التحدي عن:</b> ${escapeHtml(q)}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: kb },
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const banMatch = replyText.match(/#chg_ban_mins:([0-9a-fA-F-]+)/);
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
      'حظر إداري مؤقت في تحدي المليون بالسبحة الإلكترونية';
    await applyChallengeAdminBan(uid, mins, reason);
    const card = await buildChallengeUserCardPayload(uid);
    if (card) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: `✅ <b>تم حظر المستخدم في التحدي لمدة ${Math.round(mins)} دقائق</b>\n\n${card.text}`,
        parse_mode: 'HTML',
        reply_markup: { inline_keyboard: card.inlineKeyboard },
      });
    }
    return new Response(JSON.stringify({ ok: true }));
  }

  if (replyText.includes('#chg_cfg_custom')) {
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
    await supabaseRest('global_challenges?id=eq.tasbih_challenge', {
      method: 'PATCH',
      body: JSON.stringify({
        spam_max_rapid_taps: Math.round(taps),
        spam_ban_minutes: Math.round(mins),
      }),
    });
    const panel = await buildChallengeProtectionConfigPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `✅ <b>تم حفظ إعدادات تحدي المليون بنجاح</b>\n\n${panel.text}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  return new Response(JSON.stringify({ ok: true }));
}
