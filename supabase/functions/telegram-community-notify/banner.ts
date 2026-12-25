import { callTelegram, escapeHtml, supabaseRest } from './helpers.ts';

type BannerConfig = {
  is_active: boolean;
  message: string;
  badge_label: string;
  tone: string;
  action_target: string;
  is_dismissible: boolean;
  revision: number;
  expires_at: string | null;
};

const DEFAULT_BANNER: BannerConfig = {
  is_active: false,
  message: '',
  badge_label: 'تنويه',
  tone: 'gold',
  action_target: 'none',
  is_dismissible: true,
  revision: 1,
  expires_at: null,
};

const TONE_LABELS: Record<string, string> = {
  gold: '🟡 ذهبي',
  emerald: '🟢 زمردي',
  info: '🔵 أزرق',
  alert: '🔴 تنبيه',
};

const BADGE_PRESETS: string[] = ['تنويه', 'بشرى', 'مسابقة', 'تحديث', ''];

const ACTION_OPTIONS: Array<{ key: string; label: string }> = [
  { key: 'none', label: 'بدون رابط' },
  { key: 'dhikr_garden', label: 'بستان الذكر' },
  { key: 'garden_contest', label: 'المسابقات' },
  { key: 'community', label: 'خواطر الخير' },
  { key: 'services', label: 'الخدمات' },
  { key: 'quran', label: 'القرآن الكريم' },
  { key: 'play_store', label: 'متجر Google Play' },
];

const ACTION_LABELS: Record<string, string> = Object.fromEntries(
  ACTION_OPTIONS.map((a) => [a.key, a.label]),
);

const DURATION_OPTIONS: Array<{ key: string; label: string; hours: number | null }> = [
  { key: 'perm', label: 'دائم', hours: null },
  { key: '24h', label: '24 ساعة', hours: 24 },
  { key: '72h', label: '3 أيام', hours: 72 },
  { key: '168h', label: 'أسبوع', hours: 168 },
];

async function fetchBannerConfig(): Promise<BannerConfig | null> {
  const res = await supabaseRest(
    'home_announcement_bar?id=eq.1&select=is_active,message,badge_label,tone,action_target,is_dismissible,revision,expires_at&limit=1',
  );
  if (!res.ok) return null;
  const rows = (await res.json()) as Array<Record<string, unknown>>;
  const row = rows[0];
  if (!row) return { ...DEFAULT_BANNER };
  return {
    is_active: row.is_active === true,
    message: String(row.message ?? '').trim(),
    badge_label: String(row.badge_label ?? '').trim(),
    tone: String(row.tone ?? 'gold').trim(),
    action_target: String(row.action_target ?? 'none').trim(),
    is_dismissible: row.is_dismissible !== false,
    revision: Number(row.revision ?? 1) || 1,
    expires_at: row.expires_at ? String(row.expires_at) : null,
  };
}

async function patchBannerConfig(
  patch: Record<string, unknown>,
): Promise<boolean> {
  const res = await supabaseRest('home_announcement_bar?id=eq.1', {
    method: 'PATCH',
    headers: { Prefer: 'return=representation' },
    body: JSON.stringify({
      ...patch,
      updated_at: new Date().toISOString(),
    }),
  });
  return res.ok;
}

function formatExpiry(expiresAt: string | null): string {
  if (!expiresAt) return 'دائم (حتى تُخفيه يدوياً)';
  const ms = Date.parse(expiresAt);
  if (!Number.isFinite(ms)) return 'دائم';
  const diffMs = ms - Date.now();
  if (diffMs <= 0) return 'منتهي الصلاحية ⌛';
  const hours = Math.ceil(diffMs / 3600000);
  if (hours < 24) return `ينتهي خلال ${hours} ساعة تقريباً`;
  const days = Math.ceil(hours / 24);
  return `ينتهي خلال ${days} يوم تقريباً`;
}

export async function buildBannerOverviewPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const cfg = await fetchBannerConfig();
  if (!cfg) {
    return {
      text: '⚠️ تعذر قراءة جدول <code>home_announcement_bar</code> من Supabase.\nتأكد من تشغيل ملف الـ Migration أولاً.',
      inlineKeyboard: [[{ text: '🔄 إعادة المحاولة', callback_data: 'bnr_refresh:1' }]],
    };
  }

  const isExpired = cfg.expires_at != null && Date.parse(cfg.expires_at) <= Date.now();
  const statusText = cfg.is_active && cfg.message.length > 0 && !isExpired
    ? 'ظاهر للجميع ✅'
    : (isExpired && cfg.is_active ? 'منتهي المدة ⌛' : 'مخفي ⛔');
  const messagePreview = cfg.message.length > 0
    ? escapeHtml(cfg.message.slice(0, 350))
    : '<i>(لم تُكتب رسالة بعد)</i>';
  const badgeText = cfg.badge_label.length > 0
    ? escapeHtml(cfg.badge_label)
    : 'بدون شارة';
  const toneText = TONE_LABELS[cfg.tone] ?? '🟡 ذهبي';
  const actionText = ACTION_LABELS[cfg.action_target] ?? 'بدون رابط';
  const dismissText = cfg.is_dismissible ? 'قابل للإغلاق (×)' : 'ثابت حتى تخفيه';

  const text = [
    '📣 <b>شريط الرسائل العام أعلى الصفحة الرئيسية</b>',
    '',
    `• الحالة: <b>${statusText}</b> (نسخة #${cfg.revision})`,
    `• الشارة: <b>${badgeText}</b>  |  اللون: <b>${toneText}</b>`,
    `• الإغلاق: <b>${dismissText}</b>`,
    `• عند الضغط: <b>${actionText}</b>`,
    `• المدة: <b>${formatExpiry(cfg.expires_at)}</b>`,
    '',
    '<b>نص الرسالة الحالية:</b>',
    messagePreview,
  ].join('\n');

  const keyboard: Array<Array<Record<string, string>>> = [
    [
      {
        text: cfg.is_active ? '⛔ إخفاء الشريط عن الكل' : '✅ إظهار الشريط للكل',
        callback_data: `bnr_toggle:${cfg.is_active ? '0' : '1'}`,
      },
    ],
    [
      { text: '📝 كتابة / تعديل الرسالة', callback_data: 'bnr_prompt:msg' },
      { text: '🏷️ الشارة', callback_data: 'bnr_cycle:badge' },
    ],
    [
      { text: '🎨 اللون', callback_data: 'bnr_menu:tone' },
      { text: '⏱️ مدة الظهور', callback_data: 'bnr_menu:dur' },
    ],
    [
      { text: '🔗 ربط بقسم', callback_data: 'bnr_menu:act' },
      {
        text: cfg.is_dismissible ? '🔒 جعله ثابتاً' : '❌ قابل للإغلاق',
        callback_data: `bnr_dismiss:${cfg.is_dismissible ? '0' : '1'}`,
      },
    ],
    [{ text: '🔄 تحديث', callback_data: 'bnr_refresh:1' }],
  ];

  return { text, inlineKeyboard: keyboard };
}

async function editBannerMessage(
  botToken: string,
  allowedChatId: string,
  messageId: number | null,
  payload: { text: string; inlineKeyboard: Array<Array<Record<string, string>>> },
): Promise<void> {
  if (messageId == null) return;
  await callTelegram(botToken, 'editMessageText', {
    chat_id: allowedChatId,
    message_id: messageId,
    text: payload.text,
    parse_mode: 'HTML',
    reply_markup: { inline_keyboard: payload.inlineKeyboard },
  });
}

export async function handleBannerCallback(params: {
  action: string;
  targetId: string;
  callbackId: string;
  messageId: number | null;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { action, targetId, callbackId, messageId, botToken, allowedChatId } = params;

  if (action === 'bnr_toggle') {
    const nextActive = targetId === '1';
    if (nextActive) {
      const cfg = await fetchBannerConfig();
      if (!cfg || cfg.message.length === 0) {
        await callTelegram(botToken, 'answerCallbackQuery', {
          callback_query_id: callbackId,
          text: 'اكتب الرسالة أولاً قبل الإظهار.',
          show_alert: true,
        });
        return new Response(JSON.stringify({ ok: false }), { status: 400 });
      }
    }
    const ok = await patchBannerConfig({ is_active: nextActive });
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: ok
        ? (nextActive ? 'تم إظهار الشريط لكل المستخدمين ✅' : 'تم إخفاء الشريط ⛔')
        : 'تعذر تحديث الحالة.',
      show_alert: !ok,
    });
    if (ok) {
      const panel = await buildBannerOverviewPayload();
      await editBannerMessage(botToken, allowedChatId, messageId, panel);
    }
    return new Response(JSON.stringify({ ok }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'bnr_dismiss') {
    const nextDismiss = targetId === '1';
    const ok = await patchBannerConfig({ is_dismissible: nextDismiss });
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: ok
        ? (nextDismiss ? 'أصبح الشريط قابلاً للإغلاق (×)' : 'أصبح الشريط ثابتاً للجميع')
        : 'تعذر التحديث.',
      show_alert: !ok,
    });
    if (ok) {
      const panel = await buildBannerOverviewPayload();
      await editBannerMessage(botToken, allowedChatId, messageId, panel);
    }
    return new Response(JSON.stringify({ ok }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'bnr_cycle' && targetId === 'badge') {
    const cfg = await fetchBannerConfig();
    const curIdx = cfg ? BADGE_PRESETS.indexOf(cfg.badge_label) : 0;
    const nextBadge = BADGE_PRESETS[(curIdx + 1) % BADGE_PRESETS.length];
    const ok = await patchBannerConfig({ badge_label: nextBadge });
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: ok ? `الشارة: ${nextBadge || 'بدون شارة'}` : 'تعذر التحديث.',
    });
    if (ok) {
      const panel = await buildBannerOverviewPayload();
      await editBannerMessage(botToken, allowedChatId, messageId, panel);
    }
    return new Response(JSON.stringify({ ok }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'bnr_menu') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    if (targetId === 'tone') {
      await editBannerMessage(botToken, allowedChatId, messageId, {
        text: '🎨 <b>اختر لون شريط الرسائل:</b>',
        inlineKeyboard: [
          [
            { text: '🟡 ذهبي', callback_data: 'bnr_tone:gold' },
            { text: '🟢 زمردي', callback_data: 'bnr_tone:emerald' },
          ],
          [
            { text: '🔵 أزرق', callback_data: 'bnr_tone:info' },
            { text: '🔴 تنبيه', callback_data: 'bnr_tone:alert' },
          ],
          [{ text: '↩️ رجوع', callback_data: 'bnr_refresh:1' }],
        ],
      });
    } else if (targetId === 'dur') {
      await editBannerMessage(botToken, allowedChatId, messageId, {
        text: '⏱️ <b>اختر مدة ظهور الشريط:</b>',
        inlineKeyboard: [
          [
            { text: '24 ساعة', callback_data: 'bnr_dur:24h' },
            { text: '3 أيام', callback_data: 'bnr_dur:72h' },
          ],
          [
            { text: 'أسبوع', callback_data: 'bnr_dur:168h' },
            { text: 'دائم', callback_data: 'bnr_dur:perm' },
          ],
          [{ text: '↩️ رجوع', callback_data: 'bnr_refresh:1' }],
        ],
      });
    } else if (targetId === 'act') {
      const rows: Array<Array<Record<string, string>>> = [];
      for (let i = 0; i < ACTION_OPTIONS.length; i += 2) {
        const pair = ACTION_OPTIONS.slice(i, i + 2).map((opt) => ({
          text: opt.label,
          callback_data: `bnr_act:${opt.key}`,
        }));
        rows.push(pair);
      }
      rows.push([{ text: '↩️ رجوع', callback_data: 'bnr_refresh:1' }]);
      await editBannerMessage(botToken, allowedChatId, messageId, {
        text: '🔗 <b>اختر القسم الذي يُفتح عند الضغط على الشريط:</b>',
        inlineKeyboard: rows,
      });
    }
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'bnr_tone') {
    const valid = Object.hasOwn(TONE_LABELS, targetId) ? targetId : 'gold';
    const ok = await patchBannerConfig({ tone: valid });
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: ok ? `تم اختيار اللون: ${TONE_LABELS[valid]}` : 'تعذر التحديث.',
    });
    if (ok) {
      const panel = await buildBannerOverviewPayload();
      await editBannerMessage(botToken, allowedChatId, messageId, panel);
    }
    return new Response(JSON.stringify({ ok }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'bnr_dur') {
    const match = DURATION_OPTIONS.find((d) => d.key === targetId);
    const expiresAt = match && match.hours != null
      ? new Date(Date.now() + match.hours * 3600000).toISOString()
      : null;
    const ok = await patchBannerConfig({ expires_at: expiresAt });
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: ok ? `المدة: ${match?.label ?? 'دائم'}` : 'تعذر التحديث.',
    });
    if (ok) {
      const panel = await buildBannerOverviewPayload();
      await editBannerMessage(botToken, allowedChatId, messageId, panel);
    }
    return new Response(JSON.stringify({ ok }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'bnr_act') {
    const valid = Object.hasOwn(ACTION_LABELS, targetId) ? targetId : 'none';
    const ok = await patchBannerConfig({ action_target: valid });
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: ok ? `الرابط: ${ACTION_LABELS[valid]}` : 'تعذر التحديث.',
    });
    if (ok) {
      const panel = await buildBannerOverviewPayload();
      await editBannerMessage(botToken, allowedChatId, messageId, panel);
    }
    return new Response(JSON.stringify({ ok }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'bnr_prompt' && targetId === 'msg') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '📝 <b>كتابة رسالة شريط الرئيسية</b> #bnr_msg',
        'رد على هذه الرسالة بالنص الذي سيظهر لكل المستخدمين أعلى الصفحة الرئيسية.',
        '• لو النص زاد عن 4 سطور سيظهر داخله سكرول خفيف تلقائياً.',
        '• حفظ الرسالة يرفع رقم النسخة تلقائياً لتظهر حتى لمن أغلق الرسالة السابقة.',
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: { force_reply: true },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  await callTelegram(botToken, 'answerCallbackQuery', {
    callback_query_id: callbackId,
    text: 'تم التحديث ✅',
  });
  const panel = await buildBannerOverviewPayload();
  await editBannerMessage(botToken, allowedChatId, messageId, panel);
  return new Response(JSON.stringify({ ok: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}

export async function handleBannerReply(params: {
  text: string;
  replyText: string;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { text, replyText, botToken, allowedChatId } = params;
  if (!replyText.includes('#bnr_msg')) {
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const trimmed = text.trim();
  if (trimmed.length < 2) {
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: '⚠️ اكتب رسالة واضحة لا تقل عن حرفين.',
    });
    return new Response(JSON.stringify({ ok: false }), { status: 400 });
  }

  const cfg = await fetchBannerConfig();
  const nextRevision = (cfg?.revision ?? 0) + 1;
  const ok = await patchBannerConfig({
    message: trimmed.slice(0, 600),
    revision: nextRevision,
  });

  if (!ok) {
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: '⚠️ تعذر حفظ الرسالة في Supabase.',
    });
    return new Response(JSON.stringify({ ok: false }), { status: 500 });
  }

  const panel = await buildBannerOverviewPayload();
  await callTelegram(botToken, 'sendMessage', {
    chat_id: allowedChatId,
    text: `✅ تم حفظ الرسالة (نسخة #${nextRevision}). اضغط «إظهار الشريط للكل» لو كان مخفياً.\n\n${panel.text}`,
    parse_mode: 'HTML',
    reply_markup: { inline_keyboard: panel.inlineKeyboard },
  });
  return new Response(JSON.stringify({ ok: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}
