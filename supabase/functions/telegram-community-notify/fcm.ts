import { supabaseRest } from './helpers.ts';

const LIKES_MILESTONES = [5, 10, 25, 50, 100, 250, 500];

let cachedFcmToken: {
  token: string;
  expiresAtMs: number;
  projectId: string;
} | null = null;

function toBase64Url(bytes: Uint8Array): string {
  let binary = '';
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const cleaned = pem
    .replace(/-----BEGIN PRIVATE KEY-----/g, '')
    .replace(/-----END PRIVATE KEY-----/g, '')
    .replace(/\s+/g, '');
  const binary = atob(cleaned);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

async function getFcmAccessToken(): Promise<{ token: string; projectId: string } | null> {
  if (cachedFcmToken && Date.now() < cachedFcmToken.expiresAtMs - 120_000) {
    return { token: cachedFcmToken.token, projectId: cachedFcmToken.projectId };
  }

  const rawJson = Deno.env.get('FCM_SERVICE_ACCOUNT_JSON') ?? '';
  if (!rawJson) return null;

  const sa = JSON.parse(rawJson) as {
    project_id?: string;
    client_email?: string;
    private_key?: string;
  };
  if (!sa.project_id || !sa.client_email || !sa.private_key) return null;

  const nowSec = Math.floor(Date.now() / 1000);
  const header = toBase64Url(
    new TextEncoder().encode(JSON.stringify({ alg: 'RS256', typ: 'JWT' })),
  );
  const claim = toBase64Url(
    new TextEncoder().encode(
      JSON.stringify({
        iss: sa.client_email,
        scope: 'https://www.googleapis.com/auth/firebase.messaging',
        aud: 'https://oauth2.googleapis.com/token',
        iat: nowSec,
        exp: nowSec + 3600,
      }),
    ),
  );
  const signingInput = `${header}.${claim}`;
  const cryptoKey = await crypto.subtle.importKey(
    'pkcs8',
    pemToArrayBuffer(sa.private_key),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    cryptoKey,
    new TextEncoder().encode(signingInput),
  );
  const jwt = `${signingInput}.${toBase64Url(new Uint8Array(signature))}`;

  const tokenRes = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }),
  });
  if (!tokenRes.ok) return null;

  const tokenJson = (await tokenRes.json()) as {
    access_token?: string;
    expires_in?: number;
  };
  if (!tokenJson.access_token) return null;

  cachedFcmToken = {
    token: tokenJson.access_token,
    projectId: sa.project_id,
    expiresAtMs: Date.now() + Number(tokenJson.expires_in ?? 3600) * 1000,
  };
  return { token: cachedFcmToken.token, projectId: cachedFcmToken.projectId };
}

async function sendFcmV1Message(
  accessToken: string,
  projectId: string,
  message: Record<string, unknown>,
): Promise<{ ok: boolean; unregistered: boolean; status: number }> {
  const res = await fetch(
    `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(projectId)}/messages:send`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ message }),
    },
  );
  if (res.ok) {
    return { ok: true, unregistered: false, status: res.status };
  }
  const errText = await res.text();
  const unregistered =
    res.status === 404 ||
    errText.includes('UNREGISTERED') ||
    errText.includes('INVALID_ARGUMENT');
  return { ok: false, unregistered, status: res.status };
}

export async function sendPushToUser(
  targetUserId: string,
  payload: {
    title: string;
    body: string;
    data: Record<string, string>;
    channelId?: string;
  },
): Promise<{ tokensFound: number; sent: number }> {
  const auth = await getFcmAccessToken();
  if (!auth || !targetUserId) {
    return { tokensFound: 0, sent: 0 };
  }

  const tokensRes = await supabaseRest(
    `app_push_tokens?user_id=eq.${encodeURIComponent(targetUserId)}&select=token`,
  );
  const tokenRows = tokensRes.ok
    ? ((await tokensRes.json()) as Array<{ token?: string }>)
    : [];
  const channelId = payload.channelId ?? 'community_approved_v2';
  let sent = 0;

  for (const row of tokenRows) {
    const fcmToken = String(row.token ?? '').trim();
    if (!fcmToken) continue;
    const sendRes = await sendFcmV1Message(auth.token, auth.projectId, {
      notification: {
        title: payload.title.slice(0, 120),
        body: payload.body.slice(0, 600),
      },
      data: {
        ...payload.data,
        title: payload.title.slice(0, 120),
        body: payload.body.slice(0, 600),
        click_action: 'FLUTTER_NOTIFICATION_CLICK',
      },
      android: {
        priority: 'HIGH',
        notification: {
          channel_id: channelId,
          click_action: 'FLUTTER_NOTIFICATION_CLICK',
        },
      },
      token: fcmToken,
    });
    if (sendRes.ok) {
      sent++;
    } else if (sendRes.unregistered) {
      await supabaseRest(
        `app_push_tokens?token=eq.${encodeURIComponent(fcmToken)}`,
        { method: 'DELETE' },
      );
    }
  }
  return { tokensFound: tokenRows.length, sent };
}

export async function sendCommunityApprovalPush(
  postId: string,
  record: Record<string, unknown>,
): Promise<{ ok: boolean; sent: number }> {
  const authorId = String(record.author_id ?? '').trim();
  if (!postId || !authorId) return { ok: true, sent: 0 };

  const claimRes = await supabaseRest(
    `community_posts?id=eq.${encodeURIComponent(postId)}&approval_push_sent=eq.false`,
    {
      method: 'PATCH',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify({ approval_push_sent: true }),
    },
  );
  const claimed = claimRes.ok
    ? ((await claimRes.json()) as Array<Record<string, unknown>>)
    : [];
  if (claimed.length === 0) {
    return { ok: true, sent: 0 };
  }

  const rawContent = String(record.content ?? '').replace(/\s+/g, ' ').trim();
  const preview =
    rawContent.length > 90 ? `${rawContent.slice(0, 90)}...` : rawContent;
  const title = 'بُشرى خير ✨ تمت الموافقة على خاطرتك';
  const body = preview
    ? `تم نشر خاطرتك في خواطر الخير: «${preview}»`
    : 'تم نشر خاطرتك بنجاح في صفحة خواطر الخير.';

  const res = await sendPushToUser(authorId, {
    title,
    body,
    data: {
      event_type: 'community_approved',
      related_post_id: postId,
      snippet: preview,
      action_type: 'open_route',
      action_target: 'community',
    },
  });
  return { ok: true, sent: res.sent };
}

export async function sendCommunityLikesMilestonePush(
  postId: string,
  record: Record<string, unknown>,
): Promise<{ ok: boolean; sent: number }> {
  const authorId = String(record.author_id ?? '').trim();
  const newLikes = Number(record.likes_count ?? 0);
  const notifiedMilestone = Number(record.notified_likes_milestone ?? 0);
  if (!postId || !authorId || !LIKES_MILESTONES.includes(newLikes)) {
    return { ok: true, sent: 0 };
  }
  if (newLikes <= notifiedMilestone) {
    return { ok: true, sent: 0 };
  }

  const claimRes = await supabaseRest(
    `community_posts?id=eq.${encodeURIComponent(postId)}&notified_likes_milestone=lt.${newLikes}`,
    {
      method: 'PATCH',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify({ notified_likes_milestone: newLikes }),
    },
  );
  const claimed = claimRes.ok
    ? ((await claimRes.json()) as Array<Record<string, unknown>>)
    : [];
  if (claimed.length === 0) {
    return { ok: true, sent: 0 };
  }

  const rawContent = String(record.content ?? '').replace(/\s+/g, ' ').trim();
  const preview =
    rawContent.length > 60 ? `${rawContent.slice(0, 60)}...` : rawContent;
  const title = 'أثرٌ طيب يتضاعف 🤍';
  const body = preview
    ? `خاطرتك «${preview}» نالت إعجاب ${newLikes} من إخوتك في خواطر الخير.`
    : `خاطرتك نالت إعجاب ${newLikes} من إخوتك في خواطر الخير، جعله الله في ميزان حسناتك.`;

  const res = await sendPushToUser(authorId, {
    title,
    body,
    data: {
      event_type: 'community_likes_milestone',
      related_post_id: postId,
      likes_count: String(newLikes),
      action_type: 'open_route',
      action_target: 'community',
    },
  });
  return { ok: true, sent: res.sent };
}

export async function dispatchAppNotificationPush(
  record: Record<string, unknown>,
): Promise<Record<string, unknown>> {
  if (record.is_active !== true) {
    return { ok: true, pushSkipped: 'inactive' };
  }
  const auth = await getFcmAccessToken();
  if (!auth) {
    return { ok: true, pushSkipped: 'missing_fcm_secret' };
  }

  const notifId = String(record.id ?? '');
  const title = String(record.title ?? 'رفيق المسلم').trim() || 'رفيق المسلم';
  const body = String(record.body ?? '').trim();
  const kind = String(record.kind ?? 'announcement');
  const actionType = String(record.action_type ?? 'none');
  const actionTarget = String(record.action_target ?? '');
  const targetUserId =
    record.target_user_id != null ? String(record.target_user_id).trim() : '';

  if (targetUserId.length > 0) {
    const res = await sendPushToUser(targetUserId, {
      title,
      body,
      data: {
        notification_id: notifId,
        kind,
        action_type: actionType,
        action_target: actionTarget,
      },
    });
    return {
      ok: true,
      mode: 'targeted',
      tokensFound: res.tokensFound,
      sent: res.sent,
    };
  }

  const topicRes = await sendFcmV1Message(auth.token, auth.projectId, {
    notification: {
      title: title.slice(0, 120),
      body: body.slice(0, 600),
    },
    data: {
      notification_id: notifId,
      kind,
      action_type: actionType,
      action_target: actionTarget,
      title: title.slice(0, 120),
      body: body.slice(0, 600),
      click_action: 'FLUTTER_NOTIFICATION_CLICK',
    },
    android: {
      priority: 'HIGH',
      notification: {
        channel_id: 'community_approved_v2',
        click_action: 'FLUTTER_NOTIFICATION_CLICK',
      },
    },
    topic: 'all_users',
  });
  return { ok: topicRes.ok, mode: 'topic_all_users', status: topicRes.status };
}

function isLocalMinuteInQuiet(
  utcMs: number,
  quietEnabled: boolean,
  quietStartMin: number,
  quietEndMin: number,
  tzOffsetMinutes: number,
): boolean {
  if (!quietEnabled || quietStartMin === quietEndMin) return false;
  const local = new Date(utcMs + tzOffsetMinutes * 60_000);
  const currentMin = local.getUTCHours() * 60 + local.getUTCMinutes();
  return quietStartMin < quietEndMin
    ? currentMin >= quietStartMin && currentMin < quietEndMin
    : currentMin >= quietStartMin || currentMin < quietEndMin;
}

function computeNextFloatingDhikrDueIso(opts: {
  prevDueIso: string;
  nowMs: number;
  intervalMinutes: number;
  quietEnabled: boolean;
  quietStartMin: number;
  quietEndMin: number;
  tzOffsetMinutes: number;
}): string {
  const safeInterval = Math.max(1, opts.intervalMinutes);
  const intervalMs = safeInterval * 60_000;
  const parsedDueMs = Date.parse(opts.prevDueIso);
  const baseMs = Number.isFinite(parsedDueMs) ? parsedDueMs : opts.nowMs;

  let candidateMs = baseMs + intervalMs;
  if (candidateMs <= opts.nowMs) {
    const behindSteps = Math.floor((opts.nowMs - baseMs) / intervalMs) + 1;
    candidateMs = baseMs + behindSteps * intervalMs;
  }

  const maxSkips = Math.ceil((48 * 60) / safeInterval) + 5;
  let skips = 0;
  while (
    isLocalMinuteInQuiet(
      candidateMs,
      opts.quietEnabled,
      opts.quietStartMin,
      opts.quietEndMin,
      opts.tzOffsetMinutes,
    ) &&
    skips < maxSkips
  ) {
    candidateMs += intervalMs;
    skips++;
  }

  return new Date(candidateMs).toISOString();
}

async function dispatchFloatingDhikrSlot(
  auth: { token: string; projectId: string },
): Promise<{ matched: number; sent: number; skippedQuiet: number }> {
  const nowMs = Date.now();
  const nowIso = new Date(nowMs).toISOString();
  const query =
    `app_push_schedules?floating_dhikr_enabled=eq.true` +
    `&floating_dhikr_next_due_at=not.is.null` +
    `&floating_dhikr_next_due_at=lte.${encodeURIComponent(nowIso)}` +
    `&order=floating_dhikr_next_due_at.asc&limit=200` +
    `&select=token,floating_dhikr_interval_minutes,floating_dhikr_next_due_at,floating_dhikr_quiet_enabled,floating_dhikr_quiet_start_min,floating_dhikr_quiet_end_min,floating_dhikr_tz_offset_minutes`;

  const res = await supabaseRest(query);
  if (!res.ok) return { matched: 0, sent: 0, skippedQuiet: 0 };

  const rows = (await res.json()) as Array<{
    token?: string;
    floating_dhikr_interval_minutes?: number;
    floating_dhikr_next_due_at?: string;
    floating_dhikr_quiet_enabled?: boolean;
    floating_dhikr_quiet_start_min?: number;
    floating_dhikr_quiet_end_min?: number;
    floating_dhikr_tz_offset_minutes?: number;
  }>;

  let sent = 0;
  let skippedQuiet = 0;

  for (const row of rows) {
    const fcmToken = String(row.token ?? '').trim();
    const prevDue = String(row.floating_dhikr_next_due_at ?? '').trim();
    if (!fcmToken || !prevDue) continue;

    const intervalMinutes = Number(row.floating_dhikr_interval_minutes ?? 15) || 15;
    const quietEnabled = row.floating_dhikr_quiet_enabled === true;
    const quietStartMin = Number(row.floating_dhikr_quiet_start_min ?? 1380);
    const quietEndMin = Number(row.floating_dhikr_quiet_end_min ?? 300);
    const tzOffsetMinutes = Number(row.floating_dhikr_tz_offset_minutes ?? 120);

    const nextDueIso = computeNextFloatingDhikrDueIso({
      prevDueIso: prevDue,
      nowMs,
      intervalMinutes,
      quietEnabled,
      quietStartMin,
      quietEndMin,
      tzOffsetMinutes,
    });

    const claimQuery =
      `app_push_schedules?token=eq.${encodeURIComponent(fcmToken)}` +
      `&floating_dhikr_next_due_at=eq.${encodeURIComponent(prevDue)}`;
    const claimRes = await supabaseRest(claimQuery, {
      method: 'PATCH',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify({
        floating_dhikr_next_due_at: nextDueIso,
        updated_at: nowIso,
      }),
    });
    const claimed = claimRes.ok
      ? ((await claimRes.json()) as Array<Record<string, unknown>>)
      : [];
    if (claimed.length === 0) continue;

    if (
      isLocalMinuteInQuiet(
        nowMs,
        quietEnabled,
        quietStartMin,
        quietEndMin,
        tzOffsetMinutes,
      )
    ) {
      skippedQuiet++;
      continue;
    }

    const sendRes = await sendFcmV1Message(auth.token, auth.projectId, {
      data: {
        event_type: 'floating_dhikr_wake',
        wake_bubble_mode: 'DHIKR',
        delay_seconds: '0',
      },
      android: {
        collapse_key: 'floating_dhikr',
        priority: 'HIGH',
        ttl: '120s',
      },
      token: fcmToken,
    });

    if (sendRes.ok) {
      sent++;
    } else if (sendRes.unregistered) {
      await supabaseRest(
        `app_push_tokens?token=eq.${encodeURIComponent(fcmToken)}`,
        { method: 'DELETE' },
      );
    }
  }

  return { matched: rows.length, sent, skippedQuiet };
}

type AthkarWakeKind = 'morning' | 'evening' | 'surah_mulk';

const HAPPINESS_JAR_MESSAGES: Array<{ title: string; body: string }> = [
  {
    title: 'تفاؤل ويقين بالله',
    body: 'ربُّك أرحمُ بك من نفسك، وما من ضيقٍ إلا وبعده سَعة وفرجٌ قريب بإذن الله 🤍',
  },
  {
    title: 'رسالة جَبْر لقلبك',
    body: 'لا تحزن على ما فات؛ فإنّ الله يدبّر لك في الغيب أقداراً أجمل مما تتمنى ✨',
  },
  {
    title: 'اطمئن يا عبد الله',
    body: 'من لزم الاستغفار وذكر الله جعل الله له من كل همٍّ فرجاً ومن كل ضيقٍ مخرجاً 🌿',
  },
  {
    title: 'بُشرى وسكينة',
    body: 'ثق أن دعواتك الصادقة مرفوعةٌ في السماء ولن يردّها الكريم خائبة أبداً 🤲',
  },
  {
    title: 'نورٌ لروحك',
    body: 'ابتسم وامضِ متوكلاً على الله؛ فمن كان الله معه فما فقد شيئاً 🌸',
  },
  {
    title: 'فضل الشكر والحمد',
    body: 'الحمد لله في السرّاء والضرّاء، وبها تزيد النعم ويبارك الله لك في يومك كله 💛',
  },
  {
    title: 'قُربٌ ورضا',
    body: 'سجدةٌ هادئة وصلاةٌ على الحبيب ﷺ كفيلةٌ أن تبدّل وحشة قلبك أُنساً وسعادة 🕌',
  },
];

function getDailyHappinessJarMessage(utcDate: string): {
  title: string;
  body: string;
} {
  const parsed = Date.parse(`${utcDate}T00:00:00Z`);
  const dayIndex = Number.isFinite(parsed)
    ? Math.floor(parsed / 86_400_000)
    : Math.floor(Date.now() / 86_400_000);
  const msg = HAPPINESS_JAR_MESSAGES[Math.abs(dayIndex) % HAPPINESS_JAR_MESSAGES.length];
  return {
    title: `💛 برطمان السعادة • ${msg.title}`,
    body: msg.body,
  };
}

async function dispatchAthkarSlot(
  kind: AthkarWakeKind,
  utcHhmm: string,
  utcDate: string,
  auth: { token: string; projectId: string },
): Promise<{ matched: number; sent: number }> {
  const cfgMap: Record<
    AthkarWakeKind,
    {
      enabledCol: string;
      hhmmCol: string;
      sentDateCol: string;
      wakeMode: string;
      targetRoute: string;
      title: string;
      body: string;
    }
  > = {
    morning: {
      enabledCol: 'morning_enabled',
      hhmmCol: 'morning_utc_hhmm',
      sentDateCol: 'last_morning_sent_date',
      wakeMode: 'ATHKAR_MORNING',
      targetRoute: 'athkar_morning',
      title: 'حان موعد أذكار الصباح ☀️',
      body: 'ابدأ يومك بحصن الله وذكره؛ ستظهر لك أيقونة أذكار الصباح خلال ثوانٍ.',
    },
    evening: {
      enabledCol: 'evening_enabled',
      hhmmCol: 'evening_utc_hhmm',
      sentDateCol: 'last_evening_sent_date',
      wakeMode: 'ATHKAR_EVENING',
      targetRoute: 'athkar_evening',
      title: 'حان موعد أذكار المساء 🌆',
      body: 'اغتنم وقت المساء بحفظ الله وسكينته؛ ستظهر لك أيقونة أذكار المساء خلال ثوانٍ.',
    },
    surah_mulk: {
      enabledCol: 'surah_mulk_enabled',
      hhmmCol: 'surah_mulk_utc_hhmm',
      sentDateCol: 'last_surah_mulk_sent_date',
      wakeMode: 'SURAH_MULK',
      targetRoute: 'surah_mulk',
      title: 'موعد قراءة سورة الملك 🌙',
      body: 'المنجية قبل النوم؛ ستظهر لك أيقونة سورة الملك خلال ثوانٍ.',
    },
  };

  const cfg = cfgMap[kind];
  const query =
    `app_push_schedules?${cfg.enabledCol}=eq.true` +
    `&${cfg.hhmmCol}=eq.${encodeURIComponent(utcHhmm)}` +
    `&or=(${cfg.sentDateCol}.is.null,${cfg.sentDateCol}.lt.${encodeURIComponent(utcDate)})` +
    `&limit=200&select=token`;

  const res = await supabaseRest(query);
  if (!res.ok) return { matched: 0, sent: 0 };

  const rows = (await res.json()) as Array<{ token?: string }>;
  let sent = 0;

  for (const row of rows) {
    const fcmToken = String(row.token ?? '').trim();
    if (!fcmToken) continue;

    const claimQuery =
      `app_push_schedules?token=eq.${encodeURIComponent(fcmToken)}` +
      `&or=(${cfg.sentDateCol}.is.null,${cfg.sentDateCol}.lt.${encodeURIComponent(utcDate)})`;
    const claimRes = await supabaseRest(claimQuery, {
      method: 'PATCH',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify({ [cfg.sentDateCol]: utcDate }),
    });
    const claimed = claimRes.ok
      ? ((await claimRes.json()) as Array<Record<string, unknown>>)
      : [];
    if (claimed.length === 0) continue;

    const sendRes = await sendFcmV1Message(auth.token, auth.projectId, {
      data: {
        event_type: 'athkar_wake',
        wake_bubble_mode: cfg.wakeMode,
        delay_seconds: '5',
        action_type: 'open_route',
        action_target: cfg.targetRoute,
        title: cfg.title,
        body: cfg.body,
      },
      android: {
        collapse_key: `athkar_${kind}`,
        priority: 'HIGH',
        ttl: '180s',
      },
      token: fcmToken,
    });

    if (sendRes.ok) {
      sent++;
    } else if (sendRes.unregistered) {
      await supabaseRest(
        `app_push_tokens?token=eq.${encodeURIComponent(fcmToken)}`,
        { method: 'DELETE' },
      );
    }
  }

  return { matched: rows.length, sent };
}

async function dispatchHappinessJarSlot(
  utcHhmm: string,
  utcDate: string,
  auth: { token: string; projectId: string },
): Promise<{ matched: number; sent: number }> {
  const query =
    `app_push_schedules?happiness_jar_enabled=eq.true` +
    `&happiness_jar_utc_hhmm=eq.${encodeURIComponent(utcHhmm)}` +
    `&or=(last_happiness_jar_sent_date.is.null,last_happiness_jar_sent_date.lt.${encodeURIComponent(utcDate)})` +
    `&limit=200&select=token`;

  const res = await supabaseRest(query);
  if (!res.ok) return { matched: 0, sent: 0 };

  const rows = (await res.json()) as Array<{ token?: string }>;
  const msg = getDailyHappinessJarMessage(utcDate);
  let sent = 0;

  for (const row of rows) {
    const fcmToken = String(row.token ?? '').trim();
    if (!fcmToken) continue;

    const claimQuery =
      `app_push_schedules?token=eq.${encodeURIComponent(fcmToken)}` +
      `&or=(last_happiness_jar_sent_date.is.null,last_happiness_jar_sent_date.lt.${encodeURIComponent(utcDate)})`;
    const claimRes = await supabaseRest(claimQuery, {
      method: 'PATCH',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify({ last_happiness_jar_sent_date: utcDate }),
    });
    const claimed = claimRes.ok
      ? ((await claimRes.json()) as Array<Record<string, unknown>>)
      : [];
    if (claimed.length === 0) continue;

    const sendRes = await sendFcmV1Message(auth.token, auth.projectId, {
      notification: {
        title: msg.title,
        body: msg.body,
      },
      data: {
        event_type: 'happiness_jar_wake',
        action_type: 'open_route',
        action_target: 'happiness_jar',
        title: msg.title,
        body: msg.body,
        click_action: 'FLUTTER_NOTIFICATION_CLICK',
      },
      android: {
        priority: 'HIGH',
        notification: {
          channel_id: 'happiness_jar_daily_v1',
          click_action: 'FLUTTER_NOTIFICATION_CLICK',
        },
      },
      token: fcmToken,
    });

    if (sendRes.ok) {
      sent++;
    } else if (sendRes.unregistered) {
      await supabaseRest(
        `app_push_tokens?token=eq.${encodeURIComponent(fcmToken)}`,
        { method: 'DELETE' },
      );
    }
  }

  return { matched: rows.length, sent };
}

export async function handleAthkarDueCronDispatch(
  body: Record<string, unknown>,
): Promise<Response> {
  const auth = await getFcmAccessToken();
  if (!auth) {
    return new Response(JSON.stringify({ ok: false, error: 'FCM unavailable' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const nowIso = new Date().toISOString();
  const utcDate = String(body.utc_date ?? nowIso.slice(0, 10)).trim();
  const utcHhmm = String(body.utc_hhmm ?? nowIso.slice(11, 16)).trim();

  const [floatingDhikr, morning, evening, surahMulk, happinessJar] =
    await Promise.all([
      dispatchFloatingDhikrSlot(auth),
      dispatchAthkarSlot('morning', utcHhmm, utcDate, auth),
      dispatchAthkarSlot('evening', utcHhmm, utcDate, auth),
      dispatchAthkarSlot('surah_mulk', utcHhmm, utcDate, auth),
      dispatchHappinessJarSlot(utcHhmm, utcDate, auth),
    ]);

  return new Response(
    JSON.stringify({
      ok: true,
      dispatchedAt: nowIso,
      utcDate,
      utcHhmm,
      floatingDhikr,
      morning,
      evening,
      surahMulk,
      happinessJar,
    }),
    { headers: { 'Content-Type': 'application/json' } },
  );
}
