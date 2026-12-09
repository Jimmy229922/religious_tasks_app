const TELEGRAM_API = 'https://api.telegram.org/bot';

function escapeHtml(value: unknown): string {
  return String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
}

function timingSafeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

async function callTelegram(
  botToken: string,
  method: string,
  payload: Record<string, unknown>,
): Promise<Response> {
  return fetch(`${TELEGRAM_API}${botToken}/${method}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload),
  });
}

async function supabaseRest(
  path: string,
  init: RequestInit = {},
): Promise<Response> {
  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const headers = new Headers(init.headers);
  headers.set('apikey', serviceKey);
  headers.set('Authorization', `Bearer ${serviceKey}`);
  if (!headers.has('Content-Type')) {
    headers.set('Content-Type', 'application/json');
  }
  return fetch(`${supabaseUrl}/rest/v1/${path}`, {
    ...init,
    headers,
  });
}

async function handleDatabaseWebhook(
  body: Record<string, unknown>,
  botToken: string,
  chatId: string,
): Promise<Response> {
  const eventType = String(body.type ?? '').toUpperCase();
  const table = String(body.table ?? '');
  const record = (body.record ?? {}) as Record<string, unknown>;
  const oldRecord = (body.old_record ?? {}) as Record<string, unknown>;

  if (table === 'community_posts') {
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
      return new Response(JSON.stringify({ ok: true, skipped: true }), {
        headers: { 'Content-Type': 'application/json' },
      });
    }

    const postId = String(record.id ?? '');
    const authorName = escapeHtml(record.author_name || 'مستخدم');
    const content = escapeHtml(record.content || '');
    const categoryRaw = String(record.category || 'thought');
    const categoryLabel =
      categoryRaw === 'dua'
        ? '🤲 دعاء بظهر الغيب'
        : categoryRaw === 'ayah'
          ? '📖 تدبّر آية'
          : '🕊️ خاطرة طيبة';
    const messageText = [
      '🕊️ <b>خاطرة جديدة بانتظار المراجعة</b>',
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

  return new Response(JSON.stringify({ ok: true, ignored: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}

async function handleTelegramCallback(
  update: Record<string, unknown>,
  botToken: string,
  allowedChatId: string,
): Promise<Response> {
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
  const postId = rawData.slice(sepIndex + 1);
  const messageId = message.message_id;
  const originalText = String(message.text ?? '');

  let answerText = 'تم التنفيذ';
  let statusBanner = '';

  if (action === 'approve') {
    const res = await supabaseRest(
      `community_posts?id=eq.${encodeURIComponent(postId)}&deleted_at=is.null`,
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
    answerText = 'تمت الموافقة ونشر الخاطرة ✅';
    statusBanner = '✅ <b>القرار: تمت الموافقة والنشر</b>';
  } else if (action === 'reject') {
    const res = await supabaseRest(
      `community_posts?id=eq.${encodeURIComponent(postId)}&deleted_at=is.null`,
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
      `community_posts?id=eq.${encodeURIComponent(postId)}&deleted_at=is.null`,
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
  }

  await callTelegram(botToken, 'answerCallbackQuery', {
    callback_query_id: callbackId,
    text: answerText,
  });

  if (messageId != null && statusBanner.length > 0) {
    await callTelegram(botToken, 'editMessageText', {
      chat_id: allowedChatId,
      message_id: messageId,
      text: `${escapeHtml(originalText)}\n\n${statusBanner}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: [] },
    });
  }

  return new Response(JSON.stringify({ ok: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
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
