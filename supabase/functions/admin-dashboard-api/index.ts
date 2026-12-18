const TELEGRAM_API = 'https://api.telegram.org/bot';

const CORS_HEADERS: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type, x-admin-token',
};

const VALID_ROUTES = new Set([
  'none',
  'friday_sunan',
  'surah_kahf',
  'surah_mulk',
  'quran',
  'tasbeeh',
  'community',
  'adhkar_morning',
  'adhkar_evening',
  'athkar_auto_morning',
  'athkar_auto_evening',
  'radio',
  'happiness_jar',
  'qibla',
  'statistics',
  'services',
  'settings',
  'settings_account',
  'dhikr_garden',
  'videos',
]);

const TAB_COLUMNS = new Set([
  'show_ibadat',
  'show_services',
  'show_community',
  'show_garden',
  'show_videos',
]);

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function jsonResponse(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS_HEADERS,
      'Content-Type': 'application/json; charset=utf-8',
    },
  });
}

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

async function sha256Hex(value: string): Promise<string> {
  const data = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest('SHA-256', data);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

function generateOtpCode(): string {
  const arr = new Uint32Array(1);
  crypto.getRandomValues(arr);
  return String(100000 + (arr[0] % 900000));
}

function generateSessionToken(): string {
  const bytes = new Uint8Array(32);
  crypto.getRandomValues(bytes);
  return Array.from(bytes)
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

function sanitizeSearch(raw: unknown): string {
  return String(raw ?? '')
    .trim()
    .replace(/[(),*"'\\]/g, ' ')
    .replace(/\s+/g, ' ')
    .slice(0, 80);
}

function isUuid(value: unknown): value is string {
  return typeof value === 'string' && UUID_RE.test(value.trim());
}

function getClientIp(req: Request): string {
  const forwarded = req.headers.get('x-forwarded-for') ?? '';
  if (forwarded) {
    return forwarded.split(',')[0]?.trim().slice(0, 64) || 'unknown';
  }
  return (req.headers.get('cf-connecting-ip') ?? 'unknown').trim().slice(0, 64);
}

function formatCairoNow(): string {
  try {
    return new Intl.DateTimeFormat('en-GB', {
      timeZone: 'Africa/Cairo',
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
      hour12: true,
    }).format(new Date());
  } catch (_) {
    return new Date().toISOString();
  }
}

function getCurrentUtcIsoWeekKey(): string {
  const d = new Date();
  const utc = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()));
  const dayNum = utc.getUTCDay() || 7;
  utc.setUTCDate(utc.getUTCDate() + 4 - dayNum);
  const yearStart = new Date(Date.UTC(utc.getUTCFullYear(), 0, 1));
  const weekNo = Math.ceil(((utc.getTime() - yearStart.getTime()) / 86400000 + 1) / 7);
  return `${utc.getUTCFullYear()}-W${String(weekNo).padStart(2, '0')}`;
}

async function supabaseRest(path: string, init: RequestInit = {}): Promise<Response> {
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

async function supabaseExactCount(path: string): Promise<number> {
  const sep = path.includes('?') ? '&' : '?';
  const res = await supabaseRest(`${path}${sep}select=*&limit=1`, {
    method: 'HEAD',
    headers: { Prefer: 'count=exact' },
  });
  if (!res.ok) return 0;
  const contentRange = res.headers.get('content-range') ?? '';
  const totalPart = contentRange.split('/')[1] ?? '0';
  const parsed = Number.parseInt(totalPart, 10);
  return Number.isFinite(parsed) ? parsed : 0;
}

async function sendTelegramMessage(text: string): Promise<boolean> {
  const botToken = Deno.env.get('TELEGRAM_BOT_TOKEN') ?? '';
  const chatId = Deno.env.get('TELEGRAM_CHAT_ID') ?? '';
  if (!botToken || !chatId) return false;
  try {
    const res = await fetch(`${TELEGRAM_API}${botToken}/sendMessage`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        chat_id: chatId,
        text,
        parse_mode: 'HTML',
      }),
    });
    return res.ok;
  } catch (_) {
    return false;
  }
}

async function handleRequestOtp(req: Request): Promise<Response> {
  const now = Date.now();
  const oneMinAgo = new Date(now - 60 * 1000).toISOString();
  const fifteenMinAgo = new Date(now - 15 * 60 * 1000).toISOString();

  const recentRes = await supabaseRest(
    `admin_dashboard_otps?created_at=gte.${encodeURIComponent(fifteenMinAgo)}&order=created_at.desc&limit=10&select=id,created_at`,
  );
  if (recentRes.ok) {
    const recentRows = (await recentRes.json()) as Array<Record<string, unknown>>;
    if (recentRows.length >= 6) {
      return jsonResponse(
        {
          ok: false,
          error: 'تم تجاوز الحد المسموح لطلبات الرموز. انتظر قليلاً ثم حاول مجدداً.',
        },
        429,
      );
    }
    const latestCreated = String(recentRows[0]?.created_at ?? '');
    if (latestCreated && latestCreated >= oneMinAgo) {
      return jsonResponse(
        {
          ok: false,
          error: 'يرجى الانتظار دقيقة واحدة قبل طلب رمز جديد على تليجرام.',
        },
        429,
      );
    }
  }

  try {
    await supabaseRest('rpc/cleanup_admin_dashboard_auth', { method: 'POST', body: '{}' });
  } catch (_) {}

  const nowIso = new Date(now).toISOString();
  await supabaseRest('admin_dashboard_otps?consumed_at=is.null', {
    method: 'PATCH',
    body: JSON.stringify({ consumed_at: nowIso }),
  });

  const otpCode = generateOtpCode();
  const codeHash = await sha256Hex(otpCode);
  const expiresAt = new Date(now + 5 * 60 * 1000).toISOString();
  const sourceIp = getClientIp(req);

  const insertRes = await supabaseRest('admin_dashboard_otps', {
    method: 'POST',
    body: JSON.stringify({
      code_hash: codeHash,
      source_ip: sourceIp,
      attempts: 0,
      max_attempts: 5,
      expires_at: expiresAt,
    }),
  });

  if (!insertRes.ok) {
    return jsonResponse(
      { ok: false, error: 'تعذر إنشاء رمز التحقق في قاعدة البيانات.' },
      500,
    );
  }

  const tgText = [
    '🔐 <b>رمز الدخول للوحة إدارة رفيق المسلم</b>',
    '',
    `🔢 الرمز (اضغط للنسخ): <code>${otpCode}</code>`,
    `⏱️ الصلاحية: <b>5 دقائق</b>`,
    `🌐 المصدر: <code>${escapeHtml(sourceIp)}</code>`,
    `🕒 التوقيت: ${escapeHtml(formatCairoNow())}`,
  ].join('\n');

  const sent = await sendTelegramMessage(tgText);
  if (!sent) {
    return jsonResponse(
      { ok: false, error: 'تعذر إرسال رمز الدخول إلى تليجرام. تأكد من إعدادات البوت.' },
      500,
    );
  }

  return jsonResponse({
    ok: true,
    expiresInSeconds: 300,
    message: 'تم إرسال رمز التحقق إلى حسابك على تليجرام.',
  });
}

async function handleVerifyOtp(req: Request, body: Record<string, unknown>): Promise<Response> {
  const code = String(body.code ?? '').trim();
  if (!/^\d{6}$/.test(code)) {
    return jsonResponse(
      { ok: false, error: 'يجب إدخال رمز تحقق مكوّن من 6 أرقام.' },
      400,
    );
  }

  const nowIso = new Date().toISOString();
  const activeRes = await supabaseRest(
    `admin_dashboard_otps?consumed_at=is.null&expires_at=gt.${encodeURIComponent(nowIso)}&order=created_at.desc&limit=1&select=id,code_hash,attempts,max_attempts`,
  );
  if (!activeRes.ok) {
    return jsonResponse({ ok: false, error: 'تعذر التحقق من الرمز.' }, 500);
  }

  const rows = (await activeRes.json()) as Array<Record<string, unknown>>;
  const otpRow = rows[0];
  if (!otpRow) {
    return jsonResponse(
      { ok: false, error: 'لا يوجد رمز نشط أو انتهت صلاحيته. اطلب رمزاً جديداً.' },
      401,
    );
  }

  const otpId = String(otpRow.id);
  const storedHash = String(otpRow.code_hash ?? '');
  const attempts = Number(otpRow.attempts ?? 0);
  const maxAttempts = Number(otpRow.max_attempts ?? 5);
  const inputHash = await sha256Hex(code);

  if (!timingSafeEqual(inputHash, storedHash)) {
    const nextAttempts = attempts + 1;
    const exhausted = nextAttempts >= maxAttempts;
    await supabaseRest(`admin_dashboard_otps?id=eq.${encodeURIComponent(otpId)}`, {
      method: 'PATCH',
      body: JSON.stringify({
        attempts: nextAttempts,
        ...(exhausted ? { consumed_at: nowIso } : {}),
      }),
    });

    if (exhausted) {
      await sendTelegramMessage(
        [
          '⚠️ <b>تنبيه أمان — لوحة الإدارة</b>',
          'تم استنفاد محاولات إدخال رمز OTP بشكل خاطئ وتم إلغاء الرمز.',
          `🌐 المصدر: <code>${escapeHtml(getClientIp(req))}</code>`,
          `🕒 التوقيت: ${escapeHtml(formatCairoNow())}`,
        ].join('\n'),
      );
      return jsonResponse(
        {
          ok: false,
          error: 'تم استنفاد المحاولات الخاطئة وإلغاء الرمز. اطلب رمزاً جديداً.',
        },
        401,
      );
    }

    return jsonResponse(
      {
        ok: false,
        error: `رمز غير صحيح. المحاولات المتبقية: ${maxAttempts - nextAttempts}`,
      },
      401,
    );
  }

  await supabaseRest(`admin_dashboard_otps?id=eq.${encodeURIComponent(otpId)}`, {
    method: 'PATCH',
    body: JSON.stringify({
      attempts: attempts + 1,
      consumed_at: nowIso,
    }),
  });

  const rawToken = generateSessionToken();
  const tokenHash = await sha256Hex(rawToken);
  const expiresAt = new Date(Date.now() + 12 * 60 * 60 * 1000).toISOString();

  const sessionRes = await supabaseRest('admin_dashboard_sessions', {
    method: 'POST',
    body: JSON.stringify({
      token_hash: tokenHash,
      expires_at: expiresAt,
      last_used_at: nowIso,
    }),
  });

  if (!sessionRes.ok) {
    return jsonResponse({ ok: false, error: 'تعذر إنشاء جلسة الدخول.' }, 500);
  }

  sendTelegramMessage(
    [
      '✅ <b>تم فتح لوحة إدارة رفيق المسلم</b>',
      `🌐 المصدر: <code>${escapeHtml(getClientIp(req))}</code>`,
      `🕒 التوقيت: ${escapeHtml(formatCairoNow())}`,
    ].join('\n'),
  ).catch(() => {});

  return jsonResponse({
    ok: true,
    token: rawToken,
    expiresAt,
  });
}

async function requireAdminSession(req: Request): Promise<{ id: string } | null> {
  const token = (req.headers.get('x-admin-token') ?? '').trim();
  if (token.length < 32) return null;

  const tokenHash = await sha256Hex(token);
  const nowIso = new Date().toISOString();
  const res = await supabaseRest(
    `admin_dashboard_sessions?token_hash=eq.${encodeURIComponent(tokenHash)}&revoked_at=is.null&expires_at=gt.${encodeURIComponent(nowIso)}&limit=1&select=id`,
  );
  if (!res.ok) return null;

  const rows = (await res.json()) as Array<Record<string, unknown>>;
  const session = rows[0];
  if (!session?.id) return null;

  supabaseRest(`admin_dashboard_sessions?id=eq.${encodeURIComponent(String(session.id))}`, {
    method: 'PATCH',
    body: JSON.stringify({ last_used_at: nowIso }),
  }).catch(() => {});

  return { id: String(session.id) };
}

async function handleOverview(): Promise<Response> {
  const nowIso = new Date().toISOString();
  const [
    errorsOpen,
    errorsFatal,
    gardensTotal,
    gardensBanned,
    communityPending,
    communityReports,
    notificationsActive,
    circlesActive,
    circleBansActive,
    tabsRes,
    recentErrorsRes,
    recentPendingRes,
  ] = await Promise.all([
    supabaseExactCount('app_error_groups?status=eq.open'),
    supabaseExactCount('app_error_groups?status=eq.open&severity=eq.fatal'),
    supabaseExactCount('user_dhikr_gardens'),
    supabaseExactCount(
      `user_dhikr_gardens?or=(is_permanently_banned.eq.true,spam_ban_until.gt.${encodeURIComponent(nowIso)})`,
    ),
    supabaseExactCount('community_posts?status=eq.pending&deleted_at=is.null'),
    supabaseExactCount('community_post_reports'),
    supabaseExactCount('app_notifications?is_active=eq.true'),
    supabaseExactCount('shared_dhikr_circles?is_active=eq.true'),
    supabaseExactCount(
      `shared_dhikr_circle_bans?or=(is_permanently_banned.eq.true,spam_ban_until.gt.${encodeURIComponent(nowIso)})`,
    ),
    supabaseRest(
      'app_navigation_settings?id=eq.1&select=show_ibadat,show_services,show_community,show_garden,show_videos,updated_at&limit=1',
    ),
    supabaseRest(
      'app_error_groups?status=eq.open&order=last_seen_at.desc&limit=5&select=id,severity,source,error_type,title,occurrences_count,affected_devices_count,latest_app_version,last_seen_at',
    ),
    supabaseRest(
      'community_posts?status=eq.pending&deleted_at=is.null&order=created_at.desc&limit=5&select=id,author_name,category,content,created_at',
    ),
  ]);

  const tabsRows = tabsRes.ok ? ((await tabsRes.json()) as Array<Record<string, unknown>>) : [];
  const recentErrors = recentErrorsRes.ok
    ? ((await recentErrorsRes.json()) as Array<Record<string, unknown>>)
    : [];
  const recentPending = recentPendingRes.ok
    ? ((await recentPendingRes.json()) as Array<Record<string, unknown>>)
    : [];

  return jsonResponse({
    ok: true,
    stats: {
      errorsOpen,
      errorsFatal,
      gardensTotal,
      gardensBanned,
      communityPending,
      communityReports,
      notificationsActive,
      circlesActive,
      circleBansActive,
    },
    tabs: tabsRows[0] ?? null,
    recentErrors,
    recentPending,
  });
}

async function handleListErrors(body: Record<string, unknown>): Promise<Response> {
  const status = String(body.status ?? 'open');
  const severity = String(body.severity ?? 'all');
  const search = sanitizeSearch(body.search);
  const limit = Math.min(50, Math.max(5, Number(body.limit ?? 30) || 30));
  const offset = Math.max(0, Number(body.offset ?? 0) || 0);

  const filters: string[] = [];
  if (status !== 'all' && ['open', 'resolved', 'ignored'].includes(status)) {
    filters.push(`status=eq.${status}`);
  }
  if (severity !== 'all' && ['fatal', 'error', 'warning'].includes(severity)) {
    filters.push(`severity=eq.${severity}`);
  }
  if (search.length >= 2) {
    const pattern = `*${search}*`;
    filters.push(
      `or=(title.ilike.${encodeURIComponent(pattern)},source.ilike.${encodeURIComponent(pattern)},error_type.ilike.${encodeURIComponent(pattern)},sample_message.ilike.${encodeURIComponent(pattern)})`,
    );
  }

  const filterQuery = filters.length > 0 ? `${filters.join('&')}&` : '';
  const selectCols =
    'id,short_id,fingerprint,layer,severity,source,error_type,title,sample_message,sample_stack,status,occurrences_count,affected_devices_count,affected_versions,affected_models,latest_app_version,latest_os_version,latest_device_model,latest_route,regression_count,first_seen_at,last_seen_at';

  const res = await supabaseRest(
    `app_error_groups?${filterQuery}order=last_seen_at.desc&limit=${limit}&offset=${offset}&select=${selectCols}`,
    { headers: { Prefer: 'count=exact' } },
  );
  if (!res.ok) {
    return jsonResponse({ ok: false, error: 'تعذر تحميل سجل الأخطاء.' }, 500);
  }

  const items = (await res.json()) as Array<Record<string, unknown>>;
  const contentRange = res.headers.get('content-range') ?? '';
  const total = Number.parseInt(contentRange.split('/')[1] ?? String(items.length), 10) || items.length;

  return jsonResponse({ ok: true, items, total });
}

async function handleErrorDetail(body: Record<string, unknown>): Promise<Response> {
  const groupId = body.groupId;
  if (!isUuid(groupId)) {
    return jsonResponse({ ok: false, error: 'معرف الخطأ غير صالح.' }, 400);
  }

  const [groupRes, eventsRes, devicesRes] = await Promise.all([
    supabaseRest(`app_error_groups?id=eq.${groupId}&limit=1&select=*`),
    supabaseRest(
      `app_error_events?group_id=eq.${groupId}&order=occurred_at.desc&limit=5&select=id,device_id,app_version,os_version,device_model,route,message,stack_trace,occurred_at`,
    ),
    supabaseRest(
      `app_error_affected_devices?group_id=eq.${groupId}&order=last_seen_at.desc&limit=10&select=device_key,device_model,os_version,app_version,occurrences_count,last_seen_at`,
    ),
  ]);

  const groups = groupRes.ok ? ((await groupRes.json()) as Array<Record<string, unknown>>) : [];
  if (!groups[0]) {
    return jsonResponse({ ok: false, error: 'لم يتم العثور على مجموعة الخطأ.' }, 404);
  }

  const events = eventsRes.ok ? ((await eventsRes.json()) as Array<Record<string, unknown>>) : [];
  const devices = devicesRes.ok ? ((await devicesRes.json()) as Array<Record<string, unknown>>) : [];

  return jsonResponse({ ok: true, group: groups[0], events, devices });
}

async function handleUpdateErrorStatus(body: Record<string, unknown>): Promise<Response> {
  const groupId = body.groupId;
  const status = String(body.status ?? '');
  if (!isUuid(groupId) || !['open', 'resolved', 'ignored'].includes(status)) {
    return jsonResponse({ ok: false, error: 'بيانات تحديث الحالة غير صالحة.' }, 400);
  }

  const nowIso = new Date().toISOString();
  const res = await supabaseRest(`app_error_groups?id=eq.${groupId}`, {
    method: 'PATCH',
    headers: { Prefer: 'return=representation' },
    body: JSON.stringify({
      status,
      resolved_at: status === 'resolved' ? nowIso : null,
      updated_at: nowIso,
    }),
  });
  if (!res.ok) {
    return jsonResponse({ ok: false, error: 'تعذر تحديث حالة الخطأ.' }, 500);
  }
  const rows = (await res.json()) as Array<Record<string, unknown>>;
  return jsonResponse({ ok: true, item: rows[0] ?? null });
}

async function fetchVerificationMap(userIds: string[]): Promise<Map<string, Record<string, unknown>>> {
  const map = new Map<string, Record<string, unknown>>();
  const cleanIds = Array.from(new Set(userIds.filter((id) => isUuid(id))));
  if (cleanIds.length === 0) return map;

  const res = await supabaseRest(
    `user_verification_records?user_id=in.(${cleanIds.join(',')})&select=user_id,email,badge_override`,
  );
  if (!res.ok) return map;
  const rows = (await res.json()) as Array<Record<string, unknown>>;
  for (const r of rows) {
    const uid = String(r.user_id ?? '');
    if (uid) map.set(uid, r);
  }
  return map;
}

async function handleListGardens(body: Record<string, unknown>): Promise<Response> {
  const filter = String(body.filter ?? 'all_time');
  const search = sanitizeSearch(body.search);
  const limit = Math.min(50, Math.max(5, Number(body.limit ?? 30) || 30));
  const offset = Math.max(0, Number(body.offset ?? 0) || 0);
  const nowIso = new Date().toISOString();

  const filters: string[] = [];
  if (filter === 'shadow') {
    filters.push('is_shadow_hidden_by_admin=eq.true');
  } else if (filter === 'hidden') {
    filters.push('is_hidden_by_admin=eq.true');
  } else if (filter === 'banned') {
    filters.push(
      `or=(is_permanently_banned.eq.true,spam_ban_until.gt.${encodeURIComponent(nowIso)})`,
    );
  }

  if (search.length >= 2) {
    if (isUuid(search)) {
      filters.push(`user_id=eq.${search.trim()}`);
    } else {
      const pattern = `*${search}*`;
      const verRes = await supabaseRest(
        `user_verification_records?or=(email.ilike.${encodeURIComponent(pattern)},display_name.ilike.${encodeURIComponent(pattern)})&limit=20&select=user_id`,
      );
      const matchedUids = verRes.ok
        ? ((await verRes.json()) as Array<Record<string, unknown>>)
            .map((r) => String(r.user_id ?? ''))
            .filter((id) => isUuid(id))
        : [];
      if (matchedUids.length > 0) {
        filters.push(
          `or=(display_name.ilike.${encodeURIComponent(pattern)},user_id.in.(${matchedUids.join(',')}))`,
        );
      } else {
        filters.push(`display_name=ilike.${encodeURIComponent(pattern)}`);
      }
    }
  }

  let orderClause = 'total_score.desc,updated_at.desc';
  if (filter === 'weekly') {
    orderClause = 'weekly_points.desc,total_score.desc';
  } else if (filter === 'palaces') {
    orderClause = 'palaces_count.desc,total_score.desc';
  } else if (filter === 'banned') {
    orderClause = 'is_permanently_banned.desc,spam_ban_until.desc';
  } else if (filter === 'shadow' || filter === 'hidden') {
    orderClause = 'updated_at.desc';
  }

  const filterQuery = filters.length > 0 ? `${filters.join('&')}&` : '';
  const selectCols =
    'user_id,display_name,intention_banner,is_public,is_hidden_by_admin,is_shadow_hidden_by_admin,palms_count,trees_count,salawat_roses_count,treasures_count,palaces_count,rawatib_palaces_count,morning_evening_completions,challenge_rivers_count,kahf_completions_count,night_lanterns_count,total_score,weekly_points,week_key,blessings_count,spam_ban_until,spam_ban_count,spam_ban_stage,is_permanently_banned,last_ban_duration_minutes,last_ban_reason,updated_at';

  const res = await supabaseRest(
    `user_dhikr_gardens?${filterQuery}order=${orderClause}&limit=${limit}&offset=${offset}&select=${selectCols}`,
    { headers: { Prefer: 'count=exact' } },
  );
  if (!res.ok) {
    return jsonResponse({ ok: false, error: 'تعذر تحميل بيانات بستان الذاكرين.' }, 500);
  }

  const rows = (await res.json()) as Array<Record<string, unknown>>;
  const verMap = await fetchVerificationMap(rows.map((r) => String(r.user_id ?? '')));
  const curWeek = getCurrentUtcIsoWeekKey();

  const items = rows.map((r) => {
    const uid = String(r.user_id ?? '');
    const ver = verMap.get(uid);
    return {
      ...r,
      email: String(ver?.email ?? ''),
      badge_status: String(ver?.badge_override ?? 'none'),
      effective_weekly_points:
        String(r.week_key ?? '') === curWeek ? Number(r.weekly_points ?? 0) : 0,
    };
  });

  const contentRange = res.headers.get('content-range') ?? '';
  const total = Number.parseInt(contentRange.split('/')[1] ?? String(items.length), 10) || items.length;

  return jsonResponse({ ok: true, items, total });
}

function computeGardenTotalScore(row: Record<string, number>): number {
  return (
    Math.max(0, row.palms_count) +
    Math.max(0, row.trees_count) +
    Math.max(0, row.salawat_roses_count) +
    Math.max(0, row.treasures_count) +
    Math.max(0, row.palaces_count) * 15 +
    Math.max(0, row.morning_evening_completions) * 5 +
    Math.max(0, row.night_lanterns_count) * 5 +
    Math.max(0, row.kahf_completions_count) * 10
  );
}

async function handleGardenAction(body: Record<string, unknown>): Promise<Response> {
  const userId = body.userId;
  const subAction = String(body.subAction ?? '');
  if (!isUuid(userId)) {
    return jsonResponse({ ok: false, error: 'معرف المستخدم غير صالح.' }, 400);
  }

  const rowRes = await supabaseRest(
    `user_dhikr_gardens?user_id=eq.${userId}&limit=1&select=*`,
  );
  if (!rowRes.ok) {
    return jsonResponse({ ok: false, error: 'تعذر قراءة سجل المستخدم.' }, 500);
  }
  const rows = (await rowRes.json()) as Array<Record<string, unknown>>;
  const current = rows[0];
  if (!current) {
    return jsonResponse({ ok: false, error: 'لا يوجد بستان لهذا المستخدم.' }, 404);
  }

  const nowIso = new Date().toISOString();
  let patch: Record<string, unknown> = { updated_at: nowIso };
  let needsReconcile = false;

  if (subAction === 'adjust_element') {
    const element = String(body.element ?? '');
    const rawDelta = Number.parseInt(String(body.delta ?? 0), 10);
    if (!Number.isFinite(rawDelta) || rawDelta === 0) {
      return jsonResponse({ ok: false, error: 'قيمة التعديل غير صالحة.' }, 400);
    }
    const delta = Math.max(-1000, Math.min(1000, rawDelta));

    const counts: Record<string, number> = {
      palms_count: Number(current.palms_count ?? 0),
      trees_count: Number(current.trees_count ?? 0),
      salawat_roses_count: Number(current.salawat_roses_count ?? 0),
      treasures_count: Number(current.treasures_count ?? 0),
      palaces_count: Number(current.palaces_count ?? 0),
      morning_evening_completions: Number(current.morning_evening_completions ?? 0),
      challenge_rivers_count: Number(current.challenge_rivers_count ?? 0),
      night_lanterns_count: Number(current.night_lanterns_count ?? 0),
      kahf_completions_count: Number(current.kahf_completions_count ?? 0),
    };

    const columnMap: Record<string, string> = {
      palms: 'palms_count',
      trees: 'trees_count',
      roses: 'salawat_roses_count',
      treasures: 'treasures_count',
      palaces: 'palaces_count',
      rivers: 'morning_evening_completions',
      lanterns: 'night_lanterns_count',
      kahf: 'kahf_completions_count',
    };

    if (element === 'challenge_rivers') {
      const nextChallengeRivers = Math.max(0, counts.challenge_rivers_count + delta);
      const effectiveDelta = nextChallengeRivers - counts.challenge_rivers_count;
      counts.challenge_rivers_count = nextChallengeRivers;
      counts.morning_evening_completions = Math.max(
        nextChallengeRivers,
        counts.morning_evening_completions + effectiveDelta,
      );
      patch.challenge_rivers_count = counts.challenge_rivers_count;
      patch.morning_evening_completions = counts.morning_evening_completions;
    } else if (columnMap[element]) {
      const col = columnMap[element];
      counts[col] = Math.max(0, counts[col] + delta);
      patch[col] = counts[col];
      if (
        col === 'morning_evening_completions' &&
        counts.challenge_rivers_count > counts.morning_evening_completions
      ) {
        counts.challenge_rivers_count = counts.morning_evening_completions;
        patch.challenge_rivers_count = counts.challenge_rivers_count;
      }
    } else {
      return jsonResponse({ ok: false, error: 'عنصر البستان غير معروف.' }, 400);
    }

    const oldScore = Number(current.total_score ?? 0);
    const nextScore = computeGardenTotalScore(counts);
    const scoreDiff = nextScore - oldScore;
    const curWeek = getCurrentUtcIsoWeekKey();
    const prevWeekly =
      String(current.week_key ?? '') === curWeek ? Number(current.weekly_points ?? 0) : 0;

    patch.total_score = nextScore;
    patch.weekly_points = Math.max(0, prevWeekly + scoreDiff);
    patch.week_key = curWeek;
    needsReconcile = true;
  } else if (subAction === 'toggle_shadow_hide') {
    patch.is_shadow_hidden_by_admin = !(current.is_shadow_hidden_by_admin === true);
  } else if (subAction === 'toggle_hide') {
    patch.is_hidden_by_admin = !(current.is_hidden_by_admin === true);
  } else if (subAction === 'unban') {
    patch = {
      spam_ban_until: null,
      is_permanently_banned: false,
      spam_ban_stage: 0,
      spam_ban_stage_date: null,
      last_ban_duration_minutes: 0,
      last_ban_reason: '',
      unbanned_at: nowIso,
      updated_at: nowIso,
    };
  } else if (subAction === 'ban_perm') {
    const reason = String(body.reason ?? '').trim().slice(0, 120);
    patch = {
      is_permanently_banned: true,
      spam_ban_stage: 4,
      spam_ban_until: null,
      last_ban_source: 'admin_dashboard',
      last_ban_reason: reason || 'حظر إداري من لوحة التحكم',
      updated_at: nowIso,
    };
  } else {
    return jsonResponse({ ok: false, error: 'إجراء غير مدعوم لبستان الذاكرين.' }, 400);
  }

  const updateRes = await supabaseRest(`user_dhikr_gardens?user_id=eq.${userId}`, {
    method: 'PATCH',
    headers: { Prefer: 'return=representation' },
    body: JSON.stringify(patch),
  });
  if (!updateRes.ok) {
    return jsonResponse({ ok: false, error: 'تعذر تحديث بستان المستخدم.' }, 500);
  }

  if (needsReconcile) {
    await supabaseRest('rpc/admin_reconcile_garden_baselines', {
      method: 'POST',
      body: JSON.stringify({ p_uid: userId }),
    });
  }

  const refreshedRes = await supabaseRest(
    `user_dhikr_gardens?user_id=eq.${userId}&limit=1&select=*`,
  );
  const refreshed = refreshedRes.ok
    ? ((await refreshedRes.json()) as Array<Record<string, unknown>>)[0] ?? null
    : null;

  return jsonResponse({ ok: true, item: refreshed });
}

async function handleListCommunity(body: Record<string, unknown>): Promise<Response> {
  const filter = String(body.filter ?? 'pending');
  const search = sanitizeSearch(body.search);
  const limit = Math.min(50, Math.max(5, Number(body.limit ?? 30) || 30));
  const offset = Math.max(0, Number(body.offset ?? 0) || 0);

  const [pendingCount, reportedCount] = await Promise.all([
    supabaseExactCount('community_posts?status=eq.pending&deleted_at=is.null'),
    supabaseExactCount('community_post_reports'),
  ]);

  if (filter === 'reported') {
    const reportsRes = await supabaseRest(
      'community_post_reports?order=created_at.desc&limit=60&select=post_id,reason,created_at',
    );
    if (!reportsRes.ok) {
      return jsonResponse({ ok: false, error: 'تعذر تحميل البلاغات.' }, 500);
    }
    const reports = (await reportsRes.json()) as Array<Record<string, unknown>>;
    const byPost = new Map<string, Array<Record<string, unknown>>>();
    for (const rep of reports) {
      const pid = String(rep.post_id ?? '');
      if (!isUuid(pid)) continue;
      const list = byPost.get(pid) ?? [];
      list.push(rep);
      byPost.set(pid, list);
    }
    const postIds = Array.from(byPost.keys());
    if (postIds.length === 0) {
      return jsonResponse({
        ok: true,
        items: [],
        total: 0,
        counts: { pending: pendingCount, reported: reportedCount },
      });
    }
    const postsRes = await supabaseRest(
      `community_posts?id=in.(${postIds.join(',')})&deleted_at=is.null&order=created_at.desc&select=id,author_id,author_name,category,content,status,likes_count,rejection_reason,created_at,approved_at`,
    );
    const posts = postsRes.ok ? ((await postsRes.json()) as Array<Record<string, unknown>>) : [];
    const items = posts.map((p) => ({
      ...p,
      reports: byPost.get(String(p.id)) ?? [],
    }));
    return jsonResponse({
      ok: true,
      items,
      total: items.length,
      counts: { pending: pendingCount, reported: reportedCount },
    });
  }

  const filters: string[] = ['deleted_at=is.null'];
  if (['pending', 'approved', 'rejected', 'needs_edit'].includes(filter)) {
    filters.push(`status=eq.${filter}`);
  }
  if (search.length >= 2) {
    const pattern = `*${search}*`;
    filters.push(
      `or=(author_name.ilike.${encodeURIComponent(pattern)},content.ilike.${encodeURIComponent(pattern)})`,
    );
  }

  const res = await supabaseRest(
    `community_posts?${filters.join('&')}&order=created_at.desc&limit=${limit}&offset=${offset}&select=id,author_id,author_name,category,content,status,likes_count,rejection_reason,created_at,approved_at`,
    { headers: { Prefer: 'count=exact' } },
  );
  if (!res.ok) {
    return jsonResponse({ ok: false, error: 'تعذر تحميل منشورات المجتمع.' }, 500);
  }
  const items = (await res.json()) as Array<Record<string, unknown>>;
  const contentRange = res.headers.get('content-range') ?? '';
  const total = Number.parseInt(contentRange.split('/')[1] ?? String(items.length), 10) || items.length;

  return jsonResponse({
    ok: true,
    items,
    total,
    counts: { pending: pendingCount, reported: reportedCount },
  });
}

async function handleCommunityAction(body: Record<string, unknown>): Promise<Response> {
  const postId = body.postId;
  const subAction = String(body.subAction ?? '');
  if (!isUuid(postId)) {
    return jsonResponse({ ok: false, error: 'معرف المنشور غير صالح.' }, 400);
  }

  const nowIso = new Date().toISOString();

  if (subAction === 'approve') {
    const res = await supabaseRest(`community_posts?id=eq.${postId}`, {
      method: 'PATCH',
      body: JSON.stringify({
        status: 'approved',
        approved_at: nowIso,
        rejection_reason: null,
      }),
    });
    if (!res.ok) return jsonResponse({ ok: false, error: 'تعذر قبول المنشور.' }, 500);
    return jsonResponse({ ok: true });
  }

  if (subAction === 'reject') {
    const reason = String(body.reason ?? '').trim().slice(0, 200);
    const res = await supabaseRest(`community_posts?id=eq.${postId}`, {
      method: 'PATCH',
      body: JSON.stringify({
        status: 'rejected',
        rejection_reason: reason || null,
      }),
    });
    if (!res.ok) return jsonResponse({ ok: false, error: 'تعذر رفض المنشور.' }, 500);
    return jsonResponse({ ok: true });
  }

  if (subAction === 'delete') {
    const res = await supabaseRest(`community_posts?id=eq.${postId}`, {
      method: 'PATCH',
      body: JSON.stringify({
        deleted_at: nowIso,
        status: 'rejected',
      }),
    });
    if (!res.ok) return jsonResponse({ ok: false, error: 'تعذر حذف المنشور.' }, 500);
    return jsonResponse({ ok: true });
  }

  if (subAction === 'dismiss_reports') {
    const res = await supabaseRest(`community_post_reports?post_id=eq.${postId}`, {
      method: 'DELETE',
    });
    if (!res.ok) return jsonResponse({ ok: false, error: 'تعذر تجاهل البلاغات.' }, 500);
    return jsonResponse({ ok: true });
  }

  return jsonResponse({ ok: false, error: 'إجراء غير معروف.' }, 400);
}

async function handleListNotifications(body: Record<string, unknown>): Promise<Response> {
  const limit = Math.min(50, Math.max(5, Number(body.limit ?? 30) || 30));
  const offset = Math.max(0, Number(body.offset ?? 0) || 0);

  const [notifsRes, tabsRes] = await Promise.all([
    supabaseRest(
      `app_notifications?order=created_at.desc&limit=${limit}&offset=${offset}&select=id,title,body,kind,target_user_id,action_type,action_target,action_label,response_status,is_active,clicks_count,completions_count,starts_at,expires_at,created_at`,
      { headers: { Prefer: 'count=exact' } },
    ),
    supabaseRest(
      'app_navigation_settings?id=eq.1&select=show_ibadat,show_services,show_community,show_garden,show_videos,updated_at&limit=1',
    ),
  ]);

  if (!notifsRes.ok) {
    return jsonResponse({ ok: false, error: 'تعذر تحميل الإشعارات.' }, 500);
  }

  const items = (await notifsRes.json()) as Array<Record<string, unknown>>;
  const contentRange = notifsRes.headers.get('content-range') ?? '';
  const total = Number.parseInt(contentRange.split('/')[1] ?? String(items.length), 10) || items.length;
  const tabsRows = tabsRes.ok ? ((await tabsRes.json()) as Array<Record<string, unknown>>) : [];

  return jsonResponse({
    ok: true,
    items,
    total,
    tabs: tabsRows[0] ?? null,
  });
}

async function handleCreateNotification(body: Record<string, unknown>): Promise<Response> {
  const title = String(body.title ?? '').trim().slice(0, 120);
  const bodyText = String(body.body ?? '').trim().slice(0, 1200);
  const route = String(body.route ?? 'none').trim();
  const routeLabel = String(body.routeLabel ?? '').trim().slice(0, 60);
  const targetUserRaw = String(body.targetUserId ?? '').trim();

  if (title.length < 2 || bodyText.length < 2) {
    return jsonResponse(
      { ok: false, error: 'يجب ألا يقل العنوان والنص عن حرفين.' },
      400,
    );
  }
  if (!VALID_ROUTES.has(route)) {
    return jsonResponse({ ok: false, error: 'الوجهة المختارة غير صالحة.' }, 400);
  }

  let targetUserId: string | null = null;
  if (targetUserRaw) {
    if (!isUuid(targetUserRaw)) {
      return jsonResponse(
        { ok: false, error: 'معرّف المستخدم المحدد يجب أن يكون UUID صالحاً.' },
        400,
      );
    }
    targetUserId = targetUserRaw;
  }

  const isInteractive = route !== 'none';
  const expiresAt = new Date(Date.now() + 15 * 24 * 60 * 60 * 1000).toISOString();

  const res = await supabaseRest('app_notifications', {
    method: 'POST',
    headers: { Prefer: 'return=representation' },
    body: JSON.stringify({
      title,
      body: bodyText,
      kind: isInteractive ? 'interactive' : 'announcement',
      target_user_id: targetUserId,
      action_type: isInteractive ? 'open_route' : 'none',
      action_target: isInteractive ? route : null,
      action_label: isInteractive ? routeLabel || `فتح ${route}` : null,
      response_status: 'none',
      is_active: true,
      expires_at: expiresAt,
    }),
  });

  if (!res.ok) {
    return jsonResponse({ ok: false, error: 'تعذر إرسال الإشعار.' }, 500);
  }

  const rows = (await res.json()) as Array<Record<string, unknown>>;
  return jsonResponse({ ok: true, item: rows[0] ?? null });
}

async function handleToggleNotification(body: Record<string, unknown>): Promise<Response> {
  const notificationId = body.notificationId;
  const isActive = body.isActive === true;
  if (!isUuid(notificationId)) {
    return jsonResponse({ ok: false, error: 'معرف الإشعار غير صالح.' }, 400);
  }

  const res = await supabaseRest(`app_notifications?id=eq.${notificationId}`, {
    method: 'PATCH',
    headers: { Prefer: 'return=representation' },
    body: JSON.stringify({ is_active: isActive }),
  });
  if (!res.ok) {
    return jsonResponse({ ok: false, error: 'تعذر تحديث حالة الإشعار.' }, 500);
  }
  const rows = (await res.json()) as Array<Record<string, unknown>>;
  return jsonResponse({ ok: true, item: rows[0] ?? null });
}

async function handleToggleTab(body: Record<string, unknown>): Promise<Response> {
  const column = String(body.column ?? '');
  const visible = body.visible === true;
  if (!TAB_COLUMNS.has(column)) {
    return jsonResponse({ ok: false, error: 'اسم التبويب غير صالح.' }, 400);
  }

  const res = await supabaseRest('app_navigation_settings?id=eq.1', {
    method: 'PATCH',
    headers: { Prefer: 'return=representation' },
    body: JSON.stringify({
      [column]: visible,
      updated_at: new Date().toISOString(),
    }),
  });
  if (!res.ok) {
    return jsonResponse({ ok: false, error: 'تعذر تحديث الشريط السفلي.' }, 500);
  }
  const rows = (await res.json()) as Array<Record<string, unknown>>;
  return jsonResponse({ ok: true, tabs: rows[0] ?? null });
}

async function handleListCircles(body: Record<string, unknown>): Promise<Response> {
  const view = String(body.view ?? 'circles');
  const search = sanitizeSearch(body.search);
  const limit = Math.min(50, Math.max(5, Number(body.limit ?? 30) || 30));
  const offset = Math.max(0, Number(body.offset ?? 0) || 0);

  if (view === 'bans') {
    const filters: string[] = [];
    if (search.length >= 2) {
      const pattern = `*${search}*`;
      filters.push(
        `or=(display_name.ilike.${encodeURIComponent(pattern)},email.ilike.${encodeURIComponent(pattern)},device_id.ilike.${encodeURIComponent(pattern)})`,
      );
    }
    const filterQuery = filters.length > 0 ? `${filters.join('&')}&` : '';
    const res = await supabaseRest(
      `shared_dhikr_circle_bans?${filterQuery}order=is_permanently_banned.desc,spam_ban_until.desc,updated_at.desc&limit=${limit}&offset=${offset}&select=device_id,short_id,user_id,display_name,email,total_contributed,spam_ban_until,spam_ban_count,spam_ban_stage,is_permanently_banned,last_ban_duration_minutes,last_ban_reason,unbanned_at,updated_at`,
      { headers: { Prefer: 'count=exact' } },
    );
    if (!res.ok) {
      return jsonResponse({ ok: false, error: 'تعذر تحميل قائمة حظر الحلقات.' }, 500);
    }
    const items = (await res.json()) as Array<Record<string, unknown>>;
    const contentRange = res.headers.get('content-range') ?? '';
    const total = Number.parseInt(contentRange.split('/')[1] ?? String(items.length), 10) || items.length;
    return jsonResponse({ ok: true, items, total });
  }

  const filters: string[] = [];
  if (search.length >= 2) {
    const pattern = `*${search}*`;
    filters.push(
      `or=(title.ilike.${encodeURIComponent(pattern)},share_code.ilike.${encodeURIComponent(pattern)},dhikr_phrase.ilike.${encodeURIComponent(pattern)},creator_name.ilike.${encodeURIComponent(pattern)})`,
    );
  }
  const filterQuery = filters.length > 0 ? `${filters.join('&')}&` : '';
  const res = await supabaseRest(
    `shared_dhikr_circles?${filterQuery}order=created_at.desc&limit=${limit}&offset=${offset}&select=id,share_code,title,dhikr_phrase,intention_text,creator_name,target_count,current_count,participants_count,is_active,created_at,updated_at`,
    { headers: { Prefer: 'count=exact' } },
  );
  if (!res.ok) {
    return jsonResponse({ ok: false, error: 'تعذر تحميل حلقات الذكر.' }, 500);
  }
  const items = (await res.json()) as Array<Record<string, unknown>>;
  const contentRange = res.headers.get('content-range') ?? '';
  const total = Number.parseInt(contentRange.split('/')[1] ?? String(items.length), 10) || items.length;
  return jsonResponse({ ok: true, items, total });
}

async function handleCircleAction(body: Record<string, unknown>): Promise<Response> {
  const subAction = String(body.subAction ?? '');
  const nowIso = new Date().toISOString();

  if (subAction === 'toggle_circle_active') {
    const circleId = body.circleId;
    if (!isUuid(circleId)) {
      return jsonResponse({ ok: false, error: 'معرف الحلقة غير صالح.' }, 400);
    }
    const res = await supabaseRest(`shared_dhikr_circles?id=eq.${circleId}`, {
      method: 'PATCH',
      body: JSON.stringify({ is_active: body.isActive === true, updated_at: nowIso }),
    });
    if (!res.ok) return jsonResponse({ ok: false, error: 'تعذر تحديث حالة الحلقة.' }, 500);
    return jsonResponse({ ok: true });
  }

  if (subAction === 'delete_circle') {
    const circleId = body.circleId;
    if (!isUuid(circleId)) {
      return jsonResponse({ ok: false, error: 'معرف الحلقة غير صالح.' }, 400);
    }
    const res = await supabaseRest(`shared_dhikr_circles?id=eq.${circleId}`, {
      method: 'DELETE',
    });
    if (!res.ok) return jsonResponse({ ok: false, error: 'تعذر حذف الحلقة.' }, 500);
    return jsonResponse({ ok: true });
  }

  if (subAction === 'unban_participant' || subAction === 'ban_perm_participant') {
    const deviceId = String(body.deviceId ?? '').trim();
    if (deviceId.length < 4) {
      return jsonResponse({ ok: false, error: 'معرف الجهاز غير صالح.' }, 400);
    }
    const patch =
      subAction === 'unban_participant'
        ? {
            spam_ban_until: null,
            is_permanently_banned: false,
            spam_ban_stage: 0,
            spam_ban_stage_date: null,
            last_ban_duration_minutes: 0,
            last_ban_reason: '',
            unbanned_at: nowIso,
            updated_at: nowIso,
          }
        : {
            is_permanently_banned: true,
            spam_ban_stage: 4,
            spam_ban_until: null,
            last_ban_source: 'admin_dashboard',
            last_ban_reason: String(body.reason ?? '').trim().slice(0, 120) || 'حظر إداري من لوحة التحكم',
            updated_at: nowIso,
          };

    const res = await supabaseRest(
      `shared_dhikr_circle_bans?device_id=eq.${encodeURIComponent(deviceId)}`,
      {
        method: 'PATCH',
        body: JSON.stringify(patch),
      },
    );
    if (!res.ok) return jsonResponse({ ok: false, error: 'تعذر تحديث حالة المشارك.' }, 500);
    return jsonResponse({ ok: true });
  }

  return jsonResponse({ ok: false, error: 'إجراء غير مدعوم.' }, 400);
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response(null, { status: 204, headers: CORS_HEADERS });
  }
  if (req.method !== 'POST') {
    return jsonResponse({ ok: false, error: 'Method Not Allowed' }, 405);
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  if (!supabaseUrl || !serviceKey) {
    return jsonResponse({ ok: false, error: 'Server configuration missing' }, 500);
  }

  let body: Record<string, unknown> = {};
  try {
    body = (await req.json()) as Record<string, unknown>;
  } catch (_) {
    return jsonResponse({ ok: false, error: 'Invalid JSON payload' }, 400);
  }

  const action = String(body.action ?? '').trim();

  try {
    if (action === 'request_otp') {
      return await handleRequestOtp(req);
    }
    if (action === 'verify_otp') {
      return await handleVerifyOtp(req, body);
    }

    const session = await requireAdminSession(req);
    if (!session) {
      return jsonResponse(
        { ok: false, error: 'انتهت الجلسة أو الرمز غير صالح. سجّل الدخول من جديد.' },
        401,
      );
    }

    switch (action) {
      case 'logout':
        await supabaseRest(`admin_dashboard_sessions?id=eq.${encodeURIComponent(session.id)}`, {
          method: 'PATCH',
          body: JSON.stringify({ revoked_at: new Date().toISOString() }),
        });
        return jsonResponse({ ok: true });
      case 'overview':
        return await handleOverview();
      case 'list_errors':
        return await handleListErrors(body);
      case 'error_detail':
        return await handleErrorDetail(body);
      case 'update_error_status':
        return await handleUpdateErrorStatus(body);
      case 'list_gardens':
        return await handleListGardens(body);
      case 'garden_action':
        return await handleGardenAction(body);
      case 'list_community':
        return await handleListCommunity(body);
      case 'community_action':
        return await handleCommunityAction(body);
      case 'list_notifications':
        return await handleListNotifications(body);
      case 'create_notification':
        return await handleCreateNotification(body);
      case 'toggle_notification':
        return await handleToggleNotification(body);
      case 'toggle_tab':
        return await handleToggleTab(body);
      case 'list_circles':
        return await handleListCircles(body);
      case 'circle_action':
        return await handleCircleAction(body);
      default:
        return jsonResponse({ ok: false, error: 'Action not supported' }, 400);
    }
  } catch (err) {
    console.error('admin-dashboard-api error:', err);
    return jsonResponse(
      { ok: false, error: 'حدث خطأ غير متوقع في الخادم.' },
      500,
    );
  }
});
