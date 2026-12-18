export const TELEGRAM_API = 'https://api.telegram.org/bot';

export function escapeHtml(value: unknown): string {
  return String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
}

export function timingSafeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

export async function callTelegram(
  botToken: string,
  method: string,
  payload: Record<string, unknown>,
): Promise<Response> {
  return fetch(`${TELEGRAM_API}${botToken}/${method}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload),
  });
}

export async function supabaseRest(
  path: string,
  init: RequestInit = {},
): Promise<Response> {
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

export function formatRemainingBan(
  banUntilRaw: unknown,
  isPermRaw?: unknown,
): string | null {
  if (isPermRaw === true) return 'حظر دائم 🛑';
  if (!banUntilRaw) return null;
  const ms = Date.parse(String(banUntilRaw));
  if (!Number.isFinite(ms)) return null;
  const diffSec = Math.floor((ms - Date.now()) / 1000);
  if (diffSec <= 0) return null;
  const mins = Math.floor(diffSec / 60);
  const secs = diffSec % 60;
  if (mins >= 60) {
    const hrs = Math.floor(mins / 60);
    const remMins = mins % 60;
    return `${hrs} س ${remMins} د`;
  }
  return `${mins}:${String(secs).padStart(2, '0')} د`;
}

export function formatBanStageLabel(
  stageRaw: unknown,
  isPermRaw?: unknown,
  durationMinsRaw?: unknown,
): string {
  const stage = Number(stageRaw ?? 0);
  const mins = Number(durationMinsRaw ?? 0);
  if (isPermRaw === true || stage >= 4) {
    return 'المرحلة ٤/٤ — حظر دائم 🛑';
  }
  if (stage === 3) {
    return 'المرحلة ٣/٤ — حظر يوم كامل (٢٤ ساعة)';
  }
  if (stage === 2) {
    return 'المرحلة ٢/٤ — حظر ساعة كاملة (٦٠ دقيقة)';
  }
  if (stage === 1) {
    return `المرحلة ١/٤ — حظر مؤقت (${mins > 0 ? mins : 5} دقائق)`;
  }
  return 'لا توجد مخالفات نشطة (٠/٤)';
}

export function formatCairoTimestamp(isoRaw: unknown): string {
  if (!isoRaw) return '';
  const d = new Date(String(isoRaw));
  if (Number.isNaN(d.getTime())) return '';
  try {
    return new Intl.DateTimeFormat('en-GB', {
      timeZone: 'Africa/Cairo',
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
      hour12: true,
    }).format(d);
  } catch (_) {
    return d.toISOString().replace('T', ' ').slice(0, 16);
  }
}

export function getCairoTodayDate(): string {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Africa/Cairo',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(new Date());
}

export function buildNextBanTierHint(
  stage: number,
  isPerm: boolean,
): string {
  if (isPerm || stage >= 4) {
    return '🛑 <b>الحالة النهائية:</b> محظور بشكل دائم حتى تفك الحظر يدوياً.';
  }
  if (stage === 3) {
    return '⚠️ <b>التصعيد القادم:</b> إذا كرر المخالفة خلال ٤٨ ساعة بعد انتهاء اليوم سيصبح الحظر <b>دائماً 🛑</b>.';
  }
  if (stage === 2) {
    return '⚠️ <b>التصعيد القادم:</b> إذا كرر اليوم سيُحظر لمدة <b>يوم كامل (٢٤ ساعة)</b>.';
  }
  return '⚠️ <b>التصعيد القادم:</b> إذا كرر اليوم سيُحظر لمدة <b>ساعة كاملة</b>.';
}

export async function fetchUserEmailById(userId: string): Promise<string> {
  if (!userId) return '';
  try {
    const res = await supabaseRest(
      `user_verification_records?user_id=eq.${encodeURIComponent(userId)}&select=email&limit=1`,
    );
    if (!res.ok) return '';
    const rows = (await res.json()) as Array<Record<string, unknown>>;
    return String(rows[0]?.email ?? '').trim();
  } catch (_) {
    return '';
  }
}

export async function resolveUserIdsByQuery(rawQuery: string): Promise<string[]> {
  const q = rawQuery.trim();
  if (q.length < 2) return [];
  const res = await supabaseRest(
    `user_verification_records?or=(email.ilike.*${encodeURIComponent(q)}*,display_name.ilike.*${encodeURIComponent(q)}*)&limit=10&select=user_id`,
  );
  if (!res.ok) return [];
  const rows = (await res.json()) as Array<Record<string, unknown>>;
  return rows
    .map((r) => String(r.user_id ?? '').trim())
    .filter((id) => id.length > 0);
}
