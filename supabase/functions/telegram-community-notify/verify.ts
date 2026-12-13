import { callTelegram, escapeHtml, supabaseRest } from './helpers.ts';

export function computeEffectiveBadgeStatus(
  overrideRaw: unknown,
  expiresRaw: unknown,
): 'blue' | 'gray' | 'none' {
  const override = String(overrideRaw ?? 'auto');
  if (override === 'blue') return 'blue';
  if (override === 'gray') return 'gray';
  if (override === 'none') return 'none';
  if (!expiresRaw) return 'none';
  const expMs = Date.parse(String(expiresRaw));
  if (Number.isNaN(expMs)) return 'none';
  return expMs > Date.now() ? 'blue' : 'gray';
}

export function formatBadgeLabel(status: 'blue' | 'gray' | 'none'): string {
  if (status === 'blue') return '🔵 علامة زرقاء';
  if (status === 'gray') return '⚪ علامة رصاصي';
  return '➖ بدون علامة';
}

export async function buildVerifyOverviewPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const res = await supabaseRest(
    'user_verification_records?order=referrals_count.desc,updated_at.desc&limit=8&select=user_id,email,display_name,referral_code,referrals_count,badge_override,badge_expires_at',
  );
  const items = res.ok
    ? ((await res.json()) as Array<Record<string, unknown>>)
    : [];

  const lines: string[] = [
    '☑️ <b>لوحة إدارة التوثيق والدعوات</b>',
    items.length === 0
      ? 'لا توجد حسابات مسجلة في نظام التوثيق حتى الآن.'
      : 'اضغط على أي مستخدم للتحكم في علامته (أزرق / رصاصي / إلغاء / تلقائي):',
    '',
  ];

  const keyboard: Array<Array<Record<string, string>>> = [];

  items.forEach((item, idx) => {
    const uid = String(item.user_id ?? '');
    const email = String(item.email ?? '').trim();
    const name = String(item.display_name ?? '').trim();
    const code = String(item.referral_code ?? '').trim();
    const refs = Number(item.referrals_count ?? 0);
    const eff = computeEffectiveBadgeStatus(item.badge_override, item.badge_expires_at);
    const icon = eff === 'blue' ? '🔵' : (eff === 'gray' ? '⚪' : '➖');
    const title = name || email || code || uid.slice(0, 8);
    const shortTitle = title.length > 24 ? `${title.slice(0, 24)}...` : title;

    lines.push(
      `${idx + 1}. ${icon} <b>${escapeHtml(shortTitle)}</b> • 🤝 ${refs} • <code>${escapeHtml(code)}</code>`,
    );
    keyboard.push([
      {
        text: `${icon} ${shortTitle} (${refs})`,
        callback_data: `vrf_u:${uid}`,
      },
    ]);
  });

  keyboard.push([
    { text: '🔍 بحث بالإيميل / الاسم / الكود', callback_data: 'vrf_search:prompt' },
  ]);
  keyboard.push([
    { text: '🔄 تحديث القائمة', callback_data: 'vrf_list:1' },
  ]);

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
  const eff = computeEffectiveBadgeStatus(override, expiresRaw);
  const expiresFormatted = expiresRaw
    ? new Date(expiresRaw).toISOString().slice(0, 10)
    : 'غير محدد';

  const overrideLabel =
    override === 'blue'
      ? 'تفعيل يدوي (أزرق دائم)'
      : override === 'gray'
        ? 'تحويل يدوي (رصاصي)'
        : override === 'none'
          ? 'إلغاء يدوي (بدون علامة)'
          : 'تلقائي حسب الدعوات (auto)';

  const text = [
    '☑️ <b>بطاقة التحكم في توثيق المستخدم</b>',
    '',
    `👤 <b>الاسم:</b> ${escapeHtml(name)}`,
    `📧 <b>الإيميل:</b> <code>${escapeHtml(email)}</code>`,
    `🔑 <b>رمز الدعوة:</b> <code>${escapeHtml(code)}</code>`,
    `🤝 <b>الدعوات المسجلة:</b> ${refs}`,
    `🏷️ <b>الوضع الحالي:</b> ${escapeHtml(overrideLabel)}`,
    `✨ <b>العلامة الظاهرة بالتطبيق:</b> ${formatBadgeLabel(eff)}`,
    `📅 <b>تاريخ الانتهاء التلقائي:</b> ${escapeHtml(expiresFormatted)}`,
    `🆔 <code>${escapeHtml(uid)}</code>`,
  ].join('\n');

  const inlineKeyboard: Array<Array<Record<string, string>>> = [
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
      { text: '🔙 رجوع لقائمة التوثيق', callback_data: 'vrf_list:1' },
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
    `user_verification_records?or=(email.ilike.*${encodeURIComponent(query)}*,display_name.ilike.*${encodeURIComponent(query)}*,referral_code.ilike.*${encodeURIComponent(query)}*)&limit=8&select=user_id,email,display_name,referral_code,referrals_count,badge_override,badge_expires_at`,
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
    );
    const icon = eff === 'blue' ? '🔵' : (eff === 'gray' ? '⚪' : '➖');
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

  if (action === 'vrf_list') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم التحديث 🔄',
    });
    const panel = await buildVerifyOverviewPayload();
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
    if (modeCode === 'b30') {
      patchBody.badge_override = 'auto';
      patchBody.badge_expires_at = new Date(
        Date.now() + 30 * 24 * 60 * 60 * 1000,
      ).toISOString();
      toast = 'تم تفعيل العلامة الزرقاء لمدة ٣٠ يوماً 🔵';
    } else if (modeCode === 'blu') {
      patchBody.badge_override = 'blue';
      toast = 'تم تفعيل العلامة الزرقاء الدائمة 💎';
    } else if (modeCode === 'gry') {
      patchBody.badge_override = 'gray';
      toast = 'تم تحويل العلامة إلى رصاصي ⚪';
    } else if (modeCode === 'non') {
      patchBody.badge_override = 'none';
      toast = 'تم إلغاء العلامة تماماً 🚫';
    } else {
      patchBody.badge_override = 'auto';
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
