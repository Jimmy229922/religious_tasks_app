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
  const timer = setTimeout(() => controller.abort(), 2500);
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

  let body: Record<string, unknown>;
  try {
    body = (await req.json()) as Record<string, unknown>;
  } catch (_) {
    return new Response(JSON.stringify({ ok: false, error: 'Invalid JSON' }), {
      status: 400,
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

  const rpcRes = await fetch(`${supabaseUrl}/rest/v1/rpc/report_app_error`, {
    method: 'POST',
    headers: {
      apikey: serviceKey,
      Authorization: `Bearer ${serviceKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      p_fingerprint: String(body.fingerprint ?? '').slice(0, 180),
      p_layer: String(body.layer ?? 'service').slice(0, 32),
      p_severity: String(body.severity ?? 'error').slice(0, 16),
      p_source: String(body.source ?? 'app').slice(0, 80),
      p_error_type: String(body.error_type ?? 'UnknownError').slice(0, 160),
      p_title: String(body.title ?? '').slice(0, 300),
      p_message: String(body.message ?? '').slice(0, 1000),
      p_stack_trace: String(body.stack_trace ?? '').slice(0, 6000),
      p_app_version: String(body.app_version ?? '').slice(0, 48),
      p_os_version: String(body.os_version ?? '').slice(0, 64),
      p_device_model: String(body.device_model ?? '').slice(0, 80),
      p_route: String(body.route ?? '').slice(0, 120),
      p_device_id: String(body.device_id ?? '').slice(0, 120),
      p_context:
        body.context && typeof body.context === 'object' && !Array.isArray(body.context)
          ? body.context
          : {},
      p_verified_user_id: verifiedUid,
    }),
  });

  if (!rpcRes.ok) {
    const errText = await rpcRes.text();
    return new Response(
      JSON.stringify({ ok: false, error: errText.slice(0, 300) }),
      { status: 500, headers: CORS_HEADERS },
    );
  }

  const result = (await rpcRes.json()) as Record<string, unknown>;
  const notifyReason = result.notify_reason;

  if (notifyReason && dbSecret) {
    try {
      await fetch(`${supabaseUrl}/functions/v1/telegram-community-notify`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'x-webhook-secret': dbSecret,
        },
        body: JSON.stringify({
          cron_type: 'app_error_alert',
          alert: result,
        }),
      });
    } catch (_) {}
  }

  return new Response(
    JSON.stringify({
      ok: true,
      accepted: result.accepted === true,
      short_id: result.short_id ?? null,
    }),
    { status: 200, headers: CORS_HEADERS },
  );
});
