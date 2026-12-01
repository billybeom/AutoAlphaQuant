// 시험 도우미 — 가짜 Supabase(GoTrue 관리 · 로그인 · PostgREST 티켓 · 클레임 · 기기 행)와 함수 올리기(설계 13 §8 R311).
//
// 🔴 함수(`viewer-pair/index.ts`)의 판정을 부르지 않는다 — `pairing_claim` 은 SQL 원문(data_sync `sql/supabase_command_pairing_rpc.sql`)의
//    차례를 따로 옮겨 적었다. 실 프로젝트 호출 0 · 배포 0 · 모듈 0.
// 🔴 공개 키 · 비밀 키 · 사용자 토큰의 자격을 모두 본다 — 자격이 틀린 부름은 통과하지 않는다(401 · 403).
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';

export const source = readFileSync(new URL('../viewer-pair/index.ts', import.meta.url), 'utf8');

/** 함수 원문을 글자 그대로 올린다(형 표기가 없는 TypeScript = JavaScript). */
export const load = () => import(`data:text/javascript;base64,${Buffer.from(source).toString('base64')}`);

export const OWNER = '11111111-2222-4333-8444-555555555555';
export const NONCE = 'nonce-SECRET-1';
export const DEVICE = 'viewer-device-SECRET';
export const SECRET = 'sb_secret_SECRET-0';
export const OPEN = 'sb_publishable_PUBLIC-0';
export const LEGACY_SECRET = 'eyJ.service_role.SECRET';
export const LEGACY_OPEN = 'eyJ.anon.PUBLIC';
export const URL_BASE = 'https://ref.example.supabase.co';

const sha = (text) => createHash('sha256').update(text, 'utf8').digest('hex');
const LOST = Symbol('답을 잃음');

export class FakeSupabase {
  /** 손잡이 이름 = ticket · create · login · claim · device · delete — 값 = 차례대로 쓸 꼴(null = 정상). */
  faults = {};
  calls = [];
  users = new Map();
  sessions = new Map();
  refresh = new Map();
  openKeys = [OPEN, LEGACY_OPEN];
  devices = [{ device_id: 'op-1', label: '운영 폰', role: 'operator', status: 'ACTIVE', owner_uid: OWNER, auth_uid: OWNER }];
  tickets = [];
  ticketGrant = true;
  ignoresId = false;
  clock = Date.parse('2026-12-01T09:00:00Z');
  settings = {
    SUPABASE_URL: URL_BASE,
    SUPABASE_SECRET_KEYS: JSON.stringify({ default: SECRET }),
    SUPABASE_PUBLISHABLE_KEYS: JSON.stringify({ default: OPEN }),
  };
  made = 0;
  deleted = [];
  limits = [];
  #pending = [];
  #serial = 0;

  issue(nonce = NONCE, ms = 900_000) {
    this.tickets = this.tickets.filter((t) => t.owner_uid !== OWNER);
    this.tickets.push({
      owner_uid: OWNER,
      ticket_hash: sha(nonce),
      issued_by_device: 'op-1',
      expires_at: new Date(this.clock + ms).toISOString(),
    });
    return this;
  }

  get deps() {
    const controllers = new Map();
    this.controllers = controllers;
    return {
      env: (name) => this.settings[name],
      fetch: (url, init) => this.fetch(url, init),
      now: () => this.clock,
      uuid: () => this.uuid(),
      bytes: (n) => new Uint8Array(n).map((_, i) => (i * 37 + 1 + this.#serial++) % 256),
      timeout: (ms) => {
        const c = new AbortController();
        controllers.set(c.signal, [c, ms]);
        this.limits.push(ms);
        return c.signal;
      },
    };
  }

  uuid() {
    return `00000000-0000-4000-8000-${String(++this.#serial).padStart(12, '0')}`;
  }

  names() {
    return this.calls.map((c) => c.name);
  }

  async fetch(url, init) {
    const u = new URL(url);
    const name = this.#nameOf(init.method, u);
    const call = { name, url, method: init.method, headers: { ...init.headers }, body: init.body, init };
    this.calls.push(call);
    for (const p of this.#pending.filter((p) => p.at === name)) p.run();
    this.#pending = this.#pending.filter((p) => p.at !== name);
    const queue = this.faults[name] ?? [];
    const fault = (Array.isArray(queue) ? queue.shift() : queue) ?? null;
    const run = () => this.#route(name, u, init);
    if (fault === null) return run();
    if (fault === 'down') throw new TypeError('망');
    if (fault === 'lost') return run(), this.#fail();
    if (fault === 'twice') return run(), run(); // 중간 서버가 같은 청을 두 번 보냈다.
    if (fault === 'hang') return this.#hang(init.signal);
    if (fault === 'hangAfter') return run(), this.#hang(init.signal);
    if (fault === 'empty') return run(), new Response(null, { status: 204 });
    if (fault === 'html') return new Response('<html>로그인</html>', { status: 200 });
    if (fault.late) {
      this.#pending.push({ at: fault.late, run });
      return this.#fail();
    }
    if (fault.slow !== undefined) return (this.clock += fault.slow), run();
    if (fault.effect) return run(), json(fault.body, fault.status);
    return json(fault.body, fault.status);
  }

  #fail() {
    throw new TypeError(String(LOST));
  }

  /** 끊는 신호가 울릴 때까지 — 가짜 시계를 상한만큼 돌리고 곧바로 울린다. */
  #hang(signal) {
    const [c, ms] = this.controllers.get(signal);
    this.clock += ms;
    return new Promise((_, reject) => {
      signal.addEventListener('abort', () => reject(signal.reason));
      queueMicrotask(() => c.abort(new DOMException('상한', 'TimeoutError')));
    });
  }

  #nameOf(method, u) {
    const at = `${method} ${u.pathname}${u.searchParams.has('grant_type') ? `?grant_type=${u.searchParams.get('grant_type')}` : ''}`;
    if (at === 'GET /rest/v1/pairing_ticket') return 'ticket';
    if (at === 'POST /auth/v1/admin/users') return 'create';
    if (at === 'POST /auth/v1/token?grant_type=password') return 'login';
    if (at === 'POST /rest/v1/rpc/pairing_claim') return 'claim';
    if (at === 'GET /rest/v1/app_device') return 'device';
    if (/^DELETE \/auth\/v1\/admin\/users\/[^/]+$/.test(at)) return 'delete';
    return `모르는 부름 ${at}`;
  }

  /** 관문 — 머리로 역할을 정한다(모르면 null = 401). */
  #roleOf(h) {
    const bearer = h.authorization;
    if (h.apikey === SECRET && bearer === undefined) return { role: 'service_role' };
    if (h.apikey === LEGACY_SECRET && bearer === `Bearer ${LEGACY_SECRET}`) return { role: 'service_role' };
    if (!this.openKeys.includes(h.apikey)) return null;
    if (bearer === undefined) return { role: 'anon' };
    const uid = this.sessions.get(bearer.replace(/^Bearer /, ''));
    return uid === undefined ? null : { role: 'authenticated', uid };
  }

  #route(name, u, init) {
    const who = this.#roleOf(init.headers);
    if (who === null) return json({ message: 'Invalid API key' }, 401);
    const body = init.body === undefined ? undefined : JSON.parse(init.body);
    switch (name) {
      case 'ticket': {
        if (who.role !== 'service_role' || !this.ticketGrant) return denied('pairing_ticket');
        if (u.searchParams.get('select') !== 'expires_at') return json({ message: 'select' }, 400);
        const want = /^eq\.([0-9a-f]{64})$/.exec(u.searchParams.get('ticket_hash') ?? '')?.[1];
        if (want === undefined || [...u.searchParams].length !== 2) return json({ message: 'filter' }, 400);
        return json(this.tickets.filter((t) => t.ticket_hash === want).map((t) => ({ expires_at: t.expires_at })));
      }
      case 'create': {
        if (who.role !== 'service_role') return json({ error_code: 'not_admin' }, 403);
        if (!/^[^@\s]+@[^@\s]+\.[a-z]+$/.test(body.email)) return json({ error_code: 'validation_failed' }, 400);
        if ([...this.users.values()].some((v) => v.email === body.email)) return json({ error_code: 'email_exists' }, 422);
        const id = this.ignoresId ? this.uuid() : body.id;
        this.users.set(id, { email: body.email, password: body.password, confirmed: body.email_confirm === true });
        this.made++;
        return json({ id, email: body.email, role: 'authenticated' });
      }
      case 'login': {
        if (who.role !== 'anon') return json({ message: 'Invalid API key' }, 401);
        const found = [...this.users].find(([, v]) => v.email === body.email && v.password === body.password);
        if (found === undefined) return json({ error_code: 'invalid_credentials' }, 400);
        if (!found[1].confirmed) return json({ error_code: 'email_not_confirmed' }, 400);
        const n = ++this.#serial;
        this.sessions.set(`acc-SECRET-${n}`, found[0]);
        this.refresh.set(`ref-SECRET-${n}`, found[0]);
        return json({ access_token: `acc-SECRET-${n}`, refresh_token: `ref-SECRET-${n}`, expires_in: 3600, user: { id: found[0] } });
      }
      case 'claim': {
        if (who.role !== 'authenticated') return denied('function pairing_claim');
        const names = Object.keys(body).sort().join();
        if (names !== 'p_device_id,p_label,p_platform,p_ticket_nonce') return json({ code: 'PGRST202' }, 404);
        if (Object.values(body).some((v) => v?.includes('\u0000'))) return json({ code: '22P05' }, 400); // Postgres 는 NUL 을 담지 못한다.
        if (!this.users.has(who.uid)) return json({ code: '23503' }, 409);
        return json([{ code: this.#claim(who.uid, body), epoch: null, expires_at: null }]);
      }
      case 'device': {
        if (who.role !== 'authenticated') return denied('app_device');
        if (u.search !== '?select=device_id') return json({ message: 'select' }, 400);
        return json(
          this.devices.filter((d) => d.owner_uid === who.uid || d.auth_uid === who.uid).map((d) => ({ device_id: d.device_id })),
        );
      }
      case 'delete': {
        if (who.role !== 'service_role') return json({ error_code: 'not_admin' }, 403);
        if (body?.should_soft_delete !== false) return json({ error_code: 'validation_failed' }, 400);
        const id = u.pathname.split('/').pop();
        if (!this.users.has(id)) return json({ error_code: 'user_not_found' }, 404);
        // app_device.auth_uid references auth.users(id) — 기기 행이 있으면 지워지지 않는다.
        if (this.devices.some((d) => d.auth_uid === id)) return json({ error_code: 'unexpected_failure' }, 500);
        this.users.delete(id);
        for (const [k, v] of this.refresh) if (v === id) this.refresh.delete(k);
        this.deleted.push(id);
        return json({});
      }
      default:
        throw new Error(name);
    }
  }

  /** `pairing_claim` 본문의 차례(SQL 원문). */
  #claim(uid, a) {
    const no = 'PAIRING_DEVICE_NOT_ELIGIBLE';
    const bad = 'PAIRING_TICKET_INVALID';
    if (a.p_device_id === null || a.p_device_id.trim() === '' || a.p_label === null || a.p_label.trim() === '') return no;
    if (this.devices.some((d) => d.auth_uid === uid || d.device_id === a.p_device_id)) return no;
    if (a.p_ticket_nonce === null || a.p_ticket_nonce === '') return bad;
    const t = this.tickets.find(
      (t) =>
        t.ticket_hash === sha(a.p_ticket_nonce) &&
        this.devices.some(
          (d) => d.device_id === t.issued_by_device && d.owner_uid === t.owner_uid && d.role === 'operator' && d.status === 'ACTIVE',
        ),
    );
    if (t === undefined) return bad;
    if (t.owner_uid === uid) return no;
    if (Date.parse(t.expires_at) <= this.clock) return 'PAIRING_TICKET_EXPIRED';
    this.devices.push({
      device_id: a.p_device_id,
      label: a.p_label.trim(),
      role: 'viewer',
      status: 'ACTIVE',
      platform: a.p_platform,
      owner_uid: t.owner_uid,
      auth_uid: uid,
    });
    this.tickets = this.tickets.filter((x) => x !== t);
    return null;
  }

  /** 이 시험이 만든 뷰어 기기 행들. */
  get viewers() {
    return this.devices.filter((d) => d.role === 'viewer');
  }
}

export const json = (body, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });

const denied = (what) => json({ code: '42501', message: `permission denied for ${what}` }, 403);

/** 뷰어가 보내는 청. */
export const request = (over = {}, init = {}, key = OPEN) =>
  new Request(`${URL_BASE}/functions/v1/viewer-pair`, {
    method: 'POST',
    headers: { ...(key === null ? {} : { apikey: key }), 'content-type': 'application/json' },
    body: JSON.stringify({ p_ticket_nonce: NONCE, p_device_id: DEVICE, p_label: '아이폰', p_platform: 'ios', ...over }),
    ...init,
  });
