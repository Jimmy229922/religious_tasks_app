import { callTelegram, escapeHtml, supabaseRest } from './helpers.ts';

type VersionConfig = {
  is_active: boolean;
  latest_version: string;
  latest_build_number: number;
  force_update_enabled: boolean;
  min_supported_build_number: number;
  release_notes: string;
  updated_at: string | null;
};

const DEFAULT_CONFIG: VersionConfig = {
  is_active: false,
  latest_version: '9.0.0',
  latest_build_number: 69,
  force_update_enabled: false,
  min_supported_build_number: 0,
  release_notes: '',
  updated_at: null,
};

async function fetchVersionConfig(): Promise<VersionConfig | null> {
  const res = await supabaseRest(
    'app_version_config?id=eq.1&select=is_active,latest_version,latest_build_number,force_update_enabled,min_supported_build_number,release_notes,updated_at&limit=1',
  );
  if (!res.ok) return null;
  const rows = (await res.json()) as Array<Record<string, unknown>>;
  const row = rows[0];
  if (!row) return { ...DEFAULT_CONFIG };
  return {
    is_active: row.is_active === true,
    latest_version: String(row.latest_version ?? '').trim(),
    latest_build_number: Number(row.latest_build_number ?? 0) || 0,
    force_update_enabled: row.force_update_enabled === true,
    min_supported_build_number: Number(row.min_supported_build_number ?? 0) || 0,
    release_notes: String(row.release_notes ?? '').trim(),
    updated_at: row.updated_at ? String(row.updated_at) : null,
  };
}

async function patchVersionConfig(
  patch: Record<string, unknown>,
): Promise<boolean> {
  const res = await supabaseRest('app_version_config?id=eq.1', {
    method: 'PATCH',
    headers: { Prefer: 'return=representation' },
    body: JSON.stringify({
      ...patch,
      updated_at: new Date().toISOString(),
    }),
  });
  return res.ok;
}

function buildRangeSummaryLines(cfg: VersionConfig): string[] {
  const lines: string[] = [];
  if (!cfg.is_active) {
    lines.push('ℹ️ التنبيه السحابي <b>متوقف حالياً</b> — يعتمد التطبيق على Google Play فقط.');
    return lines;
  }

  const latest = cfg.latest_build_number;
  const minBuild = cfg.min_supported_build_number;
  if (cfg.force_update_enabled && minBuild > 0) {
    lines.push(`• أقل من Build <b>${minBuild}</b> (يعني ${minBuild - 1} وتحت) ← <b>تحديث إجباري 🛑</b>`);
    if (latest > minBuild) {
      lines.push(`• من Build <b>${minBuild}</b> إلى Build <b>${latest - 1}</b> ← <b>تحديث اختياري 📢</b>`);
    }
    const safeTop = latest > minBuild ? latest : minBuild;
    lines.push(`• Build <b>${safeTop}</b> فأعلى ← لا يظهر شيء ✅`);
  } else if (latest > 0) {
    lines.push(`• أقل من Build <b>${latest}</b> (يعني ${latest - 1} وتحت) ← <b>تحديث اختياري 📢</b>`);
    lines.push(`• Build <b>${latest}</b> فأعلى ← لا يظهر شيء ✅`);
  } else {
    lines.push('⚠️ يرجى تحديد رقم الإصدار والـ Build أولاً.');
  }
  return lines;
}

export async function buildVersionOverviewPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const cfg = await fetchVersionConfig();
  if (!cfg) {
    return {
      text: '⚠️ تعذر قراءة جدول <code>app_version_config</code> من Supabase.\nتأكد من تشغيل ملف الـ Migration أولاً.',
      inlineKeyboard: [[{ text: '🔄 إعادة المحاولة', callback_data: 'ver_refresh:1' }]],
    };
  }

  const activeBadge = cfg.is_active ? 'مفعّل ✅' : 'متوقف ⛔';
  const forceBadge = cfg.force_update_enabled && cfg.min_supported_build_number > 0
    ? `مفعّل 🛑 (أقل من Build ${cfg.min_supported_build_number})`
    : 'متوقف';
  const notesPreview = cfg.release_notes.length > 0
    ? escapeHtml(cfg.release_notes.slice(0, 260))
    : '<i>(لا توجد ملاحظات)</i>';
  const versionLabel = cfg.latest_version.length > 0
    ? `${escapeHtml(cfg.latest_version)}+${cfg.latest_build_number}`
    : `Build ${cfg.latest_build_number}`;

  const lines: string[] = [
    '🚀 <b>إدارة تحديثات تطبيق رفيق المسلم</b>',
    '',
    `• حالة تنبيه التحديث: <b>${activeBadge}</b>`,
    `• أحدث إصدار على المتجر: <b>${versionLabel}</b>`,
    `• التحديث الإجباري: <b>${forceBadge}</b>`,
    `• ملاحظات الإصدار:\n${notesPreview}`,
    '',
    '<b>من سيظهر له التحديث؟</b>',
    ...buildRangeSummaryLines(cfg),
    '',
    '💡 <i>فعّل التنبيه فقط بعد ما Google Play يوافق على التحديث ويظهر زر «تحديث» فعلياً.</i>',
  ];

  const keyboard: Array<Array<Record<string, string>>> = [
    [
      {
        text: cfg.is_active ? '⛔ إيقاف تنبيه التحديث' : '✅ تفعيل تنبيه التحديث',
        callback_data: `ver_toggle_active:${cfg.is_active ? '0' : '1'}`,
      },
    ],
    [
      { text: '📝 تعيين الإصدار والـ Build', callback_data: 'ver_prompt:ver' },
      { text: '📋 ملاحظات الإصدار', callback_data: 'ver_prompt:notes' },
    ],
    [
      {
        text: cfg.force_update_enabled ? '✅ إيقاف التحديث الإجباري' : '🛑 تفعيل التحديث الإجباري',
        callback_data: `ver_toggle_force:${cfg.force_update_enabled ? '0' : '1'}`,
      },
    ],
    [
      { text: '🎯 حد الإجباري (Build)', callback_data: 'ver_prompt:min' },
      { text: '🔄 تحديث', callback_data: 'ver_refresh:1' },
    ],
  ];

  return { text: lines.join('\n'), inlineKeyboard: keyboard };
}

async function editPanelMessage(
  botToken: string,
  allowedChatId: string,
  messageId: number | null,
): Promise<void> {
  if (messageId == null) return;
  const panel = await buildVersionOverviewPayload();
  await callTelegram(botToken, 'editMessageText', {
    chat_id: allowedChatId,
    message_id: messageId,
    text: panel.text,
    parse_mode: 'HTML',
    reply_markup: { inline_keyboard: panel.inlineKeyboard },
  });
}

export async function handleVersionCallback(params: {
  action: string;
  targetId: string;
  callbackId: string;
  messageId: number | null;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { action, targetId, callbackId, messageId, botToken, allowedChatId } = params;

  if (action === 'ver_toggle_active') {
    const nextActive = targetId === '1';
    const ok = await patchVersionConfig({ is_active: nextActive });
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: ok
        ? (nextActive ? 'تم تفعيل تنبيه التحديث لكل المستخدمين ✅' : 'تم إيقاف التنبيه السحابي ⛔')
        : 'تعذر تحديث الحالة.',
      show_alert: !ok,
    });
    if (ok) await editPanelMessage(botToken, allowedChatId, messageId);
    return new Response(JSON.stringify({ ok }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'ver_toggle_force') {
    const nextForce = targetId === '1';
    const cfg = await fetchVersionConfig();
    if (!cfg) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تعذر قراءة الإعدادات الحالية.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    if (nextForce && cfg.min_supported_build_number <= 0) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'حدّد رقم Build الإجباري أولاً',
      });
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: [
          '🛑 <b>تحديد حد التحديث الإجباري</b> #ver_min',
          'رد على هذه الرسالة برقم الـ Build المطلوب (مثال: <code>69</code>).',
          '• أي مستخدم على رقم أقل منه (مثلاً 68 وتحت) سيُجبر على التحديث.',
          '• أرسل <code>0</code> لإيقاف الإجباري.',
        ].join('\n'),
        parse_mode: 'HTML',
        reply_markup: { force_reply: true },
      });
      return new Response(JSON.stringify({ ok: true }), {
        headers: { 'Content-Type': 'application/json' },
      });
    }

    const patch: Record<string, unknown> = { force_update_enabled: nextForce };
    if (nextForce) patch.is_active = true;
    const ok = await patchVersionConfig(patch);
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: ok
        ? (nextForce
            ? `تم تفعيل التحديث الإجباري لأقل من Build ${cfg.min_supported_build_number} 🛑`
            : 'تم إيقاف التحديث الإجباري ✅')
        : 'تعذر تحديث الحالة.',
      show_alert: !ok,
    });
    if (ok) await editPanelMessage(botToken, allowedChatId, messageId);
    return new Response(JSON.stringify({ ok }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'ver_prompt') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    let promptText = '';
    if (targetId === 'ver') {
      promptText = [
        '📝 <b>تعيين أحدث إصدار على المتجر</b> #ver_set',
        'رد على هذه الرسالة بالإصدار ورقم الـ Build (مثال: <code>9.0.0+69</code> أو <code>9.1.0+70</code>).',
      ].join('\n');
    } else if (targetId === 'notes') {
      promptText = [
        '📋 <b>تعديل ملاحظات الإصدار</b> #ver_notes',
        'رد على هذه الرسالة بالنص الذي سيظهر للمستخدمين داخل شاشة التحديث.',
        '• أرسل <code>مسح</code> لإزالة الملاحظات.',
      ].join('\n');
    } else if (targetId === 'min') {
      promptText = [
        '🎯 <b>تحديد حد التحديث الإجباري (Build)</b> #ver_min',
        'رد على هذه الرسالة برقم الـ Build الأدنى المسموح به (مثال: <code>69</code>).',
        '• كل من هو أقل من الرقم (مثلاً 68 وتحت) يُجبر على التحديث عند تفعيل الإجباري.',
        '• أرسل <code>0</code> لمسح الحد وإيقاف الإجباري.',
      ].join('\n');
    }
    if (promptText) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: promptText,
        parse_mode: 'HTML',
        reply_markup: { force_reply: true },
      });
    }
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  await callTelegram(botToken, 'answerCallbackQuery', {
    callback_query_id: callbackId,
    text: 'تم التحديث ✅',
  });
  await editPanelMessage(botToken, allowedChatId, messageId);
  return new Response(JSON.stringify({ ok: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}

export async function handleVersionReply(params: {
  text: string;
  replyText: string;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { text, replyText, botToken, allowedChatId } = params;
  const trimmed = text.trim();

  if (replyText.includes('#ver_set')) {
    const match = trimmed.match(/^v?(\d+(?:\.\d+){1,2})[\s+]+(\d+)$/i);
    if (!match) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ الصيغة غير صحيحة. أرسلها مثل: <code>9.0.0+69</code>',
        parse_mode: 'HTML',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 400 });
    }
    const version = match[1];
    const buildNum = Number(match[2]);
    if (!Number.isInteger(buildNum) || buildNum <= 0) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ رقم الـ Build يجب أن يكون رقماً صحيحاً أكبر من 0.',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 400 });
    }
    const ok = await patchVersionConfig({
      latest_version: version,
      latest_build_number: buildNum,
    });
    if (!ok) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ تعذر حفظ الإصدار في Supabase.',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    const panel = await buildVersionOverviewPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `✅ تم حفظ الإصدار <b>${escapeHtml(version)}+${buildNum}</b>.\n\n${panel.text}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (replyText.includes('#ver_notes')) {
    const nextNotes = trimmed === 'مسح' || trimmed.toLowerCase() === 'clear' ? '' : trimmed;
    const ok = await patchVersionConfig({ release_notes: nextNotes });
    if (!ok) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ تعذر حفظ ملاحظات الإصدار.',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    const panel = await buildVersionOverviewPayload();
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `${nextNotes ? '✅ تم تحديث ملاحظات الإصدار.' : '✅ تم مسح ملاحظات الإصدار.'}\n\n${panel.text}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (replyText.includes('#ver_min')) {
    const parsed = Number(trimmed);
    if (!Number.isInteger(parsed) || parsed < 0) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ أرسل رقماً صحيحاً فقط (مثال: <code>69</code> أو <code>0</code> لإيقاف الإجباري).',
        parse_mode: 'HTML',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 400 });
    }
    const cfg = await fetchVersionConfig();
    if (parsed > 0 && cfg && cfg.latest_build_number > 0 && parsed > cfg.latest_build_number) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: `⚠️ رقم الحد الإجباري (<b>${parsed}</b>) أكبر من أحدث إصدار مسجّل (<b>${cfg.latest_build_number}</b>). حدّث رقم الإصدار أولاً أو اختر رقماً لا يتجاوز ${cfg.latest_build_number}.`,
        parse_mode: 'HTML',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 400 });
    }
    const patch: Record<string, unknown> = {
      min_supported_build_number: parsed,
    };
    if (parsed === 0) {
      patch.force_update_enabled = false;
    }
    const ok = await patchVersionConfig(patch);
    if (!ok) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ تعذر حفظ حد التحديث الإجباري.',
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    const panel = await buildVersionOverviewPayload();
    const note = parsed === 0
      ? '✅ تم مسح الحد وإيقاف التحديث الإجباري.'
      : `✅ تم تحديد الحد: أقل من Build <b>${parsed}</b> (${parsed - 1} وتحت).`;
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `${note}\n\n${panel.text}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: panel.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  return new Response(JSON.stringify({ ok: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}
