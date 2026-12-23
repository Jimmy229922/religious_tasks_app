const CORS_HEADERS: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Content-Type': 'application/json; charset=utf-8',
};

async function resolveVerifiedUserId(
  supabaseUrl: string,
  authHeader: string,
  publishableKey: string,
): Promise<string | null> {
  if (!authHeader.toLowerCase().startsWith('bearer ')) return null;
  const token = authHeader.slice(7).trim();
  if (!token || token.startsWith('sb_publishable_') || token === publishableKey) {
    return null;
  }
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 3500);
  try {
    const res = await fetch(`${supabaseUrl}/auth/v1/user`, {
      method: 'GET',
      headers: {
        apikey: publishableKey || token,
        Authorization: `Bearer ${token}`,
      },
      signal: controller.signal,
    });
    if (!res.ok) return null;
    const user = (await res.json()) as Record<string, unknown>;
    const uid = String(user.id ?? '').trim();
    return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(uid)
      ? uid
      : null;
  } catch (_) {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: CORS_HEADERS });
  }
  if (req.method !== 'POST') {
    return new Response(JSON.stringify({ ok: false, error: 'Method Not Allowed' }), {
      status: 405,
      headers: CORS_HEADERS,
    });
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const dbSecret = Deno.env.get('DB_WEBHOOK_SECRET') ?? '';
  if (!supabaseUrl || !serviceKey) {
    return new Response(JSON.stringify({ ok: false, error: 'Missing configuration' }), {
      status: 500,
      headers: CORS_HEADERS,
    });
  }

  const apikeyHeader = req.headers.get('apikey') ?? '';
  const authHeader = req.headers.get('authorization') ?? '';
  const verifiedUid = await resolveVerifiedUserId(
    supabaseUrl,
    authHeader,
    apikeyHeader,
  );
  if (!verifiedUid) {
    return new Response(
      JSON.stringify({ ok: false, code: 'AUTH_REQUIRED' }),
      { status: 401, headers: CORS_HEADERS },
    );
  }

  let body: Record<string, unknown>;
  try {
    body = (await req.json()) as Record<string, unknown>;
  } catch (_) {
    return new Response(JSON.stringify({ ok: false, code: 'INVALID_JSON' }), {
      status: 400,
      headers: CORS_HEADERS,
    });
  }

  const rpcRes = await fetch(`${supabaseUrl}/rest/v1/rpc/submit_support_ticket`, {
    method: 'POST',
    headers: {
      apikey: serviceKey,
      Authorization: `Bearer ${serviceKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      p_category: String(body.category ?? '').slice(0, 32),
      p_subject: String(body.subject ?? '').slice(0, 120),
      p_message: String(body.message ?? '').slice(0, 1500),
      p_app_version: String(body.app_version ?? '').slice(0, 48),
      p_device_model: String(body.device_model ?? '').slice(0, 80),
      p_os_version: String(body.os_version ?? '').slice(0, 64),
      p_verified_user_id: verifiedUid,
    }),
  });

  if (!rpcRes.ok) {
    const errText = await rpcRes.text();
    if (errText.includes('OPEN_TICKET_EXISTS')) {
      return new Response(
        JSON.stringify({ ok: false, code: 'OPEN_TICKET_EXISTS' }),
        { status: 409, headers: CORS_HEADERS },
      );
    }
    if (errText.includes('GOOGLE_IDENTITY_REQUIRED')) {
      return new Response(
        JSON.stringify({ ok: false, code: 'GOOGLE_IDENTITY_REQUIRED' }),
        { status: 403, headers: CORS_HEADERS },
      );
    }
    if (errText.includes('INVALID_SUPPORT_')) {
      return new Response(
        JSON.stringify({ ok: false, code: 'INVALID_INPUT', error: errText.slice(0, 200) }),
        { status: 400, headers: CORS_HEADERS },
      );
    }
    return new Response(
      JSON.stringify({ ok: false, code: 'SERVER_ERROR', error: errText.slice(0, 200) }),
      { status: 500, headers: CORS_HEADERS },
    );
  }

  const ticket = (await rpcRes.json()) as Record<string, unknown>;

  if (dbSecret) {
    try {
      await fetch(`${supabaseUrl}/functions/v1/telegram-community-notify`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'x-webhook-secret': dbSecret,
        },
        body: JSON.stringify({
          cron_type: 'support_ticket_alert',
          ticket,
        }),
      });
    } catch (_) {}
  }

  return new Response(
    JSON.stringify({ ok: true, ticket }),
    { status: 200, headers: CORS_HEADERS },
  );
});
