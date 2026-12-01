// @ts-nocheck — 형 표기가 없는 TypeScript(= JavaScript 부분집합)다: 시험이 이 글자를 그대로 node 에 올린다(배포 0 · 형 벗기기 도구 0).
//
// viewer-pair — 뷰어 페어링 Edge Function(설계 13 §8 R311 · R272 Y8 · R298 VT13 · 01 §8 미결 247 ⓐ · 04 §9-7).
//
// 🔵 왜 있나 — 뷰어 기기는 자기 Auth 사용자다(로그인 폼 0 · QR 만). 공개 가입이 꺼져 있어 뷰어가 스스로 사용자가 될 길이 없다 → 이 함수가
//    QR 의 티켓을 확인하고 사용자를 만들어 **그 사용자의 JWT 로** `pairing_claim`(계약 v1.41 · SQL 하나가 판정)을 부른 뒤 새로고침 토큰을 준다.
// 🔴 차례: ⓪ 공개 키를 든 부름만 · 본문은 4096바이트까지 · 10초까지(인터넷에 열려 있다 — 아무나 DB 를 읽게 하거나 본문으로 메모리를 채워 남의
//    페어링을 죽이지 못하게) ① 티켓을 **먼저** 확인한다(해시 · 만료) — 맞는 티켓이 없으면 사용자를 만들지 않는다(아무나 사용자를 쌓지 못하게)
//    ② Auth 사용자(무작위 주소 · 무작위 비밀번호 · 확인됨) ③ 그 사용자로 로그인 ④ 그 JWT 로 `pairing_claim` ⑤ 성공 = 새로고침 토큰 · 기기 id.
// 🔴 거절 · 중간 실패 = 만든 사용자를 지운다(두 번까지 · 다 지운 뒤에 답한다 · id 를 여기서 지어 넣으므로 만들기의 응답을 잃어도 지울 수 있다).
//    🔵 그래도 남을 수 있는 것 = 지우기가 두 번 다 닿지 않음 · 만들기가 지우기보다 늦게 닿음 · 함수가 도중에 죽음 — 남는 것은 **기기 행이 없는
//    사용자**(모든 정책이 ACTIVE 기기 행을 보므로 아무 힘이 없고 비밀번호를 아는 이가 없다) · 유효한 티켓을 든 부름마다 많아야 하나.
// 🔴 클레임의 답이 «성공»이 아니면 **그 사용자로** 자기 기기 행을 읽어 정한다 — 답을 잃었으면 먼저 읽는다 · 지우지 못했으면 읽는다 · 행이 있으면
//    성공이다. `app_device.auth_uid` 의 외래 키가 심판이다: 먼저 지워지면 늦은 클레임이 실패하고, 먼저 클레임되면 지워지지 않는다.
// 🔴 응답의 뜻 = 본문 `code` 하나(`pairing_claim` 글자 그대로 · null = 성공) · 200 = 판정 · 그 밖 = 판정하지 못함(본문 = 멈춘 자리 `step` 하나 —
//    배포 뒤 확인용 · 뷰어는 읽지 않는다) — 상태 · 문장으로 코드를 짓지 않는다(01 §50 K365). ① 이 내는 둘(무효 · 만료)은 SQL 과 같은 글자다 —
//    받아들이는 것은 늘 SQL 이 정하고, ① 은 거절만 한다(만료 = 이 함수의 시계 · 시차만큼 먼저 거절할 수 있다 — 할 일은 같다: 새 QR).
// 🔴 값(티켓 · 토큰 · 키 · 비밀번호 · 기기 id · 응답 본문)을 기록하지 않는다 — 기록하는 줄이 하나도 없다 · 주소에 싣는 것은 티켓의 해시와 사용자
//    id 뿐이다. 바깥 모듈 0(받아 실행하는 코드 0).
// 🔴 `SUPABASE_SECRET_KEYS`(옛 `SUPABASE_SERVICE_ROLE_KEY`)는 Supabase 가 함수 안에만 넣어 준다(X3 ⑨ — 어디에도 보관하지 않는다). 쓰는 곳 셋 =
//    티켓 읽기 · 사용자 만들기 · 지우기. 그 밖(로그인 · 클레임 · 기기 행)은 공개 키와 그 사용자의 토큰으로만.
//    🔴 티켓 읽기에는 표 권한이 있어야 한다(`pairing_ticket` 두 열 select → service_role — 부트스트랩 SQL 의 맨 끝 한 줄이 준다 · 01 §8 314 ·
//    R321: 2026-10-30 뒤 자동 권한이 없고, 있던 옛 자동 권한도 그 SQL 이 걷는다 — 여기서 다른 표 · 열을 만지려면 그 줄부터 고친다).
//    권한이 없으면 사용자를 만들지 않고 502 · `step` = ticket(닫힌 쪽).
// 🔵 배포 = 발주자(17 절차서 «V-01 때»): 이름 `viewer-pair` · 함수 관문 `verify_jwt` **끔**(뷰어는 아직 로그인 전이라 JWT 가 없고, 공개 키만 든
//    부름을 관문이 받는지는 문서마다 다르다 — 켜도 부르는 이를 가르지 못한다. 판정은 이 안의 티켓). 🔴 `supabase/config.toml` 을 두지 않는다 —
//    `supabase config push` 가 공개 가입을 다시 켤 수 있다.
// 🔵 시한: 부름 하나 10초(지우기 5초) · 클레임은 청을 받은 때부터 15초 안에만 시작한다(본문을 받는 시간도 든다) — 가장 오래 걸려도
//    15 + 10(클레임) + 10(읽기) + 5(지우기) + 10(읽기) + 5(지우기) = 55초(뷰어가 기다리는 60초 안).

const LIMIT_MS = 10_000;
const DELETE_MS = 5_000;
const BUDGET_MS = 15_000;
const BODY_MAX = 4096;

// ───── 계약 글자(시험이 domain_contracts · SQL 원문과 대조) ─────

const TICKET_INVALID = 'PAIRING_TICKET_INVALID';
const TICKET_EXPIRED = 'PAIRING_TICKET_EXPIRED';
const DEVICE_NOT_ELIGIBLE = 'PAIRING_DEVICE_NOT_ELIGIBLE';
const CODES = [TICKET_INVALID, TICKET_EXPIRED, DEVICE_NOT_ELIGIBLE];

// ───── 판정(순수 함수 — 네트워크 0) ─────

/** 청한 본문 → 클레임 인자 넷 · 꼴이 아니면 null(제어 글자 = Postgres 가 뒤늦게 거절하는 글자 — 여기서 막는다). */
export function requestOf(text) {
  const json = jsonOf(text);
  if (!isRecord(json)) return null;
  const { p_ticket_nonce, p_device_id, p_label } = json;
  const p_platform = json.p_platform ?? null;
  if (!isText(p_ticket_nonce) || !isText(p_label)) return null;
  if (!isWord(p_device_id) || p_device_id.length > 128) return null;
  if (p_platform !== null && !isText(p_platform)) return null;
  return { p_ticket_nonce, p_device_id, p_label, p_platform };
}

/** 티켓 행들 → null = 쓸 수 있다 · 글자 = 거절 · undefined = 읽지 못했다(표 권한 없음 · 5xx · 꼴 아님). */
export function ticketRefusalOf(answer, now) {
  const rows = rowsOf(answer);
  if (rows === null) return undefined;
  if (rows.length === 0) return TICKET_INVALID;
  const ends = rows.map((row) => (typeof row.expires_at === 'string' ? Date.parse(row.expires_at) : NaN));
  if (ends.some(Number.isNaN)) return undefined;
  return ends.some((end) => end > now) ? null : TICKET_EXPIRED;
}

/** `pairing_claim` 한 행 → null = 성공 · 글자 = 거절 · undefined = 모른다(답을 잃음 · 오류 · 꼴 아님 · 모르는 글자). */
export function claimCodeOf(answer) {
  const rows = rowsOf(answer);
  if (rows === null || rows.length !== 1) return undefined;
  const code = rows[0].code;
  return code === null || CODES.includes(code) ? code : undefined;
}

/** 로그인 응답 → 두 토큰 · 꼴이 아니면 null. */
export function sessionOf(answer) {
  if (answer?.status !== 200) return null;
  const access = answer.body?.access_token;
  const refresh = answer.body?.refresh_token;
  return isWord(access) && isWord(refresh) ? { access, refresh } : null;
}

/** 만든 사용자의 id · 꼴이 아니면 null. */
export function userIdOf(answer) {
  const id = answer?.status === 200 || answer?.status === 201 ? answer.body?.id : null;
  return typeof id === 'string' && /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(id) ? id : null;
}

/** 지우기의 답 → 그 사용자가 이제 없다(본문은 보지 않는다 — 단 404 는 GoTrue 의 «없는 사용자»일 때만: 관문의 404 는 닿지 않은 것이다). */
export function goneOf(answer) {
  if (answer === null) return false;
  if (answer.status === 404) return [answer.body?.error_code, answer.body?.code].includes('user_not_found');
  return answer.status < 300;
}

/** 함수 안 환경 → 주소 · 비밀 키 · 공개 키들 · 하나라도 없으면 null. */
export function settingsOf(env) {
  const url = env('SUPABASE_URL');
  const secret = defaultKeyOf(keysOf(env('SUPABASE_SECRET_KEYS'))) ?? env('SUPABASE_SERVICE_ROLE_KEY');
  const opens = [...Object.values(keysOf(env('SUPABASE_PUBLISHABLE_KEYS'))), env('SUPABASE_ANON_KEY')].filter(isWord);
  return url && secret && opens.length > 0 ? { url: url.replace(/\/+$/, ''), secret, opens } : null;
}

/** `{"이름": "키"}` 꾸러미(없음 · 꼴 아님 = 빈 꾸러미). */
function keysOf(text) {
  const keys = jsonOf(text);
  return isRecord(keys) ? keys : {};
}

/** `default` · 하나뿐이면 그것 · 여럿인데 `default` 가 없으면 고르지 않는다(null). */
function defaultKeyOf(keys) {
  const names = Object.keys(keys);
  const key = keys.default ?? (names.length === 1 ? keys[names[0]] : null);
  return isWord(key) ? key : null;
}

/** 비밀 키의 머리 — 새 키(`sb_secret_…`)는 `apikey` 에만(JWT 가 아니다) · 옛 service_role JWT 는 둘 다. */
export function secretHeaders(secret) {
  return secret.startsWith('sb_') ? { apikey: secret } : { apikey: secret, authorization: `Bearer ${secret}` };
}

const isRecord = (v) => typeof v === 'object' && v !== null && !Array.isArray(v);
const isWord = (v) => typeof v === 'string' && /^[\x21-\x7e]+$/.test(v);
const isText = (v) => typeof v === 'string' && v.trim() !== '' && !/[\x00-\x1f\x7f]/.test(v);

function jsonOf(text) {
  try {
    return JSON.parse(text);
  } catch {
    return undefined;
  }
}

/** 200 · 객체 배열 → 행 · 아니면 null. */
function rowsOf(answer) {
  return answer?.status === 200 && Array.isArray(answer.body) && answer.body.every(isRecord) ? answer.body : null;
}

// ───── 부르기 ─────

/** [deps] = { env · fetch · now(밀리초) · uuid · bytes(n) · timeout(밀리초 → 끊는 신호) } — 시험이 바꿔 넣는다. */
export async function handle(req, deps) {
  try {
    const until = deps.now() + BUDGET_MS;
    if (req.method !== 'POST') return reply(405, { step: 'request' });
    const settings = settingsOf(deps.env);
    if (settings === null) return reply(500, { step: 'settings' });
    const open = req.headers.get('apikey');
    if (!settings.opens.includes(open)) return reply(401, { step: 'key' });
    const ask = requestOf(await bodyOf(req, deps.timeout(LIMIT_MS)));
    if (ask === null) return reply(400, { step: 'request' });
    return await pair(ask, settings, open, until, deps);
  } catch {
    return reply(500, { step: 'error' });
  }
}

/** 본문을 [BODY_MAX]바이트까지만 · [signal] 까지만 받는다 — 넘으면 · 늦으면 빈 글자(= 꼴 아님). */
async function bodyOf(req, signal) {
  if (Number(req.headers.get('content-length')) > BODY_MAX || req.body === null) return '';
  const reader = req.body.getReader();
  const stop = () => reader.cancel().catch(() => {});
  signal.addEventListener('abort', stop);
  try {
    const decoder = new TextDecoder();
    let size = 0;
    let text = '';
    for (;;) {
      const { done, value } = await reader.read();
      if (signal.aborted) return '';
      if (done) return text + decoder.decode();
      size += value.byteLength;
      if (size > BODY_MAX) {
        stop();
        return '';
      }
      text += decoder.decode(value, { stream: true });
    }
  } finally {
    signal.removeEventListener('abort', stop);
  }
}

async function pair(ask, { url, secret }, open, until, deps) {
  const call = async (method, path, headers, body, limit = LIMIT_MS) => {
    if (limit <= 0) return null;
    try {
      const res = await deps.fetch(`${url}${path}`, {
        method,
        headers: { ...headers, 'content-type': 'application/json' },
        body: body === undefined ? undefined : JSON.stringify(body),
        redirect: 'error', // 키를 다른 곳으로 옮겨 싣지 않는다.
        signal: deps.timeout(limit),
      });
      return { status: res.status, body: jsonOf(await res.text()) };
    } catch {
      return null;
    }
  };
  const left = () => Math.min(LIMIT_MS, until - deps.now());
  const admin = secretHeaders(secret);

  // ① 티켓 먼저.
  const hash = hex(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(ask.p_ticket_nonce)));
  const ticket = await call('GET', `/rest/v1/pairing_ticket?select=expires_at&ticket_hash=eq.${hash}`, admin);
  const refusal = ticketRefusalOf(ticket, deps.now());
  if (refusal === undefined) return reply(502, { step: 'ticket' });
  if (refusal !== null) return reply(200, { code: refusal });

  // ② 사용자 — 여기서부터는 끝까지 가지 못하면 지운다.
  let uid = deps.uuid();
  let done = false; // 성공한 사용자다 · 이미 지웠다 — 더 지울 것이 없다.
  let tries = 2;
  const remove = async () => {
    tries--;
    const gone = goneOf(await call('DELETE', `/auth/v1/admin/users/${uid}`, admin, { should_soft_delete: false }, DELETE_MS));
    return (done = gone);
  };
  try {
    const email = `viewer-${deps.uuid()}@viewer.invalid`; // 받는 곳이 없는 주소(RFC 2606) — 메일을 보내지 않는다.
    const password = `Aa1-${base64Url(deps.bytes(32))}`; // 앞 넷 = 비밀번호 규칙(글자 종류)을 늘 채운다 · 기억하지 않는다.
    const made = userIdOf(await call('POST', '/auth/v1/admin/users', admin, { id: uid, email, password, email_confirm: true }, left()));
    if (made === null) return reply(502, { step: 'user' });
    uid = made;

    // ③ 그 사용자로 로그인.
    const session = sessionOf(
      await call('POST', '/auth/v1/token?grant_type=password', { apikey: open }, { email, password }, left()),
    );
    if (session === null || left() <= 0) return reply(502, { step: 'login' });

    // ④ 그 사용자로 클레임.
    const self = { apikey: open, authorization: `Bearer ${session.access}` };
    const mine = async () => // RLS 가 자기 행만 보인다(기기 id 를 주소에 싣지 않는다).
      rowsOf(await call('GET', '/rest/v1/app_device?select=device_id', self))?.some((row) => row.device_id === ask.p_device_id);
    const code = claimCodeOf(await call('POST', '/rest/v1/rpc/pairing_claim', self, ask));
    if (code !== null && !(code === undefined && (await mine()))) {
      // 거절 · 모름 → 지운다 · 지워지지 않았는데 기기 행이 있으면 클레임은 성공했다(외래 키가 막았다).
      if ((await remove()) || !(await mine())) return code === undefined ? reply(502, { step: 'claim' }) : reply(200, { code });
    }
    done = true;
    return reply(200, { code: null, refresh_token: session.refresh, device_id: ask.p_device_id });
  } finally {
    while (!done && tries > 0) await remove();
  }
}

function reply(status, body) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' },
  });
}

const hex = (buffer) => [...new Uint8Array(buffer)].map((b) => b.toString(16).padStart(2, '0')).join('');

const base64Url = (bytes) =>
  btoa(String.fromCharCode(...bytes)).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');

// ───── Supabase Edge Runtime 에서만 선다 ─────

if (typeof Deno !== 'undefined') {
  Deno.serve((req) => {
    const work = handle(req, {
      env: (name) => Deno.env.get(name),
      fetch: (url, init) => fetch(url, init),
      now: () => Date.now(),
      uuid: () => crypto.randomUUID(),
      bytes: (n) => crypto.getRandomValues(new Uint8Array(n)),
      timeout: (ms) => AbortSignal.timeout(ms),
    });
    globalThis.EdgeRuntime?.waitUntil?.(work); // 뷰어가 먼저 끊어도 지우기까지 마친다.
    return work;
  });
}
