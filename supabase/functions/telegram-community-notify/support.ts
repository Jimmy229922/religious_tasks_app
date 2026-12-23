import {
  callTelegram,
  escapeHtml,
  formatCairoTimestamp,
  supabaseRest,
} from './helpers.ts';

const PAGE_SIZE = 8;

function formatCategoryLabel(category: unknown): string {
  switch (String(category ?? '').trim()) {
    case 'bug':
      return '🐞 مشكلة تقنية';
    case 'question':
      return '💬 استفسار عام';
    default:
      return '💡 اقتراح جديد';
  }
}

function formatStatusLabel(status: unknown): string {
  switch (String(status ?? '').trim()) {
    case 'replied':
      return 'تم الرد ✅';
    case 'closed':
      return 'مغلقة 🔒';
    default:
      return 'بانتظار الرد ⏳';
  }
}

function clipText(value: unknown, maxLen: number): string {
  const s = String(value ?? '').trim();
  if (s.length <= maxLen) return s;
  return `${s.slice(0, Math.max(1, maxLen - 3))}...`;
}

function formatTicketCardText(ticket: Record<string, unknown>, header?: string): string {
  const shortId = String(ticket.short_id ?? '');
  const userName = String(ticket.user_name ?? 'مستخدم');
  const userEmail = String(ticket.user_email ?? '').trim();
  const deviceModel = String(ticket.device_model ?? '').trim();
  const appVersion = String(ticket.app_version ?? '').trim();
  const osVersion = String(ticket.os_version ?? '').trim();
  const subject = String(ticket.subject ?? '');
  const message = String(ticket.message ?? '');
  const status = String(ticket.status ?? 'pending');
  const adminReply = String(ticket.admin_reply ?? '').trim();
  const createdAt = formatCairoTimestamp(ticket.created_at);
  const repliedAt = formatCairoTimestamp(ticket.replied_at);

  const deviceLine = [
    deviceModel || '',
    appVersion ? `v${appVersion}` : '',
    osVersion || '',
  ]
    .filter(Boolean)
    .join(' • ');

  const lines: string[] = [
    header ?? `📩 <b>رسالة دعم (#${escapeHtml(shortId)})</b>`,
    '',
    `📊 <b>الحالة:</b> ${formatStatusLabel(status)}`,
    `🏷️ <b>التصنيف:</b> ${formatCategoryLabel(ticket.category)}`,
    `👤 <b>المستخدم:</b> ${escapeHtml(userName)}${userEmail ? ` (<code>${escapeHtml(userEmail)}</code>)` : ''}`,
    ...(deviceLine ? [`📱 <b>الجهاز:</b> ${escapeHtml(deviceLine)}`] : []),
    ...(createdAt ? [`🕒 <b>بتوقيت مصر:</b> ${escapeHtml(createdAt)}`] : []),
    '',
    `📌 <b>العنوان:</b> ${escapeHtml(subject)}`,
    `📝 <b>الرسالة:</b>\n${escapeHtml(clipText(message, 1500))}`,
  ];

  if (adminReply) {
    lines.push(
      '',
      `💬 <b>ردك${repliedAt ? ` (${escapeHtml(repliedAt)})` : ''}:</b>\n${escapeHtml(clipText(adminReply, 1100))}`,
    );
  }

  return lines.join('\n');
}

function buildTicketKeyboard(ticket: Record<string, unknown>): Array<Array<Record<string, string>>> {
  const shortId = String(ticket.short_id ?? '');
  const userId = String(ticket.user_id ?? '').trim();
  const status = String(ticket.status ?? 'pending');
  const kb: Array<Array<Record<string, string>>> = [];

  if (status === 'pending') {
    kb.push([
      { text: '↩️ الرد على المستخدم', callback_data: `sup_reply:${shortId}` },
      { text: '✅ إغلاق بدون رد', callback_data: `sup_close:${shortId}` },
    ]);
  }
  const navRow: Array<Record<string, string>> = [];
  if (userId) {
    navRow.push({ text: '👤 بطاقة الحساب', callback_data: `vrf_u:${userId}` });
  }
  navRow.push({ text: '📋 قائمة الدعم', callback_data: `sup_list:${status}:0` });
  kb.push(navRow);
  return kb;
}

async function fetchTicketByShortId(shortId: string): Promise<Record<string, unknown> | null> {
  const res = await supabaseRest(
    `support_tickets?short_id=eq.${encodeURIComponent(shortId)}&limit=1`,
  );
  if (!res.ok) return null;
  const rows = (await res.json()) as Array<Record<string, unknown>>;
  return rows[0] ?? null;
}

async function countByStatus(status: string): Promise<number> {
  const res = await supabaseRest(
    `support_tickets?status=eq.${encodeURIComponent(status)}&select=id`,
    { headers: { Prefer: 'count=exact', Range: '0-0' } },
  );
  const contentRange = res.headers.get('content-range') ?? '';
  const match = contentRange.match(/\/(\d+)$/);
  return match ? Number(match[1]) : 0;
}

export async function notifySupportTicketToTelegram(params: {
  ticket: Record<string, unknown>;
  botToken: string;
  chatId: string;
}): Promise<void> {
  const { ticket, botToken, chatId } = params;
  const shortId = String(ticket.short_id ?? '');
  const text = formatTicketCardText(
    ticket,
    `📩 <b>رسالة دعم جديدة (#${escapeHtml(shortId)})</b>`,
  );
  const tgRes = await callTelegram(botToken, 'sendMessage', {
    chat_id: chatId,
    text,
    parse_mode: 'HTML',
    reply_markup: { inline_keyboard: buildTicketKeyboard(ticket) },
  });
  if (tgRes.ok && shortId) {
    try {
      const json = (await tgRes.json()) as { result?: { message_id?: number } };
      const msgId = json.result?.message_id;
      if (typeof msgId === 'number') {
        await supabaseRest(
          `support_tickets?short_id=eq.${encodeURIComponent(shortId)}`,
          {
            method: 'PATCH',
            body: JSON.stringify({ telegram_message_id: msgId }),
          },
        );
      }
    } catch (_) {}
  }
}

export async function buildSupportOverviewPayload(
  statusFilter = 'pending',
  page = 0,
): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const safeStatus =
    statusFilter === 'replied' || statusFilter === 'closed'
      ? statusFilter
      : 'pending';
  const safePage = Math.max(0, page);
  const offset = safePage * PAGE_SIZE;

  const [pendingCount, repliedCount, closedCount, listRes] = await Promise.all([
    countByStatus('pending'),
    countByStatus('replied'),
    countByStatus('closed'),
    supabaseRest(
      `support_tickets?status=eq.${encodeURIComponent(safeStatus)}&order=created_at.desc&limit=${PAGE_SIZE}&offset=${offset}&select=short_id,category,subject,user_name,status,created_at`,
    ),
  ]);

  const rows = listRes.ok
    ? ((await listRes.json()) as Array<Record<string, unknown>>)
    : [];

  const totalForFilter =
    safeStatus === 'pending'
      ? pendingCount
      : safeStatus === 'replied'
        ? repliedCount
        : closedCount;
  const totalPages = Math.max(1, Math.ceil(totalForFilter / PAGE_SIZE));

  const lines: string[] = [
    '💬 <b>إدارة رسائل واقتراحات الدعم</b>',
    `⏳ معلّقة: <b>${pendingCount}</b> | ✅ تم الرد: <b>${repliedCount}</b> | 🔒 مغلقة: <b>${closedCount}</b>`,
    '',
    `<b>القسم الحالي:</b> ${formatStatusLabel(safeStatus)} (صفحة ${safePage + 1}/${totalPages})`,
    '',
  ];

  const kb: Array<Array<Record<string, string>>> = [
    [
      {
        text: `${safeStatus === 'pending' ? '• ' : ''}⏳ معلّقة (${pendingCount})`,
        callback_data: 'sup_list:pending:0',
      },
      {
        text: `${safeStatus === 'replied' ? '• ' : ''}✅ تم الرد (${repliedCount})`,
        callback_data: 'sup_list:replied:0',
      },
      {
        text: `${safeStatus === 'closed' ? '• ' : ''}🔒 مغلقة (${closedCount})`,
        callback_data: 'sup_list:closed:0',
      },
    ],
  ];

  if (rows.length === 0) {
    lines.push('لا توجد رسائل في هذا القسم حالياً.');
  } else {
    rows.forEach((r, idx) => {
      const sid = String(r.short_id ?? '');
      const catIcon =
        r.category === 'bug' ? '🐞' : r.category === 'question' ? '💬' : '💡';
      const subject = clipText(r.subject ?? 'رسالة', 42);
      const userName = clipText(r.user_name ?? 'مستخدم', 20);
      lines.push(
        `${idx + 1}. ${catIcon} <b>${escapeHtml(subject)}</b> — ${escapeHtml(userName)} (<code>#${escapeHtml(sid)}</code>)`,
      );
      kb.push([
        {
          text: `${catIcon} ${idx + 1}. ${clipText(r.subject, 28)} (${userName})`,
          callback_data: `sup_view:${sid}`,
        },
      ]);
    });
  }

  const pageRow: Array<Record<string, string>> = [];
  if (safePage > 0) {
    pageRow.push({
      text: '⬅️ السابق',
      callback_data: `sup_list:${safeStatus}:${safePage - 1}`,
    });
  }
  pageRow.push({
    text: '🔄 تحديث',
    callback_data: `sup_list:${safeStatus}:${safePage}`,
  });
  if ((safePage + 1) * PAGE_SIZE < totalForFilter) {
    pageRow.push({
      text: 'التالي ➡️',
      callback_data: `sup_list:${safeStatus}:${safePage + 1}`,
    });
  }
  kb.push(pageRow);

  return { text: lines.join('\n'), inlineKeyboard: kb };
}

async function createSupportNotification(params: {
  targetUserId: string;
  title: string;
  body: string;
}): Promise<void> {
  const expiresAt = new Date(Date.now() + 15 * 24 * 60 * 60 * 1000).toISOString();
  await supabaseRest('app_notifications', {
    method: 'POST',
    body: JSON.stringify({
      title: clipText(params.title, 120),
      body: clipText(params.body, 1180),
      kind: 'interactive',
      target_user_id: params.targetUserId,
      action_type: 'open_route',
      action_target: 'support',
      action_label: 'عرض الرد',
      response_status: 'none',
      is_active: true,
      expires_at: expiresAt,
    }),
  });
}

export async function handleSupportCallback(params: {
  action: string;
  targetId: string;
  callbackId: string;
  messageId: number | null;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { action, targetId, callbackId, messageId, botToken, allowedChatId } =
    params;

  if (action === 'sup_list') {
    const [statusPart, pagePart] = targetId.split(':');
    const page = Number(pagePart ?? '0');
    const panel = await buildSupportOverviewPayload(
      statusPart || 'pending',
      Number.isFinite(page) ? page : 0,
    );
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم التحديث 🔄',
    });
    if (messageId != null) {
      await callTelegram(botToken, 'editMessageText', {
        chat_id: allowedChatId,
        message_id: messageId,
        text: panel.text,
        parse_mode: 'HTML',
        reply_markup: { inline_keyboard: panel.inlineKeyboard },
      });
    }
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'sup_view') {
    const ticket = await fetchTicketByShortId(targetId);
    if (!ticket) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'لم يتم العثور على رسالة الدعم.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    if (messageId != null) {
      await callTelegram(botToken, 'editMessageText', {
        chat_id: allowedChatId,
        message_id: messageId,
        text: formatTicketCardText(ticket),
        parse_mode: 'HTML',
        reply_markup: { inline_keyboard: buildTicketKeyboard(ticket) },
      });
    }
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'sup_reply') {
    const ticket = await fetchTicketByShortId(targetId);
    if (!ticket) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'لم يتم العثور على رسالة الدعم.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    if (ticket.status !== 'pending') {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تم الرد على هذه الرسالة أو إغلاقها بالفعل.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'اكتب ردك الآن في رسالة الرد ↩️',
    });
    const origMsgId = messageId ?? Number(ticket.telegram_message_id ?? 0);
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        `↩️ <b>الرد على رسالة الدعم (#${escapeHtml(targetId)})</b>`,
        `👤 <b>المستخدم:</b> ${escapeHtml(ticket.user_name ?? 'مستخدم')}`,
        `📌 <b>العنوان:</b> ${escapeHtml(clipText(ticket.subject, 80))}`,
        '',
        'اكتب ردك في الرد على هذه الرسالة (سيصل للمستخدم داخل التطبيق وبإشعار):',
        '',
        `#sup_reply:${targetId}:${origMsgId}`,
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        force_reply: true,
        selective: true,
        input_field_placeholder: 'اكتب ردك للمستخدم هنا...',
      },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'sup_close') {
    const ticket = await fetchTicketByShortId(targetId);
    if (!ticket) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'لم يتم العثور على رسالة الدعم.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    if (ticket.status !== 'pending') {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'الرسالة مغلقة أو تم الرد عليها بالفعل.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const nowIso = new Date().toISOString();
    const res = await supabaseRest(
      `support_tickets?short_id=eq.${encodeURIComponent(targetId)}&status=eq.pending`,
      {
        method: 'PATCH',
        headers: { Prefer: 'return=representation' },
        body: JSON.stringify({
          status: 'closed',
          closed_at: nowIso,
          updated_at: nowIso,
        }),
      },
    );
    if (!res.ok) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تعذر إغلاق الرسالة.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    const updatedRows = (await res.json()) as Array<Record<string, unknown>>;
    const updated = updatedRows[0] ?? { ...ticket, status: 'closed', closed_at: nowIso };
    const targetUid = String(updated.user_id ?? '').trim();
    if (targetUid) {
      await createSupportNotification({
        targetUserId: targetUid,
        title: 'تم تحديث حالة رسالتك في الدعم',
        body: `تم إغلاق رسالتك «${clipText(updated.subject, 80)}». يمكنك الآن إرسال رسالة جديدة متى شئت.`,
      });
    }
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم إغلاق الرسالة ✅',
    });
    if (messageId != null) {
      await callTelegram(botToken, 'editMessageText', {
        chat_id: allowedChatId,
        message_id: messageId,
        text: formatTicketCardText(
          updated,
          `🔒 <b>رسالة دعم مغلقة (#${escapeHtml(targetId)})</b>`,
        ),
        parse_mode: 'HTML',
        reply_markup: { inline_keyboard: buildTicketKeyboard(updated) },
      });
    }
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  return new Response(JSON.stringify({ ok: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}

export async function handleSupportReply(params: {
  text: string;
  replyText: string;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { text, replyText, botToken, allowedChatId } = params;
  const match = replyText.match(/#sup_reply:([0-9a-zA-Z-]+):(\d+)/);
  if (!match) {
    return new Response(JSON.stringify({ ok: true }));
  }
  const shortId = match[1];
  const origMsgId = Number(match[2]);
  const cleanReply = text.trim();

  if (cleanReply.length < 2 || cleanReply.length > 1100) {
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: '⚠️ يرجى كتابة رد بين حرفين و ١١٠٠ حرف.',
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const existing = await fetchTicketByShortId(shortId);
  if (!existing) {
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: '⚠️ تعذر العثور على رسالة الدعم.',
    });
    return new Response(JSON.stringify({ ok: true }));
  }
  if (existing.status !== 'pending') {
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: '⚠️ تم الرد على هذه الرسالة أو إغلاقها بالفعل.',
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const nowIso = new Date().toISOString();
  const patchRes = await supabaseRest(
    `support_tickets?short_id=eq.${encodeURIComponent(shortId)}&status=eq.pending`,
    {
      method: 'PATCH',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify({
        status: 'replied',
        admin_reply: cleanReply,
        replied_at: nowIso,
        updated_at: nowIso,
      }),
    },
  );

  if (!patchRes.ok) {
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: '❌ تعذر حفظ الرد في قاعدة البيانات.',
    });
    return new Response(JSON.stringify({ ok: false }), { status: 500 });
  }

  const updatedRows = (await patchRes.json()) as Array<Record<string, unknown>>;
  const updated = updatedRows[0] ?? {
    ...existing,
    status: 'replied',
    admin_reply: cleanReply,
    replied_at: nowIso,
  };

  const targetUid = String(updated.user_id ?? '').trim();
  if (targetUid) {
    await createSupportNotification({
      targetUserId: targetUid,
      title: 'تم الرد على رسالتك في الدعم 💬',
      body: cleanReply,
    });
  }

  const cardMsgId = origMsgId > 0 ? origMsgId : Number(updated.telegram_message_id ?? 0);
  if (cardMsgId > 0) {
    await callTelegram(botToken, 'editMessageText', {
      chat_id: allowedChatId,
      message_id: cardMsgId,
      text: formatTicketCardText(
        updated,
        `✅ <b>تم الرد على رسالة الدعم (#${escapeHtml(shortId)})</b>`,
      ),
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: buildTicketKeyboard(updated) },
    });
  }

  await callTelegram(botToken, 'sendMessage', {
    chat_id: allowedChatId,
    text: [
      `✅ <b>تم إرسال ردك بنجاح إلى ${escapeHtml(updated.user_name ?? 'المستخدم')}!</b>`,
      `🆔 <code>#${escapeHtml(shortId)}</code>`,
      `💬 «${escapeHtml(clipText(cleanReply, 400))}»`,
      '',
      'تم إرسال إشعار للمستخدم وأصبحت الاستمارة متاحة له لإرسال رسالة جديدة متى شاء.',
    ].join('\n'),
    parse_mode: 'HTML',
  });

  return new Response(JSON.stringify({ ok: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}
