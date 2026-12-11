// 🆕 R350(계약 v1.51 · 01 §59 · 01 §8 미결 252) PGlite 하네스 — 운영 폰 «지금 실행 모드» 한 행(`operator_run_mode`)과 `op_push` 여섯째 갈래 ·
// 둘째 이주 SQL(적용된 판 f3b4093c53e7 → 지금 판)을 Postgres 16(WASM)에서 잰다.
// 🔵 CI 밖 로컬 도구(node + @electric-sql/pglite) — 배치 D · op_push · 이주 SQL 이 바뀌는 PR 에서 손으로 돌린다(lease_handover_harness.mjs 와 같은 꼴).
// 쓰는 법:
//   1) 빈 폴더 <pg> 에서: npm init -y && npm install --ignore-scripts @electric-sql/pglite@0.5.15
//   2) packages/data_sync 에서: dart run tool/gen_supabase_bootstrap_full.dart
//   3) git show 5b50f103:packages/data_sync/sql/supabase_bootstrap_full.sql > <old>    (판 f3b4093c53e7 — 발주자 프로젝트에 적용된 판)
//      git show 0102a9dc:packages/data_sync/sql/supabase_bootstrap_full.sql > <older>  (판 82c86beaf12a — 그 앞 판 · 가드 확인용)
//   4) node tool/pglite/run_mode_harness.mjs <pg> sql/supabase_bootstrap_full.sql <old> <older> sql/supabase_migrate_f3b4093c53e7.sql
// 🔵 Supabase 흉내 = lease_harness.mjs 와 같다(auth.users · auth.uid() · 역할 anon · authenticated · service_role) · 표 권한 = 전문 ⑦ 그대로
//    (다시 열지 않는다 — 권한까지 함께 잰다).
// 🔴 잡는 것:
//   Ⓐ 새 판 표 = 한 행 키(id = 1) · run_mode check 3값 · RLS 켬 · 정책 = select 하나(K311 본문) · 권한 = authenticated select 만 · anon 0
//   Ⓑ op_push 여섯째 갈래 — 리스 보유자만 · 행 = {run_mode} · id · lease_epoch · updated_at = 서버(행 값 무시) · 덮음 · 두 행 = ROWS_INVALID ·
//      값 밖 · 빈 값 = ROWS_INVALID · 거부 = 0행(앞 값 그대로) · 빈 배열 = 0행 성공 · 남의 기기 · epoch 다름 = 리스 거부
//   Ⓒ 읽기 = ACTIVE 기기(운영 · 뷰어)만 · PENDING · 기기 없음 = 0행 · 직접 쓰기 = 거부 · 리스 세대 대조(비상 회수 뒤 = 세대 다름 = «모름»)
//   Ⓓ 이주 SQL — 옛 판 + 이주 = 새 판과 public 표 · 열 · 정책 · 함수 정의 · 실행 권한 · 표 권한이 같다 · 상태(리스 · 기기 행) 그대로 · 두 번 =
//      같다 · 부트스트랩 전 · 그 앞 판(82c86beaf12a) = 가드가 멈추고 아무것도 바뀌지 않는다 · 이주 뒤 새 갈래가 돈다
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const [pgDir, fullPath, oldPath, olderPath, migPath] = process.argv.slice(2);
const { PGlite } = await import(pathToFileURL(`${pgDir}/node_modules/@electric-sql/pglite/dist/index.js`).href);
const full = readFileSync(fullPath, 'utf8');
const oldFull = readFileSync(oldPath, 'utf8');
const olderFull = readFileSync(olderPath, 'utf8');
const mig = readFileSync(migPath, 'utf8');

let pass = 0, fail = 0;
const ok = (c, m) => { if (c) { pass++; } else { fail++; console.log('FAIL', m); } };
const throws = async (f, re, m) => { try { await f(); ok(false, m + ' (안 던짐)'); } catch (e) { ok(re.test(String(e.message)), `${m} — ${e.message}`); } };

const U = { op: '11111111-1111-1111-1111-111111111111', view: '22222222-2222-2222-2222-222222222222', none: '33333333-3333-3333-3333-333333333333', pend: '44444444-4444-4444-4444-444444444444' };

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
  await db.exec(`insert into auth.users values ('${U.op}'),('${U.view}'),('${U.none}'),('${U.pend}')`);
  return db;
}

function api(db) {
  async function as(role, uid, f) {
    await db.exec(`set role ${role}; select set_config('request.jwt.claim.sub', '${uid ?? ''}', false);`);
    try { return await f(); } finally { await db.exec(`reset role; select set_config('request.jwt.claim.sub', '', false);`); }
  }
  return {
    as,
    seed: () => db.exec(`
      insert into app_device(device_id,label,role,status,owner_uid,auth_uid) values
       ('d_op','폰','operator','ACTIVE','${U.op}','${U.op}'),
       ('d_v','랩탑','viewer','ACTIVE','${U.op}','${U.view}'),
       ('d_p','태블릿','viewer','PENDING','${U.op}','${U.pend}');
      insert into operator_lease(id, device_id, epoch, expires_at) values (1, 'd_op', 3, now() + interval '30 minutes');`),
    push: async (uid, dev, epoch, rows, table = 'operator_run_mode') =>
      (await as('authenticated', uid, () => db.query(`select code, epoch::int epoch, accepted, skipped from op_push($1, $2, $3, $4::jsonb)`, [dev, epoch, table, JSON.stringify(rows)]))).rows[0],
    row: async () => (await db.query(`select id, run_mode, lease_epoch::int le, updated_at > now() - interval '1 minute' fresh, updated_at from operator_run_mode`)).rows,
    readAs: async (uid) => (await as('authenticated', uid, () => db.query(`select r.run_mode, r.lease_epoch::int le, l.epoch::int lease from operator_run_mode r cross join operator_lease l`))).rows,
  };
}

// ════ Ⓐ 새 판 표 ════
const db = await fresh(full);
const N = api(db);
const q1 = async (s, p = []) => (await db.query(s, p)).rows[0];
const cols = (await db.query(`select column_name c, data_type d, is_nullable n, column_default f from information_schema.columns where table_schema='public' and table_name='operator_run_mode' order by ordinal_position`)).rows;
ok(JSON.stringify(cols.map((c) => c.c)) === JSON.stringify(['id', 'run_mode', 'lease_epoch', 'updated_at']), `Ⓐ 열 = id · run_mode · lease_epoch · updated_at (${cols.map((c) => c.c)})`);
ok(cols.every((c) => c.n === 'NO'), 'Ⓐ 열 넷 다 not null');
ok((await q1(`select relrowsecurity r from pg_class where relname='operator_run_mode'`)).r === true, 'Ⓐ RLS 켜짐');
const pol = (await db.query(`select policyname, cmd, roles::text roles, qual from pg_policies where tablename='operator_run_mode'`)).rows;
ok(pol.length === 1 && pol[0].cmd === 'SELECT' && pol[0].roles === '{authenticated}' && pol[0].policyname === 'operator_run_mode_select', `Ⓐ 정책 = select 하나 (${JSON.stringify(pol)})`);
const k311 = (await q1(`select qual from pg_policies where tablename='calendar_sync_status'`)).qual;
ok(pol[0]?.qual === k311, 'Ⓐ 정책 본문 = calendar_sync_status 와 같은 K311 본문');
const priv = async (role, p) => (await q1(`select has_table_privilege($1, 'public.operator_run_mode', $2) x`, [role, p])).x;
ok(await priv('authenticated', 'select') && !(await priv('authenticated', 'insert')) && !(await priv('authenticated', 'update')) && !(await priv('authenticated', 'delete')), 'Ⓐ 권한 authenticated = select 만');
ok(!(await priv('anon', 'select')) && !(await priv('anon', 'insert')), 'Ⓐ 권한 anon = 0');
await N.seed();
await throws(() => db.exec(`insert into operator_run_mode(id, run_mode, lease_epoch) values (2, 'LIVE', 3)`), /check/, 'Ⓐ id ≠ 1 = check 거부');
await throws(() => db.exec(`insert into operator_run_mode(id, run_mode, lease_epoch) values (1, 'PAPER', 3)`), /check/, 'Ⓐ run_mode 값 밖 = check 거부');

// ════ Ⓑ op_push 여섯째 갈래 ════
let r = await N.push(U.op, 'd_op', 3, []);
ok(r.code === null && r.accepted === 0 && r.skipped === 0, `Ⓑ 빈 배열 = 0행 성공 (${JSON.stringify(r)})`);
ok((await N.row()).length === 0, 'Ⓑ 빈 배열 뒤 행 0');
r = await N.push(U.op, 'd_op', 3, [{ run_mode: 'SIM_INTERNAL', id: 7, lease_epoch: 999, updated_at: '2000-01-01T00:00:00Z' }]);
ok(r.code === null && r.epoch === 3 && r.accepted === 1 && r.skipped === 0, `Ⓑ 첫 push = 1행 (${JSON.stringify(r)})`);
let rows = await N.row();
ok(rows.length === 1 && rows[0].id === 1 && rows[0].run_mode === 'SIM_INTERNAL' && rows[0].le === 3 && rows[0].fresh, `Ⓑ 덮는 칸 = id 1 · lease_epoch 인자 · updated_at now() (${JSON.stringify(rows)})`);
r = await N.push(U.op, 'd_op', 3, [{ run_mode: 'LIVE' }]);
ok(r.code === null && r.accepted === 1, 'Ⓑ 다시 push = 덮음');
rows = await N.row();
ok(rows.length === 1 && rows[0].run_mode === 'LIVE', 'Ⓑ 덮은 뒤 한 행 · LIVE');
for (const [bad, why] of [
  [[{ run_mode: 'SIM_BROKER' }, { run_mode: 'LIVE' }], '두 행'],
  [[{ run_mode: 'PAPER' }], '값 밖'],
  [[{ run_mode: null }], 'null'],
  [[{}], '빈 행'],
  [[{ run_mode: 5 }], '형'],
]) {
  r = await N.push(U.op, 'd_op', 3, bad);
  ok(r.code === 'OPS_PUSH_ROWS_INVALID' && r.accepted === 0 && r.skipped === 0, `Ⓑ ${why} = ROWS_INVALID (${JSON.stringify(r)})`);
}
rows = await N.row();
ok(rows.length === 1 && rows[0].run_mode === 'LIVE' && rows[0].le === 3, 'Ⓑ 거부 = 0행(앞 값 그대로)');
r = await N.push(U.op, 'd_op', 4, [{ run_mode: 'SIM_BROKER' }]);
ok(r.code === 'LEASE_LOST' && r.epoch === 3, `Ⓑ epoch 다름 = LEASE_LOST (${JSON.stringify(r)})`);
r = await N.push(U.view, 'd_v', 3, [{ run_mode: 'SIM_BROKER' }]);
ok(r.code === 'LEASE_DEVICE_NOT_ELIGIBLE', `Ⓑ 뷰어 = NOT_ELIGIBLE (${JSON.stringify(r)})`);
r = await N.push(U.none, 'd_op', 3, [{ run_mode: 'SIM_BROKER' }]);
ok(r.code === 'LEASE_DEVICE_NOT_ELIGIBLE', `Ⓑ 남의 사용자 = NOT_ELIGIBLE (${JSON.stringify(r)})`);
ok((await N.row())[0].run_mode === 'LIVE', 'Ⓑ 리스 거부 뒤 값 그대로');

// ════ Ⓒ 읽기 · 직접 쓰기 · 세대 대조 ════
let seen = await N.readAs(U.view);
ok(seen.length === 1 && seen[0].run_mode === 'LIVE' && seen[0].le === seen[0].lease, `Ⓒ ACTIVE 뷰어 읽기 = LIVE · 세대 같음 = «안다» (${JSON.stringify(seen)})`);
ok((await N.readAs(U.op)).length === 1, 'Ⓒ 운영 폰 읽기 = 1');
ok((await N.readAs(U.pend)).length === 0, 'Ⓒ PENDING 뷰어 = 0행');
ok((await N.readAs(U.none)).length === 0, 'Ⓒ 기기 없는 사용자 = 0행');
await throws(() => N.as('authenticated', U.op, () => db.exec(`update operator_run_mode set run_mode = 'SIM_BROKER'`)), /permission denied/, 'Ⓒ 운영 폰도 직접 UPDATE = 권한 거부');
await throws(() => N.as('authenticated', U.view, () => db.exec(`insert into operator_run_mode(run_mode, lease_epoch) values ('LIVE', 3)`)), /permission denied/, 'Ⓒ 뷰어 직접 INSERT = 권한 거부');
await throws(() => N.as('anon', null, () => db.query(`select * from operator_run_mode`)), /permission denied/, 'Ⓒ anon 읽기 = 권한 거부');
// 비상 회수 흉내(세대 +1 · 다른 기기) — 옛 값은 남지만 세대가 다르다 = «모름»
await db.exec(`insert into app_device(device_id,label,role,status,owner_uid,auth_uid) values ('d_new','새 폰','operator','ACTIVE','${U.op}','${U.op}');
  update operator_lease set device_id = 'd_new', epoch = 4, expires_at = now() + interval '30 minutes' where id = 1;
  update app_device set status = 'REVOKED' where device_id = 'd_op';`);
seen = await N.readAs(U.view);
ok(seen.length === 1 && seen[0].le === 3 && seen[0].lease === 4, `Ⓒ 회수 뒤 = 옛 세대 행(3 ≠ 4) = «모름» (${JSON.stringify(seen)})`);
r = await N.push(U.op, 'd_op', 3, [{ run_mode: 'SIM_BROKER' }]);
ok(r.code === 'LEASE_DEVICE_NOT_ELIGIBLE', `Ⓒ 회수된 옛 폰 push = 거부 (${r.code})`);
r = await N.push(U.op, 'd_new', 4, [{ run_mode: 'SIM_INTERNAL' }]);
ok(r.code === null && r.accepted === 1, 'Ⓒ 새 보유 폰 push = 덮음');
seen = await N.readAs(U.view);
ok(seen[0].run_mode === 'SIM_INTERNAL' && seen[0].le === 4 && seen[0].lease === 4, 'Ⓒ 새 보유 폰이 덮은 뒤 = 세대 같음 = «안다»');

// ════ Ⓓ 이주 SQL ════
const SHAPE = {
  fns: `select p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')' sig, pg_get_functiondef(p.oid) def,
               has_function_privilege('anon', p.oid, 'execute') anon_x, has_function_privilege('authenticated', p.oid, 'execute') auth_x
          from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' order by 1`,
  cols: `select table_name t, column_name c, data_type d, is_nullable n, column_default f from information_schema.columns
          where table_schema = 'public' order by 1, ordinal_position`,
  pols: `select tablename, policyname, cmd, roles::text roles, qual, with_check from pg_policies where schemaname = 'public' order by 1, 2`,
  rls: `select relname, relrowsecurity from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and relkind = 'r' order by 1`,
  grants: `select table_name, grantee, privilege_type from information_schema.role_table_grants
            where table_schema = 'public' and grantee in ('anon','authenticated','service_role','public') order by 1, 2, 3`,
  colGrants: `select table_name, column_name, grantee, privilege_type from information_schema.column_privileges
               where table_schema = 'public' and grantee = 'service_role' order by 1, 2, 3, 4`,
  cons: `select conrelid::regclass::text t, conname, pg_get_constraintdef(oid) d from pg_constraint
          where connamespace = 'public'::regnamespace order by 1, 2`,
};
const shape = async (d) => {
  const o = {};
  for (const [k, s] of Object.entries(SHAPE)) o[k] = (await d.query(s)).rows;
  return JSON.stringify(o);
};
const want = await shape(await fresh(full));

const od = await fresh(oldFull);
const O = api(od);
ok(!(await od.query(`select to_regclass('public.operator_run_mode') r`)).rows[0].r, 'Ⓓ 옛 판 = operator_run_mode 없음');
await O.seed();
r = await O.push(U.op, 'd_op', 3, [{ run_mode: 'LIVE' }]);
ok(r.code === 'OPS_PUSH_TABLE_UNKNOWN', `Ⓓ 옛 판 op_push 새 표 = TABLE_UNKNOWN(이주 전 엔진 push 결과) (${r.code})`);
const before = (await od.query(`select device_id, epoch::int e from operator_lease`)).rows;
await od.exec(mig);
const got = await shape(od);
ok(got === want, 'Ⓓ 옛 판 + 이주 = 새 판 표 · 열 · 정책 · RLS · 함수 · 실행 권한 · 표 권한 · 제약');
if (got !== want) {
  const g = JSON.parse(got), w = JSON.parse(want);
  for (const k of Object.keys(w)) if (JSON.stringify(g[k]) !== JSON.stringify(w[k])) console.log('  다름', k);
}
ok(JSON.stringify((await od.query(`select device_id, epoch::int e from operator_lease`)).rows) === JSON.stringify(before), 'Ⓓ 이주 뒤 리스 행 그대로');
ok((await od.query(`select count(*)::int n from app_device`)).rows[0].n === 3, 'Ⓓ 이주 뒤 기기 행 그대로');
r = await O.push(U.op, 'd_op', 3, [{ run_mode: 'SIM_BROKER' }]);
ok(r.code === null && r.accepted === 1, `Ⓓ 이주 뒤 새 갈래 = 성공 (${JSON.stringify(r)})`);
r = await O.push(U.op, 'd_op', 3, [{ mode: 'LIVE', last_ok_date: null, status: 'OK', quarantined_count: 0 }], 'calendar_sync_status');
ok(r.code === null && r.accepted === 1, `Ⓓ 이주 뒤 옛 갈래(calendar_sync_status) 그대로 (${JSON.stringify(r)})`);
await od.exec(mig);
ok(await shape(od) === want, 'Ⓓ 이주 두 번 = 같다');
ok((await O.row())[0].run_mode === 'SIM_BROKER', 'Ⓓ 이주 두 번 = 행 그대로');

for (const [label, sql, re] of [
  ['부트스트랩 전', null, /부트스트랩이 적용되지 않은/],
  ['그 앞 판 82c86beaf12a', olderFull, /리스 넘김 함수가 없습니다/],
]) {
  const d = await fresh(sql);
  const s0 = await shape(d);
  let err = null;
  try { await d.exec(mig); } catch (e) { err = e; }
  ok(err !== null && re.test(String(err.message)), `Ⓓ ${label} = 가드가 멈춤 (${err?.message})`);
  await d.exec('rollback').catch(() => {});
  ok(await shape(d) === s0, `Ⓓ ${label} 가드 멈춤 = 아무것도 안 바뀜`);
}

console.log(`PGlite 실행 모드 하네스: ${pass} 통과 · ${fail} 실패`);
process.exit(fail ? 1 : 0);
