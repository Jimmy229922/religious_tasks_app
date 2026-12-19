import {
  callTelegram,
  escapeHtml,
  formatCairoTimestamp,
  supabaseRest,
} from './helpers.ts';

const PAGE_SIZE = 8;

const ROUTE_FRIENDLY_LABELS: Record<string, string> = {
  '/': 'الشاشة الرئيسية',
  '/tab/home': 'التبويب الرئيسي (مواقيت الصلاة والمهام)',
  '/tab/ibadat': 'تبويب العبادات',
  '/tab/services': 'تبويب الخدمات والمزايا',
  '/tab/community': 'تبويب خواطر الخير',
  '/tab/garden': 'تبويب بستان الذكر',
  '/tab/videos': 'تبويب المرئيات الدعوية',
  '/dhikr_garden': 'شاشة بستان الذكر',
  '/athkar_details_morning': 'شاشة أذكار الصباح',
  '/athkar_details_evening': 'شاشة أذكار المساء',
  '/adhkar_morning': 'شاشة أذكار الصباح',
  '/adhkar_evening': 'شاشة أذكار المساء',
  '/athkar_auto_morning': 'شاشة استماع أذكار الصباح',
  '/athkar_auto_evening': 'شاشة استماع أذكار المساء',
  '/custom_tasbeeh': 'شاشة التسبيح الإلكتروني',
  '/nearby_mosques': 'شاشة المساجد القريبة (الخريطة)',
  '/qibla': 'شاشة اتجاه القبلة (البوصلة والخريطة)',
  '/radio': 'شاشة راديو القرآن الكريم',
  '/happiness_jar': 'شاشة برطمان السعادة',
  '/videos': 'شاشة المرئيات الدعوية',
  '/friday_sunan': 'شاشة سنن يوم الجمعة',
  '/surah_kahf': 'شاشة سورة الكهف',
  '/surah_mulk': 'شاشة سورة الملك',
  '/quran': 'شاشة القرآن الكريم',
  '/community': 'شاشة خواطر الخير',
  '/statistics': 'شاشة الإحصائيات',
  '/settings': 'شاشة الإعدادات والمؤذن',
  '/settings_account': 'شاشة حسابك والتوثيق والدعوات',
  '/native': 'خدمة Android الخلفية (الأذان / الإشعارات / الويدجت)',
};

function resolveFriendlyRoute(route: string, layer: string): string {
  const clean = route.trim();
  if (clean && ROUTE_FRIENDLY_LABELS[clean]) {
    return ROUTE_FRIENDLY_LABELS[clean];
  }
  if (clean && clean !== '/') {
    return `شاشة (${clean})`;
  }
  if (layer === 'native_android') {
    return ROUTE_FRIENDLY_LABELS['/native'];
  }
  return 'الشاشة الرئيسية';
}

function buildPlainArabicExplanation(params: {
  source: string;
  layer: string;
  severity: string;
  errorType: string;
  route: string;
  message: string;
  stackTrace: string;
}): { where: string; what: string; impact: string } {
  const srcLower = params.source.toLowerCase();
  const typeLower = params.errorType.toLowerCase();
  const msgLower = params.message.toLowerCase();
  const stackLower = params.stackTrace.toLowerCase();
  const combined = `${srcLower}\n${typeLower}\n${msgLower}\n${stackLower}`;

  const routeLabel = resolveFriendlyRoute(params.route, params.layer);
  const isSpecificRoute =
    params.route.trim() !== '' &&
    params.route.trim() !== '/' &&
    params.route.trim() !== '/tab/home';

  let where = routeLabel;
  if (combined.includes('arcgisonline.com') || combined.includes('world_imagery')) {
    where = isSpecificRoute
      ? `${routeLabel} (صور القمر الصناعي)`
      : 'خريطة المساجد القريبة أو خريطة القبلة (صور القمر الصناعي)';
  } else if (
    combined.includes('openstreetmap.org') ||
    combined.includes('network_tile_provider') ||
    combined.includes('flutter_map')
  ) {
    where = isSpecificRoute
      ? `${routeLabel} (الخريطة التفاعلية)`
      : 'خريطة المساجد القريبة أو خريطة القبلة';
  } else if (combined.includes('fonts.gstatic.com') || combined.includes('google_fonts')) {
    where = isSpecificRoute
      ? `${routeLabel} — تحميل خط للواجهة`
      : 'تحميل خط من خطوط واجهة التطبيق';
  } else if (
    combined.includes('fcmpushservice') ||
    combined.includes('fcm_push_service') ||
    combined.includes('upsert_push_schedule')
  ) {
    where = 'خدمة مزامنة الإشعارات والتذكيرات التلقائية (الأذكار والذكر العائم)';
  } else if (
    combined.includes('dhikrgardenservice') ||
    combined.includes('dhikr_garden_service') ||
    combined.includes('get_my_dhikr_garden') ||
    combined.includes('sync_my_dhikr_garden')
  ) {
    where = 'بستان الذكر (المزامنة مع السيرفر)';
  } else if (
    combined.includes('backupservice') ||
    combined.includes('backup_service') ||
    combined.includes('app_backups')
  ) {
    where = 'النسخ الاحتياطي السحابي لحساب Google';
  } else if (
    combined.includes('refresh_token') ||
    combined.includes('gotrue') ||
    typeLower.includes('authretryablefetchexception')
  ) {
    where = 'تجديد جلسة تسجيل الدخول بحساب Google في الخلفية';
  } else if (combined.includes('app_notification_service') || combined.includes('adhan')) {
    where = 'خدمة الأذان والتنبيهات في الخلفية';
  } else if (combined.includes('radioservice') || combined.includes('radio_view_model')) {
    where = 'راديو القرآن الكريم (البث المباشر)';
  } else if (combined.includes('videos_service') || combined.includes('youtube')) {
    where = 'قسم المرئيات الدعوية';
  } else if (combined.includes('community_service') || combined.includes('community_view_model')) {
    where = 'قسم خواطر الخير';
  }

  const isOffline =
    combined.includes('failed host lookup') ||
    combined.includes('no address associated with hostname') ||
    combined.includes('network is unreachable') ||
    combined.includes('connection refused') ||
    combined.includes('connection reset by peer') ||
    combined.includes('software caused connection abort') ||
    combined.includes('broken pipe') ||
    combined.includes('errno = 7') ||
    combined.includes('errno = 101') ||
    combined.includes('errno = 111') ||
    combined.includes('errno = 113');

  const isTimeout =
    typeLower.includes('timeoutexception') ||
    combined.includes('timeoutexception') ||
    combined.includes('connection timed out') ||
    combined.includes('errno = 110');

  let what = '';
  let impact = '';

  if (
    combined.includes('arcgisonline.com') ||
    combined.includes('openstreetmap.org') ||
    combined.includes('network_tile_provider')
  ) {
    what = 'مربع من صور الخريطة معرفش يتحمّل لأن النت عند المستخدم كان بطيء أو قاطع (أو الزووم عالي زيادة).';
    impact = 'بسيط ومؤقت — الخريطة بتفضل شغالة وباقي المربعات بتتحمل لما النت يتحسن.';
  } else if (combined.includes('fonts.gstatic.com') || combined.includes('failed to load font')) {
    what = 'التطبيق حاول يحمّل خط من الإنترنت عشان يعرض بيه الكلام، بس الموبايل ما كانش فيه نت وقتها.';
    impact = 'التطبيق بيفتح عادي بخط بديل — محتاج ندمج كل الخطوط محلياً عشان ما يطلبش نت تاني.';
  } else if (typeLower.includes('authretryablefetchexception') && (isOffline || isTimeout)) {
    what = 'التطبيق حاول يجدد جلسة دخول Google في الخلفية بس النت كان قاطع أو بطيء جداً.';
    impact = 'مؤقت بسبب النت — الحساب مش بيتسجّل خروجه والتجديد بيتم تلقائي لما النت يرجع.';
  } else if (combined.includes('upsert_push_schedule') && (isOffline || isTimeout)) {
    what = 'مزامنة مواعيد إشعارات الأذكار والذكر العائم مع السيرفر اتأخرت أو النت فصل قبل ما تخلص.';
    impact = 'بسيط ومؤقت — المواعيد محفوظة على الموبايل وهتتبعت تاني تلقائي.';
  } else if (combined.includes('dhikrgardenservice') && (isOffline || isTimeout)) {
    what = 'التطبيق حاول يحدّث بيانات بستان الذكر من السيرفر بس النت كان قاطع أو بطيء.';
    impact = 'بسيط ومؤقت — الأذكار والنقاط محفوظة محلياً وهتتزامن لما النت يرجع.';
  } else if (combined.includes('backupservice') && (isOffline || isTimeout)) {
    what = 'محاولة رفع النسخة الاحتياطية السحابية فشلت مؤقتاً بسبب انقطاع أو بطء النت.';
    impact = 'بسيط ومؤقت — البيانات محفوظة على الموبايل والمحاولة هتتكرر لوحدها.';
  } else if (isOffline) {
    what = 'الموبايل ما كانش فيه إنترنت وقتها (أو النت قطع فجأة)، فمقدرش يوصل للسيرفر.';
    impact = 'مش عطل في الكود — غالباً مشكلة نت عند المستخدم نفسه.';
  } else if (isTimeout) {
    what = 'النت عند المستخدم كان بطيء جداً أو السيرفر اتأخر في الرد فانتهت مهلة الانتظار.';
    impact = 'مؤقت غالباً — لو اتكرر مع مستخدمين كتير في نفس الوقت يبقى السيرفر محتاج مراجعة.';
  } else if (combined.includes('renderflex overflowed') || combined.includes('overflowed by')) {
    what = 'مشكلة تصميم في الشاشة: عنصر أو كلام طلع برّه المساحة المخصصة ليه (غالباً على شاشة صغيرة أو خط مكبّر).';
    impact = 'عطل حقيقي في الواجهة ومحتاج تظبيط عشان ما يظهرش شريط أصفر/أسود.';
  } else if (combined.includes('missingpluginexception')) {
    what = 'استدعاء وظيفة أندرويد/مكتبة مش مربوطة صح أو مش مدعومة على جهاز المستخدم.';
    impact = 'عطل حقيقي محتاج متابعة وإصلاح في الكود أو ملفات أندرويد.';
  } else if (combined.includes('outofmemoryerror')) {
    what = 'ذاكرة الموبايل (الرام) خلصت أثناء تشغيل الشاشة أو تحميل صور/صوتيات تقيلة.';
    impact = 'عطل مهم — ممكن يقفل التطبيق فجأة على الأجهزة الضعيفة.';
  } else if (
    combined.includes('postgrestexception') ||
    combined.includes('permission denied') ||
    combined.includes('42501') ||
    combined.includes('pgrst')
  ) {
    what = 'السيرفر رفض أو فشل في تنفيذ طلب قاعدة البيانات (صلاحيات/استعلام SQL).';
    impact = 'عطل حقيقي في الباك إند أو الربط بين التطبيق وقاعدة البيانات ومحتاج فحص.';
  } else if (combined.includes('formatexception')) {
    what = 'التطبيق استلم بيانات بشكل مختلف عن المتوقع ومعرفش يقراها.';
    impact = 'عطل حقيقي في قراءة البيانات ومحتاج مراجعة.';
  } else if (
    typeLower.includes('null') ||
    typeLower.includes('typeerror') ||
    typeLower.includes('nosuchmethoderror') ||
    typeLower.includes('rangeerror') ||
    typeLower.includes('stateerror') ||
    params.layer === 'native_android'
  ) {
    what = `حصل كراش/خطأ برمجي فعلي من نوع (${params.errorType}) داخل الكود أو طبقة النظام.`;
    impact = params.severity === 'fatal'
      ? 'عطل قاتل حقيقي محتاج يتراجع ويتصلّح في أقرب تحديث.'
      : 'عطل حقيقي محتاج متابعة وإصلاح.';
  } else {
    what = `حصل خطأ تقني من نوع (${params.errorType}) أثناء تشغيل (${params.source}).`;
    impact = params.severity === 'fatal'
      ? 'خطورة عالية — يُفضّل تنسخ البيانات اللي تحت وتبعتها للمساعد الذكي يفحصها.'
      : 'محتاج متابعة لو بدأ يتكرر عند أكتر من مستخدم.';
  }

  return { where, what, impact };
}

function formatLayerLabel(raw: unknown): string {
  switch (String(raw ?? '')) {
    case 'flutter_ui':
      return '🎨 واجهة Flutter';
    case 'dart_async':
      return '⚡ عملية Dart غير متزامنة';
    case 'native_android':
      return '🤖 عطل Android أصلي (Kotlin)';
    default:
      return '⚙️ خدمة خلفية (Service)';
  }
}

function formatSeverityLabel(raw: unknown): string {
  switch (String(raw ?? '')) {
    case 'fatal':
      return '💥 قاتل (Fatal)';
    case 'warning':
      return '⚠️ تحذير (Warning)';
    default:
      return '❌ خطأ (Error)';
  }
}

function formatStatusLabel(raw: unknown): string {
  switch (String(raw ?? '')) {
    case 'resolved':
      return '✅ تم الحل';
    case 'ignored':
      return '🔇 متجاهَل';
    default:
      return '🔴 مفتوح';
  }
}

function toStringArray(raw: unknown): string[] {
  if (!Array.isArray(raw)) return [];
  return raw.map((v) => String(v ?? '').trim()).filter((v) => v.length > 0);
}

function clipText(raw: unknown, maxLen: number): string {
  const s = String(raw ?? '').trim();
  if (s.length <= maxLen) return s;
  return `${s.slice(0, maxLen - 3)}...`;
}

function buildCopyableSnippet(params: {
  shortId: string;
  fingerprint: string;
  layer: string;
  severity: string;
  source: string;
  errorType: string;
  affectedDevices: number;
  occurrences: number;
  appVersion: string;
  osVersion: string;
  deviceModel: string;
  route: string;
  message: string;
  stackTrace: string;
  versions: string[];
  models: string[];
  stackLimit: number;
}): string {
  const versionsLine = params.versions.length > 0 ? params.versions.join(', ') : params.appVersion;
  const modelsLine = params.models.length > 0 ? params.models.join(', ') : params.deviceModel;
  const parts = [
    `[BUG_REPORT_ID: ${params.shortId}]`,
    `Fingerprint: ${params.fingerprint}`,
    `Layer: ${params.layer} | Severity: ${params.severity}`,
    `Source: ${params.source} | Type: ${params.errorType}`,
    `Affected Users: ${params.affectedDevices} | Occurrences: ${params.occurrences}`,
    `Latest Version: ${params.appVersion || '-'} | All Versions: ${versionsLine || '-'}`,
    `Latest Device: ${params.deviceModel || '-'} (${params.osVersion || '-'})`,
    modelsLine ? `Models: ${modelsLine}` : '',
    `Route: ${params.route || '-'}`,
    `Message: ${clipText(params.message, 600)}`,
    params.stackTrace
      ? `StackTrace:\n${clipText(params.stackTrace, params.stackLimit)}`
      : '',
  ].filter(Boolean);
  return parts.join('\n');
}

function buildAlertActionKeyboard(
  shortId: string,
  status: string,
): Array<Array<Record<string, string>>> {
  const rows: Array<Array<Record<string, string>>> = [];
  if (status === 'resolved') {
    rows.push([
      { text: '🔓 إعادة فتح', callback_data: `err_open:${shortId}` },
      { text: '🔇 تجاهل', callback_data: `err_ign:${shortId}` },
    ]);
  } else if (status === 'ignored') {
    rows.push([
      { text: '🔓 إعادة فتح', callback_data: `err_open:${shortId}` },
      { text: '✅ تم الحل', callback_data: `err_res:${shortId}` },
    ]);
  } else {
    rows.push([
      { text: '✅ تم الحل', callback_data: `err_res:${shortId}` },
      { text: '🔇 تجاهل', callback_data: `err_ign:${shortId}` },
    ]);
  }
  rows.push([
    { text: '📋 تصدير كامل للـ AI', callback_data: `err_exp:${shortId}` },
    { text: '👥 الأجهزة المتأثرة', callback_data: `err_devs:${shortId}` },
  ]);
  rows.push([
    { text: '🔄 تحديث العدد', callback_data: `err_u:${shortId}` },
    { text: '🐞 لوحة الأخطاء', callback_data: 'err_list:open:0' },
  ]);
  return rows;
}

export async function notifyErrorToTelegram(params: {
  alert: Record<string, unknown>;
  botToken: string;
  chatId: string;
}): Promise<void> {
  const { alert, botToken, chatId } = params;
  const shortId = String(alert.short_id ?? '').trim();
  if (!shortId) return;

  const reason = String(alert.notify_reason ?? 'new_error');
  const severity = String(alert.severity ?? 'error');
  const layer = String(alert.layer ?? 'service');
  const source = String(alert.source ?? 'app');
  const errorType = String(alert.error_type ?? 'UnknownError');
  const occurrences = Number(alert.occurrences_count ?? 1);
  const affectedDevices = Number(alert.affected_devices_count ?? 1);
  const regressionCount = Number(alert.regression_count ?? 0);
  const appVersion = String(alert.latest_app_version ?? '').trim();
  const osVersion = String(alert.latest_os_version ?? '').trim();
  const deviceModel = String(alert.latest_device_model ?? '').trim();
  const route = String(alert.latest_route ?? '').trim();
  const message = String(alert.message ?? '').trim();
  const stackTrace = String(alert.stack_trace ?? '').trim();
  const fingerprint = String(alert.fingerprint ?? '').trim();
  const versions = toStringArray(alert.affected_versions);
  const models = toStringArray(alert.affected_models);
  const lastSeen = formatCairoTimestamp(alert.last_seen_at ?? new Date().toISOString());

  let header = severity === 'fatal'
    ? '💥🚨 <b>عطل قاتل جديد في التطبيق!</b>'
    : '🚨 <b>خطأ جديد في التطبيق (صامت)</b>';
  if (reason === 'regression') {
    header = `🔁🚨 <b>عودة خطأ كان محلولاً (تكرار #${Math.max(1, regressionCount)})!</b>`;
  } else if (reason === 'surge') {
    header = `📈🚨 <b>تصاعد خطأ ليصل إلى ${affectedDevices} مستخدمين!</b>`;
  }

  const snippet = buildCopyableSnippet({
    shortId,
    fingerprint,
    layer,
    severity,
    source,
    errorType,
    affectedDevices,
    occurrences,
    appVersion,
    osVersion,
    deviceModel,
    route,
    message,
    stackTrace,
    versions,
    models,
    stackLimit: 1300,
  });

  const explanation = buildPlainArabicExplanation({
    source,
    layer,
    severity,
    errorType,
    route,
    message,
    stackTrace,
  });

  const text = [
    header,
    '',
    `🗣️ <b>بالبلدي إيه اللي حصل:</b> ${escapeHtml(explanation.what)}`,
    `📍 <b>فين في البرنامج:</b> ${escapeHtml(explanation.where)}`,
    `💡 <b>التأثير:</b> ${escapeHtml(explanation.impact)}`,
    '',
    `📌 <b>المصدر:</b> ${escapeHtml(source)} | ${escapeHtml(formatLayerLabel(layer))}`,
    `⚠️ <b>الخطورة:</b> ${escapeHtml(formatSeverityLabel(severity))}`,
    `👥 <b>المستخدمون المتأثرون:</b> <b>${affectedDevices}</b> | 🔁 <b>المرات:</b> <b>${occurrences}</b>`,
    `📱 <b>الجهاز والإصدار:</b> ${escapeHtml(deviceModel || 'غير محدد')} (${escapeHtml(appVersion || '-')})`,
    route ? `🧭 <b>الشاشة:</b> <code>${escapeHtml(route)}</code>` : '',
    lastSeen ? `🕒 <b>بتوقيت مصر:</b> ${escapeHtml(lastSeen)}` : '',
    '',
    '📋 <b>بيانات الخطأ (اضغط للنسخ وإرساله للمساعد الذكي):</b>',
    `<pre><code>${escapeHtml(clipText(snippet, 1950))}</code></pre>`,
  ]
    .filter(Boolean)
    .join('\n');

  await callTelegram(botToken, 'sendMessage', {
    chat_id: chatId,
    text,
    parse_mode: 'HTML',
    reply_markup: {
      inline_keyboard: buildAlertActionKeyboard(shortId, String(alert.status ?? 'open')),
    },
  });
}

export async function buildErrorsOverviewPayload(
  filter = 'open',
  page = 0,
): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
}> {
  const safePage = Math.max(0, page);
  const offset = safePage * PAGE_SIZE;

  const [openRes, resolvedRes, ignoredRes] = await Promise.all([
    supabaseRest('app_error_groups?status=eq.open&select=id,severity,affected_devices_count'),
    supabaseRest('app_error_groups?status=eq.resolved&select=id'),
    supabaseRest('app_error_groups?status=eq.ignored&select=id'),
  ]);

  const openRows = openRes.ok ? ((await openRes.json()) as Array<Record<string, unknown>>) : [];
  const resolvedRows = resolvedRes.ok ? ((await resolvedRes.json()) as Array<Record<string, unknown>>) : [];
  const ignoredRows = ignoredRes.ok ? ((await ignoredRes.json()) as Array<Record<string, unknown>>) : [];

  const openFatalCount = openRows.filter((r) => r.severity === 'fatal').length;

  let query =
    `app_error_groups?order=affected_devices_count.desc,last_seen_at.desc&limit=${PAGE_SIZE + 1}&offset=${offset}` +
    '&select=short_id,title,layer,severity,source,status,occurrences_count,affected_devices_count,latest_app_version,last_seen_at';
  let filterLabel = '🔴 الأخطاء المفتوحة';

  if (filter === 'fatal') {
    query =
      `app_error_groups?status=eq.open&or=(severity.eq.fatal,layer.eq.native_android)&order=last_seen_at.desc&limit=${PAGE_SIZE + 1}&offset=${offset}` +
      '&select=short_id,title,layer,severity,source,status,occurrences_count,affected_devices_count,latest_app_version,last_seen_at';
    filterLabel = '💥 القاتلة وأعطال Android المفتوحة';
  } else if (filter === 'resolved') {
    query =
      `app_error_groups?status=eq.resolved&order=last_seen_at.desc&limit=${PAGE_SIZE + 1}&offset=${offset}` +
      '&select=short_id,title,layer,severity,source,status,occurrences_count,affected_devices_count,latest_app_version,last_seen_at';
    filterLabel = '✅ الأخطاء المحلولة';
  } else if (filter === 'ignored') {
    query =
      `app_error_groups?status=eq.ignored&order=last_seen_at.desc&limit=${PAGE_SIZE + 1}&offset=${offset}` +
      '&select=short_id,title,layer,severity,source,status,occurrences_count,affected_devices_count,latest_app_version,last_seen_at';
    filterLabel = '🔇 الأخطاء المتجاهلة';
  } else {
    query =
      `app_error_groups?status=eq.open&order=affected_devices_count.desc,last_seen_at.desc&limit=${PAGE_SIZE + 1}&offset=${offset}` +
      '&select=short_id,title,layer,severity,source,status,occurrences_count,affected_devices_count,latest_app_version,last_seen_at';
  }

  const listRes = await supabaseRest(query);
  const rawList = listRes.ok ? ((await listRes.json()) as Array<Record<string, unknown>>) : [];
  const hasNext = rawList.length > PAGE_SIZE;
  const rows = rawList.slice(0, PAGE_SIZE);

  const lines: string[] = [
    '🐞 <b>مركز متابعة أعطال وأخطاء التطبيق الصامت</b>',
    '',
    `🔴 <b>مفتوح:</b> ${openRows.length} (منهم 💥 قاتل: ${openFatalCount})`,
    `✅ <b>تم حله:</b> ${resolvedRows.length} | 🔇 <b>متجاهَل:</b> ${ignoredRows.length}`,
    `📂 <b>العرض الحالي:</b> ${filterLabel} (صفحة ${safePage + 1})`,
    '',
  ];

  const kb: Array<Array<Record<string, string>>> = [
    [
      { text: `🔴 مفتوحة (${openRows.length})`, callback_data: 'err_list:open:0' },
      { text: `💥 قاتلة/أندرويد`, callback_data: 'err_list:fatal:0' },
    ],
    [
      { text: `✅ محلولة (${resolvedRows.length})`, callback_data: 'err_list:resolved:0' },
      { text: `🔇 متجاهلة (${ignoredRows.length})`, callback_data: 'err_list:ignored:0' },
    ],
  ];

  if (rows.length === 0) {
    lines.push('✨ ممتاز! لا توجد أخطاء مسجلة في هذا التصنيف حالياً.');
  } else {
    rows.forEach((row, idx) => {
      const sid = String(row.short_id ?? '');
      const title = clipText(row.title ?? row.source ?? 'خطأ', 55);
      const sev = row.severity === 'fatal' ? '💥' : (row.severity === 'warning' ? '⚠️' : '❌');
      const users = Number(row.affected_devices_count ?? 1);
      const occ = Number(row.occurrences_count ?? 1);
      const ver = String(row.latest_app_version ?? '').trim();
      lines.push(
        `${idx + 1}. ${sev} <b>${escapeHtml(title)}</b>`,
      );
      lines.push(
        `   👥 <b>${users}</b> مستخدم • 🔁 <b>${occ}</b> مرة${ver ? ` • v${escapeHtml(ver)}` : ''}`,
      );
      kb.push([
        {
          text: `${sev} ${idx + 1}. [${users}👥|${occ}🔁] ${clipText(row.source ?? title, 26)}`,
          callback_data: `err_u:${sid}`,
        },
      ]);
    });
  }

  const navRow: Array<Record<string, string>> = [];
  if (safePage > 0) {
    navRow.push({ text: '⬅️ السابق', callback_data: `err_list:${filter}:${safePage - 1}` });
  }
  if (hasNext) {
    navRow.push({ text: 'التالي ➡️', callback_data: `err_list:${filter}:${safePage + 1}` });
  }
  if (navRow.length > 0) {
    kb.push(navRow);
  }

  kb.push([
    { text: '🔍 بحث عن خطأ', callback_data: 'err_search:1' },
    { text: '🔄 تحديث اللوحة', callback_data: `err_list:${filter}:${safePage}` },
  ]);

  return { text: lines.join('\n'), inlineKeyboard: kb };
}

async function fetchErrorGroupByShortId(
  shortId: string,
): Promise<Record<string, unknown> | null> {
  const clean = shortId.trim();
  if (!clean) return null;
  const res = await supabaseRest(
    `app_error_groups?short_id=eq.${encodeURIComponent(clean)}&limit=1`,
  );
  if (!res.ok) return null;
  const rows = (await res.json()) as Array<Record<string, unknown>>;
  return rows[0] ?? null;
}

export async function buildErrorDetailPayload(shortId: string): Promise<{
  text: string;
  inlineKeyboard: Array<Array<Record<string, string>>>;
} | null> {
  const g = await fetchErrorGroupByShortId(shortId);
  if (!g) return null;

  const versions = toStringArray(g.affected_versions);
  const models = toStringArray(g.affected_models);
  const affected = Number(g.affected_devices_count ?? 1);
  const occurrences = Number(g.occurrences_count ?? 1);
  const status = String(g.status ?? 'open');
  const firstSeen = formatCairoTimestamp(g.first_seen_at);
  const lastSeen = formatCairoTimestamp(g.last_seen_at);
  const explanation = buildPlainArabicExplanation({
    source: String(g.source ?? ''),
    layer: String(g.layer ?? 'service'),
    severity: String(g.severity ?? 'error'),
    errorType: String(g.error_type ?? 'UnknownError'),
    route: String(g.latest_route ?? ''),
    message: String(g.sample_message ?? g.title ?? ''),
    stackTrace: String(g.sample_stack ?? ''),
  });

  const lines = [
    '🐞 <b>تفاصيل مجموعة الخطأ</b>',
    '',
    `🗣️ <b>بالبلدي إيه اللي حصل:</b> ${escapeHtml(explanation.what)}`,
    `📍 <b>فين في البرنامج:</b> ${escapeHtml(explanation.where)}`,
    `💡 <b>التأثير:</b> ${escapeHtml(explanation.impact)}`,
    '',
    `📌 <b>الحالة:</b> ${escapeHtml(formatStatusLabel(status))}`,
    `🧩 <b>الطبقة:</b> ${escapeHtml(formatLayerLabel(g.layer))}`,
    `⚠️ <b>الخطورة:</b> ${escapeHtml(formatSeverityLabel(g.severity))}`,
    `🏷️ <b>المصدر والنوع:</b> ${escapeHtml(g.source)} — <code>${escapeHtml(g.error_type)}</code>`,
    `👥 <b>عدد المتأثرين:</b> <b>${affected}</b> | 🔁 <b>مرات الحدوث:</b> <b>${occurrences}</b>`,
    Number(g.regression_count ?? 0) > 0
      ? `↩️ <b>عدد مرات العودة بعد الحل:</b> ${Number(g.regression_count)}`
      : '',
    `📦 <b>الإصدارات المصابة:</b> ${escapeHtml(versions.join('، ') || g.latest_app_version || '-')}`,
    `📱 <b>الأجهزة المصابة:</b> ${escapeHtml(models.slice(0, 6).join('، ') || g.latest_device_model || '-')}`,
    g.latest_os_version ? `🤖 <b>النظام:</b> ${escapeHtml(g.latest_os_version)}` : '',
    g.latest_route ? `🧭 <b>آخر شاشة:</b> <code>${escapeHtml(g.latest_route)}</code>` : '',
    firstSeen ? `📅 <b>أول ظهور:</b> ${escapeHtml(firstSeen)}` : '',
    lastSeen ? `🕒 <b>آخر ظهور:</b> ${escapeHtml(lastSeen)}` : '',
    '',
    '💬 <b>الرسالة المختصرة:</b>',
    `<pre><code>${escapeHtml(clipText(g.sample_message || g.title, 700))}</code></pre>`,
    g.sample_stack
      ? `📜 <b>بداية الـ Stack Trace:</b>\n<pre><code>${escapeHtml(clipText(g.sample_stack, 900))}</code></pre>`
      : '',
  ].filter(Boolean);

  return {
    text: lines.join('\n'),
    inlineKeyboard: buildAlertActionKeyboard(String(g.short_id ?? shortId), status),
  };
}

export async function handleErrorsCallback(params: {
  action: string;
  targetId: string;
  callbackId: string;
  messageId: unknown;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { action, targetId, callbackId, messageId, botToken, allowedChatId } = params;

  if (action === 'err_list') {
    const parts = targetId.split(':');
    const filter = parts[0] || 'open';
    const page = Number(parts[1] ?? '0') || 0;
    const panel = await buildErrorsOverviewPayload(filter, page);
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم تحديث لوحة الأخطاء 🔄',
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

  if (action === 'err_u') {
    const card = await buildErrorDetailPayload(targetId);
    if (!card) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'لم يتم العثور على هذا الخطأ.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم تحديث بيانات الخطأ ✅',
    });
    if (messageId != null) {
      await callTelegram(botToken, 'editMessageText', {
        chat_id: allowedChatId,
        message_id: messageId,
        text: card.text,
        parse_mode: 'HTML',
        reply_markup: { inline_keyboard: card.inlineKeyboard },
      });
    }
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'err_res' || action === 'err_ign' || action === 'err_open') {
    const nextStatus =
      action === 'err_res' ? 'resolved' : action === 'err_ign' ? 'ignored' : 'open';
    const patchBody: Record<string, unknown> = {
      status: nextStatus,
      updated_at: new Date().toISOString(),
      resolved_at: nextStatus === 'resolved' ? new Date().toISOString() : null,
    };
    const res = await supabaseRest(
      `app_error_groups?short_id=eq.${encodeURIComponent(targetId)}`,
      {
        method: 'PATCH',
        headers: { Prefer: 'return=representation' },
        body: JSON.stringify(patchBody),
      },
    );
    if (!res.ok) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'تعذر تحديث حالة الخطأ.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: false }), { status: 500 });
    }
    const toast =
      nextStatus === 'resolved'
        ? 'تم تحديد الخطأ كمحلول ✅ (سيصلك تنبيه إذا عاد)'
        : nextStatus === 'ignored'
          ? 'تم تجاهل الخطأ 🔇'
          : 'تمت إعادة فتح الخطأ 🔴';
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: toast,
    });
    const card = await buildErrorDetailPayload(targetId);
    if (card && messageId != null) {
      await callTelegram(botToken, 'editMessageText', {
        chat_id: allowedChatId,
        message_id: messageId,
        text: card.text,
        parse_mode: 'HTML',
        reply_markup: { inline_keyboard: card.inlineKeyboard },
      });
    }
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'err_devs') {
    const g = await fetchErrorGroupByShortId(targetId);
    if (!g) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'الخطأ غير موجود.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const groupId = String(g.id ?? '');
    const devRes = await supabaseRest(
      `app_error_affected_devices?group_id=eq.${encodeURIComponent(groupId)}&order=last_seen_at.desc&limit=15&select=device_id,user_id,device_model,os_version,app_version,occurrences_count,last_seen_at`,
    );
    const devRows = devRes.ok ? ((await devRes.json()) as Array<Record<string, unknown>>) : [];
    const lines: string[] = [
      `👥 <b>الأجهزة المتأثرة (${Number(g.affected_devices_count ?? devRows.length)})</b>`,
      `🏷️ <b>الخطأ:</b> ${escapeHtml(clipText(g.title ?? g.source, 90))}`,
      '',
    ];
    if (devRows.length === 0) {
      lines.push('لا توجد سجلات أجهزة.');
    } else {
      devRows.forEach((d, idx) => {
        const model = String(d.device_model ?? 'غير معروف');
        const os = String(d.os_version ?? '');
        const ver = String(d.app_version ?? '');
        const occ = Number(d.occurrences_count ?? 1);
        const uid = String(d.user_id ?? '').trim();
        const ts = formatCairoTimestamp(d.last_seen_at);
        lines.push(
          `${idx + 1}. 📱 <b>${escapeHtml(model)}</b> (${escapeHtml(os || '-')}) • v${escapeHtml(ver || '-')}`,
        );
        lines.push(
          `   🔁 ${occ} مرة • ${uid ? 'حساب Google مسجل' : 'ضيف'}${ts ? ` • ${escapeHtml(ts)}` : ''}`,
        );
      });
    }
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
    });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: lines.join('\n'),
      parse_mode: 'HTML',
      reply_markup: {
        inline_keyboard: [[{ text: '🔙 بطاقة الخطأ', callback_data: `err_u:${targetId}` }]],
      },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'err_exp') {
    const g = await fetchErrorGroupByShortId(targetId);
    if (!g) {
      await callTelegram(botToken, 'answerCallbackQuery', {
        callback_query_id: callbackId,
        text: 'لم يتم العثور على الخطأ.',
        show_alert: true,
      });
      return new Response(JSON.stringify({ ok: true }));
    }
    const groupId = String(g.id ?? '');
    const evtRes = await supabaseRest(
      `app_error_events?group_id=eq.${encodeURIComponent(groupId)}&order=occurred_at.desc&limit=1&select=app_version,os_version,device_model,route,message,stack_trace,context,occurred_at`,
    );
    const evts = evtRes.ok ? ((await evtRes.json()) as Array<Record<string, unknown>>) : [];
    const latestEvt = evts[0] ?? {};

    const fullSnippet = [
      buildCopyableSnippet({
        shortId: String(g.short_id ?? targetId),
        fingerprint: String(g.fingerprint ?? ''),
        layer: String(g.layer ?? ''),
        severity: String(g.severity ?? ''),
        source: String(g.source ?? ''),
        errorType: String(g.error_type ?? ''),
        affectedDevices: Number(g.affected_devices_count ?? 1),
        occurrences: Number(g.occurrences_count ?? 1),
        appVersion: String(latestEvt.app_version ?? g.latest_app_version ?? ''),
        osVersion: String(latestEvt.os_version ?? g.latest_os_version ?? ''),
        deviceModel: String(latestEvt.device_model ?? g.latest_device_model ?? ''),
        route: String(latestEvt.route ?? g.latest_route ?? ''),
        message: String(latestEvt.message ?? g.sample_message ?? ''),
        stackTrace: String(latestEvt.stack_trace ?? g.sample_stack ?? ''),
        versions: toStringArray(g.affected_versions),
        models: toStringArray(g.affected_models),
        stackLimit: 3200,
      }),
      latestEvt.context && Object.keys(latestEvt.context as Record<string, unknown>).length > 0
        ? `Context: ${JSON.stringify(latestEvt.context)}`
        : '',
    ]
      .filter(Boolean)
      .join('\n');

    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'تم تجهيز التقرير الكامل للنسخ 📋',
    });

    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `📋 <b>تقرير كامل جاهز للنسخ وإرساله للمساعد الذكي:</b>\n\n<pre><code>${escapeHtml(clipText(fullSnippet, 3600))}</code></pre>`,
      parse_mode: 'HTML',
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (action === 'err_search') {
    await callTelegram(botToken, 'answerCallbackQuery', {
      callback_query_id: callbackId,
      text: 'اكتب كلمة البحث أو كود الخطأ في الرد 🔍',
    });
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: '🔍 <b>البحث في سجل الأخطاء</b>\nاكتب اسم الخدمة أو كلمة من رسالة الخطأ أو كود التقرير للبحث:\n\n#err_search',
      parse_mode: 'HTML',
      reply_markup: {
        force_reply: true,
        selective: true,
        input_field_placeholder: 'مثلاً: Adhan أو Backup أو DhikrGarden...',
      },
    });
    return new Response(JSON.stringify({ ok: true }), {
      headers: { 'Content-Type': 'application/json' },
    });
  }

  return new Response(JSON.stringify({ ok: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
}

export async function handleErrorsReply(params: {
  text: string;
  replyText: string;
  botToken: string;
  allowedChatId: string;
}): Promise<Response> {
  const { text, replyText, botToken, allowedChatId } = params;
  if (!replyText.includes('#err_search')) {
    return new Response(JSON.stringify({ ok: true }));
  }
  const q = text.trim();
  if (q.length < 2) {
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: '⚠️ يرجى كتابة كلمتين أو حرفين على الأقل للبحث.',
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const encoded = encodeURIComponent(q);
  const res = await supabaseRest(
    `app_error_groups?or=(title.ilike.*${encoded}*,source.ilike.*${encoded}*,error_type.ilike.*${encoded}*,sample_message.ilike.*${encoded}*)&order=last_seen_at.desc&limit=10&select=short_id,title,source,severity,status,affected_devices_count,occurrences_count`,
  );
  const rows = res.ok ? ((await res.json()) as Array<Record<string, unknown>>) : [];

  if (rows.length === 0) {
    await callTelegram(botToken, 'sendMessage', {
      chat_id: allowedChatId,
      text: `🔍 لم يتم العثور على أخطاء مطابقة لـ «${escapeHtml(q)}».`,
      parse_mode: 'HTML',
    });
    return new Response(JSON.stringify({ ok: true }));
  }

  const lines: string[] = [`🔍 <b>نتائج البحث عن:</b> ${escapeHtml(q)}`, ''];
  const kb: Array<Array<Record<string, string>>> = [];

  rows.forEach((r, idx) => {
    const sid = String(r.short_id ?? '');
    const users = Number(r.affected_devices_count ?? 1);
    const occ = Number(r.occurrences_count ?? 1);
    lines.push(
      `${idx + 1}. ${escapeHtml(formatStatusLabel(r.status))} — <b>${escapeHtml(clipText(r.title ?? r.source, 60))}</b> (👥${users} | 🔁${occ})`,
    );
    kb.push([
      {
        text: `🐞 ${idx + 1}. ${clipText(r.source ?? r.title, 28)} (${users}👥)`,
        callback_data: `err_u:${sid}`,
      },
    ]);
  });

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
