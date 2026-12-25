import { callTelegram, escapeHtml, supabaseRest } from './helpers.ts';

type SalawatVoiceRow = {
  id: string;
  slug: string;
  title: string;
  description: string;
  audio_url: string;
  storage_path: string | null;
  file_ext: string;
  size_bytes: number;
  is_active: boolean;
  sort_order: number;
};

const BUCKET_NAME = 'salawat-audio';
const MAX_FILE_BYTES = 3 * 1024 * 1024;
const MIN_FILE_BYTES = 4 * 1024;

function formatSize(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes <= 0) return 'غير محدد';
  if (bytes < 1024 * 1024) {
    return `${Math.max(1, Math.round(bytes / 1024))} ك.ب`;
  }
  return `${(bytes / (1024 * 1024)).toFixed(1)} ميجا`;
}

function makeSlug(): string {
  const rand = crypto.randomUUID().replace(/-/g, '').slice(0, 10);
  return `sv_${rand}`;
}

function detectExtFromMimeOrName(mime: string, name: string): { ext: string; mime: string } {
  const lowerName = name.toLowerCase();
  const lowerMime = mime.toLowerCase();
  if (lowerName.endsWith('.m4a') || lowerMime.includes('m4a') || lowerMime.includes('mp4')) {
    return { ext: 'm4a', mime: 'audio/mp4' };
  }
  if (lowerName.endsWith('.ogg') || lowerName.endsWith('.oga') || lowerMime.includes('ogg')) {
    return { ext: 'ogg', mime: 'audio/ogg' };
  }
  if (lowerName.endsWith('.wav') || lowerMime.includes('wav')) {
    return { ext: 'wav', mime: 'audio/wav' };
  }
  if (lowerName.endsWith('.aac') || lowerMime.includes('aac')) {
    return { ext: 'aac', mime: 'audio/aac' };
  }
  return { ext: 'mp3', mime: 'audio/mpeg' };
}

function getStorageBase(): { url: string; key: string } {
  return {
    url: Deno.env.get('SUPABASE_URL') ?? '',
    key: Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  };
}

async function uploadToStorage(
  storagePath: string,
  bytes: Uint8Array,
  contentType: string,
): Promise<string | null> {
  const { url, key } = getStorageBase();
  if (!url || !key) return null;
  const res = await fetch(
    `${url}/storage/v1/object/${BUCKET_NAME}/${storagePath}`,
    {
      method: 'POST',
      headers: {
        apikey: key,
        Authorization: `Bearer ${key}`,
        'Content-Type': contentType,
        'x-upsert': 'true',
      },
      body: bytes,
    },
  );
  if (!res.ok) return null;
  return `${url}/storage/v1/object/public/${BUCKET_NAME}/${storagePath}`;
}

async function deleteFromStorage(storagePath: string | null): Promise<void> {
  if (!storagePath) return;
  const { url, key } = getStorageBase();
  if (!url || !key) return;
  try {
    await fetch(`${url}/storage/v1/object/${BUCKET_NAME}/${storagePath}`, {
      method: 'DELETE',
      headers: {
        apikey: key,
        Authorization: `Bearer ${key}`,
      },
    });
  } catch (_) {}
}

async function fetchTelegramFileBytes(
  botToken: string,
  fileId: string,
): Promise<{ bytes: Uint8Array; filePath: string } | null> {
  const infoRes = await callTelegram(botToken, 'getFile', { file_id: fileId });
  if (!infoRes.ok) return null;
  const infoJson = (await infoRes.json()) as {
    ok?: boolean;
    result?: { file_path?: string };
  };
  const filePath = infoJson.result?.file_path ?? '';
  if (!filePath) return null;
  const dlRes = await fetch(
    `https://api.telegram.org/file/bot${botToken}/${filePath}`,
  );
  if (!dlRes.ok) return null;
  const bytes = new Uint8Array(await dlRes.arrayBuffer());
  return { bytes, filePath };
}

async function fetchAllVoices(): Promise<SalawatVoiceRow[] | null> {
  const res = await supabaseRest(
    'salawat_voices?order=sort_order.asc,created_at.asc&select=id,slug,title,description,audio_url,storage_path,file_ext,size_bytes,is_active,sort_order',
  );
  if (!res.ok) return null;
  return (await res.json()) as SalawatVoiceRow[];
}

async function fetchVoiceById(id: string): Promise<SalawatVoiceRow | null> {
  const res = await supabaseRest(
    `salawat_voices?id=eq.${encodeURIComponent(id)}&select=id,slug,title,description,audio_url,storage_path,file_ext,size_bytes,is_active,sort_order&limit=1`,
  );
  if (!res.ok) return null;
  const rows = (await res.json()) as SalawatVoiceRow[];
  return rows[0] ?? null;
}

export async function buildSalawatOverviewPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const rows = await fetchAllVoices();
  if (!rows) {
    return {
      text: '⚠️ تعذر قراءة جدول <code>salawat_voices</code> من Supabase.\nتأكد من تشغيل ملف الـ Migration أولاً.',
      inlineKeyboard: [[{ text: '🔄 إعادة المحاولة', callback_data: 'slw_refresh:1' }]],
    };
  }

  const activeCount = rows.filter((r) => r.is_active).length;
  const lines: string[] = [
    '🕌 <b>إدارة أصوات الصلاة على النبي ﷺ</b>',
    `الأصوات السحابية: <b>${rows.length}</b> (الظاهر للمستخدمين: <b>${activeCount}</b>)`,
    '• الصوت المدمج الافتراضي يعمل دائماً بدون تحميل أو حذف.',
    '',
  ];

  const keyboard: Array<Array<Record<string, string>>> = [
    [{ text: '➕ إضافة صوت جديد (ملف أو رابط)', callback_data: 'slw_add:1' }],
  ];

  if (rows.length === 0) {
    lines.push('<i>لا توجد أصوات إضافية مضافة بعد. اضغط «إضافة صوت جديد» وابعت مقطع MP3 قصير (5–15 ثانية).</i>');
  } else {
    for (const v of rows) {
      const icon = v.is_active ? '✅' : '🚫';
      lines.push(`${icon} <b>${escapeHtml(v.title)}</b> — ${formatSize(v.size_bytes)}`);
      keyboard.push([
        {
          text: `${icon} ${v.title.slice(0, 28)} (${formatSize(v.size_bytes)})`,
          callback_data: `slw_view:${v.id}`,
        },
      ]);
    }
  }

  keyboard.push([{ text: '🔄 تحديث القائمة', callback_data: 'slw_refresh:1' }]);
  return { text: lines.join('\n'), inlineKeyboard: keyboard };
}

async function buildVoiceDetailPayload(id: string): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const v = await fetchVoiceById(id);
  if (!v) return buildSalawatOverviewPayload();

  const statusText = v.is_active ? 'ظاهر للمستخدمين ✅' : 'مخفي 🚫';
  const text = [
    `🎧 <b>${escapeHtml(v.title)}</b>`,
    `• الحالة: <b>${statusText}</b>`,
    `• الصيغة: <code>${escapeHtml(v.file_ext)}</code>  |  الحجم: <b>${formatSize(v.size_bytes)}</b>`,
    `• الوصف: ${v.description ? escapeHtml(v.description) : '<i>(بدون وصف)</i>'}`,
    `• المعرّف: <code>${escapeHtml(v.slug)}</code>`,
  ].join('\n');

  return {
    text,
    inlineKeyboard: [
      [
        {
          text: v.is_active ? '🚫 إخفاء عن المستخدمين' : '✅ إظهار للمستخدمين',
          callback_data: `slw_toggle:${v.id}:${v.is_active ? '0' : '1'}`,
        },
      ],
      [
        { text: '✏️ تعديل الاسم', callback_data: `slw_et:${v.id}` },
        { text: '📝 تعديل الوصف', callback_data: `slw_ed:${v.id}` },
      ],
      [
        { text: '🔁 استبدال الملف الصوتي', callback_data: `slw_er:${v.id}` },
      ],
      [
        { text: '🗑️ حذف الصوت نهائياً', callback_data: `slw_da:${v.id}` },
      ],
      [{ text: '↩️ رجوع للقائمة', callback_data: 'slw_refresh:1' }],
    ],
  };
}

async function editMessage(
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

export async function handleSalawatCallback(params: {
  action: string;
  targetId: string;
  callbackId: string;
  messageId: number | null;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { action, targetId, callbackId, messageId, botToken, allowedChatId } = params;

  if (action === 'slw_add') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '➕ <b>إضافة صوت جديد للصلاة على النبي ﷺ</b> #slw_add',
        'رد على هذه الرسالة بأحد الخيارين:',
        '1) <b>ارفق ملف صوت (MP3 / M4A / OGG / WAV)</b> حتى 3 ميجا واكتب <b>اسم الشيخ</b> في الـ Caption.',
        '2) أو أرسل <b>رابط MP3 مباشر</b> ثم سطر جديد فيه اسم الشيخ (مثال:)',
        '<code>https://example.com/clip.mp3</code>',
        '<code>الشيخ مشاري العفاسي</code>',
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: { force_reply: true },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'slw_view') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    const detail = await buildVoiceDetailPayload(targetId);
    await editMessage(botToken, allowedChatId, messageId, detail);
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'slw_toggle') {
    const idx = targetId.lastIndexOf(':');
    const id = idx > 0 ? targetId.slice(0, idx) : targetId;
    const nextActive = idx > 0 ? targetId.slice(idx + 1) === '1' : false;
    const res = await supabaseRest(
      `salawat_voices?id=eq.${encodeURIComponent(id)}`,
      {
        method: 'PATCH',
        headers: { Prefer: 'return=representation' },
        body: JSON.stringify({
          is_active: nextActive,
          updated_at: new Date().toISOString(),
        }),
      },
    );
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: res.ok ? (nextActive ? 'تم الإظهار ✅' : 'تم الإخفاء 🚫') : 'تعذر التحديث.',
      show_alert: !res.ok,
    });
    if (res.ok) {
      await editMessage(botToken, allowedChatId, messageId, await buildVoiceDetailPayload(id));
    }
    return new Response(JSON.stringify({ ok: res.ok }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'slw_et' || action === 'slw_ed' || action === 'slw_er') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    const promptText = action === 'slw_et'
      ? `✏️ <b>تعديل اسم الصوت</b> #slw_title:${targetId}\nرد على هذه الرسالة بالاسم الجديد (مثال: <code>الشيخ ياسر الدوسري</code>).`
      : action === 'slw_ed'
        ? `📝 <b>تعديل وصف الصوت</b> #slw_desc:${targetId}\nرد على هذه الرسالة بالوصف الجديد (أو أرسل <code>مسح</code>).`
        : `🔁 <b>استبدال الملف الصوتي</b> #slw_rep:${targetId}\nرد على هذه الرسالة بملف الصوت الجديد (MP3 / M4A / OGG / WAV حتى 3 ميجا).`;
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: promptText,
      parse_mode: 'HTML',
      reply_markup: { force_reply: true },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'slw_da') {
    const v = await fetchVoiceById(targetId);
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    if (!v) {
      await editMessage(botToken, allowedChatId, messageId, await buildSalawatOverviewPayload());
      return new Response(JSON.stringify({ ok: false }), { status: 404 });
    }
    await editMessage(botToken, allowedChatId, messageId, {
      text: `⚠️ <b>تأكيد حذف الصوت نهائياً</b>\nهل تريد حذف <b>${escapeHtml(v.title)}</b> من التطبيق ومن مساحة التخزين؟`,
      inlineKeyboard: [
        [
          { text: '🗑️ نعم، احذف نهائياً', callback_data: `slw_dy:${v.id}` },
          { text: '↩️ إلغاء', callback_data: `slw_view:${v.id}` },
        ],
      ],
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'slw_dy') {
    const v = await fetchVoiceById(targetId);
    if (!v) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'الصوت غير موجود.',
      });
      await editMessage(botToken, allowedChatId, messageId, await buildSalawatOverviewPayload());
      return new Response(JSON.stringify({ ok: false }), { status: 404 });
    }
    const delRes = await supabaseRest(
      `salawat_voices?id=eq.${encodeURIComponent(v.id)}`,
      { method: 'DELETE' },
    );
    if (delRes.ok) {
      await deleteFromStorage(v.storage_path);
    }
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: delRes.ok ? 'تم حذف الصوت نهائياً ✅' : 'تعذر حذف الصوت.',
      show_alert: !delRes.ok,
    });
    await editMessage(botToken, allowedChatId, messageId, await buildSalawatOverviewPayload());
    return new Response(JSON.stringify({ ok: delRes.ok }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  await callTelegram(botToken, 'answerCallbackQuery', {
    callback_query_id: callbackId,
    text: 'تم التحديث ✅',
  });
  await editMessage(botToken, allowedChatId, messageId, await buildSalawatOverviewPayload());
  return new Response(JSON.stringify({ ok: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}

function extractTelegramMedia(message: Record<string, unknown>): {
  fileId: string;
  fileName: string;
  mimeType: string;
  fallbackTitle: string;
} | null {
  const audio = message.audio as Record<string, unknown> | undefined;
  if (audio?.file_id) {
    const performer = String(audio.performer ?? '').trim();
    const title = String(audio.title ?? '').trim();
    return {
      fileId: String(audio.file_id),
      fileName: String(audio.file_name ?? 'salawat.mp3'),
      mimeType: String(audio.mime_type ?? 'audio/mpeg'),
      fallbackTitle: performer && title ? `${performer} — ${title}` : (title || performer || 'صوت جديد'),
    };
  }
  const voice = message.voice as Record<string, unknown> | undefined;
  if (voice?.file_id) {
    return {
      fileId: String(voice.file_id),
      fileName: 'salawat.ogg',
      mimeType: String(voice.mime_type ?? 'audio/ogg'),
      fallbackTitle: 'صوت صلاة على النبي',
    };
  }
  const doc = message.document as Record<string, unknown> | undefined;
  if (doc?.file_id) {
    const mime = String(doc.mime_type ?? '').toLowerCase();
    const name = String(doc.file_name ?? '');
    if (mime.startsWith('audio/') || /\.(mp3|m4a|ogg|wav|aac)$/i.test(name)) {
      return {
        fileId: String(doc.file_id),
        fileName: name || 'salawat.mp3',
        mimeType: mime || 'audio/mpeg',
        fallbackTitle: name.replace(/\.[^.]+$/, '').trim() || 'صوت صلاة على النبي',
      };
    }
  }
  return null;
}

export async function handleSalawatReply(params: {
  text: string;
  replyText: string;
  message: Record<string, unknown>;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { text, replyText, message, botToken, allowedChatId } = params;
  const trimmed = text.trim();

  if (replyText.includes('#slw_add')) {
    const media = extractTelegramMedia(message);
    if (media) {
      const fetched = await fetchTelegramFileBytes(botToken, media.fileId);
      if (!fetched) {
        await callTelegram(botToken, 'sendMessage', {
          chat_id: allowedChatId,
          text: '⚠️ تعذر تحميل الملف الصوتي من تليجرام.',
        });
        return new Response(JSON.stringify({ ok: false }), { status: 500 });
      }
      if (fetched.bytes.length < MIN_FILE_BYTES || fetched.bytes.length > MAX_FILE_BYTES) {
        await callTelegram(botToken, 'sendMessage', {
          chat_id: allowedChatId,
          text: `⚠️ حجم الملف (${formatSize(fetched.bytes.length)}) خارج الحد المسموح (من 4 ك.ب حتى 3 ميجا).`,
        });
        return new Response(JSON.stringify({ ok: false }), { status: 400 });
      }
      const { ext, mime } = detectExtFromMimeOrName(media.mimeType, media.fileName || fetched.filePath);
      const slug = makeSlug();
      const storagePath = `${slug}.${ext}`;
      const publicUrl = await uploadToStorage(storagePath, fetched.bytes, mime);
      if (!publicUrl) {
        await callTelegram(botToken, 'sendMessage', {
          chat_id: allowedChatId,
          text: '⚠️ تعذر رفع الملف إلى Supabase Storage. تأكد من تشغيل ملف Migration أولاً.',
        });
        return new Response(JSON.stringify({ ok: false }), { status: 500 });
      }
      const title = (trimmed.length >= 2 ? trimmed : media.fallbackTitle).slice(0, 80);
      const insRes = await supabaseRest('salawat_voices', {
        method: 'POST',
        headers: { Prefer: 'return=representation' },
        body: JSON.stringify({
          slug,
          title,
          description: '',
          audio_url: publicUrl,
          storage_path: storagePath,
          file_ext: ext,
          size_bytes: fetched.bytes.length,
          is_active: true,
        }),
      });
      if (!insRes.ok) {
        await deleteFromStorage(storagePath);
        await callTelegram(botToken, 'sendMessage', {
          chat_id: allowedChatId,
          text: '⚠️ تم رفع الملف لكن تعذر حفظه في قاعدة البيانات.',
        });
        return new Response(JSON.stringify({ ok: false }), { status: 500 });
      }
      const panel = await buildSalawatOverviewPayload();
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: `✅ تم رفع وإضافة الصوت <b>${escapeHtml(title)}</b> (${formatSize(fetched.bytes.length)}) بنجاح!\nسيظهر للمستخدمين فوراً.\n\n${panel.text}`,
        parse_mode: 'HTML',
        reply_markup: { inline_keyboard: panel.inlineKeyboard },
      });
      return new Response(JSON.stringify({ ok: true }), {
        headers: { 'Content-Type': 'application/json' },
      });
    }

    const lines = trimmed.split(/\r?\n/).map((l) => l.trim()).filter((l) => l.length > 0);
    const urlLine = lines[0] ?? '';
    const nameLine = lines.slice(1).join(' ').trim();
    if (!/^https:\/\/\S+/i.test(urlLine)) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ ارفق ملف صوت (MP3/M4A/OGG/WAV) أو أرسل رابط https:// مباشر متبوعاً بالاسم في سطر جديد.',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 400 });
    }
    const slug = makeSlug();
    const { ext } = detectExtFromMimeOrName('', urlLine);
    const title = (nameLine.length >= 2 ? nameLine : 'صوت صلاة على النبي').slice(0, 80);
    const insRes = await supabaseRest('salawat_voices', {
      method: 'POST',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify({
        slug,
        title,
        description: '',
        audio_url: urlLine,
        storage_path: null,
        file_ext: ext,
        size_bytes: 0,
        is_active: true,
      }),
    });
    if (!insRes.ok) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ تعذر حفظ الرابط في قاعدة البيانات.',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    const panel = await buildSalawatOverviewPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `✅ تمت إضافة الصوت <b>${escapeHtml(title)}</b>!\n\n${panel.text}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const titleMatch = replyText.match(/#slw_title:([a-f0-9-]+)/i);
  if (titleMatch) {
    const id = titleMatch[1];
    if (trimmed.length < 2) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ اكتب اسماً واضحاً لا يقل عن حرفين.',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 400 });
    }
    const res = await supabaseRest(
      `salawat_voices?id=eq.${encodeURIComponent(id)}`,
      {
        method: 'PATCH',
        body: JSON.stringify({
          title: trimmed.slice(0, 80),
          updated_at: new Date().toISOString(),
        }),
      },
    );
    const detail = await buildVoiceDetailPayload(id);
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `${res.ok ? '✅ تم تعديل الاسم.' : '⚠️ تعذر التعديل.'}\n\n${detail.text}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: detail.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: res.ok }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const descMatch = replyText.match(/#slw_desc:([a-f0-9-]+)/i);
  if (descMatch) {
    const id = descMatch[1];
    const nextDesc = trimmed === 'مسح' || trimmed.toLowerCase() === 'clear' ? '' : trimmed.slice(0, 180);
    const res = await supabaseRest(
      `salawat_voices?id=eq.${encodeURIComponent(id)}`,
      {
        method: 'PATCH',
        body: JSON.stringify({
          description: nextDesc,
          updated_at: new Date().toISOString(),
        }),
      },
    );
    const detail = await buildVoiceDetailPayload(id);
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `${res.ok ? '✅ تم تحديث الوصف.' : '⚠️ تعذر التحديث.'}\n\n${detail.text}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: detail.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: res.ok }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const repMatch = replyText.match(/#slw_rep:([a-f0-9-]+)/i);
  if (repMatch) {
    const id = repMatch[1];
    const existing = await fetchVoiceById(id);
    const media = extractTelegramMedia(message);
    if (!existing || !media) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ ارفق ملف صوت صالح (MP3/M4A/OGG/WAV).',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 400 });
    }
    const fetched = await fetchTelegramFileBytes(botToken, media.fileId);
    if (!fetched || fetched.bytes.length < MIN_FILE_BYTES || fetched.bytes.length > MAX_FILE_BYTES) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ تعذر تحميل الملف أو حجمه خارج الحد (4 ك.ب – 3 ميجا).',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 400 });
    }
    const { ext, mime } = detectExtFromMimeOrName(media.mimeType, media.fileName || fetched.filePath);
    const newPath = `${existing.slug}_${Date.now().toString(36)}.${ext}`;
    const publicUrl = await uploadToStorage(newPath, fetched.bytes, mime);
    if (!publicUrl) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ تعذر رفع الملف الجديد.',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    const res = await supabaseRest(
      `salawat_voices?id=eq.${encodeURIComponent(id)}`,
      {
        method: 'PATCH',
        body: JSON.stringify({
          audio_url: publicUrl,
          storage_path: newPath,
          file_ext: ext,
          size_bytes: fetched.bytes.length,
          updated_at: new Date().toISOString(),
        }),
      },
    );
    if (res.ok && existing.storage_path && existing.storage_path !== newPath) {
      await deleteFromStorage(existing.storage_path);
    }
    const detail = await buildVoiceDetailPayload(id);
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `${res.ok ? '✅ تم استبدال الملف الصوتي بنجاح.' : '⚠️ تعذر التحديث.'}\n\n${detail.text}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: detail.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: res.ok }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  return new Response(JSON.stringify({ ok: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}
