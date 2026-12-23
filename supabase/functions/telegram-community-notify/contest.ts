import {
  callTelegram,
  escapeHtml,
  formatCairoTimestamp,
  supabaseRest,
} from './helpers.ts';

const METRIC_LABELS: Record<string, string> = {
  total_score: '⭐ إجمالي نقاط الغرس',
  palaces: '🏰 قصور الإخلاص',
  salawat: '🌹 ورود الصلاة على النبي ﷺ',
  palms: '🌴 النخل',
  trees: '🌳 الشجر',
  treasures: '💎 الكنوز',
  rivers: '💧 الأنهار (الصباح والمساء)',
};

const METRIC_SHORT: Record<string, string> = {
  total_score: '⭐ نقاط شاملة',
  palaces: '🏰 قصور',
  salawat: '🌹 صلاة ﷺ',
  palms: '🌴 نخل',
  trees: '🌳 شجر',
  treasures: '💎 كنوز',
  rivers: '💧 أنهار',
};

const STATUS_LABELS: Record<string, string> = {
  draft: 'مسودة 📝',
  registration: 'باب التسجيل مفتوح 📣',
  active: 'جارية الآن 🔥',
  ended: 'انتهت — بانتظار المراجعة ⏳',
  rewarded: 'مكتملة وموزّعة الجوائز 🏆',
  cancelled: 'ملغاة ❌',
};

interface ContestTemplate {
  id: string;
  label: string;
  title: string;
  description: string;
  metric: string;
  minScore: number;
  regHours: number;
  durDays: number;
  r1: string;
  r2: string;
  r3: string;
  d1: number;
  d2: number;
  d3: number;
}

const CONTEST_TEMPLATES: ContestTemplate[] = [
  {
    id: 'grand',
    label: '🏆 بستان الذكر الكبرى (7 أيام)',
    title: 'مسابقة بستان الذكر الكبرى',
    description: 'سجّل خلال ٢٤ ساعة وتنافس على صافي نقاط الغرس لمدة ٧ أيام للفوز بالعلامة الزرقاء ولقب أسطوري فريد!',
    metric: 'total_score', minScore: 20, regHours: 24, durDays: 7,
    r1: 'سلطان بستان الذكر', r2: 'وصيف الفردوس الماسي', r3: 'حارس رياض الذكر',
    d1: 30, d2: 15, d3: 7,
  },
  {
    id: 'friday',
    label: '🕌 سباق الجمعة المباركة (يوم)',
    title: 'سباق الجمعة المباركة في البستان',
    description: 'مسابقة يومية سريعة خلال يوم الجمعة المبارك — تنافس على أكبر صافي غرس قبل مغيب الشمس!',
    metric: 'total_score', minScore: 10, regHours: 6, durDays: 1,
    r1: 'فارس يوم الجمعة', r2: 'نور الجمعة الماسي', r3: 'سفير الجمعة البرونزي',
    d1: 14, d2: 7, d3: 3,
  },
  {
    id: 'palaces',
    label: '🏰 أسبوع قصور الإخلاص (7 أيام)',
    title: 'أسبوع قصور سورة الإخلاص',
    description: 'ارفع قصرك في الجنة بقراءة سورة الإخلاص وتنافس على أكبر عدد قصور جديدة خلال ٧ أيام!',
    metric: 'palaces', minScore: 3, regHours: 24, durDays: 7,
    r1: 'سلطان القصور العُلا', r2: 'فارس الإخلاص الماسي', r3: 'حارس القصر البرونزي',
    d1: 30, d2: 15, d3: 7,
  },
  {
    id: 'salawat',
    label: '🌹 ورود الصلاة على النبي ﷺ (7 أيام)',
    title: 'مسابقة ورود الصلاة على النبي ﷺ',
    description: 'عطّر لسانك بالصلاة على الحبيب ﷺ واغرس أكبر عدد من الورود في بستانك خلال ٧ أيام!',
    metric: 'salawat', minScore: 15, regHours: 24, durDays: 7,
    r1: 'سلطان الصلاة على النبي', r2: 'صاحب الورد الماسي', r3: 'سفير الصلاة البرونزي',
    d1: 30, d2: 15, d3: 7,
  },
  {
    id: 'palms',
    label: '🌴 غرس النخل المبارك (5 أيام)',
    title: 'تحدي غرس النخل في الجنة',
    description: 'قال ﷺ: من قال سبحان الله العظيم وبحمده غرست له نخلة في الجنة — تنافس على أكثر نخل جديد!',
    metric: 'palms', minScore: 15, regHours: 24, durDays: 5,
    r1: 'غارس النخل الأول', r2: 'راعي الواحة الماسي', r3: 'حارس النخيل البرونزي',
    d1: 21, d2: 10, d3: 5,
  },
  {
    id: 'trees',
    label: '🌳 رياض الأشجار والظلال (5 أيام)',
    title: 'مسابقة رياض الأشجار والظلال',
    description: 'ازرع بستانك بالتسبيح والتحميد والتهليل والتكبير وتنافس على أكثر أشجار جديدة خلال ٥ أيام!',
    metric: 'trees', minScore: 15, regHours: 24, durDays: 5,
    r1: 'أمير رياض الظلال', r2: 'وصيف البستان الأخضر', r3: 'حارس الأشجار البرونزي',
    d1: 21, d2: 10, d3: 5,
  },
  {
    id: 'treasures',
    label: '💎 كنوز الباقيات الصالحات (7 أيام)',
    title: 'سباق كنوز الجنة',
    description: 'لا حول ولا قوة إلا بالله كنز من كنوز الجنة — اجمع أكبر عدد من الكنوز الجديدة خلال ٧ أيام!',
    metric: 'treasures', minScore: 10, regHours: 24, durDays: 7,
    r1: 'صاحب الكنز الأعظم', r2: 'فارس الكنوز الماسي', r3: 'أمين الكنوز البرونزي',
    d1: 30, d2: 15, d3: 7,
  },
  {
    id: 'rivers',
    label: '💧 أنهار الصباح والمساء (7 أيام)',
    title: 'تحدي أنهار الصباح والمساء',
    description: 'حافظ على أذكار الصباح والمساء يومياً وأجرِ أكبر عدد من الأنهار الجديدة في بستانك!',
    metric: 'rivers', minScore: 2, regHours: 24, durDays: 7,
    r1: 'سيد أنهار الذكر', r2: 'حافظ الأوراد الماسي', r3: 'رفيق الأذكار البرونزي',
    d1: 30, d2: 15, d3: 7,
  },
  {
    id: 'ashr',
    label: '🌙 ماراثون العشر المباركة (10 أيام)',
    title: 'ماراثون العشر المباركة في البستان',
    description: 'عشر ليالٍ مباركة للسباق في الخيرات والذكر — اغتنمها بالمسابقة الكبرى!',
    metric: 'total_score', minScore: 50, regHours: 12, durDays: 10,
    r1: 'نجم العشر الأسطوري', r2: 'قمر العشر الماسي', r3: 'سراج العشر البرونزي',
    d1: 45, d2: 21, d3: 10,
  },
  {
    id: 'weekend',
    label: '⚡ تحدي نهاية الأسبوع (48 ساعة)',
    title: 'تحدي نهاية الأسبوع السريع',
    description: 'سباق ٤٨ ساعة مشعلل في بستان الذكر — سارع بالتسجيل وتنافس على القمة!',
    metric: 'total_score', minScore: 15, regHours: 6, durDays: 2,
    r1: 'بطل نهاية الأسبوع', r2: 'فارس العطلة الماسي', r3: 'صاحب الهمة البرونزي',
    d1: 15, d2: 7, d3: 3,
  },
  {
    id: 'salawat3',
    label: '🌸 مئوية الورد السريعة (3 أيام)',
    title: 'تحدي مئوية الصلاة على النبي ﷺ',
    description: 'ثلاثة أيام عامرة بالصلاة والسلام على رسول الله ﷺ — كل وردة تُغرس في بستانك!',
    metric: 'salawat', minScore: 30, regHours: 12, durDays: 3,
    r1: 'لؤلؤة الصلاة على النبي', r2: 'تاج الورد الماسي', r3: 'عطر الصلاة البرونزي',
    d1: 21, d2: 10, d3: 5,
  },
  {
    id: 'month',
    label: '👑 التحدي الشهري الذهبي (30 يوم)',
    title: 'التحدي الشهري الذهبي للبساتين',
    description: 'سباق الشهر الكامل لأصحاب الهمم العالية — جائزة استثنائية وتوثيق طويل ولقب تاريخي!',
    metric: 'total_score', minScore: 100, regHours: 48, durDays: 30,
    r1: 'أسطورة الشهر الذهبي', r2: 'عميد البستان الماسي', r3: 'فارس الثبات البرونزي',
    d1: 60, d2: 30, d3: 14,
  },
];

function formatRankMedal(rank: number): string {
  if (rank === 1) return '🥇';
  if (rank === 2) return '🥈';
  if (rank === 3) return '🥉';
  return `${rank}.`;
}

function shortHex(uuid: string): string {
  return uuid.replace(/-/g, '').slice(0, 12);
}

async function resolveContestByShort(shortId: string): Promise<string | null> {
  if (shortId.length >= 32) return shortId;
  const res = await supabaseRest('garden_contests?select=id&limit=100');
  if (!res.ok) return null;
  const rows = (await res.json()) as Array<Record<string, unknown>>;
  const match = rows.find((r) => shortHex(String(r.id ?? '')) === shortId);
  return match ? String(match.id) : null;
}

async function resolveContestAndUser(
  cShort: string,
  uShort: string,
): Promise<{ contestId: string; userId: string } | null> {
  const fullContestId = await resolveContestByShort(cShort);
  if (!fullContestId) return null;
  const pRes = await supabaseRest(
    `garden_contest_participants?contest_id=eq.${encodeURIComponent(fullContestId)}&select=user_id`,
  );
  if (!pRes.ok) return null;
  const pRows = (await pRes.json()) as Array<Record<string, unknown>>;
  const matchP = pRows.find((r) => shortHex(String(r.user_id ?? '')) === uShort);
  if (!matchP) return null;
  return { contestId: fullContestId, userId: String(matchP.user_id) };
}

async function rpcCall(
  fn: string,
  payload: Record<string, unknown>,
): Promise<Record<string, unknown> | null> {
  const res = await supabaseRest(`rpc/${fn}`, {
    method: 'POST',
    body: JSON.stringify(payload),
  });
  if (!res.ok) return null;
  const data = await res.json().catch(() => null);
  return data && typeof data === 'object' ? (data as Record<string, unknown>) : null;
}

function dateTag(): string {
  return new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Africa/Cairo',
    day: '2-digit',
    month: '2-digit',
  }).format(new Date());
}

export async function notifyContestJoinToTelegram(params: {
  record: Record<string, unknown>;
  botToken: string;
  chatId: string;
}): Promise<void> {
  const { record, botToken, chatId } = params;
  const contestId = String(record.contest_id ?? '').trim();
  const userId = String(record.user_id ?? '').trim();
  if (!contestId || !userId) return;

  const [cRes, countRes] = await Promise.all([
    supabaseRest(`garden_contests?id=eq.${encodeURIComponent(contestId)}&select=title,starts_at&limit=1`),
    supabaseRest(`garden_contest_participants?contest_id=eq.${encodeURIComponent(contestId)}&status=eq.approved&select=user_id`),
  ]);
  const cRows = cRes.ok ? ((await cRes.json()) as Array<Record<string, unknown>>) : [];
  const countRows = countRes.ok ? ((await countRes.json()) as Array<Record<string, unknown>>) : [];
  const contestTitle = String(cRows[0]?.title ?? 'مسابقة بستان الذكر');
  const name = String(record.display_name ?? 'ذاكر لله').trim() || 'ذاكر لله';
  const email = String(record.email ?? '').trim();

  const text = [
    '🎉 <b>تسجيل جديد في مسابقة بستان الذكر!</b>',
    '',
    `🏆 <b>المسابقة:</b> ${escapeHtml(contestTitle)}`,
    `👤 <b>المتسابق:</b> ${escapeHtml(name)}`,
    email ? `📧 <b>البريد:</b> <code>${escapeHtml(email)}</code>` : '',
    `👥 <b>إجمالي المسجلين الآن:</b> ${countRows.length}`,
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
          { text: '🚫 استبعاد', callback_data: `cnt_dq:${shortHex(contestId)}:${shortHex(userId)}` },
          { text: '✉️ رسالة خاصة', callback_data: `dm_user:${userId}` },
        ],
        [
          { text: '📋 إدارة المسابقة', callback_data: `cnt_view:${contestId}` },
        ],
      ],
    },
  });
}

export async function buildContestOverviewPayload(): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const res = await supabaseRest(
    'garden_contests?order=created_at.desc&limit=15&select=id,title,status,metric_type,starts_at,ends_at',
  );
  const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
  const hasCancelled = rows.some((r) => r.status === 'cancelled' || r.status === 'draft');

  const lines = [
    '🏆 <b>لوحة إدارة مسابقات بستان الذكر</b>',
    '',
    rows.length === 0
      ? 'لا توجد مسابقات حالياً — اختر قالباً جاهزاً أو أنشئ مسابقة مخصصة.'
      : `إجمالي المسابقات المعروضة: <b>${rows.length}</b>`,
    '',
  ];

  const keyboard: Array<Array<Record<string, string>>> = [];
  for (const r of rows) {
    const id = String(r.id ?? '');
    const title = String(r.title ?? 'مسابقة');
    const st = STATUS_LABELS[String(r.status ?? '')] ?? String(r.status ?? '');
    lines.push(`• <b>${escapeHtml(title)}</b> — ${escapeHtml(st)}`);
    keyboard.push([
      { text: `📋 ${title.slice(0, 26)}`, callback_data: `cnt_view:${id}` },
      { text: '🗑️', callback_data: `cnt_del:${shortHex(id)}` },
    ]);
  }

  keyboard.push([
    { text: `⚡ قوالب مسابقات جاهزة (${CONTEST_TEMPLATES.length})`, callback_data: 'cnt_tpls:0' },
  ]);
  keyboard.push([
    { text: '✍️ إنشاء مسابقة مخصصة', callback_data: 'cnt_new:0' },
    { text: '👑 الألقاب الممنوحة', callback_data: 'cnt_awd:0' },
  ]);
  if (hasCancelled) {
    keyboard.push([
      { text: '🧹 حذف كل المسابقات الملغاة/المسودات', callback_data: 'cnt_clr:0' },
    ]);
  }
  keyboard.push([
    { text: '🔄 تحديث القائمة', callback_data: 'cnt_list:0' },
  ]);

  return { text: lines.join('\n'), inlineKeyboard: keyboard };
}

function buildTemplatesPayload(page: number): {
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
} {
  const pageSize = 6;
  const totalPages = Math.max(1, Math.ceil(CONTEST_TEMPLATES.length / pageSize));
  const safePage = Math.max(0, Math.min(page, totalPages - 1));
  const slice = CONTEST_TEMPLATES.slice(safePage * pageSize, (safePage + 1) * pageSize);

  const lines = [
    `⚡ <b>مكتبة قوالب المسابقات الجاهزة (${CONTEST_TEMPLATES.length} قالباً)</b>`,
    `الصفحة ${safePage + 1} من ${totalPages} — اختر أي مسابقة لإنشائها فوراً (وتقدر تعدل كل تفاصيلها قبل البث):`,
  ];

  const keyboard: Array<Array<Record<string, string>>> = slice.map((t) => [
    { text: t.label, callback_data: `cnt_tpl:${t.id}` },
  ]);

  const navRow: Array<Record<string, string>> = [];
  if (safePage > 0) navRow.push({ text: '⬅️ السابق', callback_data: `cnt_tpls:${safePage - 1}` });
  if (safePage < totalPages - 1) navRow.push({ text: 'التالي ➡️', callback_data: `cnt_tpls:${safePage + 1}` });
  if (navRow.length > 0) keyboard.push(navRow);
  keyboard.push([{ text: '🔙 رجوع للمسابقات', callback_data: 'cnt_list:0' }]);

  return { text: lines.join('\n'), inlineKeyboard: keyboard };
}

async function buildContestDetailPayload(contestId: string): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const detail = await rpcCall('admin_get_garden_contest_detail', {
    p_contest_id: contestId,
  });
  if (!detail || detail.ok !== true) {
    return {
      text: '⚠️ تعذر تحميل بيانات المسابقة.',
      inlineKeyboard: [[{ text: '⬅️ رجوع للمسابقات', callback_data: 'cnt_list:0' }]],
    };
  }

  const c = (detail.contest ?? {}) as Record<string, unknown>;
  const participants = Array.isArray(detail.participants)
    ? (detail.participants as Array<Record<string, unknown>>)
    : [];
  const status = String(c.status ?? '');
  const metric = String(c.metric_type ?? 'total_score');

  const lines = [
    `🏆 <b>${escapeHtml(c.title)}</b>`,
    c.description ? `📝 ${escapeHtml(c.description)}` : '',
    '',
    `📌 <b>الحالة:</b> ${STATUS_LABELS[status] ?? status}`,
    `🎯 <b>المقياس:</b> ${METRIC_LABELS[metric] ?? metric}`,
    `🛡️ <b>الحد الأدنى للفوز:</b> ${Number(c.min_score_to_win ?? 20)}`,
    `⏳ <b>مهلة التسجيل:</b> ${Number(c.registration_hours ?? 24)} ساعة | <b>مدة السباق:</b> ${Math.round(Number(c.duration_hours ?? 168) / 24 * 10) / 10} يوم`,
    `🕒 <b>البداية:</b> ${formatCairoTimestamp(c.starts_at)}`,
    `🏁 <b>النهاية:</b> ${formatCairoTimestamp(c.ends_at)}`,
    `👥 <b>المسجلين:</b> ${Number(detail.approved_count ?? 0)} | مستبعد: ${Number(detail.disqualified_count ?? 0)}`,
    '',
    `🥇 ${escapeHtml(c.reward_1_title)} (${Number(c.reward_1_badge_days ?? 30)} يوم توثيق)`,
    `🥈 ${escapeHtml(c.reward_2_title)} (${Number(c.reward_2_badge_days ?? 15)} يوم توثيق)`,
    `🥉 ${escapeHtml(c.reward_3_title)} (${Number(c.reward_3_badge_days ?? 7)} يوم توثيق)`,
    '',
    '<b>📊 أعلى المتسابقين الآن:</b>',
  ].filter(Boolean);

  if (participants.length === 0) {
    lines.push('لا يوجد مسجلون بعد.');
  } else {
    participants.slice(0, 10).forEach((p, idx) => {
      const flag = p.status === 'disqualified'
        ? ' [مستبعد]'
        : (p.is_banned ? ' [⚠️ محظور]' : (p.is_shadow_hidden ? ' [👁️ مخفي]' : ''));
      lines.push(
        `${formatRankMedal(idx + 1)} ${escapeHtml(p.display_name)} — <b>+${Number(p.net_score ?? 0)}</b>${flag}`,
      );
    });
  }

  const keyboard: Array<Array<Record<string, string>>> = [];
  if (status !== 'rewarded' && status !== 'cancelled') {
    keyboard.push([
      { text: '⚙️ تعديل كل تفاصيل المسابقة', callback_data: `cnt_edit:${contestId}` },
    ]);
  }
  if (status === 'registration' || status === 'active') {
    keyboard.push([
      { text: '📣 بث دعوة المسابقة', callback_data: `cnt_bc:${contestId}` },
      { text: '🔔 تذكير للمستخدمين', callback_data: `cnt_rm:${contestId}` },
    ]);
    if (status === 'active') {
      keyboard.push([
        { text: '⏰ تشغيل التذكير الذكي (آخر 24س/1س)', callback_data: `cnt_sr2:${shortHex(contestId)}` },
      ]);
    }
  }
  if (status === 'registration') {
    keyboard.push([
      { text: '🔥 بدء الآن', callback_data: `cnt_st:${contestId}` },
      { text: '⏳ +12س للتسجيل', callback_data: `cnt_xr:${contestId}` },
    ]);
  } else if (status === 'active') {
    keyboard.push([
      { text: '⏰ +6س', callback_data: `cnt_x6:${contestId}` },
      { text: '⏰ +24س', callback_data: `cnt_ex:${contestId}` },
      { text: '⏰ +72س', callback_data: `cnt_x72:${contestId}` },
    ]);
    keyboard.push([
      { text: '⏹️ إنهاء للمراجعة', callback_data: `cnt_en:${contestId}` },
    ]);
  } else if (status === 'ended') {
    keyboard.push([
      { text: '🔄 إعادة فتح +24س', callback_data: `cnt_ro:${contestId}` },
    ]);
  }
  if (status === 'ended' || status === 'active') {
    keyboard.push([
      { text: '🏆 اعتماد الفائزين وتوزيع الجوائز', callback_data: `cnt_fn:${contestId}` },
    ]);
  }
  keyboard.push([
    { text: '👥 إدارة المتسابقين', callback_data: `cnt_ps:${contestId}` },
    status !== 'rewarded' && status !== 'cancelled'
      ? { text: '❌ إلغاء المسابقة', callback_data: `cnt_cn:${contestId}` }
      : { text: '🔄 تحديث', callback_data: `cnt_view:${contestId}` },
  ]);
  keyboard.push([
    { text: '🔄 تصفير نقاط الجميع', callback_data: `cnt_rst:${shortHex(contestId)}` },
    { text: '🗑️ حذف المسابقة نهائياً', callback_data: `cnt_del:${shortHex(contestId)}` },
  ]);
  keyboard.push([{ text: '⬅️ رجوع لقائمة المسابقات', callback_data: 'cnt_list:0' }]);

  return { text: lines.join('\n'), inlineKeyboard: keyboard };
}

function buildEditMenuPayload(contestId: string): {
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
} {
  const s = shortHex(contestId);
  return {
    text: '⚙️ <b>تعديل كافة تفاصيل المسابقة</b>\nاختر البند الذي تريد تغييره فوراً:',
    inlineKeyboard: [
      [
        { text: '📝 الاسم والوصف', callback_data: `cnt_et:${s}` },
        { text: '🛡️ الحد الأدنى للفوز', callback_data: `cnt_em:${s}` },
      ],
      [
        { text: '👑 تعديل الألقاب الـ 3', callback_data: `cnt_er:${s}` },
        { text: '🔵 أيام التوثيق (3 مراكز)', callback_data: `cnt_ed:${s}` },
      ],
      [
        { text: '🎯 تغيير المقياس', callback_data: `cnt_mc:${s}` },
        { text: '⏳ مدة التسجيل', callback_data: `cnt_rc:${s}` },
      ],
      [
        { text: '📆 مدة المسابقة الفعلية', callback_data: `cnt_dc:${s}` },
      ],
      [{ text: '⬅️ رجوع للمسابقة', callback_data: `cnt_view:${contestId}` }],
    ],
  };
}

async function sendAppNotification(params: {
  title: string;
  body: string;
  route: string;
  targetUserId?: string | null;
}): Promise<boolean> {
  const row: Record<string, unknown> = {
    title: params.title,
    body: params.body,
    kind: 'interactive',
    route: params.route,
    audience: params.targetUserId ? 'user' : 'all',
  };
  if (params.targetUserId) {
    row.target_user_id = params.targetUserId;
  }
  const res = await supabaseRest('app_notifications', {
    method: 'POST',
    headers: { Prefer: 'return=minimal' },
    body: JSON.stringify(row),
  });
  return res.ok;
}

export async function handleContestReply(params: {
  text: string;
  replyText?: string;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { text, replyText = '', botToken, allowedChatId } = params;

  const scoreMatch = replyText.match(/#cnt_sc:([a-f0-9]{12,36}):([a-f0-9]{12,36})/i);
  if (scoreMatch) {
    const resolved = await resolveContestAndUser(scoreMatch[1], scoreMatch[2]);
    if (!resolved) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ لم يتم العثور على المتسابق أو المسابقة.',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const newScore = Number.parseInt(text.trim(), 10);
    if (!Number.isFinite(newScore) || newScore < 0) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ أرسل رقماً صحيحاً موجباً (مثال: <code>50</code> أو <code>0</code>).',
        parse_mode: 'HTML',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const res = await rpcCall('admin_set_contest_participant_score', {
      p_contest_id: resolved.contestId,
      p_user_id: resolved.userId,
      p_net_score: newScore,
    });
    if (!res || res.ok !== true) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: `⚠️ تعذر تحديث النقاط: ${escapeHtml(String(res?.error ?? 'ERROR'))}`,
        parse_mode: 'HTML',
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const detail = await buildContestDetailPayload(resolved.contestId);
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `✅ <b>تم تعديل نقاط المتسابق إلى +${newScore}!</b>\n\n${detail.text}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: detail.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const editMatch = replyText.match(/#(cnt_et|cnt_em|cnt_er|cnt_ed):([a-f0-9]{12,36})/i);
  if (editMatch) {
    const mode = editMatch[1].toLowerCase();
    const contestId = await resolveContestByShort(editMatch[2]);
    if (!contestId) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: '⚠️ لم يتم العثور على المسابقة.',
      });
      return new Response(JSON.stringify({ ok: true }));
    }

    const patch: Record<string, unknown> = {};
    if (mode === 'cnt_et') {
      const [title, desc] = text.split('|').map((s) => s.trim());
      if (title) patch.title = title;
      if (desc !== undefined) patch.description = desc;
    } else if (mode === 'cnt_em') {
      patch.min_score_to_win = Math.max(1, Number.parseInt(text.trim(), 10) || 20);
    } else if (mode === 'cnt_er') {
      const [r1, r2, r3] = text.split('|').map((s) => s.trim());
      if (r1) patch.reward_1_title = r1;
      if (r2) patch.reward_2_title = r2;
      if (r3) patch.reward_3_title = r3;
    } else if (mode === 'cnt_ed') {
      const [d1, d2, d3] = text.split('|').map((s) => Number.parseInt(s.trim(), 10));
      if (Number.isFinite(d1)) patch.reward_1_badge_days = Math.max(0, d1);
      if (Number.isFinite(d2)) patch.reward_2_badge_days = Math.max(0, d2);
      if (Number.isFinite(d3)) patch.reward_3_badge_days = Math.max(0, d3);
    }

    const res = await rpcCall('admin_edit_garden_contest', {
      p_contest_id: contestId,
      p_patch: patch,
    });
    if (!res || res.ok !== true) {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text: `⚠️ تعذر حفظ التعديل: ${escapeHtml(String(res?.error ?? 'ERROR'))}`,
        parse_mode: 'HTML',
      });
      return new Response(JSON.stringify({ ok: true }));
    }

    const detail = await buildContestDetailPayload(contestId);
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `✅ <b>تم تحديث تفاصيل المسابقة بنجاح!</b>\n\n${detail.text}`,
      parse_mode: 'HTML',
      reply_markup: { inline_keyboard: detail.inlineKeyboard },
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const parts = text.split('|').map((s) => s.trim());
  if (parts.length < 5) {
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: '⚠️ الصيغة غير مكتملة. أرسل:\n<code>اسم المسابقة | المقياس | الحد الأدنى | ساعات التسجيل | أيام المسابقة | لقب الأول | لقب الثاني | لقب الثالث</code>',
      parse_mode: 'HTML',
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const title = parts[0];
  const metricRaw = parts[1].toLowerCase();
  const validMetrics = new Set(['total_score', 'palaces', 'salawat', 'palms', 'trees', 'treasures', 'rivers']);
  const metricType = validMetrics.has(metricRaw) ? metricRaw : 'total_score';
  const minScore = Math.max(1, Number.parseInt(parts[2] || '20', 10) || 20);
  const regHours = Math.max(1, Number.parseInt(parts[3] || '24', 10) || 24);
  const durationDays = Math.max(1, Number.parseInt(parts[4] || '7', 10) || 7);
  const stamp = dateTag();
  const r1 = parts[5] || `سلطان بستان الذكر • ${stamp}`;
  const r2 = parts[6] || `وصيف الفردوس الماسي • ${stamp}`;
  const r3 = parts[7] || `حارس رياض الذكر • ${stamp}`;

  const created = await rpcCall('admin_create_garden_contest', {
    p_title: title,
    p_description: `سجّل خلال ${regHours} ساعة وتنافس على صافي الذكر لمدة ${durationDays} أيام للفوز بشارة التوثيق الزرقاء ولقب أسطوري لا يتكرر!`,
    p_metric_type: metricType,
    p_min_score: minScore,
    p_registration_hours: regHours,
    p_duration_hours: durationDays * 24,
    p_reward_1_title: r1,
    p_reward_1_days: 30,
    p_reward_2_title: r2,
    p_reward_2_days: 15,
    p_reward_3_title: r3,
    p_reward_3_days: 7,
  });

  if (!created || created.ok !== true) {
    const err = String(created?.error ?? 'ERROR');
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: err === 'TITLE_ALREADY_TAKEN'
        ? '⚠️ أحد الألقاب الأسطورية مُستخدم لمستخدم سابق! اختر لقباً جديداً فريداً.'
        : `⚠️ تعذر إنشاء المسابقة (${escapeHtml(err)}).`,
      parse_mode: 'HTML',
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const contest = (created.contest ?? {}) as Record<string, unknown>;
  const detail = await buildContestDetailPayload(String(contest.id ?? ''));
  await callTelegram(botToken, 'sendMessage', {
    chat_id: allowedChatId,
    text: `✅ <b>تم إنشاء المسابقة بنجاح!</b>\n\n${detail.text}`,
    parse_mode: 'HTML',
    reply_markup: { inline_keyboard: detail.inlineKeyboard },
  });
  return new Response(JSON.stringify({ ok: true }));
}

export async function handleContestCallback(params: {
  action: string;
  targetId: string;
  callbackId: string;
  messageId?: number;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { action, targetId, callbackId, messageId, botToken, allowedChatId } = params;

  const answer = (msg: string, alert = false) =>
    callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: msg,
      show_alert: alert,
    });

  const renderEdit = async (text: string, keyboard: Array<Array<Record<string, string>>>) => {
    if (messageId) {
      await callTelegram(botToken, 'editMessageText', {
        chat_id: allowedChatId,
        message_id: messageId,
        text,
        parse_mode: 'HTML',
        reply_markup: { inline_keyboard: keyboard },
      });
    } else {
      await callTelegram(botToken, 'sendMessage', {
        chat_id: allowedChatId,
        text,
        parse_mode: 'HTML',
        reply_markup: { inline_keyboard: keyboard },
      });
    }
  };

  if (action === 'cnt_list') {
    await answer('تم التحديث');
    const panel = await buildContestOverviewPayload();
    await renderEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_tpls') {
    await answer('قوالب المسابقات');
    const panel = buildTemplatesPayload(Number.parseInt(targetId || '0', 10) || 0);
    await renderEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_tpl') {
    const tpl = CONTEST_TEMPLATES.find((t) => t.id === targetId);
    if (!tpl) {
      await answer('القالب غير موجود', true);
      return new Response(JSON.stringify({ ok: true }));
    }
    const tag = `${dateTag()}-${Math.floor(10 + Math.random() * 89)}`;
    const created = await rpcCall('admin_create_garden_contest', {
      p_title: `${tpl.title} (${dateTag()})`,
      p_description: tpl.description,
      p_metric_type: tpl.metric,
      p_min_score: tpl.minScore,
      p_registration_hours: tpl.regHours,
      p_duration_hours: tpl.durDays * 24,
      p_reward_1_title: `${tpl.r1} • ${tag}`,
      p_reward_1_days: tpl.d1,
      p_reward_2_title: `${tpl.r2} • ${tag}`,
      p_reward_2_days: tpl.d2,
      p_reward_3_title: `${tpl.r3} • ${tag}`,
      p_reward_3_days: tpl.d3,
    });
    if (!created || created.ok !== true) {
      await answer(`تعذر الإنشاء: ${String(created?.error ?? 'ERROR')}`, true);
      return new Response(JSON.stringify({ ok: true }));
    }
    const contest = (created.contest ?? {}) as Record<string, unknown>;
    await answer('تم إنشاء المسابقة من القالب ✅');
    const detail = await buildContestDetailPayload(String(contest.id ?? ''));
    await renderEdit(detail.text, detail.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_new') {
    await answer('أرسل تفاصيل المسابقة');
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: [
        '✍️ <b>إنشاء مسابقة جديدة</b> #cnt_new',
        'رد على هذه الرسالة بهذه الصيغة:',
        '<code>اسم المسابقة | المقياس | الحد الأدنى | ساعات التسجيل | أيام المسابقة | لقب الأول | لقب الثاني | لقب الثالث</code>',
        '',
        'المقاييس: <code>total_score</code>، <code>palaces</code>، <code>salawat</code>، <code>palms</code>، <code>trees</code>، <code>treasures</code>، <code>rivers</code>',
      ].join('\n'),
      parse_mode: 'HTML',
      reply_markup: { force_reply: true },
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_view') {
    await answer('تم فتح المسابقة');
    const detail = await buildContestDetailPayload(targetId);
    await renderEdit(detail.text, detail.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_edit') {
    await answer('قائمة التعديل الشاملة');
    const panel = buildEditMenuPayload(targetId);
    await renderEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_et' || action === 'cnt_em' || action === 'cnt_er' || action === 'cnt_ed') {
    const prompts: Record<string, string> = {
      cnt_et: 'رد بالاسم الجديد والوصف:\n<code>الاسم الجديد | الوصف الجديد</code>',
      cnt_em: 'رد بالرقم الجديد للحد الأدنى للفوز (مثال: <code>50</code>):',
      cnt_er: 'رد بالألقاب الأسطورية الثلاثة مفصولة بـ | :\n<code>لقب الأول | لقب الثاني | لقب الثالث</code>',
      cnt_ed: 'رد بأيام العلامة الزرقاء للمراكز الـ 3 مفصولة بـ | :\n<code>30 | 15 | 7</code>',
    };
    await answer('اكتب القيمة الجديدة في رد');
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `✏️ <b>تعديل المسابقة</b> #${action}:${targetId}\n${prompts[action]}`,
      parse_mode: 'HTML',
      reply_markup: { force_reply: true },
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_mc') {
    await answer('اختر المقياس');
    const rows = Object.entries(METRIC_SHORT).map(([k, v]) => [{ text: v, callback_data: `cnt_sm:${targetId}:${k}` }]);
    rows.push([{ text: '⬅️ رجوع', callback_data: `cnt_edit:${targetId}` }]);
    await renderEdit('🎯 <b>اختر مقياس المسابقة الجديد:</b>', rows);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_rc') {
    await answer('اختر مدة التسجيل');
    await renderEdit('⏳ <b>اختر مهلة التسجيل قبل بدء المسابقة:</b>', [
      [
        { text: '6 ساعات', callback_data: `cnt_sr:${targetId}:6` },
        { text: '12 ساعة', callback_data: `cnt_sr:${targetId}:12` },
        { text: '24 ساعة', callback_data: `cnt_sr:${targetId}:24` },
      ],
      [
        { text: '48 ساعة', callback_data: `cnt_sr:${targetId}:48` },
        { text: '72 ساعة', callback_data: `cnt_sr:${targetId}:72` },
      ],
      [{ text: '⬅️ رجوع', callback_data: `cnt_edit:${targetId}` }],
    ]);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_dc') {
    await answer('اختر مدة المسابقة');
    await renderEdit('📆 <b>اختر مدة المسابقة الفعلية:</b>', [
      [
        { text: '24 ساعة', callback_data: `cnt_sd:${targetId}:24` },
        { text: '3 أيام', callback_data: `cnt_sd:${targetId}:72` },
        { text: '5 أيام', callback_data: `cnt_sd:${targetId}:120` },
      ],
      [
        { text: '7 أيام', callback_data: `cnt_sd:${targetId}:168` },
        { text: '14 يوم', callback_data: `cnt_sd:${targetId}:336` },
        { text: '30 يوم', callback_data: `cnt_sd:${targetId}:720` },
      ],
      [{ text: '⬅️ رجوع', callback_data: `cnt_edit:${targetId}` }],
    ]);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_sm' || action === 'cnt_sr' || action === 'cnt_sd') {
    const [cShort, val] = targetId.split(':');
    const contestId = await resolveContestByShort(cShort ?? '');
    if (!contestId) {
      await answer('المسابقة غير موجودة', true);
      return new Response(JSON.stringify({ ok: true }));
    }
    const patch: Record<string, unknown> = action === 'cnt_sm'
      ? { metric_type: val }
      : action === 'cnt_sr'
        ? { registration_hours: Number.parseInt(val, 10) || 24 }
        : { duration_hours: Number.parseInt(val, 10) || 168 };
    const res = await rpcCall('admin_edit_garden_contest', {
      p_contest_id: contestId,
      p_patch: patch,
    });
    await answer(res?.ok === true ? 'تم الحفظ ✅' : `فشل: ${String(res?.error ?? '')}`, res?.ok !== true);
    const detail = await buildContestDetailPayload(contestId);
    await renderEdit(detail.text, detail.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_sr2') {
    const res = await rpcCall('dispatch_garden_contest_reminders', {});
    await answer(
      res?.ok === true
        ? `تم إرسال ${Number(res.sent_count ?? 0)} تذكير ذكي للمتسابقين ⏰`
        : `تعذر الإرسال: ${String(res?.error ?? 'ERROR')}`,
      true,
    );
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_bc' || action === 'cnt_rm') {
    const detail = await rpcCall('admin_get_garden_contest_detail', { p_contest_id: targetId });
    const c = (detail?.contest ?? {}) as Record<string, unknown>;
    const ok = await sendAppNotification({
      title: action === 'cnt_rm'
        ? `🔔 تذكير: ${String(c.title ?? 'مسابقة البستان')}`
        : `🏆 مسابقة جديدة: ${String(c.title ?? 'بستان الذكر')}`,
      body: action === 'cnt_rm'
        ? 'الوقت يمضي! افتح مسابقة بستان الذكر الآن وسجّل أو واصل الذكر للحفاظ على مركزك ✨'
        : 'باب التسجيل مفتوح الآن! سجّل ونافس على العلامة الزرقاء والألقاب الأسطورية الفريدة ✨',
      route: 'garden_contest',
    });
    await answer(ok ? 'تم إرسال الإشعار للجميع 📣' : 'فشل الإرسال', !ok);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_st' || action === 'cnt_en' || action === 'cnt_cn' || action === 'cnt_ex' || action === 'cnt_x6' || action === 'cnt_x72' || action === 'cnt_xr' || action === 'cnt_ro') {
    const actMap: Record<string, { act: string; hrs: number }> = {
      cnt_st: { act: 'start_now', hrs: 0 },
      cnt_en: { act: 'end_now', hrs: 0 },
      cnt_cn: { act: 'cancel', hrs: 0 },
      cnt_x6: { act: 'extend_end', hrs: 6 },
      cnt_ex: { act: 'extend_end', hrs: 24 },
      cnt_x72: { act: 'extend_end', hrs: 72 },
      cnt_xr: { act: 'extend_reg', hrs: 12 },
      cnt_ro: { act: 'reopen', hrs: 24 },
    };
    const cfg = actMap[action];
    const res = await rpcCall('admin_update_garden_contest_status', {
      p_contest_id: targetId,
      p_action: cfg.act,
      p_extra_hours: cfg.hrs,
    });
    if (!res || res.ok !== true) {
      await answer(`تعذر التنفيذ: ${String(res?.error ?? '')}`, true);
      return new Response(JSON.stringify({ ok: true }));
    }
    if (action === 'cnt_st') {
      const c = (res.contest ?? {}) as Record<string, unknown>;
      await sendAppNotification({
        title: `🔥 انطلقت ${String(c.title ?? 'مسابقة البستان')} الآن!`,
        body: 'بدأ احتساب صافي الذكر للمتسابقين — افتح بستانك الآن وابدأ السباق!',
        route: 'garden_contest',
      });
    }
    await answer('تم التحديث بنجاح ✅');
    const detail = await buildContestDetailPayload(targetId);
    await renderEdit(detail.text, detail.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_del') {
    const contestId = await resolveContestByShort(targetId);
    if (!contestId) {
      await answer('المسابقة غير موجودة', true);
      return new Response(JSON.stringify({ ok: true }));
    }
    const cRes = await supabaseRest(
      `garden_contests?id=eq.${encodeURIComponent(contestId)}&select=title,status&limit=1`,
    );
    const cRows = cRes.ok ? ((await cRes.json()) as Array<Record<string, unknown>>) : [];
    const title = String(cRows[0]?.title ?? 'المسابقة');
    const s = shortHex(contestId);
    await answer('تأكيد الحذف');
    await renderEdit(
      [
        '⚠️ <b>تأكيد حذف المسابقة نهائياً</b>',
        '',
        `🏆 <b>${escapeHtml(title)}</b>`,
        '',
        'سيتم حذف المسابقة وجميع المتسابقين وسجل الفائزين المرتبط بها نهائياً ولا يمكن التراجع.',
        'اختر نوع الحذف:',
      ].join('\n'),
      [
        [{ text: '🗑️ تأكيد الحذف الكامل (مع الألقاب)', callback_data: `cnt_dc1:${s}` }],
        [{ text: '🧹 حذف المسابقة وإبقاء الألقاب', callback_data: `cnt_dc2:${s}` }],
        [{ text: '↩️ تراجع والرجوع', callback_data: `cnt_view:${contestId}` }],
      ],
    );
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_dc1' || action === 'cnt_dc2') {
    const contestId = await resolveContestByShort(targetId);
    if (!contestId) {
      await answer('المسابقة غير موجودة أو حُذفت بالفعل', true);
      return new Response(JSON.stringify({ ok: true }));
    }
    const deleteAwards = action === 'cnt_dc1';
    const res = await rpcCall('admin_delete_garden_contest', {
      p_contest_id: contestId,
      p_delete_awards: deleteAwards,
    });
    if (!res || res.ok !== true) {
      await answer(`تعذر الحذف: ${String(res?.error ?? 'ERROR')}`, true);
      return new Response(JSON.stringify({ ok: true }));
    }
    await answer('تم حذف المسابقة نهائياً 🗑️', true);
    const panel = await buildContestOverviewPayload();
    await renderEdit(
      `✅ <b>تم حذف «${escapeHtml(String(res.deleted_title ?? ''))}»</b> (المتسابقون: ${Number(res.deleted_participants ?? 0)} | الألقاب: ${Number(res.deleted_awards ?? 0)})\n\n${panel.text}`,
      panel.inlineKeyboard,
    );
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_clr') {
    await answer('تأكيد مسح الملغاة');
    await renderEdit(
      '🧹 <b>حذف كل المسابقات الملغاة والمسودات نهائياً؟</b>\nلن تتأثر أي مسابقة شغالة أو متوّجة.',
      [
        [{ text: '⚠️ نعم، امسح الملغاة والمسودات', callback_data: 'cnt_clc:0' }],
        [{ text: '↩️ تراجع', callback_data: 'cnt_list:0' }],
      ],
    );
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_clc') {
    const res = await rpcCall('admin_clear_cancelled_contests', {});
    await answer(res?.ok === true ? `تم حذف ${Number(res.deleted_count ?? 0)} مسابقة 🧹` : 'فشل المسح', res?.ok !== true);
    const panel = await buildContestOverviewPayload();
    await renderEdit(panel.text, panel.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_rst') {
    const contestId = await resolveContestByShort(targetId);
    if (!contestId) {
      await answer('المسابقة غير موجودة', true);
      return new Response(JSON.stringify({ ok: true }));
    }
    await answer('تأكيد تصفير النقاط');
    await renderEdit(
      '🔄 <b>تأكيد تصفير نقاط جميع المتسابقين؟</b>\nسيتم أخذ Snapshot جديد من القيمة الحالية لكل متسابق وتعود النقاط إلى 0.',
      [
        [{ text: '⚠️ نعم، صفّر نقاط الجميع', callback_data: `cnt_rsc:${shortHex(contestId)}` }],
        [{ text: '↩️ تراجع', callback_data: `cnt_view:${contestId}` }],
      ],
    );
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_rsc') {
    const contestId = await resolveContestByShort(targetId);
    if (!contestId) {
      await answer('المسابقة غير موجودة', true);
      return new Response(JSON.stringify({ ok: true }));
    }
    const res = await rpcCall('admin_reset_contest_scores', { p_contest_id: contestId });
    await answer(res?.ok === true ? `تم تصفير ${Number(res.reset_count ?? 0)} متسابق 🔄` : 'فشل التصفير', res?.ok !== true);
    const detail = await buildContestDetailPayload(contestId);
    await renderEdit(detail.text, detail.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_ps') {
    const [rawContest, rawPage] = targetId.split(':');
    const contestId = await resolveContestByShort(rawContest ?? targetId);
    if (!contestId) {
      await answer('المسابقة غير موجودة', true);
      return new Response(JSON.stringify({ ok: true }));
    }
    const page = Math.max(0, Number.parseInt(rawPage ?? '0', 10) || 0);
    const pageSize = 8;
    const pRes = await supabaseRest(
      `garden_contest_participants?contest_id=eq.${encodeURIComponent(contestId)}&order=net_score.desc,joined_at.asc&select=user_id,display_name,status,net_score`,
    );
    const participants = pRes.ok
      ? ((await pRes.json()) as Array<Record<string, unknown>>)
      : [];
    const totalPages = Math.max(1, Math.ceil(participants.length / pageSize));
    const safePage = Math.min(page, totalPages - 1);
    const slice = participants.slice(safePage * pageSize, (safePage + 1) * pageSize);
    const cShort = shortHex(contestId);
    const keyboard: Array<Array<Record<string, string>>> = [];
    for (const p of slice) {
      const uid = String(p.user_id ?? '');
      const uShort = shortHex(uid);
      const isDisq = p.status === 'disqualified';
      keyboard.push([
        {
          text: `${isDisq ? '✅' : '🚫'} ${String(p.display_name ?? '').slice(0, 14)} (+${Number(p.net_score ?? 0)})`,
          callback_data: `${isDisq ? 'cnt_ap' : 'cnt_dq'}:${cShort}:${uShort}`,
        },
        { text: '✏️', callback_data: `cnt_sc:${cShort}:${uShort}` },
        { text: '🗑️', callback_data: `cnt_dp:${cShort}:${uShort}` },
        { text: '✉️', callback_data: `dm_user:${uid}` },
      ]);
    }
    const nav: Array<Record<string, string>> = [];
    if (safePage > 0) nav.push({ text: '⬅️ السابق', callback_data: `cnt_ps:${cShort}:${safePage - 1}` });
    if (safePage < totalPages - 1) nav.push({ text: 'التالي ➡️', callback_data: `cnt_ps:${cShort}:${safePage + 1}` });
    if (nav.length > 0) keyboard.push(nav);
    keyboard.push([{ text: '🔄 تصفير نقاط الجميع', callback_data: `cnt_rst:${cShort}` }]);
    keyboard.push([{ text: '⬅️ رجوع للمسابقة', callback_data: `cnt_view:${contestId}` }]);
    await answer('تم فتح المتسابقين');
    await renderEdit(
      `👥 <b>إدارة المتسابقين (${participants.length}) — صفحة ${safePage + 1}/${totalPages}</b>\n🚫 استبعاد | ✅ إعادة | ✏️ تعديل نقاط | 🗑️ حذف نهائي | ✉️ رسالة`,
      keyboard,
    );
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_dp') {
    const [cShort, uShort] = targetId.split(':');
    const resolved = await resolveContestAndUser(cShort ?? '', uShort ?? '');
    if (!resolved) {
      await answer('تعذر العثور على المتسابق', true);
      return new Response(JSON.stringify({ ok: true }));
    }
    const res = await rpcCall('admin_delete_contest_participant', {
      p_contest_id: resolved.contestId,
      p_user_id: resolved.userId,
    });
    await answer(res?.ok === true ? 'تم حذف المتسابق نهائياً 🗑️' : 'فشل الحذف', res?.ok !== true);
    const detail = await buildContestDetailPayload(resolved.contestId);
    await renderEdit(detail.text, detail.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_sc') {
    const [cShort, uShort] = targetId.split(':');
    const resolved = await resolveContestAndUser(cShort ?? '', uShort ?? '');
    if (!resolved) {
      await answer('تعذر العثور على المتسابق', true);
      return new Response(JSON.stringify({ ok: true }));
    }
    await answer('أرسل النقاط الجديدة');
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `✏️ <b>تعديل نقاط المتسابق</b> #cnt_sc:${shortHex(resolved.contestId)}:${shortHex(resolved.userId)}\nرد على هذه الرسالة برقم النقاط الصحيح الجديد (مثال: <code>50</code> أو <code>0</code>):`,
      parse_mode: 'HTML',
      reply_markup: { force_reply: true },
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_dq' || action === 'cnt_ap') {
    const [cShort, uShort] = targetId.split(':');
    const resolved = await resolveContestAndUser(cShort ?? '', uShort ?? '');
    if (!resolved) {
      await answer('تعذر العثور على المتسابق', true);
      return new Response(JSON.stringify({ ok: true }));
    }
    const { contestId, userId } = resolved;
    const newStatus = action === 'cnt_dq' ? 'disqualified' : 'approved';
    const res = await rpcCall('admin_set_contest_participant_status', {
      p_contest_id: contestId,
      p_user_id: userId,
      p_status: newStatus,
    });
    await answer(res?.ok === true ? (newStatus === 'disqualified' ? 'تم الاستبعاد 🚫' : 'تمت الإعادة ✅') : 'فشل التحديث', res?.ok !== true);
    const detail = await buildContestDetailPayload(contestId);
    await renderEdit(detail.text, detail.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_awd') {
    const res = await supabaseRest('user_legendary_awards?order=awarded_at.desc&limit=15&select=id,user_id,title_ar,rank,contest_title');
    const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
    const lines = ['👑 <b>الألقاب الأسطورية الممنوحة</b>', ''];
    const keyboard: Array<Array<Record<string, string>>> = [];
    if (rows.length === 0) {
      lines.push('لا توجد ألقاب ممنوحة بعد.');
    } else {
      for (const a of rows) {
        const rank = Number(a.rank ?? 1);
        const title = String(a.title_ar ?? '');
        lines.push(`${formatRankMedal(rank)} <b>${escapeHtml(title)}</b> — ${escapeHtml(a.contest_title)}`);
        keyboard.push([
          { text: `🗑️ سحب: ${title.slice(0, 22)}`, callback_data: `cnt_rvk:${shortHex(String(a.id ?? ''))}` },
        ]);
      }
    }
    keyboard.push([{ text: '⬅️ رجوع للمسابقات', callback_data: 'cnt_list:0' }]);
    await answer('الألقاب الممنوحة');
    await renderEdit(lines.join('\n'), keyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_rvk') {
    const res = await supabaseRest('user_legendary_awards?select=id&limit=100');
    const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];
    const match = rows.find((r) => shortHex(String(r.id ?? '')) === targetId);
    if (!match) {
      await answer('اللقب غير موجود', true);
      return new Response(JSON.stringify({ ok: true }));
    }
    const del = await rpcCall('admin_revoke_legendary_award', { p_award_id: String(match.id) });
    await answer(del?.ok === true ? 'تم سحب اللقب' : 'تعذر السحب', del?.ok !== true);
    const listRes = await supabaseRest('user_legendary_awards?order=awarded_at.desc&limit=15&select=id,title_ar,rank,contest_title');
    const left = listRes.ok ? ((await listRes.json()) as Array<Record<string, unknown>>) : [];
    const kb: Array<Array<Record<string, string>>> = left.map((a) => [
      { text: `🗑️ سحب: ${String(a.title_ar ?? '').slice(0, 22)}`, callback_data: `cnt_rvk:${shortHex(String(a.id ?? ''))}` },
    ]);
    kb.push([{ text: '⬅️ رجوع للمسابقات', callback_data: 'cnt_list:0' }]);
    await renderEdit(`👑 <b>الألقاب الأسطورية الممنوحة (${left.length})</b>`, kb);
    return new Response(JSON.stringify({ ok: true }));
  }

  if (action === 'cnt_fn') {
    const res = await rpcCall('admin_finalize_garden_contest', { p_contest_id: targetId });
    if (!res || res.ok !== true) {
      await answer(`تعذر التوزيع: ${String(res?.error ?? 'ERROR')}`, true);
      return new Response(JSON.stringify({ ok: true }));
    }
    const winners = Array.isArray(res.winners)
      ? (res.winners as Array<Record<string, unknown>>)
      : [];
    const contestTitle = String(res.contest_title ?? 'مسابقة بستان الذكر');
    for (const w of winners) {
      const rank = Number(w.rank ?? 1);
      await sendAppNotification({
        title: `${formatRankMedal(rank)} مبارك فوزك بالمركز ${rank}!`,
        body: `نلت لقب «${String(w.title_ar ?? '')}» الدائم + ${Number(w.badge_days ?? 0)} يوم علامة زرقاء وإطار بستان VIP مميز ✨`,
        route: 'garden_contest',
        targetUserId: String(w.user_id ?? ''),
      });
    }
    if (winners.length > 0) {
      const summary = winners
        .map((w) => `${formatRankMedal(Number(w.rank))} ${String(w.display_name)} («${String(w.title_ar)}»)`)
        .join(' • ');
      await sendAppNotification({
        title: `🏆 نتائج ${contestTitle}`,
        body: `مبارك للأبطال: ${summary}`,
        route: 'garden_contest',
      });
    }
    await answer(`تم تتويج ${winners.length} فائزين وإصدار ${Number(res.certificates_count ?? 0)} شهادة مشاركة 🏆`, true);
    const detail = await buildContestDetailPayload(targetId);
    await renderEdit(detail.text, detail.inlineKeyboard);
    return new Response(JSON.stringify({ ok: true }));
  }

  await answer('إجراء غير معروف');
  return new Response(JSON.stringify({ ok: true }));
}
