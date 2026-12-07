// 🆕 D9e1(설계 13 §8 R339 · 01 §8 미결 228 ⓐ · 계약 v1.37 01 §46 K324 · K325) PGlite 하네스 — X1 계획 이전 리스 넘김 RPC
// (device_retire · lease_claim 셋째 인자 p_ticket_nonce · lease_revoke 티켓 지움)를 Postgres 16(WASM)에서 재고, 첫 이주 SQL
// (적용된 판 82c86beaf12a → 지금 판)이 옛 판 프로젝트를 새 판과 같은 함수 · 권한으로 올리는지 잰다.
// 🔵 CI 밖 로컬 도구(node + @electric-sql/pglite) — 리스 RPC 본문 · 이주 SQL 이 바뀌는 PR 에서 손으로 돌린다(lease_harness.mjs 와 같은 꼴).
// 쓰는 법:
//   1) 빈 폴더 <pg> 에서: npm init -y && npm install --ignore-scripts @electric-sql/pglite@0.5.15
//   2) packages/data_sync 에서: dart run tool/gen_supabase_bootstrap_full.dart
//   3) git show 0102a9dc:packages/data_sync/sql/supabase_bootstrap_full.sql > <old>   (판 82c86beaf12a — 발주자 프로젝트에 적용된 판)
//   4) node tool/pglite/lease_handover_harness.mjs <pg> sql/supabase_bootstrap_full.sql <old> sql/supabase_migrate_82c86beaf12a.sql
// 🔵 Supabase 흉내 = lease_harness.mjs 와 같다(auth.users · auth.uid() · 역할 anon · authenticated · service_role).
// 🔴 잡는 것:
//   Ⓐ 은퇴 = 한 트랜잭션(RETIRED · 리스 즉시 만료 · 티켓 해시 · 만료) · epoch 그대로 · 반환 expires_at = 티켓 만료 · 거부 차례
//   Ⓑ 대기 티켓 = 논스를 쥔 기기만(없음 REQUIRED · 다름 INVALID · 만료 EXPIRED — 다름 먼저) · 거부 = 리스 그대로 · 맞음 = epoch+1 · 티켓 지움
//   Ⓒ 재발급(이미 RETIRED ∧ 같은 epoch ∧ 클레임 전) = 티켓 교체 · 옛 논스 INVALID · 클레임 뒤 = LEASE_LOST
//   Ⓓ 응답 잃은 재시도(이미 보유 · 티켓 없음) = 같은 기기 규칙으로 성공(epoch 그대로)
//   Ⓔ 비상(lease_revoke) = 대기 티켓도 지운다
//   Ⓕ 이주 SQL — 옛 판 + 이주 = 새 판과 public 함수 정의 · 실행 권한이 같다 · 상태(리스 행) 그대로 · 두 번 = 같다 ·
//      부트스트랩 전 프로젝트 = 가드가 멈추고 아무것도 바뀌지 않는다 · 옛 두 인자 호출(이름 인자) 그대로 돈다
import { readFileSync } from 'node:fs';
import { createHash, randomBytes } from 'node:crypto';
import { pathToFileURL } from 'node:url';

const [pgDir, fullPath, oldPath, migPath] = process.argv.slice(2);
const { PGlite } = await import(pathToFileURL(`${pgDir}/node_modules/@electric-sql/pglite/dist/index.js`).href);
const full = readFileSync(fullPath, 'utf8');
const oldFull = readFileSync(oldPath, 'utf8');
const mig = readFileSync(migPath, 'utf8');

let pass = 0, fail = 0;
const ok = (c, m) => { if (c) { pass++; } else { fail++; console.log('FAIL', m); } };

const U = { op: '11111111-1111-1111-1111-111111111111', x: '99999999-9999-9999-9999-999999999999' };

async function fresh(sql) {
  const db = new PGlite();
  await db.exec(`
    create schema auth;
    create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
    grant usage on schema public, auth to anon, authenticated;
    grant execute on function auth.uid() to anon, authenticated;
    alter default privileges in schema public grant all on tables to anon, authenticated;
  `);
  if (sql) await db.exec(sql);
  await db.exec(`insert into auth.users values ('${U.op}'),('${U.x}')`);
  return db;
}

function api(db) {
  async function as(uid, f) {
    await db.exec(`set role authenticated; select set_config('request.jwt.claim.sub', '${uid}', false);`);
    try { return await f(); } finally { await db.exec(`reset role; select set_config('request.jwt.claim.sub', '', false);`); }
  }
  const rpc = async (uid, sql, args) => (await as(uid, () => db.query(sql, args))).rows[0];
  return {
    as,
    claim: (uid, dev, hash = null) => rpc(uid, `select code, epoch::int epoch, expires_at from lease_claim(p_device_id => $1, p_recovery_code_hash => $2)`, [dev, hash]),
    claimT: (uid, dev, nonce) => rpc(uid, `select code, epoch::int epoch, expires_at from lease_claim(p_device_id => $1, p_ticket_nonce => $2)`, [dev, nonce]),
    renew: (uid, dev, epoch) => rpc(uid, `select code, epoch::int epoch, expires_at from lease_renew($1, $2)`, [dev, epoch]),
    revoke: (uid, dev, code, newHash) => rpc(uid, `select code, epoch::int epoch, expires_at from lease_revoke($1, $2, $3)`, [dev, code, newHash]),
    retire: (uid, dev, epoch, hash, ttl) => rpc(uid, `select code, epoch::int epoch, expires_at from device_retire(p_device_id => $1, p_epoch => $2, p_ticket_nonce_hash => $3, p_ticket_ttl_minutes => $4)`, [dev, epoch, hash, ttl]),
    register: (uid, dev) => as(uid, () => db.query(
      `insert into app_device(device_id, label, role, status, platform, owner_uid, auth_uid) values ($1, '폰', 'viewer', 'PENDING', 'android', $2, $2)`, [dev, uid])),
    lease: async () => (await db.query(`select device_id, epoch::int epoch, expires_at, expires_at <= now() expired, ticket_hash, ticket_expires_at from operator_lease`)).rows[0],
    device: async (dev) => (await db.query(`select role, status from app_device where device_id = $1`, [dev])).rows[0],
  };
}

const norm = (c) => c.replace(/[^0-9A-Za-z]/g, '').toUpperCase();
const hashOf = (code) => { const salt = randomBytes(16).toString('hex'); return `sha256:${salt}:${createHash('sha256').update(`${salt}:${norm(code)}`).digest('hex')}`; };
const nonce = () => randomBytes(24).toString('base64url');
const sha = (s) => createHash('sha256').update(s, 'utf8').digest('hex');
const near = (a, b, ms = 5000) => Math.abs(new Date(a).getTime() - new Date(b).getTime()) <= ms;

// ════ 새 판(부트스트랩 전문) ════
const db = await fresh(full);
const A = api(db);
const codeA = 'AAAA-BBBB-CCCC-DDDD';
await A.register(U.op, 'd_a');
let r = await A.claim(U.op, 'd_a', hashOf(codeA));
ok(r.code === null && r.epoch === 1, `A 첫 클레임 epoch 1 (${JSON.stringify(r)})`);
await A.register(U.op, 'd_b');

// Ⓐ 은퇴 거부 차례 — 아무것도 바꾸지 않는다
const n1 = nonce();
r = await A.retire(U.op, 'd_a', 1, null, 10);
ok(r.code === 'LEASE_TICKET_REQUIRED', `Ⓐ 해시 없음 = TICKET_REQUIRED (${r.code})`);
r = await A.retire(U.op, 'd_a', 1, sha(n1).toUpperCase(), 10);
ok(r.code === 'LEASE_TICKET_REQUIRED', `Ⓐ 해시 꼴 아님(대문자) = TICKET_REQUIRED (${r.code})`);
r = await A.retire(U.op, 'd_a', 1, sha(n1), 0);
ok(r.code === 'LEASE_TICKET_REQUIRED', `Ⓐ TTL 0 = TICKET_REQUIRED (${r.code})`);
r = await A.retire(U.op, 'd_a', 1, sha(n1), null);
ok(r.code === 'LEASE_TICKET_REQUIRED', `Ⓐ TTL null = TICKET_REQUIRED (${r.code})`);
r = await A.retire(U.op, 'd_a', 2, sha(n1), 10);
ok(r.code === 'LEASE_LOST' && r.epoch === 1, `Ⓐ epoch 다름 = LOST · 지금 epoch (${JSON.stringify(r)})`);
r = await A.retire(U.op, 'd_b', 1, sha(n1), 10);
ok(r.code === 'LEASE_LOST' && r.epoch === 1, `Ⓐ 보유 아닌 기기(B · PENDING) = LOST (${JSON.stringify(r)})`);
r = await A.retire(U.x, 'd_a', 1, sha(n1), 10);
ok(r.code === 'LEASE_DEVICE_NOT_ELIGIBLE', `Ⓐ 남의 사용자 = NOT_ELIGIBLE (${r.code})`);
let L = await A.lease();
ok(L.device_id === 'd_a' && L.epoch === 1 && !L.expired && L.ticket_hash === null, 'Ⓐ 거부 뒤 리스 그대로(A · 1 · 유효 · 티켓 0)');
ok((await A.device('d_a')).status === 'ACTIVE', 'Ⓐ 거부 뒤 A = ACTIVE 그대로');

// Ⓐ 은퇴 성공
const t0 = Date.now();
r = await A.retire(U.op, 'd_a', 1, sha(n1), 10);
ok(r.code === null && r.epoch === 1, `Ⓐ 은퇴 = 성공 · epoch 그대로 1 (${JSON.stringify(r)})`);
ok(near(r.expires_at, t0 + 10 * 60000), `Ⓐ 반환 expires_at = 티켓 만료(now + 10분) (${r.expires_at})`);
L = await A.lease();
ok(L.device_id === 'd_a' && L.epoch === 1 && L.expired, 'Ⓐ 리스 = A · 1 · 즉시 만료');
ok(L.ticket_hash === sha(n1) && new Date(L.ticket_expires_at).getTime() === new Date(r.expires_at).getTime(), 'Ⓐ 티켓 해시 · 만료 = 반환과 같음');
ok((await A.device('d_a')).status === 'RETIRED', 'Ⓐ A = RETIRED');
r = await A.renew(U.op, 'd_a', 1);
ok(r.code === 'LEASE_DEVICE_NOT_ELIGIBLE', `Ⓐ 은퇴한 A renew = NOT_ELIGIBLE (${r.code})`);
r = await A.claim(U.op, 'd_a');
ok(r.code === 'LEASE_DEVICE_NOT_ELIGIBLE', `Ⓐ 은퇴한 A claim = NOT_ELIGIBLE (${r.code})`);

// Ⓑ 대기 티켓 — 논스 없음 · 다름 = 거부 · 리스 그대로(만료 ∧ RETIRED 길로 못 가져간다)
r = await A.claim(U.op, 'd_b');
ok(r.code === 'LEASE_TICKET_REQUIRED', `Ⓑ B claim(논스 없음) = TICKET_REQUIRED (${r.code})`);
r = await A.claimT(U.op, 'd_b', '');
ok(r.code === 'LEASE_TICKET_REQUIRED', `Ⓑ B claim(빈 논스) = TICKET_REQUIRED (${r.code})`);
r = await A.claimT(U.op, 'd_b', nonce());
ok(r.code === 'LEASE_TICKET_INVALID', `Ⓑ B claim(다른 논스) = TICKET_INVALID (${r.code})`);
L = await A.lease();
ok(L.device_id === 'd_a' && L.epoch === 1 && L.ticket_hash === sha(n1), 'Ⓑ 거부 뒤 리스 · 티켓 그대로');
ok((await A.device('d_b')).status === 'PENDING', 'Ⓑ B = PENDING 그대로');

// Ⓒ 재발급 — 같은 epoch · 새 해시 = 교체 · 옛 논스 INVALID
const n2 = nonce();
r = await A.retire(U.op, 'd_a', 1, sha(n2), 15);
ok(r.code === null && r.epoch === 1, `Ⓒ 재발급 = 성공 (${JSON.stringify(r)})`);
L = await A.lease();
ok(L.ticket_hash === sha(n2) && L.epoch === 1 && L.expired, 'Ⓒ 티켓 = 새 해시 · epoch 1 · 리스 만료 그대로');
r = await A.claimT(U.op, 'd_b', n1);
ok(r.code === 'LEASE_TICKET_INVALID', `Ⓒ 옛 논스 = INVALID (${r.code})`);

// Ⓑ 만료 — 다름을 먼저 본다 · 맞는 논스 = EXPIRED
await db.exec(`update operator_lease set ticket_expires_at = now() - interval '1 minute'`);
r = await A.claimT(U.op, 'd_b', nonce());
ok(r.code === 'LEASE_TICKET_INVALID', `Ⓑ 만료 ∧ 다른 논스 = INVALID(만료를 알리지 않는다) (${r.code})`);
r = await A.claimT(U.op, 'd_b', n2);
ok(r.code === 'LEASE_TICKET_EXPIRED', `Ⓑ 만료 ∧ 맞는 논스 = EXPIRED (${r.code})`);
ok((await A.lease()).device_id === 'd_a', 'Ⓑ 만료 거부 뒤 리스 = A 그대로');

// Ⓒ 만료 뒤 재발급 → Ⓑ 맞는 논스 = 클레임(epoch+1 · 티켓 지움 · B operator ACTIVE)
const n3 = nonce();
r = await A.retire(U.op, 'd_a', 1, sha(n3), 10);
ok(r.code === null, `Ⓒ 만료 뒤 재발급 = 성공 (${r.code})`);
r = await A.claimT(U.op, 'd_b', n3);
ok(r.code === null && r.epoch === 2, `Ⓑ B claim(맞는 논스) = epoch 2 (${JSON.stringify(r)})`);
L = await A.lease();
ok(L.device_id === 'd_b' && L.epoch === 2 && !L.expired && L.ticket_hash === null && L.ticket_expires_at === null, 'Ⓑ 리스 = B · 2 · 유효 · 티켓 지움');
ok((await A.device('d_b')).status === 'ACTIVE' && (await A.device('d_b')).role === 'operator', 'Ⓑ B = operator ACTIVE');

// Ⓓ 응답 잃은 재시도 = 같은 기기 규칙(epoch 그대로) · 클레임 뒤 옛 폰 재발급 = LOST
r = await A.claimT(U.op, 'd_b', n3);
ok(r.code === null && r.epoch === 2, `Ⓓ B 재시도(같은 논스) = 성공 · epoch 2 그대로 (${JSON.stringify(r)})`);
r = await A.retire(U.op, 'd_a', 1, sha(nonce()), 10);
ok(r.code === 'LEASE_LOST' && r.epoch === 2, `Ⓒ 클레임 뒤 A 재발급 = LOST · epoch 2 (${JSON.stringify(r)})`);
r = await A.renew(U.op, 'd_b', 2);
ok(r.code === null && r.epoch === 2, 'Ⓓ B renew = 성공');

// Ⓔ 비상이 넘김 대기를 이긴다 — B 은퇴(티켓 대기) → C 회수(종이 코드) = epoch 3 · 티켓 지움 · B REVOKED
const n4 = nonce();
r = await A.retire(U.op, 'd_b', 2, sha(n4), 10);
ok(r.code === null && r.epoch === 2, `Ⓔ B 은퇴 = 성공 (${r.code})`);
await A.register(U.op, 'd_c');
r = await A.revoke(U.op, 'd_c', codeA, hashOf('CCCC-NEW'));
ok(r.code === null && r.epoch === 3, `Ⓔ C 회수 = epoch 3 (${JSON.stringify(r)})`);
L = await A.lease();
ok(L.device_id === 'd_c' && L.epoch === 3 && L.ticket_hash === null && L.ticket_expires_at === null, 'Ⓔ 리스 = C · 3 · 티켓 지움');
ok((await A.device('d_b')).status === 'REVOKED', 'Ⓔ B(RETIRED) → REVOKED');
r = await A.claimT(U.op, 'd_d', n4);
ok(r.code === 'LEASE_DEVICE_NOT_ELIGIBLE', `Ⓔ 등록 안 한 기기 = NOT_ELIGIBLE (${r.code})`);
r = await A.claim(U.op, 'd_c');
ok(r.code === null && r.epoch === 3, `Ⓔ C claim(보유 = C) = epoch 3 · 논스 없이 (${JSON.stringify(r)})`);
r = await A.retire(U.op, 'd_b', 2, sha(nonce()), 10);
ok(r.code === 'LEASE_DEVICE_NOT_ELIGIBLE', `Ⓔ 회수된 B 은퇴 = NOT_ELIGIBLE (${r.code})`);

// 로그인 없음 · anon = 거부
r = await (async () => { await db.exec(`set role authenticated; select set_config('request.jwt.claim.sub', '', false);`); try { return (await db.query(`select code from device_retire('d_c', 3, $1, 10)`, [sha('x')])).rows[0]; } finally { await db.exec('reset role'); } })();
ok(r.code === 'LEASE_DEVICE_NOT_ELIGIBLE', `uid 없음 = NOT_ELIGIBLE (${r.code})`);
const anonRetire = await (async () => { try { await db.exec(`set role anon`); return (await db.query(`select code from device_retire('d_c', 3, $1, 10)`, [sha('x')])).rows[0]; } catch (e) { return { err: e.message }; } finally { await db.exec('reset role'); } })();
ok(anonRetire.err !== undefined, `anon device_retire 실행 권한 없음 (${JSON.stringify(anonRetire)})`);

// ════ Ⓕ 이주 SQL ════
const FN = `
  select p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')' sig, pg_get_functiondef(p.oid) def,
         has_function_privilege('anon', p.oid, 'execute') anon_x, has_function_privilege('authenticated', p.oid, 'execute') auth_x
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' order by 1`;
const fns = async (d) => (await d.query(FN)).rows;
const want = await fns(await fresh(full));
ok(want.filter((f) => f.sig.startsWith('lease_claim(')).length === 1, '새 판 lease_claim = 하나(세 인자)');
ok(want.some((f) => f.sig === 'device_retire(p_device_id text, p_epoch bigint, p_ticket_nonce_hash text, p_ticket_ttl_minutes integer)'), '새 판 device_retire 서명');

const od = await fresh(oldFull);
const O = api(od);
ok(!(await fns(od)).some((f) => f.sig.startsWith('device_retire(')), 'Ⓕ 옛 판 = device_retire 없음');
await O.register(U.op, 'd_a');
r = await O.claim(U.op, 'd_a', hashOf(codeA));
ok(r.code === null && r.epoch === 1, `Ⓕ 옛 판 첫 클레임 (${r.code})`);
await od.exec(mig);
const got = await fns(od);
ok(JSON.stringify(got) === JSON.stringify(want), `Ⓕ 옛 판 + 이주 = 새 판 함수 정의 · 실행 권한 (${got.length} · ${want.length})`);
for (const w of want) {
  const g = got.find((x) => x.sig === w.sig);
  if (!g) { console.log('  없음', w.sig); continue; }
  if (g.def !== w.def || g.anon_x !== w.anon_x || g.auth_x !== w.auth_x) console.log('  다름', w.sig);
}
for (const g of got) if (!want.some((w) => w.sig === g.sig)) console.log('  남음', g.sig);
L = await O.lease();
ok(L.device_id === 'd_a' && L.epoch === 1 && !L.expired, 'Ⓕ 이주 뒤 리스 행 그대로(A · 1 · 유효)');
r = await O.claim(U.op, 'd_a');
ok(r.code === null && r.epoch === 1, `Ⓕ 이주 뒤 옛 두 인자 호출(이름 인자) 그대로 (${JSON.stringify(r)})`);
r = await O.renew(U.op, 'd_a', 1);
ok(r.code === null, 'Ⓕ 이주 뒤 renew 그대로');
await od.exec(mig);
ok(JSON.stringify(await fns(od)) === JSON.stringify(want), 'Ⓕ 이주 두 번 = 같다');
const n5 = nonce();
r = await O.retire(U.op, 'd_a', 1, sha(n5), 10);
ok(r.code === null && r.epoch === 1, `Ⓕ 이주 뒤 은퇴 = 성공 (${r.code})`);
await O.register(U.op, 'd_b');
r = await O.claimT(U.op, 'd_b', n5);
ok(r.code === null && r.epoch === 2, `Ⓕ 이주 뒤 넘김 클레임 = epoch 2 (${r.code})`);

const empty = await fresh(null);
let guardErr = null;
try { await empty.exec(mig); } catch (e) { guardErr = e; }
ok(guardErr !== null && /부트스트랩이 적용되지 않은/.test(String(guardErr.message)), `Ⓕ 부트스트랩 전 = 가드가 멈춤 (${guardErr?.message})`);
await empty.exec('rollback').catch(() => {});
ok((await empty.query(`select count(*)::int n from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public'`)).rows[0].n === 0, 'Ⓕ 가드 멈춤 = 아무것도 안 바뀜(public 함수 0)');

console.log(`PGlite 리스 넘김 하네스: ${pass} 통과 · ${fail} 실패`);
process.exit(fail ? 1 : 0);
