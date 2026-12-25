import { TELEGRAM_API, callTelegram, escapeHtml, supabaseRest, timingSafeEqual } from './helpers.ts';
import { NOTIFY_MENU_REPLY_MARKUP, QUICK_TEMPLATES, ROUTE_LABELS, TEMPLATE_CATEGORIES, buildCategoryTemplatesMarkup, buildTemplateCategoriesMarkup } from './templates.ts';
import { dispatchAppNotificationPush, handleAthkarDueCronDispatch, sendCommunityApprovalPush, sendCommunityLikesMilestonePush } from './fcm.ts';
import { buildUserVerifyCardPayload, buildVerifyOverviewPayload, handleVerifyCallback, handleVerifyReply } from './verify.ts';
import { buildGardenOverviewPayload, handleGardenCallback, handleGardenReply, notifyGardenBanToTelegram } from './garden.ts';
import { buildChallengeOverviewPayload, handleChallengeCallback, handleChallengeReply, notifyChallengeBanToTelegram } from './challenge.ts';
import { buildCirclesOverviewPayload, handleCirclesCallback, handleCirclesReply, notifyCircleBanToTelegram } from './circles.ts';
import { buildVideosOverviewPayload, handleVideosCallback, handleVideosReply } from './videos.ts';
import { buildTabsOverviewPayload, handleTabsCallback } from './tabs.ts';
import { buildVersionOverviewPayload, handleVersionCallback, handleVersionReply } from './version.ts';
import { buildBannerOverviewPayload, handleBannerCallback, handleBannerReply } from './banner.ts';
import { buildSalawatOverviewPayload, handleSalawatCallback, handleSalawatReply } from './salawat.ts';
import { notifyMultiDeviceLoginToTelegram } from './session_alerts.ts';
import { buildErrorsOverviewPayload, handleErrorsCallback, handleErrorsReply, notifyErrorToTelegram } from './errors.ts';
import {
  buildContestOverviewPayload,
  handleContestCallback,
  handleContestReply,
  notifyContestJoinToTelegram,
} from './contest.ts';
import { buildSupportOverviewPayload, handleSupportCallback, handleSupportReply, notifySupportTicketToTelegram } from './support.ts';

let commandsSynced = false;

const BOT_COMMANDS = [
  { command: 'notify', description: '📢 إرسال إشعار عام أو تفاعلي للتطبيق' },
  { command: 'errors', description: '🐞 لوحة متابعة أعطال وأخطاء التطبيق' },
  { command: 'support', description: '💬 إدارة والرد على رسائل الدعم والاقتراحات' },
  { command: 'videos', description: '🎬 إدارة الفيديوهات ومنشئ المحتوى' },
  { command: 'verify', description: '☑️ إدارة توثيق الحسابات والدعوات (ذهبي / أزرق / رصاصي)' },
  { command: 'garden', description: '🌴 إدارة وإحصائيات بستان الذكر والمواسم' },
  { command: 'contest', description: '🏆 إدارة مسابقات بستان الذكر والجوائز والألقاب' },
  { command: 'tasbeeh', description: '📿 إدارة وحظر تحدي المليون (السبحة الإلكترونية)' },
  { command: 'circles', description: '🤲 إدارة وحظر حلقات الصدقة الجارية والذكر' },
  { command: 'tabs', description: '📱 إظهار وإخفاء عناصر الشريط السفلي' },
  { command: 'version', description: '🚀 إدارة تحديثات التطبيق والتحديث الإجباري' },
  { command: 'banner', description: '📣 شريط الرسائل العام أعلى الصفحة الرئيسية' },
  { command: 'salawat', description: '🕌 إدارة أصوات الصلاة على النبي ﷺ' },
  { command: 'manage', description: '🛠️ إدارة وإخفاء الإشعارات النشطة (عامة وخاصة)' },
  { command: 'stats', description: '📊 عرض إحصائيات التفاعل وسورة الكهف' },
  { command: 'dashboard', description: '🖥️ إصدار رمز دخول سريع للوحة إدارة الويب' },
  { command: 'help', description: '🤖 عرض تفاصيل وأوامر البوت' },
];


async function buildManagePanelPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const res = await supabaseRest(
    'app_notifications?order=created_at.desc&limit=8&select=id,title,kind,target_user_id,is_active,response_status,clicks_count',
  );
  const items = res.ok
    ? ((await res.json()) as Array<Record<string, unknown>>)
    : [];

  if (items.length === 0) {
    return {
      text: '🛠️ <b>إدارة الإشعارات</b>\n\nلا توجد إشعارات مسجلة حالياً.',
      inlineKeyboard: [],
    };
  }

  const lines: string[] = [
    '🛠️ <b>إدارة الإشعارات (العامة والخاصة)</b>',
    'اضغط على أي إشعار بالأسفل لإخفائه من التطبيق أو إعادة إظهاره:',
    '',
  ];
  const keyboard: Array<Array<Record<string, string>>> = [];

  items.forEach((item, idx) => {
    const id = String(item.id ?? '');
    const titleRaw = String(item.title ?? 'إشعار').trim();
    const shortTitle =
      titleRaw.length > 28 ? `${titleRaw.slice(0, 28)}...` : titleRaw;
    const isActive = item.is_active === true;
    const isPrivate = item.target_user_id != null;
    const kindIcon = item.kind === 'community_edit_request'
      ? '✏️ خاص'
      : (isPrivate ? '👤 خاص' : '📢 عام');
    const stateIcon = isActive ? 'ظاهر ✅' : 'مخفي 🚫';
    const clicks = Number(item.clicks_count ?? 0);

    lines.push(
      `${idx + 1}. <b>${escapeHtml(shortTitle)}</b> (${kindIcon} • ${stateIcon} • 👆 ${clicks})`,
    );

    const nextActive = isActive ? '0' : '1';
    const btnLabel = isActive
      ? `🗑️ إخفاء ${idx + 1}: ${shortTitle}`
      : `↩️ إظهار ${idx + 1}: ${shortTitle}`;
    keyboard.push([
      {
        text: btnLabel,
        callback_data: `mgr_toggle:${id}:${nextActive}`,
      },
    ]);
  });

  keyboard.push([{ text: '🔄 تحديث القائمة', callback_data: 'mgr_refresh:1' }]);

  return {
    text: lines.join('\n'),
    inlineKeyboard: keyboard,
  };
}

async function ensureTelegramCommands(
  botToken: string,
  allowedChatId: string,
  force = false,
): Promise<void> {
  if (commandsSynced && !force) return;
  try {
    const parsedChatId = Number(allowedChatId);
    const res = await fetch(`${TELEGRAM_API}${botToken}/setMyCommands`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        commands: BOT_COMMANDS,
        scope: {
          type: 'chat',
          chat_id: Number.isNaN(parsedChatId) ? allowedChatId : parsedChatId,
        },
      }),
    });
    if (res.ok) {
      commandsSynced = true;
    }
  } catch (_) {}
}

async function handleDatabaseWebhook(
  body: Record<string, unknown>,
  botToken: string,
  chatId: string,
): Promise<Response> {
  if (String(body.cron_type ?? '') === 'athkar_due_dispatch') {
    return handleAthkarDueCronDispatch(body);
  }

  if (String(body.cron_type ?? '') === 'app_error_alert') {
    const alert = (body.alert ?? {}) as Record<string, unknown>;
    await notifyErrorToTelegram({ alert, botToken, chatId });
    return new Response(JSON.stringify({ ok: true, notified: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (String(body.cron_type ?? '') === 'support_ticket_alert') {
    const ticket = (body.ticket ?? {}) as Record<string, unknown>;
    await notifySupportTicketToTelegram({ ticket, botToken, chatId });
    return new Response(JSON.stringify({ ok: true, notified: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const eventType = String(body.type ?? '').toUpperCase();
  const table = String(body.table ?? '');
  const record = (body.record ?? {}) as Record<string, unknown>;
  const oldRecord = (body.old_record ?? {}) as Record<string, unknown>;

  if (table === 'garden_contest_participants' && eventType === 'INSERT') {
    await notifyContestJoinToTelegram({ record, botToken, chatId });
    return new Response(JSON.stringify({ ok: true, notified: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (table === 'community_posts') {
    const postId = String(record.id ?? '');
    const isApprovedUpdate =
      eventType === 'UPDATE' &&
      record.status === 'approved' &&
      record.deleted_at == null;

    if (isApprovedUpdate && oldRecord.status !== 'approved') {
      await sendCommunityApprovalPush(postId, record);
    }

    if (
      isApprovedUpdate &&
      Number(record.likes_count ?? 0) > Number(oldRecord.likes_count ?? 0)
    ) {
      await sendCommunityLikesMilestonePush(postId, record);
    }

    const isNewPending =
      eventType === 'INSERT' &&
      record.status === 'pending' &&
      record.deleted_at == null;
    const becamePending =
      eventType === 'UPDATE' &&
      record.status === 'pending' &&
      oldRecord.status !== 'pending' &&
      record.deleted_at == null;

    if (!isNewPending && !becamePending) {
      return new Response(JSON.stringify({ ok: true, skipped: !isApprovedUpdate }), {
        headers: { 'Content-Type': 'application/json' },
      });
    }

    const isRevised =
      eventType === 'UPDATE' && String(oldRecord.status ?? '') === 'needs_edit';
    const authorName = escapeHtml(record.author_name || 'مستخدم');
    const content = escapeHtml(record.content || '');
    const categoryRaw = String(record.category || 'thought');
    const categoryLabel =
      categoryRaw === 'dua'
        ? '🤲 دعاء بظهر الغيب'
        : categoryRaw === 'ayah'
          ? '📖 تدبّر آية'
          : '🕊️ خاطرة طيبة';
    const headerLine = isRevised
      ? '✏️ <b>خاطرة معدّلة بانتظار المراجعة</b>'
      : '🕊️ <b>خاطرة جديدة بانتظار المراجعة</b>';

    const messageText = [
      headerLine,
      '',
      `🏷️ <b>التصنيف:</b> ${categoryLabel}`,
      `👤 <b>الكاتب:</b> ${authorName}`,
      `📝 <b>النص:</b>`,
      content,
      '',
      `🆔 <code>${escapeHtml(postId)}</code>`,
    ].join('\n');

    const tgRes = await callTelegram(botToken, 'sendMessage', {
      chat_id: chatId,
      text: messageText,
      parse_mode: 'HTML',
      reply_markup: {
        inline_keyboard: [
          [
            { text: '✅ موافقة ونشر', callback_data: `approve:${postId}` },
            { text: '❌ رفض', callback_data: `reject:${postId}` },
          ],
          [
            { text: '✏️ طلب تعديل من الكاتب', callback_data: `request_edit:${postId}` },
          ],
        ],
      },
    });

    if (!tgRes.ok) {
      const errText = await tgRes.text();
      return new Response(JSON.stringify({ ok: false, error: errText }), {
        status: 500,
        headers: { 'Content-Type': 'application/json' },
      });
    }

    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (table === 'community_post_reports' && eventType === 'INSERT') {
    const postId = String(record.post_id ?? '');
    const reason = escapeHtml(record.reason || 'محتوى غير مناسب');

    let authorLine = '';
    let contentLine = '';
    if (postId) {
      const postRes = await supabaseRest(
        `community_posts?id=eq.${encodeURIComponent(postId)}&select=author_name,content&limit=1`,
      );
      if (postRes.ok) {
        const rows = (await postRes.json()) as Array<Record<string, unknown>>;
        if (rows.length > 0) {
          authorLine = `👤 <b>صاحب المنشور:</b> ${escapeHtml(rows[0].author_name || 'مستخدم')}`;
          contentLine = `📝 <b>المحتوى:</b>\n${escapeHtml(rows[0].content || '')}`;
        }
      }
    }

    const messageText = [
      '🚩 <b>بلاغ جديد على منشور في خواطر الخير</b>',
      '',
      `⚠️ <b>سبب البلاغ:</b> ${reason}`,
      ...(authorLine ? [authorLine] : []),
      ...(contentLine ? [contentLine] : []),
      '',
      `🆔 <code>${escapeHtml(postId)}</code>`,
    ].join('\n');

    const tgRes = await callTelegram(botToken, 'sendMessage', {
      chat_id: chatId,
      text: messageText,
      parse_mode: 'HTML',
      reply_markup: {
        inline_keyboard: [
          [
            { text: '🗑️ حذف المنشور', callback_data: `delete_reported:${postId}` },
            { text: '✅ إبقاء وتجاهل', callback_data: `dismiss_report:${postId}` },
          ],
        ],
      },
    });

    if (!tgRes.ok) {
      const errText = await tgRes.text();
      return new Response(JSON.stringify({ ok: false, error: errText }), {
        status: 500,
        headers: { 'Content-Type': 'application/json' },
      });
    }

    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (table === 'app_notifications' && eventType === 'INSERT') {
    const pushResult = await dispatchAppNotificationPush(record);
    const editNote = String(record.edit_note ?? '');
    if (editNote.startsWith('referral_') && record.target_user_id != null) {
      const targetUid = String(record.target_user_id);
      const card = await buildUserVerifyCardPayload(targetUid);
      const isMilestone = editNote.startsWith('referral_milestone:');
      const header = isMilestone
        ? '🎉 <b>تهانينا! مستخدم أكمل ٥ دعوات وحصل على العلامة الزرقاء 🔵</b>'
        : '🤝 <b>تم تسجيل دعوة جديدة في النظام</b>';
      await callTelegram(botToken, 'sendMessage', {
        chat_id: chatId,
        text: card ? `${header}\n\n${card.text}` : header,
        parse_mode: 'HTML',
        reply_markup: card ? { inline_keyboard: card.inlineKeyboard } : undefined,
      });
    }
    return new Response(JSON.stringify(pushResult), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (
    table === 'user_dhikr_gardens' &&
    (eventType === 'INSERT' || eventType === 'UPDATE')
  ) {
    const banSource = String(record.last_ban_source ?? '');
    const prevCount = Number(oldRecord.spam_ban_count ?? 0);
    const nextCount = Number(record.spam_ban_count ?? 0);
    const becamePerm =
      record.is_permanently_banned === true &&
      oldRecord.is_permanently_banned !== true;
    const isNewBan =
      eventType === 'INSERT'
        ? nextCount > 0 || record.is_permanently_banned === true
        : nextCount > prevCount || becamePerm;

    if (isNewBan && banSource === 'auto_spam') {
      await notifyGardenBanToTelegram({
        record,
        botToken,
        chatId,
      });
      return new Response(JSON.stringify({ ok: true, notified: true }), {
        headers: { 'Content-Type': 'application/json' },
      });
    }

    return new Response(JSON.stringify({ ok: true, skipped: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (
    table === 'global_challenge_rate_limits' &&
    (eventType === 'INSERT' || eventType === 'UPDATE')
  ) {
    const banSource = String(record.last_ban_source ?? '');
    const prevCount = Number(oldRecord.spam_ban_count ?? 0);
    const nextCount = Number(record.spam_ban_count ?? 0);
    const becamePerm =
      record.is_permanently_banned === true &&
      oldRecord.is_permanently_banned !== true;
    const isNewBan =
      eventType === 'INSERT'
        ? nextCount > 0 || record.is_permanently_banned === true
        : nextCount > prevCount || becamePerm;

    if (isNewBan && banSource === 'auto_spam') {
      await notifyChallengeBanToTelegram({
        record,
        botToken,
        chatId,
      });
      return new Response(JSON.stringify({ ok: true, notified: true }), {
        headers: { 'Content-Type': 'application/json' },
      });
    }

    return new Response(JSON.stringify({ ok: true, skipped: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (
    (table === 'shared_dhikr_circle_ban_events' && eventType === 'INSERT') ||
    (table === 'shared_dhikr_circle_bans' &&
      (eventType === 'INSERT' || eventType === 'UPDATE'))
  ) {
    const banSource = String(record.last_ban_source ?? '');
    const prevCount = Number(oldRecord.spam_ban_count ?? 0);
    const nextCount = Number(record.spam_ban_count ?? 0);
    const becamePerm =
      record.is_permanently_banned === true &&
      oldRecord.is_permanently_banned !== true;
    const isNewBan =
      eventType === 'INSERT'
        ? nextCount > 0 || record.is_permanently_banned === true
        : nextCount > prevCount || becamePerm;

    if (isNewBan && banSource === 'auto_spam') {
      await notifyCircleBanToTelegram({
        record,
        botToken,
        chatId,
      });
      return new Response(JSON.stringify({ ok: true, notified: true }), {
        headers: { 'Content-Type': 'application/json' },
      });
    }

    return new Response(JSON.stringify({ ok: true, skipped: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (table === 'multi_device_login_alerts' && eventType === 'INSERT') {
    await notifyMultiDeviceLoginToTelegram({
      record,
      botToken,
      chatId,
    });
    return new Response(JSON.stringify({ ok: true, notified: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  return new Response(JSON.stringify({ ok: true, ignored: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}

async function handleTelegramMessage(
  message: Record<string, unknown>,
  botToken: string,
  allowedChatId: string,
): Promise<Response> {
  const from = (message.from ?? {}) as Record<string, unknown>;
  const chat = (message.chat ?? {}) as Record<string, unknown>;
  if (
    String(from.id ?? '') !== allowedChatId ||
    String(chat.id ?? '') !== allowedChatId
  ) {
    return new Response(JSON.stringify({ ok: false }), { status: 403 });
  }

  const text = String(message.text ?? message.caption ?? '').trim();
  const cmd = text.split(/\s+/)[0].split('@')[0].toLowerCase();
  const replyTo = (message.reply_to_message ?? null) as Record<string, unknown> | null;
  const replyText = String(replyTo?.text ?? '');

  await ensureTelegramCommands(
    botToken,
    allowedChatId,
    cmd === '/help' || cmd === '/start' || text === '/',
  );

  if (cmd === '/notify' || cmd === '/broadcast' || cmd === '/اشعار') {
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: '📢 <b>إرسال إشعار جديد للتطبيق</b>\nاختر الصفحة التي سيفتحها الإشعار عند الضغط عليه:',
      parse_mode: 'HTML',
      reply_markup: NOTIFY_MENU_REPLY_MARKUP,
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (cmd === '/help' || cmd === '/start' || text === '/') {
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '🤖 <b>أوامر بوت رفيق المسلم</b>',
        '',
        '• /dashboard — إصدار رمز دخول سريع للوحة إدارة الويب',
        '• /notify — إرسال إشعار عام أو تفاعلي لكل المستخدمين',
        '• /errors — لوحة متابعة أعطال وأخطاء التطبيق وتصدير التقارير',
        '• /videos — إضافة وتعديل وحذف فيديوهات ومنشئي المحتوى',
        '• /verify — إدارة توثيق الحسابات والدعوات (تفعيل ذهبي / أزرق / رصاصي / إلغاء)',
        '• /garden — إدارة وإحصائيات بستان الذكر والمواسم',
        '• /tasbeeh — إدارة وحظر تحدي المليون (السبحة الإلكترونية)',
        '• /circles — إدارة وحظر حلقات الصدقة الجارية والذكر',
        '• /tabs — إظهار وإخفاء عناصر الشريط السفلي لكل المستخدمين',
        '• /version — إدارة تنبيه تحديث التطبيق والتحديث الإجباري',
        '• /banner — شريط الرسائل العام أعلى الصفحة الرئيسية',
        '• /salawat — رفع وتعديل وحذف أصوات الصلاة على النبي ﷺ',
        '• /manage — إدارة وإخفاء الإشعارات العامة والخاصة',
        '• /stats — عرض تفاعل وعدد من فتحوا الإشعارات أو أتمّوا سورة الكهف',
        '• /help — عرض قائمة الأوامر والتفاصيل',
        '• أزرار المراجعة على الخواطر: موافقة / رفض / طلب تعديل من الكاتب',
      ].join('\n'),
      parse_mode: 'HTML',
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (cmd === '/verify' || cmd === '/توثيق') {
    const panel = await buildVerifyOverviewPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: panel.text,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (cmd === '/garden' || cmd === '/بستان') {
    const panel = await buildGardenOverviewPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: panel.text,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (cmd === '/tasbeeh' || cmd === '/سبحة' || cmd === '/التحدي') {
    const panel = await buildChallengeOverviewPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: panel.text,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (cmd === '/circles' || cmd === '/حلقات' || cmd === '/الحلقات') {
    const panel = await buildCirclesOverviewPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: panel.text,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (cmd === '/errors' || cmd === '/الأخطاء' || cmd === '/الاخطاء') {
    const panel = await buildErrorsOverviewPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: panel.text,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (cmd === '/contest' || cmd === '/المسابقة' || cmd === '/المسابقات') {
    const panel = await buildContestOverviewPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: panel.text,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (cmd === '/support' || cmd === '/الدعم' || cmd === '/دعم') {
    const panel = await buildSupportOverviewPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: panel.text,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (cmd === '/dashboard' || cmd === '/لوحة_التحكم' || cmd === '/اللوحة') {
    await ensureTelegramCommands(botToken, allowedChatId, true);
    const code = await issueDashboardOtp();
    const text = code
      ? [
          '🖥️ <b>لوحة إدارة رفيق المسلم (ويب)</b>',
          '',
          `🔢 <b>رمز الدخول السريع (اضغط للنسخ):</b> <code>${code}</code>`,
          '⏱️ صالح لمدة <b>5 دقائق</b> ولمرة واحدة فقط.',
          '',
          '📂 افتح ملف <code>admin_dashboard/index.html</code> على جهازك وأدخل هذا الرمز مباشرة.',
        ].join('\n')
      : '❌ تعذر إصدار رمز الدخول حالياً. تأكد من تنفيذ ترحيل قاعدة بيانات لوحة الإدارة أولاً.';

    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text,
      parse_mode: 'HTML',
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (cmd === '/videos' || cmd === '/فيديوهات') {
    const panel = await buildVideosOverviewPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: panel.text,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (cmd === '/tabs' || cmd === '/التبويبات' || cmd === '/الشريط') {
    const panel = await buildTabsOverviewPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: panel.text,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (
    cmd === '/version' ||
    cmd === '/update' ||
    cmd === '/التحديث' ||
    cmd === '/الاصدار' ||
    cmd === '/الإصدار'
  ) {
    const panel = await buildVersionOverviewPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: panel.text,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (
    cmd === '/banner' ||
    cmd === '/شريط' ||
    cmd === '/تنويه' ||
    cmd === '/اعلان' ||
    cmd === '/إعلان'
  ) {
    const panel = await buildBannerOverviewPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: panel.text,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (
    cmd === '/salawat' ||
    cmd === '/صلاة' ||
    cmd === '/الصلاة' ||
    cmd === '/الصلوات'
  ) {
    const panel = await buildSalawatOverviewPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: panel.text,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (cmd === '/manage' || cmd === '/ادارة') {
    const panel = await buildManagePanelPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: panel.text,
      parse_mode: 'HTML',
      reply_markup: panel.inlineKeyboard.length > 0
        ? { inline_keyboard: panel.inlineKeyboard }
        : undefined,
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (cmd === '/stats' || cmd === '/احصائيات') {
    const statsRes = await supabaseRest(
      'app_notifications?is_active=eq.true&kind=neq.community_edit_request&order=created_at.desc&limit=5&select=id,title,clicks_count,completions_count,action_target',
    );
    const items = statsRes.ok
      ? ((await statsRes.json()) as Array<Record<string, unknown>>)
      : [];
    if (items.length === 0) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '📊 لا توجد إشعارات نشطة حالياً.',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const lines: string[] = ['📊 <b>إحصائيات آخر الإشعارات النشطة</b>', ''];
    for (const item of items) {
      const title = escapeHtml(item.title ?? 'إشعار');
      const clicks = Number(item.clicks_count ?? 0);
      const completions = Number(item.completions_count ?? 0);
      const target = String(item.action_target ?? '');
      const hasKahf =
        target === 'surah_kahf' || target === 'friday_sunan' || completions > 0;
      lines.push(`• <b>${title}</b>`);
      lines.push(
        `  👆 فتحوا الإشعار: <b>${clicks}</b>${hasKahf ? ` | 📖 أتمّوا الكهف: <b>${completions}</b>` : ''}`,
      );
      lines.push('');
    }
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: lines.join('\n'),
      parse_mode: 'HTML',
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }


  if (replyText.includes('#vrf_')) {
    return handleVerifyReply({
      text,
      replyText,
      botToken,
      allowedChatId,
    });
  }

  if (replyText.includes('#vid_')) {
    return handleVideosReply({
      text,
      replyText,
      message,
      botToken,
      allowedChatId,
    });
  }

  if (replyText.includes('#grd_')) {
    return handleGardenReply({
      text,
      replyText,
      botToken,
      allowedChatId,
    });
  }

  if (replyText.includes('#chg_')) {
    return handleChallengeReply({
      text,
      replyText,
      botToken,
      allowedChatId,
    });
  }

  if (replyText.includes('#crc_')) {
    return handleCirclesReply({
      text,
      replyText,
      botToken,
      allowedChatId,
    });
  }

  if (replyText.includes('#err_')) {
    return handleErrorsReply({
      text,
      replyText,
      botToken,
      allowedChatId,
    });
  }

  if (
    replyText.includes('#cnt_new') ||
    /#cnt_(et|em|er|ed|sc):/i.test(replyText)
  ) {
    return handleContestReply({
      text,
      replyText,
      botToken,
      allowedChatId,
    });
  }

  if (replyText.includes('#sup_')) {
    return handleSupportReply({
      text,
      replyText,
      botToken,
      allowedChatId,
    });
  }

  if (
    replyText.includes('#ver_set') ||
    replyText.includes('#ver_notes') ||
    replyText.includes('#ver_min')
  ) {
    return handleVersionReply({
      text,
      replyText,
      botToken,
      allowedChatId,
    });
  }

  if (replyText.includes('#bnr_msg')) {
    return handleBannerReply({
      text,
      replyText,
      botToken,
      allowedChatId,
    });
  }

  if (
    replyText.includes('#slw_add') ||
    /#slw_(title|desc|rep):/i.test(replyText)
  ) {
    return handleSalawatReply({
      text,
      replyText,
      message,
      botToken,
      allowedChatId,
    });
  }

  if (replyText.includes('#dm_search')) {
    const q = text.trim();
    if (q.length < 2) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ يرجى كتابة حرفين على الأقل (اسم أو إيميل أو رمز دعوة).',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const encoded = encodeURIComponent(q);
    const res = await supabaseRest(
      `user_verification_records?or=(email.ilike.*${encoded}*,display_name.ilike.*${encoded}*,referral_code.ilike.*${encoded}*)&limit=10&select=user_id,display_name,email,referral_code`,
    );
    const rows = res.ok
      ? ((await res.json()) as Array<Record<string, unknown>>)
      : [];
    if (rows.length === 0) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: `🔍 لم يتم العثور على مستخدم مطابق لـ «${escapeHtml(q)}».`,
        parse_mode: 'HTML',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const lines: string[] = [`🔍 <b>اختر المستخدم لإرسال إشعار خاص:</b>`, ''];
    const kb: Array<Array<Record<string, string>>> = [];
    rows.forEach((r, idx) => {
      const uid = String(r.user_id ?? '');
      const name = String(r.display_name ?? '').trim();
      const email = String(r.email ?? '').trim();
      const label = name || email || uid.slice(0, 8);
      const shortLabel = label.length > 30 ? `${label.slice(0, 30)}...` : label;
      lines.push(
        `${idx + 1}. <b>${escapeHtml(name || 'مستخدم')}</b>${email ? ` (<code>${escapeHtml(email)}</code>)` : ''}`,
      );
      kb.push([
        {
          text: `✉️ ${shortLabel}`,
          callback_data: `dm_user:${uid}`,
        },
      ]);
    });
    kb.push([
      { text: '👥 عرض كل المستخدمين', callback_data: 'dm_list:0' },
      { text: '🔙 رجوع لقائمة الإشعار', callback_data: 'notif_menu:main' },
    ]);
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: lines.join('\n'),
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: kb },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const dmSendMatch = replyText.match(/#dm_send:([0-9a-fA-F-]+)/);
  if (dmSendMatch) {
    const targetUserId = dmSendMatch[1].trim();
    const rawLines = text
      .split(/\r?\n/)
      .map((l) => l.trim())
      .filter((l) => l.length > 0);
    if (rawLines.length === 0) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ يرجى كتابة نص الرسالة.',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const title = (
      rawLines.length >= 2 ? rawLines[0] : 'رسالة من إدارة رفيق المسلم'
    ).slice(0, 120);
    const bodyText = (
      rawLines.length >= 2 ? rawLines.slice(1).join('\n') : rawLines[0]
    ).slice(0, 1180);
    if (bodyText.length < 2) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ يرجى كتابة رسالة من حرفين على الأقل.',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const expiresAt = new Date(Date.now() + 15 * 24 * 60 * 60 * 1000).toISOString();
    const createRes = await supabaseRest('app_notifications', {
      method: 'POST',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify({
        title,
        body: bodyText,
        kind: 'interactive',
        target_user_id: targetUserId,
        action_type: 'none',
        action_target: null,
        action_label: null,
        response_status: 'none',
        is_active: true,
        expires_at: expiresAt,
      }),
    });
    if (!createRes.ok) {
      const errText = await createRes.text();
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: `❌ تعذر إرسال الإشعار الخاص:\n<code>${escapeHtml(errText)}</code>`,
        parse_mode: 'HTML',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    const insertedRows = (await createRes.json()) as Array<Record<string, unknown>>;
    const createdId = String(insertedRows[0]?.id ?? '');
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '✅ <b>تم إرسال الرسالة الخاصة بنجاح!</b>',
        `📌 <b>العنوان:</b> ${escapeHtml(title)}`,
        `📝 <b>النص:</b> ${escapeHtml(bodyText)}`,
        `👤 <b>المستلم:</b> <code>${escapeHtml(targetUserId)}</code>`,
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: createdId
        ? {
            inline_keyboard: [
              [
                {
                  text: '📊 عرض الإحصائيات',
                  callback_data: `notif_stats:${createdId}`,
                },
                {
                  text: '🗑️ إخفاء الإشعار عن المستخدم',
                  callback_data: `deactivate_notif:${createdId}`,
                },
              ],
            ],
          }
        : undefined,
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const editMatch = replyText.match(/#edit_post:([0-9a-fA-F-]+):(\d+)/);
  if (editMatch) {
    const postId = editMatch[1];
    const origMsgId = Number(editMatch[2]);
    if (text.length < 2 || text.length > 500) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ يرجى كتابة ملاحظة التعديل بين حرفين و ٥٠٠ حرف.',
      });
      return new Response(JSON.stringify({ ok: true }));
    }

    const postRes = await supabaseRest(
      `community_posts?id=eq.${encodeURIComponent(postId)}&deleted_at=is.null&select=id,author_id,author_name,content,status&limit=1`,
    );
    const rows = postRes.ok
      ? ((await postRes.json()) as Array<Record<string, unknown>>)
      : [];
    if (rows.length === 0) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ تعذر العثور على الخاطرة أو تم حذفها بالفعل.',
      });
      return new Response(JSON.stringify({ ok: true }));
    }

    const post = rows[0];
    const updateRes = await supabaseRest(
      `community_posts?id=eq.${encodeURIComponent(postId)}&deleted_at=is.null`,
      {
        method: 'PATCH',
        headers: { Prefer: 'return=representation' },
        body: JSON.stringify({
          status: 'needs_edit',
          rejection_reason: text,
        }),
      },
    );

    if (!updateRes.ok) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '❌ تعذر تحديث حالة الخاطرة في Supabase.',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }

    const notifRes = await supabaseRest('app_notifications', {
      method: 'POST',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify({
        title: 'مطلوب تعديل على خاطرتك ✏️',
        body: text,
        kind: 'community_edit_request',
        target_user_id: post.author_id,
        action_type: 'community_edit',
        action_target: 'community',
        action_label: 'مراجعة التعديل',
        related_post_id: post.id,
        post_original_content: post.content,
        edit_note: text,
        response_status: 'pending',
        is_active: true,
      }),
    });

    if (!notifRes.ok) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '❌ تم تحديث البوست لكن تعذر إنشاء إشعار للمستخدم في app_notifications.',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }

    const notifRows = (await notifRes.json()) as Array<Record<string, unknown>>;
    const createdNotifId = String(notifRows[0]?.id ?? '');

    if (origMsgId > 0) {
      await callTelegram(botToken, 'editMessageReplyMarkup', {
        chat_id: allowedChatId,
        message_id: origMsgId,
        reply_markup: { inline_keyboard: [] },
      });
    }

    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `✏️ تم إرسال طلب التعديل للكاتب <b>${escapeHtml(post.author_name || 'مستخدم')}</b>:\n«${escapeHtml(text)}»\n\nسيصلك هنا تلقائياً للمراجعة إذا قام بتعديله وإرساله مجدداً.`,
      parse_mode: 'HTML',
      reply_markup: createdNotifId
        ? {
            inline_keyboard: [
              [
                {
                  text: '🗑️ إخفاء الإشعار عن العميل',
                  callback_data: `deactivate_notif:${createdNotifId}`,
                },
              ],
            ],
          }
        : undefined,
    });

    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const composeMatch = replyText.match(/#notif_compose:([a-z_]+)/);
  if (composeMatch) {
    const route = composeMatch[1];
    const rawLines = text
      .split(/\r?\n/)
      .map((l) => l.trim())
      .filter((l) => l.length > 0);

    if (rawLines.length === 0) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ يرجى كتابة نص الإشعار.',
      });
      return new Response(JSON.stringify({ ok: true }));
    }

    let targetUserId: string | null = null;
    if (/^uid:[0-9a-fA-F-]+$/i.test(rawLines[0])) {
      targetUserId = rawLines.shift()!.slice(4).trim();
    }

    if (rawLines.length === 0) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ يرجى كتابة عنوان ونص الإشعار بعد السطر المحدد للمستخدم.',
      });
      return new Response(JSON.stringify({ ok: true }));
    }

    const title = rawLines.length >= 2
      ? rawLines[0].slice(0, 120)
      : 'إشعار من إدارة رفيق المسلم';
    const bodyText = (rawLines.length >= 2 ? rawLines.slice(1).join('\n') : rawLines[0]).slice(0, 1200);
    const isInteractive = route !== 'none';
    const routeLabel = ROUTE_LABELS[route] ?? route;

    const expiresAt = new Date(Date.now() + 15 * 24 * 60 * 60 * 1000).toISOString();

    const createRes = await supabaseRest('app_notifications', {
      method: 'POST',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify({
        title,
        body: bodyText,
        kind: isInteractive ? 'interactive' : 'announcement',
        target_user_id: targetUserId,
        action_type: isInteractive ? 'open_route' : 'none',
        action_target: isInteractive ? route : null,
        action_label: isInteractive ? `فتح ${routeLabel}` : null,
        response_status: 'none',
        is_active: true,
        expires_at: expiresAt,
      }),
    });

    if (!createRes.ok) {
      const errText = await createRes.text();
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: `❌ تعذر نشر الإشعار:\n<code>${escapeHtml(errText)}</code>`,
        parse_mode: 'HTML',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }

    const insertedRows = (await createRes.json()) as Array<Record<string, unknown>>;
    const createdId = String(insertedRows[0]?.id ?? '');

    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '✅ <b>تم نشر الإشعار بنجاح!</b>',
        `📌 <b>العنوان:</b> ${escapeHtml(title)}`,
        `📝 <b>النص:</b> ${escapeHtml(bodyText)}`,
        `🔗 <b>الوجهة:</b> ${escapeHtml(routeLabel)}`,
        `👥 <b>الفئة:</b> ${targetUserId ? `مستخدم محدد (<code>${escapeHtml(targetUserId)}</code>)` : 'جميع المستخدمين'}`,
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: createdId
        ? {
            inline_keyboard: [
              [
                {
                  text: '📊 عرض الإحصائيات',
                  callback_data: `notif_stats:${createdId}`,
                },
                {
                  text: '🗑️ إيقاف وحذف',
                  callback_data: `deactivate_notif:${createdId}`,
                },
              ],
            ],
          }
        : undefined,
    });

    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  return new Response(JSON.stringify({ ok: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}

async function handleTelegramCallback(
  update: Record<string, unknown>,
  botToken: string,
  allowedChatId: string,
): Promise<Response> {
  if (!update.callback_query && update.message) {
    return handleTelegramMessage(
      update.message as Record<string, unknown>,
      botToken,
      allowedChatId,
    );
  }

  const callback = update.callback_query as Record<string, unknown> | undefined;
  if (!callback) {
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const callbackId = String(callback.id ?? '');
  const from = (callback.from ?? {}) as Record<string, unknown>;
  const message = (callback.message ?? {}) as Record<string, unknown>;
  const chat = (message.chat ?? {}) as Record<string, unknown>;

  if (
    String(from.id ?? '') !== allowedChatId ||
    String(chat.id ?? '') !== allowedChatId
  ) {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'غير مصرح لك بهذا الإجراء.',
      show_alert: true,
    });
    return new Response(JSON.stringify({ ok: false }), {
      status: 403,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const rawData = String(callback.data ?? '');
  const sepIndex = rawData.indexOf(':');
  if (sepIndex <= 0) {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'إجراء غير معروف.',
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const action = rawData.slice(0, sepIndex);
  const targetId = rawData.slice(sepIndex + 1);
  const messageId = message.message_id;
  const originalText = String(message.text ?? '');

  if (action === 'request_edit') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'اكتب التعديل المطلوب في الرد القادم ✏️',
    });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '✏️ <b>إرسال طلب تعديل لصاحب الخاطرة</b>',
        'اكتب الآن ملاحظة التعديل أو الكلام الذي تريد إرساله للمستخدم في ردك على هذه الرسالة:',
        '',
        `#edit_post:${targetId}:${messageId ?? 0}`,
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        force_reply: true,
        selective: true,
        input_field_placeholder: 'اكتب التعديل المطلوب للكاتب...',
      },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'notif_menu') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    const method = messageId != null ? 'editMessageText' : 'sendMessage';
    await callTelegram(botToken, method, {
      chat_id: allowedChatId,
      ...(messageId != null ? { message_id: messageId } : {}),
      text: '📢 <b>إرسال إشعار جديد للتطبيق</b>\nاختر الصفحة التي سيفتحها الإشعار عند الضغط عليه:',
      parse_mode: 'HTML',
      reply_markup: NOTIFY_MENU_REPLY_MARKUP,
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'notif_templates') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'اختر القسم المطلوب من مكتبة القوالب ⚡',
    });
    const method = messageId != null ? 'editMessageText' : 'sendMessage';
    await callTelegram(botToken, method, {
      chat_id: allowedChatId,
      ...(messageId != null ? { message_id: messageId } : {}),
      text: [
        '⚡ <b>مكتبة قوالب الإشعارات السريعة</b>',
        `تضم <b>${TEMPLATE_CATEGORIES.length} قسماً</b> و<b>${Object.keys(QUICK_TEMPLATES).length} بطاقة جاهزة</b>.`,
        'اختر أي قسم لعرض القوالب ومعاينتها قبل الإرسال:',
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: buildTemplateCategoriesMarkup(),
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'tpl_cat') {
    const cat = TEMPLATE_CATEGORIES.find((c) => c.id === targetId);
    if (!cat) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'قسم غير موجود.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const markup = buildCategoryTemplatesMarkup(cat.id);
    const cardCount = Math.max(0, markup.inline_keyboard.length - 1);
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: `${cat.label} (${cardCount} بطاقات)`,
    });
    const method = messageId != null ? 'editMessageText' : 'sendMessage';
    await callTelegram(botToken, method, {
      chat_id: allowedChatId,
      ...(messageId != null ? { message_id: messageId } : {}),
      text: [
        `📂 <b>${escapeHtml(cat.label)}</b>`,
        `اختر إحدى البطاقات (${cardCount}) لمعاينتها قبل الإرسال للجميع:`,
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: markup,
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'tpl_view') {
    const tpl = QUICK_TEMPLATES[targetId];
    if (!tpl) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'قالب غير موجود.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const cat = TEMPLATE_CATEGORIES.find((c) => c.id === tpl.category);
    const routeLabel = ROUTE_LABELS[tpl.route] ?? tpl.route;
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'معاينة القالب قبل الإرسال 👁️',
    });
    const method = messageId != null ? 'editMessageText' : 'sendMessage';
    await callTelegram(botToken, method, {
      chat_id: allowedChatId,
      ...(messageId != null ? { message_id: messageId } : {}),
      text: [
        '👁️ <b>معاينة القالب قبل الإرسال</b>',
        ...(cat ? [`📂 <b>القسم:</b> ${escapeHtml(cat.label)}`] : []),
        '',
        `📌 <b>العنوان:</b> ${escapeHtml(tpl.title)}`,
        `📝 <b>النص:</b>\n${escapeHtml(tpl.body)}`,
        '',
        `🔗 <b>الوجهة عند الضغط:</b> ${escapeHtml(routeLabel)}`,
        '👥 <b>الجمهور:</b> جميع المستخدمين',
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        inline_keyboard: [
          [{ text: '✅ تأكيد وإرسال الآن للجميع', callback_data: `send_tpl:${targetId}` }],
          [
            { text: '🔙 رجوع للقسم', callback_data: `tpl_cat:${tpl.category}` },
            { text: '📂 كل الأقسام', callback_data: 'notif_templates:menu' },
          ],
        ],
      },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'send_tpl') {
    const tpl = QUICK_TEMPLATES[targetId];
    if (!tpl) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'قالب غير موجود.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const isInteractive = tpl.route !== 'none';
    const routeLabel = ROUTE_LABELS[tpl.route] ?? tpl.route;
    const expiresAt = new Date(Date.now() + 15 * 24 * 60 * 60 * 1000).toISOString();
    const createRes = await supabaseRest('app_notifications', {
      method: 'POST',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify({
        title: tpl.title,
        body: tpl.body,
        kind: isInteractive ? 'interactive' : 'announcement',
        target_user_id: null,
        action_type: isInteractive ? 'open_route' : 'none',
        action_target: isInteractive ? tpl.route : null,
        action_label: isInteractive ? `فتح ${routeLabel}` : null,
        response_status: 'none',
        is_active: true,
        expires_at: expiresAt,
      }),
    });
    if (!createRes.ok) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تعذر إرسال الإشعار الآن.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    const insertedRows = (await createRes.json()) as Array<Record<string, unknown>>;
    const createdId = String(insertedRows[0]?.id ?? '');
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم إرسال الإشعار للجميع ✅',
    });
    const sentMethod = messageId != null ? 'editMessageText' : 'sendMessage';
    await callTelegram(botToken, sentMethod, {
      chat_id: allowedChatId,
      ...(messageId != null ? { message_id: messageId } : {}),
      text: [
        '✅ <b>تم إرسال القالب السريع بنجاح!</b>',
        `📌 <b>العنوان:</b> ${escapeHtml(tpl.title)}`,
        `📝 <b>النص:</b> ${escapeHtml(tpl.body)}`,
        `🔗 <b>الوجهة:</b> ${escapeHtml(routeLabel)}`,
        '👥 <b>الفئة:</b> جميع المستخدمين',
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: createdId
        ? {
            inline_keyboard: [
              [
                { text: '📊 عرض الإحصائيات', callback_data: `notif_stats:${createdId}` },
                { text: '🗑️ إيقاف وحذف', callback_data: `deactivate_notif:${createdId}` },
              ],
            ],
          }
        : undefined,
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'notif_route') {
    const routeLabel = ROUTE_LABELS[targetId] ?? targetId;
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: `تم اختيار: ${routeLabel}`,
    });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '📢 <b>إنشاء إشعار جديد</b>',
        `🔗 <b>الوجهة:</b> ${escapeHtml(routeLabel)}`,
        '',
        'اكتب الإشعار في الرد على هذه الرسالة:',
        '• السطر الأول: العنوان',
        '• باقي السطور: نص الإشعار',
        '(اختياري: لو لمستخدم محدد ابدأ بأول سطر: <code>uid:USER_UUID</code>)',
        '',
        `#notif_compose:${targetId}`,
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        force_reply: true,
        selective: true,
        input_field_placeholder: 'العنوان في سطر ثم نص الإشعار...',
      },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'notif_stats') {
    const res = await supabaseRest(
      `app_notifications?id=eq.${encodeURIComponent(targetId)}&select=title,clicks_count,completions_count,action_target,is_active&limit=1`,
    );
    const rows = res.ok
      ? ((await res.json()) as Array<Record<string, unknown>>)
      : [];
    if (rows.length === 0) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'لم يتم العثور على هذا الإشعار.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const row = rows[0];
    const clicks = Number(row.clicks_count ?? 0);
    const completions = Number(row.completions_count ?? 0);
    const target = String(row.action_target ?? '');
    const isKahf =
      target === 'surah_kahf' || target === 'friday_sunan' || completions > 0;
    const statsLine = isKahf
      ? `📊 <b>الإحصائيات:</b> فتحوا الإشعار: ${clicks} • أتمّوا الكهف: ${completions}`
      : `📊 <b>الإحصائيات:</b> فتحوا الإشعار: ${clicks}`;
    const baseText = originalText.replace(/\n\n📊 الإحصائيات:.*$/s, '');

    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: isKahf
        ? `فتحوا الإشعار: ${clicks} | أتمّوا الكهف: ${completions}`
        : `فتحوا الإشعار: ${clicks}`,
    });

    if (messageId != null) {
      await callTelegram(botToken, 'editMessageText', {
        chat_id: allowedChatId,
        message_id: messageId,
        text: `${escapeHtml(baseText)}\n\n${statsLine}`,
        parse_mode: 'HTML',
        reply_markup: {
          inline_keyboard: [
            [
              {
                text: '🔄 تحديث الإحصائيات',
                callback_data: `notif_stats:${targetId}`,
              },
              {
                text: '🗑️ إيقاف وحذف',
                callback_data: `deactivate_notif:${targetId}`,
              },
            ],
          ],
        },
      });
    }

    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }


  if (action.startsWith('vrf_')) {
    return handleVerifyCallback({
      action,
      targetId,
      callbackId,
      messageId,
      botToken,
      allowedChatId,
    });
  }

  if (action.startsWith('grd_')) {
    return handleGardenCallback({
      action,
      targetId,
      callbackId,
      messageId,
      botToken,
      allowedChatId,
    });
  }

  if (action.startsWith('chg_')) {
    return handleChallengeCallback({
      action,
      targetId,
      callbackId,
      messageId,
      botToken,
      allowedChatId,
    });
  }

  if (action.startsWith('crc_')) {
    return handleCirclesCallback({
      action,
      targetId,
      callbackId,
      messageId,
      botToken,
      allowedChatId,
    });
  }

  if (action.startsWith('err_')) {
    return handleErrorsCallback({
      action,
      targetId,
      callbackId,
      messageId,
      botToken,
      allowedChatId,
    });
  }

  if (action.startsWith('cnt_')) {
    return handleContestCallback({
      action,
      targetId,
      callbackId,
      messageId,
      botToken,
      allowedChatId,
    });
  }

  if (action.startsWith('sup_')) {
    return handleSupportCallback({
      action,
      targetId,
      callbackId,
      messageId,
      botToken,
      allowedChatId,
    });
  }

  if (action === 'dm_list') {
    const pageRaw = Number(targetId.trim() || '0');
    const safePage = Number.isFinite(pageRaw) && pageRaw >= 0 ? Math.floor(pageRaw) : 0;
    const pageSize = 10;
    const offset = safePage * pageSize;

    const [countRes, listRes] = await Promise.all([
      supabaseRest('user_verification_records?select=user_id', {
        headers: { Prefer: 'count=exact', Range: '0-0' },
      }),
      supabaseRest(
        `user_verification_records?order=created_at.desc&limit=${pageSize}&offset=${offset}&select=user_id,display_name,email,referral_code`,
      ),
    ]);
    const contentRange = countRes.headers.get('content-range') ?? '';
    const totalMatch = contentRange.match(/\/(\d+)$/);
    const totalUsers = totalMatch ? Number(totalMatch[1]) : 0;
    const totalPages = Math.max(1, Math.ceil(totalUsers / pageSize));
    const rows = listRes.ok
      ? ((await listRes.json()) as Array<Record<string, unknown>>)
      : [];

    const lines: string[] = [
      '👤 <b>قائمة كل المستخدمين — اختر مستخدماً لإرسال رسالة خاصة</b>',
      `📊 إجمالي الحسابات: <b>${totalUsers}</b> • صفحة <b>${safePage + 1}/${totalPages}</b>`,
      '',
    ];
    const kb: Array<Array<Record<string, string>>> = [
      [{ text: '🔍 بحث بالاسم / الإيميل / الكود', callback_data: 'dm_search:prompt' }],
    ];

    if (rows.length === 0) {
      lines.push('لا توجد حسابات في هذه الصفحة.');
    } else {
      rows.forEach((r, idx) => {
        const uid = String(r.user_id ?? '');
        const name = String(r.display_name ?? '').trim();
        const email = String(r.email ?? '').trim();
        const num = offset + idx + 1;
        const label = name || email || uid.slice(0, 8);
        const shortLabel = label.length > 26 ? `${label.slice(0, 26)}...` : label;
        lines.push(
          `${num}. <b>${escapeHtml(name || 'مستخدم')}</b>${email ? ` (<code>${escapeHtml(email)}</code>)` : ''}`,
        );
        kb.push([
          {
            text: `✉️ ${num}. ${shortLabel}`,
            callback_data: `dm_user:${uid}`,
          },
        ]);
      });
    }

    const navRow: Array<Record<string, string>> = [];
    if (safePage > 0) {
      navRow.push({ text: '⬅️ السابق', callback_data: `dm_list:${safePage - 1}` });
    }
    navRow.push({ text: '🔄 تحديث', callback_data: `dm_list:${safePage}` });
    if ((safePage + 1) * pageSize < totalUsers) {
      navRow.push({ text: 'التالي ➡️', callback_data: `dm_list:${safePage + 1}` });
    }
    kb.push(navRow);
    kb.push([{ text: '🔙 رجوع لقائمة الإشعار', callback_data: 'notif_menu:main' }]);

    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: `صفحة ${safePage + 1}/${totalPages}`,
    });
    const method = messageId != null ? 'editMessageText' : 'sendMessage';
    await callTelegram(botToken, method, {
      chat_id: allowedChatId,
      ...(messageId != null ? { message_id: messageId } : {}),
      text: lines.join('\n'),
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: kb },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'dm_search') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'اكتب اسم المستخدم أو الإيميل 🔍',
    });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '🔍 <b>البحث عن مستخدم لإرسال إشعار خاص</b>',
        'اكتب في الرد: اسم المستخدم أو إيميله أو رمز الدعوة:',
        '',
        '#dm_search',
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        force_reply: true,
        selective: true,
        input_field_placeholder: 'مثلاً: أحمد أو name@gmail.com...',
      },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'dm_user') {
    const uid = targetId.trim();
    if (!uid) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'معرّف المستخدم غير صالح.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    let userLabel = uid.slice(0, 8);
    try {
      const uRes = await supabaseRest(
        `user_verification_records?user_id=eq.${encodeURIComponent(uid)}&select=display_name,email&limit=1`,
      );
      if (uRes.ok) {
        const uRows = (await uRes.json()) as Array<Record<string, unknown>>;
        if (uRows.length > 0) {
          const n = String(uRows[0].display_name ?? '').trim();
          const em = String(uRows[0].email ?? '').trim();
          userLabel = n && em ? `${n} (${em})` : (n || em || userLabel);
        }
      }
      if (userLabel === uid.slice(0, 8)) {
        const cpRes = await supabaseRest(
          `community_profiles?user_id=eq.${encodeURIComponent(uid)}&select=display_name&limit=1`,
        );
        if (cpRes.ok) {
          const cpRows = (await cpRes.json()) as Array<Record<string, unknown>>;
          const n = String(cpRows[0]?.display_name ?? '').trim();
          if (n) userLabel = n;
        }
      }
    } catch (_) {}

    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'اكتب رسالتك في الرد القادم ✉️',
    });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '✉️ <b>إرسال إشعار خاص لمستخدم</b>',
        `👤 <b>المستلم:</b> ${escapeHtml(userLabel)}`,
        '',
        'اكتب الرسالة في الرد على هذه الرسالة:',
        '• السطر الأول: العنوان',
        '• باقي السطور: نص الإشعار',
        '(أو اكتب سطراً واحداً فقط ليصل بعنوان «رسالة من إدارة رفيق المسلم»)',
        '',
        `#dm_send:${uid}`,
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        force_reply: true,
        selective: true,
        input_field_placeholder: 'العنوان في سطر ثم نص الرسالة...',
      },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action.startsWith('vid_')) {
    return handleVideosCallback({
      action,
      targetId,
      callbackId,
      messageId,
      botToken,
      allowedChatId,
    });
  }

  if (action.startsWith('nav_')) {
    return handleTabsCallback({
      action,
      targetId,
      callbackId,
      messageId,
      botToken,
      allowedChatId,
    });
  }

  if (action.startsWith('ver_')) {
    return handleVersionCallback({
      action,
      targetId,
      callbackId,
      messageId,
      botToken,
      allowedChatId,
    });
  }

  if (action.startsWith('bnr_')) {
    return handleBannerCallback({
      action,
      targetId,
      callbackId,
      messageId,
      botToken,
      allowedChatId,
    });
  }

  if (action.startsWith('slw_')) {
    return handleSalawatCallback({
      action,
      targetId,
      callbackId,
      messageId,
      botToken,
      allowedChatId,
    });
  }

  if (action === 'mgr_toggle' || action === 'mgr_refresh') {
    if (action === 'mgr_toggle') {
      const lastColon = targetId.lastIndexOf(':');
      const notifId = lastColon > 0 ? targetId.slice(0, lastColon) : targetId;
      const nextActive = lastColon > 0 ? targetId.slice(lastColon + 1) === '1' : false;
      const res = await supabaseRest(
        `app_notifications?id=eq.${encodeURIComponent(notifId)}`,
        {
          method: 'PATCH',
          headers: { Prefer: 'return=representation' },
          body: JSON.stringify({ is_active: nextActive }),
        },
      );
      if (!res.ok) {
        await callTelegram(botToken, 'answerCallbackQuery', {
          callback_query_id: callbackId,
          text: 'تعذر تحديث حالة الإشعار.',
          show_alert: true,
        });
        return new Response(JSON.stringify({ ok: false }), { status: 500 });
      }
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: nextActive
          ? 'تمت إعادة إظهار الإشعار ✅'
          : 'تم إخفاء الإشعار من التطبيق 🗑️',
      });
    } else {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تم تحديث القائمة 🔄',
      });
    }

    if (messageId != null) {
      const panel = await buildManagePanelPayload();
      await callTelegram(botToken, 'editMessageText', {
        chat_id: allowedChatId,
        message_id: messageId,
        text: panel.text,
        parse_mode: 'HTML',
        reply_markup: panel.inlineKeyboard.length > 0
          ? { inline_keyboard: panel.inlineKeyboard }
          : { inline_keyboard: [] },
      });
    }
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  let answerText = 'تم التنفيذ';
  let statusBanner = '';
  let nextInlineKeyboard: Array<Array<Record<string, string>>> = [];

  if (action === 'approve') {
    const res = await supabaseRest(
      `community_posts?id=eq.${encodeURIComponent(targetId)}&deleted_at=is.null`,
      {
        method: 'PATCH',
        headers: { Prefer: 'return=representation' },
        body: JSON.stringify({ status: 'approved' }),
      },
    );
    if (!res.ok) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تعذر تحديث البوست في قاعدة البيانات.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    const approvedRows = (await res.json()) as Array<Record<string, unknown>>;
    if (approvedRows.length > 0) {
      await sendCommunityApprovalPush(targetId, approvedRows[0]);
    }
    answerText = 'تمت الموافقة ونشر الخاطرة ✅';
    statusBanner = '✅ <b>القرار: تمت الموافقة والنشر</b>';
  } else if (action === 'reject') {
    const res = await supabaseRest(
      `community_posts?id=eq.${encodeURIComponent(targetId)}&deleted_at=is.null`,
      {
        method: 'PATCH',
        headers: { Prefer: 'return=representation' },
        body: JSON.stringify({
          status: 'rejected',
          rejection_reason: 'مخالف لإرشادات النشر في خواطر الخير',
        }),
      },
    );
    if (!res.ok) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تعذر رفض البوست في قاعدة البيانات.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    answerText = 'تم رفض البوست ❌';
    statusBanner = '❌ <b>القرار: تم الرفض</b>';
  } else if (action === 'delete_reported') {
    const res = await supabaseRest(
      `community_posts?id=eq.${encodeURIComponent(targetId)}&deleted_at=is.null`,
      {
        method: 'PATCH',
        headers: { Prefer: 'return=representation' },
        body: JSON.stringify({
          deleted_at: new Date().toISOString(),
          is_pinned: false,
          pinned_at: null,
        }),
      },
    );
    if (!res.ok) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تعذر حذف البوست.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    answerText = 'تم حذف المنشور المُبلّغ عنه 🗑️';
    statusBanner = '🗑️ <b>القرار: تم حذف المنشور</b>';
  } else if (action === 'dismiss_report') {
    answerText = 'تم تجاهل البلاغ وإبقاء المنشور ✅';
    statusBanner = '✅ <b>القرار: تم إبقاء المنشور وتجاهل البلاغ</b>';
  } else if (action === 'deactivate_notif') {
    const res = await supabaseRest(
      `app_notifications?id=eq.${encodeURIComponent(targetId)}`,
      {
        method: 'PATCH',
        headers: { Prefer: 'return=representation' },
        body: JSON.stringify({ is_active: false }),
      },
    );
    if (!res.ok) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تعذر حذف الإشعار.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    answerText = 'تم إخفاء وحذف الإشعار من التطبيق 🗑️';
    statusBanner = '🗑️ <b>تم إيقاف هذا الإشعار وإخفاؤه من التطبيق</b>';
    nextInlineKeyboard = [
      [
        {
          text: '↩️ إعادة إظهار الإشعار',
          callback_data: `reactivate_notif:${targetId}`,
        },
      ],
    ];
  } else if (action === 'reactivate_notif') {
    const res = await supabaseRest(
      `app_notifications?id=eq.${encodeURIComponent(targetId)}`,
      {
        method: 'PATCH',
        headers: { Prefer: 'return=representation' },
        body: JSON.stringify({ is_active: true }),
      },
    );
    if (!res.ok) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تعذر إعادة إظهار الإشعار.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    answerText = 'تمت إعادة إظهار الإشعار ✅';
    statusBanner = '✅ <b>تمت إعادة إظهار الإشعار في التطبيق</b>';
    nextInlineKeyboard = [
      [
        {
          text: '🗑️ إخفاء الإشعار من التطبيق',
          callback_data: `deactivate_notif:${targetId}`,
        },
      ],
    ];
  }

  await callTelegram(botToken, 'answerCallbackQuery', {
    callback_query_id: callbackId,
    text: answerText,
  });

  if (messageId != null && statusBanner.length > 0) {
    const cleanedOriginal = originalText
      .replace(/\n\n🗑️ تم إيقاف هذا الإشعار وإخفاؤه من التطبيق$/s, '')
      .replace(/\n\n✅ تمت إعادة إظهار الإشعار في التطبيق$/s, '');
    await callTelegram(botToken, 'editMessageText', {
      chat_id: allowedChatId,
      message_id: messageId,
      text: `${escapeHtml(cleanedOriginal)}\n\n${statusBanner}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: nextInlineKeyboard },
    });
  }

  return new Response(JSON.stringify({ ok: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}

async function issueDashboardOtp(): Promise<string | null> {
  try {
    const arr = new Uint32Array(1);
    crypto.getRandomValues(arr);
    const code = String(100000 + (arr[0] % 900000));
    const digest = await crypto.subtle.digest(
      'SHA-256',
      new TextEncoder().encode(code),
    );
    const codeHash = Array.from(new Uint8Array(digest))
      .map((b) => b.toString(16).padStart(2, '0'))
      .join('');
    const now = Date.now();
    const nowIso = new Date(now).toISOString();
    const expiresAt = new Date(now + 5 * 60 * 1000).toISOString();

    await supabaseRest('admin_dashboard_otps?consumed_at=is.null', {
      method: 'PATCH',
      body: JSON.stringify({ consumed_at: nowIso }),
    });

    const insertRes = await supabaseRest('admin_dashboard_otps', {
      method: 'POST',
      body: JSON.stringify({
        code_hash: codeHash,
        source_ip: 'telegram_bot',
        attempts: 0,
        max_attempts: 5,
        expires_at: expiresAt,
      }),
    });
    return insertRes.ok ? code : null;
  } catch (_) {
    return null;
  }
}

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') {
    return new Response('Method Not Allowed', { status: 405 });
  }

  const botToken = Deno.env.get('TELEGRAM_BOT_TOKEN') ?? '';
  const chatId = Deno.env.get('TELEGRAM_CHAT_ID') ?? '';
  const dbSecret = Deno.env.get('DB_WEBHOOK_SECRET') ?? '';
  const tgSecret = Deno.env.get('TELEGRAM_WEBHOOK_SECRET') ?? '';

  if (!botToken || !chatId || !dbSecret || !tgSecret) {
    return new Response('Missing required secrets', { status: 500 });
  }

  const tgHeader = req.headers.get('x-telegram-bot-api-secret-token') ?? '';
  const dbHeader = req.headers.get('x-webhook-secret') ?? '';

  const payload = (await req.json()) as Record<string, unknown>;

  if (tgHeader && timingSafeEqual(tgHeader, tgSecret)) {
    return handleTelegramCallback(payload, botToken, chatId);
  }

  if (dbHeader && timingSafeEqual(dbHeader, dbSecret)) {
    return handleDatabaseWebhook(payload, botToken, chatId);
  }

  return new Response('Unauthorized', { status: 401 });
});