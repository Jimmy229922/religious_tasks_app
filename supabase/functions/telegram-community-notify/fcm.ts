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

type AthkarWakeKind = 'morning' | 'evening' | 'surah_mulk';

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
      title: string;
      body: string;
      defaultRoute: string;
      fullscreenRoute?: string;
    }
  > = {
    morning: {
      enabledCol: 'morning_enabled',
      hhmmCol: 'morning_utc_hhmm',
      sentDateCol: 'last_morning_sent_date',
      wakeMode: 'ATHKAR_MORNING',
      title: 'حان الآن وقت قراءة أذكار الصباح ☀️',
      body: 'أصبحنا وأصبح الملك لله؛ افتح أذكار الصباح الآن وستظهر الأيقونة العائمة خلال ثوانٍ 🤍',
      defaultRoute: 'adhkar_morning',
      fullscreenRoute: 'athkar_auto_morning',
    },
    evening: {
      enabledCol: 'evening_enabled',
      hhmmCol: 'evening_utc_hhmm',
      sentDateCol: 'last_evening_sent_date',
      wakeMode: 'ATHKAR_EVENING',
      title: 'حان الآن وقت قراءة أذكار المساء 🌆',
      body: 'أمسينا وأمسى الملك لله؛ افتح أذكار المساء الآن وستظهر الأيقونة العائمة خلال ثوانٍ 🤍',
      defaultRoute: 'adhkar_evening',
      fullscreenRoute: 'athkar_auto_evening',
    },
    surah_mulk: {
      enabledCol: 'surah_mulk_enabled',
      hhmmCol: 'surah_mulk_utc_hhmm',
      sentDateCol: 'last_surah_mulk_sent_date',
      wakeMode: 'SURAH_MULK',
      title: 'حان الآن وقت قراءة سورة الملك 🌙',
      body: 'أضِئ ليلتك وتحصّن بسورة الملك قبل النوم؛ ستظهر الأيقونة العائمة خلال ثوانٍ 📖',
      defaultRoute: 'surah_mulk',
    },
  };

  const cfg = cfgMap[kind];
  const query =
    `app_push_schedules?${cfg.enabledCol}=eq.true` +
    `&${cfg.hhmmCol}=eq.${encodeURIComponent(utcHhmm)}` +
    `&or=(${cfg.sentDateCol}.is.null,${cfg.sentDateCol}.lt.${encodeURIComponent(utcDate)})` +
    `&select=token,auto_fullscreen`;

  const res = await supabaseRest(query);
  if (!res.ok) return { matched: 0, sent: 0 };

  const rows = (await res.json()) as Array<{
    token?: string;
    auto_fullscreen?: boolean;
  }>;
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

    const useFullscreen =
      row.auto_fullscreen === true && cfg.fullscreenRoute != null;
    const actionTarget = useFullscreen ? cfg.fullscreenRoute! : cfg.defaultRoute;

    const sendRes = await sendFcmV1Message(auth.token, auth.projectId, {
      notification: {
        title: cfg.title,
        body: cfg.body,
      },
      data: {
        event_type: 'athkar_wake',
        wake_bubble_mode: cfg.wakeMode,
        delay_seconds: '5',
        action_type: 'open_route',
        action_target: actionTarget,
        title: cfg.title,
        body: cfg.body,
        click_action: 'FLUTTER_NOTIFICATION_CLICK',
      },
      android: {
        priority: 'HIGH',
        notification: {
          channel_id: 'athkar_wake_v1',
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

  const [morning, evening, surahMulk] = await Promise.all([
    dispatchAthkarSlot('morning', utcHhmm, utcDate, auth),
    dispatchAthkarSlot('evening', utcHhmm, utcDate, auth),
    dispatchAthkarSlot('surah_mulk', utcHhmm, utcDate, auth),
  ]);

  return new Response(
    JSON.stringify({
      ok: true,
      utcDate,
      utcHhmm,
      morning,
      evening,
      surahMulk,
    }),
    { headers: { 'Content-Type': 'application/json' } },
  );
}
