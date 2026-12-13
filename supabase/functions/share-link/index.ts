const PLAY_STORE_URL =
  'https://play.google.com/store/apps/details?id=com.jimmy.religiousapp';

Deno.serve(async (req: Request) => {
  const url = new URL(req.url);
  const format = (url.searchParams.get('format') ?? '').toLowerCase();
  const rawCode = url.searchParams.get('circle') ?? '';
  const cleanCode = rawCode.replace(/[^A-Za-z0-9]/g, '').toUpperCase();

  if (format === 'json') {
    let circle: Record<string, unknown> | null = null;
    if (cleanCode.length >= 4) {
      const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
      const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
      if (supabaseUrl && serviceKey) {
        try {
          const res = await fetch(
            `${supabaseUrl}/rest/v1/shared_dhikr_circles?share_code=eq.${encodeURIComponent(cleanCode)}&is_active=eq.true&select=share_code,title,dhikr_phrase,intention_text,creator_name,target_count,current_count,participants_count&limit=1`,
            {
              headers: {
                apikey: serviceKey,
                Authorization: `Bearer ${serviceKey}`,
              },
            },
          );
          if (res.ok) {
            const rows = (await res.json()) as Array<Record<string, unknown>>;
            if (rows.length > 0) {
              circle = rows[0];
            }
          }
        } catch (_) {}
      }
    }
    return new Response(
      JSON.stringify({ ok: circle !== null, circle }),
      {
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Access-Control-Allow-Origin': '*',
          'Cache-Control': 'no-store',
        },
      },
    );
  }

  return Response.redirect(PLAY_STORE_URL, 302);
});
