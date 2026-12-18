import {
  callTelegram,
  escapeHtml,
  fetchUserEmailById,
  formatCairoTimestamp,
} from './helpers.ts';

function formatDeviceTag(labelRaw: unknown, idRaw: unknown): string {
  const label = String(labelRaw ?? '').trim();
  const id = String(idRaw ?? '').trim();
  const shortId =
    id.length > 10 ? `${id.slice(0, 6)}...${id.slice(-4)}` : id;
  if (label && shortId) {
    return `${escapeHtml(label)} (<code>${escapeHtml(shortId)}</code>)`;
  }
  if (label) {
    return escapeHtml(label);
  }
  if (shortId) {
    return `<code>${escapeHtml(shortId)}</code>`;
  }
  return 'جهاز غير معروف';
}

export async function notifyMultiDeviceLoginToTelegram(params: {
  record: Record<string, unknown>;
  botToken: string;
  chatId: string;
}): Promise<void> {
  const { record, botToken, chatId } = params;
  const uid = String(record.user_id ?? '').trim();
  if (!uid) return;

  const name = String(record.display_name ?? 'ذاكر لله').trim() || 'ذاكر لله';
  let email = String(record.email ?? '').trim();
  if (!email) {
    email = await fetchUserEmailById(uid);
  }

  const prevDevice = formatDeviceTag(
    record.previous_device_label,
    record.previous_device_id,
  );
  const nextDevice = formatDeviceTag(
    record.new_device_label,
    record.new_device_id,
  );
  const devicesCount = Math.max(2, Number(record.devices_count ?? 2));
  const detectedAt = formatCairoTimestamp(
    record.detected_at ?? new Date().toISOString(),
  );

  const text = [
    '📱🚨 <b>تنبيه: فتح نفس حساب Gmail على جهاز ثانٍ!</b>',
    '',
    `👤 <b>المستخدم:</b> ${escapeHtml(name)}`,
    email ? `📧 <b>البريد:</b> <code>${escapeHtml(email)}</code>` : '',
    `🆔 <code>${escapeHtml(uid)}</code>`,
    `📲 <b>الهاتف الأول (تم إخراجه):</b> ${prevDevice}`,
    `📱 <b>الهاتف الثاني (النشط الآن):</b> ${nextDevice}`,
    `🔢 <b>عدد الأجهزة المسجلة للحساب:</b> ${devicesCount}`,
    detectedAt ? `🕒 <b>الوقت (بتوقيت مصر):</b> ${escapeHtml(detectedAt)}` : '',
    '',
    '🔒 <b>الإجراء التلقائي:</b> تم تسجيل الخروج من Gmail وإغلاق بستان الذكر على الجهاز الأول، والإبقاء على الجهاز الثاني فقط.',
  ]
    .filter(Boolean)
    .join('\n');

  await callTelegram(botToken, 'sendMessage', {
    chat_id: chatId,
    text,
    parse_mode: 'HTML',
    reply_markup: {
      inline_keyboard: [
        [
          {
            text: '🌴 فتح بطاقة المستخدم في البستان',
            callback_data: `grd_u:${uid}`,
          },
        ],
      ],
    },
  });
}
