// 🆕 R287(01 §8 미결 271 · 설계 13 §8 R287) PGlite 하네스 — 부트스트랩 전문을 «새 표에 자동 권한이 없는» Supabase(2026-05-30 새 프로젝트 ·
// 2026-10-30 전체)와 «자동 권한이 있던» 옛 Supabase 두 꼴의 Postgres 에 실제로 붙여 넣고 표 권한을 잰다.
// 🔵 CI 밖 로컬 도구(node + @electric-sql/pglite) — 표 · 정책이 바뀌는 PR 에서 손으로 돌린다(lease_harness.mjs 와 같은 꼴).
// 쓰는 법:
//   1) 빈 폴더 <pg> 에서: npm init -y && npm install --ignore-scripts @electric-sql/pglite@0.5.15
//   2) packages/data_sync 에서: dart run tool/gen_supabase_bootstrap_full.dart
//   3) node tool/pglite/grants_harness.mjs <pg> sql/supabase_bootstrap_full.sql
// 🔴 잡는 것: ⓐ 두 꼴의 표 권한이 똑같다 ⓑ 정책이 있는 (표 · 명령) = 권한 있음 · 없는 것 = 권한 없음 ⓒ anon = 전부 0
//    ⓓ 정책 0 표(recovery_secret · pairing_ticket) = authenticated 도 0 ⓔ 온보딩 길이 실제로 돈다(기기 행 쓰기 → 되읽기 → 첫 클레임 →
//    rm_* 읽기 · command_open) ⓕ 쓰기 문 = 정책이 준 둘(app_device · command_queue insert)뿐.
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { pathToFileURL } from 'node:url';

const [pgDir, fullPath] = process.argv.slice(2);
const { PGlite } = await import(pathToFileURL(`${pgDir}/node_modules/@electric-sql/pglite/dist/index.js`).href);
const full = readFileSync(fullPath, 'utf8');
const U1 = '11111111-2222-4333-8444-555555555555';

let pass = 0, fail = 0;
const ok = (c, m) => { if (c) { pass++; } else { fail++; console.log('FAIL', m); } };

async function boot(legacy) {
  const db = new PGlite();
  await db.exec(`
    create schema auth;
    create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    create role anon nologin; create role authenticated nologin; create role service_role nologin;
    grant usage on schema public, auth to anon, authenticated, service_role;
    grant execute on function auth.uid() to anon, authenticated;
    ${legacy ? 'alter default privileges in schema public grant all on tables to anon, authenticated, service_role;' : ''}
    insert into auth.users values ('${U1}');
  `);
  await db.exec(full);
  return db;
}

const PRIVS = ['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER'];

async function grants(db) {
  const tables = (await db.query(`select relname from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' order by 1`)).rows.map((r) => r.relname);
  const out = {};
  for (const role of ['anon', 'authenticated']) {
    for (const t of tables) {
      for (const p of PRIVS) {
        const r = await db.query(`select has_table_privilege('${role}', 'public.${t}', '${p}') as h`);
        if (r.rows[0].h) out[`${role}:${t}:${p}`] = true;
      }
    }
  }
  return { tables, out };
}

async function as(db, uid, sql) {
  await db.exec(`begin; set local role authenticated; set local request.jwt.claim.sub = '${uid}';`);
  try {
    const r = await db.query(sql);
    await db.exec('commit');
    return { rows: r.rows };
  } catch (e) {
    await db.exec('rollback');
    return { code: e.code, message: e.message };
  }
}

const results = {};
for (const legacy of [false, true]) {
  const name = legacy ? '옛(자동 권한)' : '새(자동 권한 0)';
  const db = await boot(legacy);
  const g = await grants(db);
  results[name] = g;
  // 정책 → 기대 권한.
  const pol = (await db.query(`select tablename, cmd from pg_policies where schemaname = 'public'`)).rows;
  const want = new Set(pol.map((p) => `authenticated:${p.tablename}:${p.cmd}`));
  ok(pol.every((p) => ['SELECT', 'INSERT'].includes(p.cmd)), `${name} 정책 = select · insert 뿐`);
  for (const k of want) ok(g.out[k], `${name} 정책이 있는데 권한 없음: ${k}`);
  for (const k of Object.keys(g.out)) ok(want.has(k), `${name} 정책이 없는데 권한 있음: ${k}`);
  ok(Object.keys(g.out).every((k) => !k.startsWith('anon:')), `${name} anon = 0`);
  ok(Object.keys(g.out).every((k) => !/:(recovery_secret|pairing_ticket):/.test(k)), `${name} 정책 0 표 = 0`);
  const rls = (await db.query(`select relname from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' and not relrowsecurity`)).rows;
  ok(rls.length === 0, `${name} RLS 꺼진 표 ${rls.map((r) => r.relname)}`);

  // 온보딩 길.
  let r = await as(db, U1, 'select device_id, label, status, platform, last_seen_at from public.app_device');
  ok(r.rows && r.rows.length === 0, `${name} 기기 원장 읽기(빈) ${r.code ?? ''} ${r.message ?? ''}`);
  r = await as(db, U1, 'select device_id, epoch, expires_at from public.operator_lease');
  ok(r.rows && r.rows.length === 0, `${name} 리스 읽기(빈) ${r.code ?? ''}`);
  r = await as(db, U1, `insert into public.app_device(device_id, label, role, status, platform, owner_uid, auth_uid) values ('dev-me', '운영 폰', 'viewer', 'PENDING', 'android', '${U1}', '${U1}')`);
  ok(!r.code, `${name} 기기 행 쓰기 ${r.code ?? ''} ${r.message ?? ''}`);
  r = await as(db, U1, 'select device_id, status from public.app_device');
  ok(r.rows?.length === 1 && r.rows[0].status === 'PENDING', `${name} 되읽기 ${r.code ?? ''}`);
  const salt = '00112233445566778899aabbccddeeff';
  const hash = `sha256:${salt}:${createHash('sha256').update(`${salt}:ABCDE`).digest('hex')}`;
  r = await as(db, U1, `select * from public.lease_claim('dev-me', '${hash}')`);
  ok(r.rows?.[0]?.code === null && Number(r.rows[0].epoch) === 1, `${name} 첫 클레임 ${JSON.stringify(r)}`);
  r = await as(db, U1, 'select * from public.rm_journal');
  ok(r.rows && r.rows.length === 0, `${name} rm_* 읽기 ${r.code ?? ''}`);
  r = await as(db, U1, 'select * from public.command_open(10)');
  ok(r.rows && r.rows.length === 0, `${name} command_open ${r.code ?? ''} ${r.message ?? ''}`);
  // 쓰기 문 = 없음.
  for (const [sql, what] of [
    [`update public.app_device set role = 'operator'`, '승격 update'],
    ['delete from public.app_device', '기기 delete'],
    [`update public.operator_lease set epoch = 9`, '리스 update'],
    ['select * from public.recovery_secret', '복구 코드 읽기'],
    ['select * from public.pairing_ticket', '티켓 읽기'],
    [`delete from public.rm_journal`, 'rm_* delete'],
    ['truncate public.command_queue', '명령 truncate'],
  ]) {
    r = await as(db, U1, sql);
    ok(r.code === '42501', `${name} ${what} = 42501 이어야 한다(${r.code ?? '통과'})`);
  }
  await db.exec(`begin; set local role anon;`);
  let anon = null;
  try { await db.query('select * from public.app_device'); anon = 'ok'; } catch (e) { anon = e.code; }
  await db.exec('rollback');
  ok(anon === '42501', `${name} anon 읽기 = 42501(${anon})`);
  console.log(`${name}: 표 ${g.tables.length} · 정책 ${pol.length} · authenticated 권한 ${Object.keys(g.out).length}`);
}
const [a, b] = Object.values(results);
ok(JSON.stringify(a.out) === JSON.stringify(b.out), '두 꼴의 표 권한이 같다');
console.log(`통과 ${pass} · 실패 ${fail}`);
process.exit(fail === 0 ? 0 : 1);
