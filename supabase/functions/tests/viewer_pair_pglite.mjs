// 🆕 R311(01 §8 미결 247 ⓐ · 314 · 설계 13 §8 R311) PGlite 하네스 — Edge Function `viewer-pair` 원문을 **실제 부트스트랩 SQL** 위에서 돌린다
// (함수 시험의 가짜 Supabase 가 흉내 낸 `pairing_claim` · 외래 키 · 자기 기기 행 정책 · 표 권한이 실물과 같은지).
// 🔵 CI 밖 로컬 도구(node + @electric-sql/pglite) — 함수 · 페어링 SQL · 표 권한이 바뀌는 PR 에서 손으로 돌린다(data_sync `tool/pglite/grants_harness.mjs` 와 같은 꼴).
// 쓰는 법: 1) 빈 폴더 <pg> 에서 npm init -y && npm install --ignore-scripts @electric-sql/pglite@0.5.15
//          2) 저장소 뿌리에서 node supabase/functions/tests/viewer_pair_pglite.mjs <pg> packages/data_sync/sql/supabase_bootstrap_full.sql
// 🔴 잡는 것: ⓐ service_role 에 `pairing_ticket` select 가 없으면(314 를 담기 앞의 판을 실행한 프로젝트) 502 ticket · 사용자 0 → 17 §6 «V-01 때»
//    ①의 한 줄을 붙여 넣으면 끝까지 ⓑ 🆕 R321 전문만으로(권한 줄을 따로 주지 않는다 · 자동 권한이 있는/없는 두 꼴) 끝까지 —
//    기기 행(viewer · ACTIVE · 소유자) · 티켓 지움 ⓒ 거절 셋 = SQL 글자 그대로 · 사용자 0 ⓓ 답을 잃은 클레임 = 되읽어 성공 · 지우기가 외래 키에
//    막힌다 · 먼저 지우면 늦은 클레임이 실패한다 ⓔ service_role 에 준 것은 두 열 읽기뿐이어도 된다(두 꼴 모두 다른 것은 걷힌다).
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { pathToFileURL } from 'node:url';

import { load } from './fake_supabase.mjs';

const [pgDir, fullPath] = process.argv.slice(2);
const { PGlite } = await import(pathToFileURL(`${pgDir}/node_modules/@electric-sql/pglite/dist/index.js`).href);
const full = readFileSync(fullPath, 'utf8');
const { handle } = await load();
const OWNER = '11111111-2222-4333-8444-555555555555';
// 17 §6 «V-01 때» ① — 앞 판을 실행한 프로젝트에 따로 붙여 넣는 한 줄(전문 맨 끝 문장과 같은 글자여야 한다).
const GRANT = 'grant select (ticket_hash, expires_at) on table public.pairing_ticket to service_role;';
const sha = (t) => createHash('sha256').update(t, 'utf8').digest('hex');

let pass = 0, fail = 0;
const ok = (c, m) => { if (c) { pass++; } else { fail++; console.log('FAIL', m); } };

async function boot(legacy = false) {
  const db = new PGlite();
  await db.exec(`
    create schema auth;
    create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
    grant usage on schema public, auth to anon, authenticated, service_role;
    grant execute on function auth.uid() to anon, authenticated;
    ${legacy ? 'alter default privileges in schema public grant all on tables to anon, authenticated, service_role;' : ''}
    insert into auth.users values ('${OWNER}');
  `);
  await db.exec(full);
  await db.exec(`insert into public.app_device (device_id, label, role, status, platform, owner_uid, auth_uid)
                 values ('op-1', '운영 폰', 'operator', 'ACTIVE', 'android', '${OWNER}', '${OWNER}')`);
  return db;
}

async function as(db, role, uid, sql, args = []) {
  await db.exec(`begin; set local role ${role}; set local request.jwt.claim.sub = '${uid ?? ''}';`);
  try {
    const r = await db.query(sql, args);
    await db.exec('commit');
    return [200, r.rows];
  } catch (e) {
    await db.exec('rollback');
    return [e.code === '42501' ? 403 : 409, { code: e.code, message: e.message }];
  }
}

const json = (status, body) => new Response(JSON.stringify(body), { status });

/** 가짜 관문 — GoTrue 는 auth.users 한 표로 · PostgREST 는 그 역할의 SQL 로. [faults] = 이름 → 'down' · 'lost' · 함수(앞에 끼운다). */
function backend(db, faults = {}) {
  const tokens = new Map(), passwords = new Map();
  let n = 0;
  const calls = [];
  const route = async (u, init) => {
    const at = `${init.method} ${u.pathname}`;
    const body = init.body ? JSON.parse(init.body) : undefined;
    const uid = tokens.get((init.headers.authorization ?? '').replace('Bearer ', ''));
    if (at === 'GET /rest/v1/pairing_ticket')
      return as(db, 'service_role', null, 'select expires_at from public.pairing_ticket where ticket_hash = $1',
        [u.searchParams.get('ticket_hash').slice(3)]);
    if (at === 'POST /auth/v1/admin/users') {
      await db.query('insert into auth.users values ($1)', [body.id]);
      passwords.set(`${body.email} ${body.password}`, body.id);
      return [200, { id: body.id }];
    }
    if (at === 'POST /auth/v1/token') {
      const id = passwords.get(`${body.email} ${body.password}`);
      const t = `acc-${++n}`;
      tokens.set(t, id);
      return [200, { access_token: t, refresh_token: `ref-${n}` }];
    }
    if (at === 'POST /rest/v1/rpc/pairing_claim')
      return as(db, 'authenticated', uid, 'select * from public.pairing_claim($1, $2, $3, $4)',
        [body.p_ticket_nonce, body.p_device_id, body.p_label, body.p_platform]);
    if (at === 'GET /rest/v1/app_device')
      return as(db, 'authenticated', uid, 'select device_id from public.app_device');
    if (init.method === 'DELETE') {
      try {
        const r = await db.query('delete from auth.users where id = $1', [u.pathname.split('/').pop()]);
        return r.affectedRows === 1 ? [200, {}] : [404, { error_code: 'user_not_found' }];
      } catch {
        return [500, { error_code: 'unexpected_failure' }];
      }
    }
    throw new Error(at);
  };
  const nameOf = (u, m) => (m === 'DELETE' ? 'delete' : u.pathname.split('/').pop());
  return {
    calls,
    deps: {
      env: (k) => ({ SUPABASE_URL: 'http://gate', SUPABASE_SECRET_KEYS: '{"default":"sb_s"}', SUPABASE_PUBLISHABLE_KEYS: '{"default":"sb_p"}' })[k],
      now: () => Date.now(),
      uuid: () => crypto.randomUUID(),
      bytes: (k) => crypto.getRandomValues(new Uint8Array(k)),
      timeout: (ms) => AbortSignal.timeout(ms),
      fetch: async (url, init) => {
        const u = new URL(url);
        const name = nameOf(u, init.method);
        calls.push(name);
        const f = faults[name]?.shift();
        if (f === 'down') throw new Error('망');
        if (typeof f === 'function') await f(() => route(u, init));
        const [status, body] = await route(u, init);
        if (f === 'lost') throw new Error('답을 잃음');
        return json(status, body);
      },
    },
  };
}

const ticket = (db, nonce, minutes = 15) =>
  db.query(
    `insert into public.pairing_ticket (owner_uid, ticket_hash, issued_by_device, issued_at, expires_at)
     values ($1, $2, 'op-1', now(), now() + make_interval(mins => $3))
     on conflict (owner_uid) do update set ticket_hash = excluded.ticket_hash, expires_at = excluded.expires_at`,
    [OWNER, sha(nonce), minutes],
  );

async function pair(b, over = {}) {
  const res = await handle(
    new Request('http://gate/functions/v1/viewer-pair', {
      method: 'POST',
      headers: { apikey: 'sb_p' },
      body: JSON.stringify({ p_ticket_nonce: '논스-1', p_device_id: 'v-1', p_label: ' 아이폰 ', p_platform: 'ios', ...over }),
    }),
    b.deps,
  );
  return [res.status, await res.json()];
}

const users = async (db) => Number((await db.query(`select count(*) as n from auth.users where id <> '${OWNER}'`)).rows[0].n);
const viewers = async (db) => (await db.query(`select * from public.app_device where role = 'viewer'`)).rows;
const tickets = async (db) => Number((await db.query('select count(*) as n from public.pairing_ticket')).rows[0].n);
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

// ⓐ 권한이 없다(앞 판) → 한 줄을 붙여 넣는다.
{
  const db = await boot();
  ok(full.endsWith(`\n${GRANT}\n\ncommit;\n`), '전문 맨 끝 문장 = 같은 한 줄');
  await db.exec('revoke all on table public.pairing_ticket from service_role');
  await ticket(db, '논스-1');
  const raw = await as(db, 'service_role', null, 'select expires_at from public.pairing_ticket');
  ok(raw[1].code === '42501', `권한 없이 읽기 = 42501(${JSON.stringify(raw)})`);
  const b = backend(db);
  const r = await pair(b);
  ok(same(r, [502, { step: 'ticket' }]), `권한 없음 = 502 ticket(${JSON.stringify(r)})`);
  ok(same(b.calls, ['pairing_ticket']) && (await users(db)) === 0, '권한 없음 = 사용자 0');
  await db.exec(GRANT);
  const [status, body] = await pair(backend(db));
  ok(status === 200 && body.code === null, `한 줄을 붙여 넣으면 끝까지(${JSON.stringify(body)})`);
}

// 🔴 여기부터 권한 줄을 따로 주지 않는다 — 전문이 준다(R321).
const ready = async (nonce = '논스-1', minutes = 15, legacy = false) => {
  const db = await boot(legacy);
  await ticket(db, nonce, minutes);
  return db;
};

// ⓑ 끝까지 — 자동 권한이 없는/있는 두 꼴.
for (const legacy of [false, true]) {
  const db = await ready('논스-1', 15, legacy);
  const b = backend(db);
  const [status, body] = await pair(b);
  ok(status === 200 && body.code === null && body.refresh_token === 'ref-1' && body.device_id === 'v-1', `성공(${JSON.stringify(body)})`);
  const [v = {}] = await viewers(db);
  ok(v.device_id === 'v-1' && v.label === '아이폰' && v.status === 'ACTIVE' && v.platform === 'ios' && v.owner_uid === OWNER, '기기 행');
  ok(v.auth_uid !== OWNER && (await users(db)) === 1 && (await tickets(db)) === 0, '사용자 하나 · 티켓 지움');
  const again = await pair(backend(db), { p_device_id: 'v-2' });
  ok(same(again, [200, { code: 'PAIRING_TICKET_INVALID' }]) && (await users(db)) === 1, '같은 티켓 다시 = 무효');
  // ⓔ 준 것은 두 열 읽기뿐.
  for (const sql of ['select owner_uid from public.pairing_ticket', 'delete from public.pairing_ticket', 'select * from public.app_device', 'truncate public.command_queue cascade']) {
    ok((await as(db, 'service_role', null, sql))[1].code === '42501', `service_role ${sql} = 42501`);
  }
}

// ⓒ 거절 — 확인에서 · 클레임에서.
for (const [name, arrange, code, made] of [
  ['논스 다름', (db) => ticket(db, '다른 논스'), 'PAIRING_TICKET_INVALID', false],
  ['만료', (db) => ticket(db, '논스-1', -1), 'PAIRING_TICKET_EXPIRED', false],
  ['낸 기기 회수', (db) => db.exec(`update public.app_device set status = 'REVOKED' where device_id = 'op-1'`), 'PAIRING_TICKET_INVALID', true],
  ['있는 기기 id', (db) => db.exec(`insert into public.app_device (device_id, label, role, status, owner_uid, auth_uid) values ('v-1', 'x', 'viewer', 'REVOKED', '${OWNER}', '${OWNER}')`), 'PAIRING_DEVICE_NOT_ELIGIBLE', true],
]) {
  const db = await ready();
  await arrange(db);
  const b = backend(db);
  const r = await pair(b);
  ok(same(r, [200, { code }]), `${name} = ${code}(${JSON.stringify(r)})`);
  ok(b.calls.includes('users') === made && (await users(db)) === 0, `${name} 사용자 0`);
  ok(b.calls.includes('delete') === made && !b.calls.includes('app_device'), `${name} 지우기 · 되읽지 않음`);
}

// ⓓ 답을 잃은 클레임.
{
  const db = await ready();
  const b = backend(db, { pairing_claim: ['lost'] });
  const r = await pair(b);
  ok(r[0] === 200 && r[1].code === null && same(b.calls.slice(3), ['pairing_claim', 'app_device']), `되읽어 성공(${JSON.stringify(r)})`);
}
{
  const db = await ready();
  const b = backend(db, { pairing_claim: ['lost'], app_device: ['down'] });
  const r = await pair(b);
  ok(r[0] === 200 && r[1].code === null, `지우기가 외래 키에 막혀 다시 읽어 성공(${JSON.stringify(r)})`);
  ok(same(b.calls.slice(3), ['pairing_claim', 'app_device', 'delete', 'app_device']) && (await users(db)) === 1, '성공한 사용자를 지우지 않는다');
}
{
  // 클레임이 늦다 — 되읽은 뒤 · 지우기 앞에 닿는다.
  const db = await ready();
  let late;
  const b = backend(db, { pairing_claim: [(run) => { late = run; throw new Error('답을 잃음'); }], delete: [() => late()] });
  const r = await pair(b);
  ok(r[0] === 200 && r[1].code === null && (await viewers(db)).length === 1, `늦은 클레임 = 성공(${JSON.stringify(r)})`);
}
{
  // 먼저 지워졌다 — 늦은 클레임은 외래 키에 막힌다.
  const db = await ready();
  let late;
  const b = backend(db, { pairing_claim: [(run) => { late = run; throw new Error('답을 잃음'); }] });
  const r = await pair(b);
  ok(same(r, [502, { step: 'claim' }]) && (await users(db)) === 0, `먼저 지움 = 502(${JSON.stringify(r)})`);
  const [status, body] = (await late?.()) ?? [0, {}];
  ok(status === 409 && body.code === '23503' && (await viewers(db)).length === 0, `늦은 클레임 = 외래 키(${JSON.stringify(body)})`);
  ok((await tickets(db)) === 1, '티켓 그대로');
}
{
  // 같은 클레임이 두 번 닿아 뒤의 답(기기 자격 없음)을 받았다 = 성공.
  const db = await ready();
  const b = backend(db, { pairing_claim: [async (run) => void (await run())] });
  const r = await pair(b);
  ok(r[0] === 200 && r[1].code === null && (await viewers(db)).length === 1, `두 번 닿음 = 성공(${JSON.stringify(r)})`);
  ok(same(b.calls.slice(3), ['pairing_claim', 'delete', 'app_device']), '두 번 닿음 — 지우기가 막혀 되읽음');
}
{
  // 남의 기기 행이 있는 id — 지우지 못해도 성공이 되지 않는다(자기 행만 본다).
  const db = await ready();
  await db.exec(`insert into public.app_device (device_id, label, role, status, owner_uid, auth_uid) values ('v-1', 'x', 'viewer', 'ACTIVE', '${OWNER}', '${OWNER}')`);
  const b = backend(db, { delete: ['down'] });
  const r = await pair(b);
  ok(same(r, [200, { code: 'PAIRING_DEVICE_NOT_ELIGIBLE' }]) && (await users(db)) === 0, `남의 기기 id(${JSON.stringify(r)})`);
  ok(same(b.calls.slice(4), ['delete', 'app_device', 'delete']), '한 번 더 지운다');
}
{
  // NUL — Postgres 에 닿기 전에 막는다.
  const db = await ready();
  const b = backend(db);
  ok(same(await pair(b, { p_label: 'a\u0000b' }), [400, { step: 'request' }]) && b.calls.length === 0, 'NUL = 400');
}
{
  // 나란히 — 하나만.
  const db = await ready();
  const b = backend(db);
  // PGlite 는 연결이 하나라 트랜잭션이 섞이지 않게 차례로 세운다(동시성 자체는 실 프로젝트 몫).
  let chain = Promise.resolve();
  const inner = b.deps.fetch;
  b.deps.fetch = (u, i) => (chain = chain.then(() => inner(u, i), () => inner(u, i)));
  const rs = await Promise.all([pair(b, { p_device_id: 'a' }), pair(b, { p_device_id: 'b' })]);
  ok(rs.filter((r) => r[1].code === null).length === 1, `나란히 = 하나만(${JSON.stringify(rs)})`);
  ok((await users(db)) === 1 && (await viewers(db)).length === 1, '나란히 = 사용자 · 기기 하나');
}

console.log(`통과 ${pass} · 실패 ${fail}`);
process.exit(fail === 0 ? 0 : 1);
