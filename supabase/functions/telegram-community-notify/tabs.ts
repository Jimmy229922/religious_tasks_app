import { callTelegram, supabaseRest } from './helpers.ts';

type TabMeta = {
  column: string;
  label: string;
  emoji: string;
};

const CONTROLLABLE_TABS: TabMeta[] = [
  { column: 'show_ibadat', label: 'العبادات', emoji: '📿' },
  { column: 'show_services', label: 'الخدمات', emoji: '🧩' },
  { column: 'show_community', label: 'خواطر الخير', emoji: '🤲' },
  { column: 'show_garden', label: 'بستان الذكر', emoji: '🌴' },
  { column: 'show_videos', label: 'مرئيات دعوية', emoji: '🎬' },
];

const VALID_COLUMNS = new Set(CONTROLLABLE_TABS.map((t) => t.column));

async function fetchNavSettings(): Promise<Record<string, boolean>> {
  const res = await supabaseRest(
    'app_navigation_settings?id=eq.1&select=show_ibadat,show_services,show_community,show_garden,show_videos&limit=1',
  );
  const defaults: Record<string, boolean> = {
    show_ibadat: true,
    show_services: true,
    show_community: true,
    show_garden: true,
    show_videos: true,
  };
  if (!res.ok) return defaults;
  const rows = (await res.json()) as Array<Record<string, unknown>>;
  const row = rows[0];
  if (!row) return defaults;
  for (const tab of CONTROLLABLE_TABS) {
    defaults[tab.column] = row[tab.column] !== false;
  }
  return defaults;
}

export async function buildTabsOverviewPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const settings = await fetchNavSettings();
  const visibleCount = CONTROLLABLE_TABS.filter((t) => settings[t.column]).length + 1;

  const lines: string[] = [
    '📱 <b>التحكم في الشريط السفلي للتطبيق (لكل المستخدمين)</b>',
    `العناصر الظاهرة حالياً: <b>${visibleCount} / 6</b>`,
    '',
    '• 🏠 <b>الرئيسية:</b> ظاهر دائماً ✅ (أساسي)',
  ];

  const keyboard: Array<Array<Record<string, string>>> = [];

  for (const tab of CONTROLLABLE_TABS) {
    const isVisible = settings[tab.column] === true;
    const statusText = isVisible ? 'ظاهر ✅' : 'مخفي 🚫';
    lines.push(`• ${tab.emoji} <b>${tab.label}:</b> ${statusText}`);
    const nextVal = isVisible ? '0' : '1';
    keyboard.push([
      {
        text: `${tab.emoji} ${tab.label}: ${statusText}  (اضغط للتبديل)`,
        callback_data: `nav_toggle:${tab.column}:${nextVal}`,
      },
    ]);
  }

  keyboard.push([
    { text: '✅ إظهار الكل', callback_data: 'nav_all:1' },
    { text: '🔄 تحديث', callback_data: 'nav_refresh:1' },
  ]);

  return {
    text: lines.join('\n'),
    inlineKeyboard: keyboard,
  };
}

export async function handleTabsCallback(params: {
  action: string;
  targetId: string;
  callbackId: string;
  messageId: number | null;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { action, targetId, callbackId, messageId, botToken, allowedChatId } = params;
  let answerText = 'تم التحديث ✅';

  if (action === 'nav_toggle') {
    const colonIdx = targetId.indexOf(':');
    const column = colonIdx > 0 ? targetId.slice(0, colonIdx) : targetId;
    const nextBool = colonIdx > 0 ? targetId.slice(colonIdx + 1) === '1' : false;

    if (!VALID_COLUMNS.has(column)) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'عنصر غير صالح.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 400 });
    }

    const res = await supabaseRest('app_navigation_settings?id=eq.1', {
      method: 'PATCH',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify({
        [column]: nextBool,
        updated_at: new Date().toISOString(),
      }),
    });
    if (!res.ok) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تعذر تحديث إعدادات الشريط السفلي.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    const tabInfo = CONTROLLABLE_TABS.find((t) => t.column === column);
    answerText = `${tabInfo?.label ?? 'التبويب'}: ${nextBool ? 'ظاهر ✅' : 'مخفي 🚫'}`;
  } else if (action === 'nav_all') {
    const res = await supabaseRest('app_navigation_settings?id=eq.1', {
      method: 'PATCH',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify({
        show_ibadat: true,
        show_services: true,
        show_community: true,
        show_garden: true,
        show_videos: true,
        updated_at: new Date().toISOString(),
      }),
    });
    if (!res.ok) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تعذر إظهار التبويبات.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    answerText = 'تم إظهار جميع التبويبات ✅';
  }

  await callTelegram(botToken, 'answerCallbackQuery', {
    callback_query_id: callbackId,
    text: answerText,
  });

  if (messageId != null) {
    const panel = await buildTabsOverviewPayload();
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
