-- AutoAlphaQuant Supabase 이주 SQL — 판 82c86beaf12a → 판 f3b4093c53e7
-- 부트스트랩 판 82c86beaf12a 을 이미 적용한 프로젝트에서만 씁니다(새 프로젝트 = 부트스트랩 SQL 전문).
-- Supabase 대시보드 → SQL Editor 에 이 전문을 그대로 붙여 넣고 Run 을 한 번 누릅니다.
-- 한 트랜잭션입니다 — 중간에 실패하면 아무것도 바뀌지 않습니다. 다시 붙여 넣어도 같은 결과입니다.
begin;

do $guard$
begin
  if to_regclass('public.operator_lease') is null then
    raise exception 'AAQ 이주 SQL — 부트스트랩이 적용되지 않은 프로젝트입니다(부트스트랩 SQL 전문을 쓰십시오). 아무것도 바뀌지 않았습니다.';
  end if;
  if not exists (
    select 1
      from information_schema.columns c
     where c.table_schema = 'public' and c.table_name = 'operator_lease' and c.column_name = 'ticket_hash'
  ) then
    raise exception 'AAQ 이주 SQL — 리스 표에 넘김 티켓 열이 없습니다(판 82c86beaf12a 보다 옛 판). 아무것도 바뀌지 않았습니다.';
  end if;
end
$guard$;

-- ════ 옛 두 인자 lease_claim — 셋째 인자(p_ticket_nonce) 판과 겹쳐 두지 않는다 ════
drop function if exists public.lease_claim(text, text);

-- ════ 2/7 operator 리스 RPC(packages/data_sync/sql/supabase_lease_rpc.sql) — 부트스트랩 둘째 조각 원문 그대로 ════
-- ════════════════════════════════════════════════════════════════════════════
-- operator 리스 RPC 본문 — lease_claim · lease_renew · lease_revoke · 🆕 device_retire (Supabase · Postgres 전용)
-- 설계 13 §8 R221(E11k-e2) · 06 M4-3 · 01 §6-4 «리스 RPC 표»(계약 v1.29 §39 K228 · K229) ·
-- 계약 `schema/supabase_rpc.dart`(이름 · 인자 · 반환 칸) · `labels/supabase_codes.dart` `LeaseRpcResultCodes`(거부 5)
-- 🆕 계약 v1.37(01 §46 · K324 · K325 · 01 §8 미결 228 ⓐ · 설계 13 §8 R339 D9e1) X1 계획 이전 리스 넘김 — `device_retire` ·
--    `lease_claim` 셋째 인자 `p_ticket_nonce` · `lease_revoke` 티켓 지움 · 이름 · 인자 = `LeaseHandoverRpcNames` · `LeaseHandoverRpcParams` ·
--    거부 += `LeaseHandoverResultCodes`(셋) · 반환 꼴 = 같은 한 행.
-- 🔴 판 `82c86beaf12a` 를 이미 적용한 프로젝트 = 이주 SQL(`sql/supabase_migrate_82c86beaf12a.sql` · 생성물)이 이 조각을 다시 붙인다 —
--    옛 두 인자 `lease_claim(text, text)` 를 먼저 지운다(겹쳐 두면 PostgREST 가 어느 함수인지 못 고른다).
-- ════════════════════════════════════════════════════════════════════════════
-- 🔴 이 파일은 o_07 ① 부트스트랩 묶음의 둘째 조각이다(첫째 = 계약 사본 `batch_d_supabase.sql` 원문 ·
--    셋째 = E11l1 `rm_*` 생성기). 묶음 = data_sync `supabase_bootstrap.dart` · 사본 = `supabase_bootstrap_sources.dart`
--    (`python -I tool/make_supabase_bootstrap.py` 로 다시 만든다 — 시험이 이 파일과 바이트 대조한다).
-- 🔴 이름 · 인자 · 반환 칸 · 거부 글자는 계약 그대로다(엔진 · SQL 이 각자 짓지 않는다 — 지도 X18). 본문만 여기서 정한다.
--
-- 공통 규칙
--   · 반환 = 언제나 한 행 (code text, epoch bigint, expires_at timestamptz) — code = 거부 코드 ∪ null(성공).
--     🔴 거부는 이 한 행의 code 로만 알린다(예외 · HTTP 상태로 알리지 않는다 — 클라이언트는 HTTP 상태로 코드를 짓지 않는다).
--   · 시각 = 서버 now()(트랜잭션 시작 시각) · T = 30분(서버 상수 · 엔진 `kLeaseTtl` · R43 D3) · 🔴 server_now RPC 0(T1).
--   · 🔴 조건부 쓰기(CAS)만 — 모든 갱신은 «읽은 epoch · 보유 기기» 를 WHERE 에 걸고 바뀐 행 수 1 을 확인한다.
--     + 네 RPC(🆕 device_retire 포함)가 같은 트랜잭션 잠금(pg_advisory_xact_lock)을 먼저 잡는다 — 빈 표(첫 클레임)에는 잠글 행이 없어서다.
--     → 동시 클레임 2건 = 하나가 끝난 뒤 다른 하나가 그 결과를 읽는다(2건 중 1건만 성공 · 실 프로젝트 실측 = E11k-f).
--   · 부르는 기기 판정(D5) = app_device 행의 auth_uid = auth.uid() ∧ owner_uid = auth.uid()(운영 사용자의 기기) ∧
--     status ∉ {REVOKED, RETIRED} — 아니면 LEASE_DEVICE_NOT_ELIGIBLE(epoch · expires_at = null).
--     🆕 하나 예외 = device_retire 의 티켓 교체(재발급) — 이미 RETIRED 인 그 기기가 아직 리스 행 보유 ∧ 같은 epoch 일 때만(아래).
--     🔴 JWT app_metadata 에 기대지 않는다 · 뷰어 기기(auth_uid ≠ owner_uid)는 리스를 쥘 수 없다.
--   · 🆕 운영 사용자 고정(리뷰 3차 C-2 · I-U2 · 01 §8 미결 236 ⓑ · 설계 13 §8 R267) — 첫 클레임 뒤에는 recovery_secret 의 소유자
--     (= 첫 클레임을 한 운영 사용자)만 네 RPC 를 쓸 수 있다. 다른 Auth 사용자(공개 가입 · 뷰어 사용자)가 insert 정책으로 자기 기기
--     행을 넣어도 LEASE_DEVICE_NOT_ELIGIBLE(operator · ACTIVE 로 오르지 않는다 → rm_* 0행 · 운영 폰 리스를 못 막는다).
--     첫 클레임 전(리스 · 해시 0)에는 묶을 신원이 없다 — 그 틈 = 17 절차서 §3-7 «공개 가입 끄기»(필수).
--   · security definer · search_path = '' (모든 이름을 스키마로 적는다) · 실행 권한 = authenticated 만(anon · public 회수).
--
-- 복구 코드 해시(R221 — 이 판이 정한다 · 클라이언트 = data_sync `supabase_recovery_code.dart` · 발급 = E11k-e3)
--   · 꼴 = 'sha256:<소금 16진 32>:<요약 16진 64>' · 요약 = sha256(UTF-8(<소금 16진> || ':' || <정규화 코드>))
--   · 정규화 = 영숫자만 남기고 대문자(종이에 옮겨 적은 띄어쓰기 · 하이픈을 지운다).
--   · 🔴 Postgres 내장 sha256() 만 쓴다(확장 0 — pgsodium = Supabase 폐기 예정 · pgcrypto 에는 argon2 가 없다).
--     빠른 해시로 충분한 까닭 = 복구 코드는 사람이 고른 낱말이 아니라 기기가 뽑는 무작위 ≥ 100비트(E11k-e3 몫)이고
--     recovery_secret 에는 SELECT 정책이 없다(검증은 이 RPC 안에서만).
--   · recovery_secret.algo = 'sha256' 을 RPC 가 적는다(DDL 기본값도 'sha256' — 계약 v1.34 · 01 §43 · 미결 214).

-- ── lease_claim ──────────────────────────────────────────────────────────────
-- 빈 행 = 첫 클레임 → p_recovery_code_hash 필수(없음 · 꼴 아님 = RECOVERY_CODE_REQUIRED) · 리스 행 + recovery_secret 를
-- 같은 트랜잭션에 · epoch 1. 행 있음 → 보유 기기 = 이 기기 → 그대로(만료여도 되찾음 · epoch 그대로) ·
-- 🆕 다른 기기 보유 ∧ 만료 ∧ 그 기기가 REVOKED · RETIRED → 이 기기(epoch+1) · 다른 기기 보유 ∧ (유효 ∨ 그 기기가 아직 자격) =
-- LEASE_HELD_BY_OTHER(지금 epoch · expires_at). 성공 = 이 기기 role='operator' · status='ACTIVE'.
-- 🆕 리뷰 3차 C-1 · D-01(01 §8 미결 236 ⓐ · R267) — 만료만으로는 다른 기기로 넘기지 않는다: 새 폰이 R-01 을 거치지 않고
--    («처음 시작하기» ⑤) 만료 리스를 가져가고 옛 폰이 다시 켜지면 되찾아 두 기기가 번갈아 발주하던 길을 막는다.
--    다른 기기 인계 = 첫 클레임 · 비상 회수(lease_revoke — 옛 보유 기기 REVOKED · device_id = 부른 기기) · 계획 이전 은퇴(device_retire
--    — 옛 보유 기기 RETIRED · 01 §8 미결 228) 뒤에만. 🔵 01 §6-4 리스 RPC 표 «만료 ∨ 같은 기기» 문언 정정 = 계약 창 대기.
-- 🔴 첫 클레임이 아니면 p_recovery_code_hash 는 읽지 않는다(복구 코드를 클레임으로 갈아 끼울 수 없다 — 교체 = lease_revoke 만).
-- 🆕 v1.37(K325 · 미결 228 ⓐ · R339) 셋째 인자 p_ticket_nonce — 넘김 티켓이 대기 중(ticket_hash 있음 = device_retire 뒤 · 아직
--    클레임 없음)이면 위 규칙보다 먼저: 논스 없음 · 빈칸 = LEASE_TICKET_REQUIRED · sha256 다름 = LEASE_TICKET_INVALID · 만료(서버 now()) =
--    LEASE_TICKET_EXPIRED(다름을 먼저 본다 — 논스를 모르는 쪽에 만료를 알리지 않는다) · 맞음 = 이 기기(epoch+1 · 티켓 지움).
--    🔴 대기 티켓이 있는 동안 «만료 ∧ 보유 기기 RETIRED» 길로 아무 기기나 가져가지 못한다(논스를 쥔 새 폰만 · 만료 = 옛 폰 재발급 ∨ 비상).
--    대기 티켓 없음 = 논스를 읽지 않는다(응답 잃은 재시도 = 이미 이 기기 보유 → 같은 기기 규칙으로 성공 · epoch 그대로).
--    🔴 평문 논스는 대조에만 쓴다 — 저장 · 기록 0.
create or replace function public.lease_claim(
  p_device_id text,
  p_recovery_code_hash text default null,
  p_ticket_nonce text default null
)
returns table (code text, epoch bigint, expires_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_owner uuid;
  v_holder text;
  v_epoch bigint;
  v_exp timestamptz;
  v_ticket text;
  v_ticket_exp timestamptz;
  v_new_epoch bigint;
  v_new_exp timestamptz := now() + interval '30 minutes';
  v_rows int;
begin
  if v_uid is null then
    return query select 'LEASE_DEVICE_NOT_ELIGIBLE'::text, null::bigint, null::timestamptz;
    return;
  end if;
  perform pg_advisory_xact_lock(1094799692);  -- 0x4141514C «AAQL» — 리스 RPC 넷이 같이 쓴다
  select d.owner_uid into v_owner
    from public.app_device d
   where d.device_id = p_device_id
     and d.auth_uid = v_uid
     and d.owner_uid = v_uid
     and d.status not in ('REVOKED', 'RETIRED');
  if not found then
    return query select 'LEASE_DEVICE_NOT_ELIGIBLE'::text, null::bigint, null::timestamptz;
    return;
  end if;
  -- 🆕 운영 사용자 고정(리뷰 3차 C-2 · 미결 236 ⓑ) — 첫 클레임을 한 사용자가 아니면 거부(첫 클레임 전 = 해시 0 = 통과).
  perform 1 from public.recovery_secret r where r.owner_uid <> v_uid;
  if found then
    return query select 'LEASE_DEVICE_NOT_ELIGIBLE'::text, null::bigint, null::timestamptz;
    return;
  end if;
  select l.device_id, l.epoch, l.expires_at, l.ticket_hash, l.ticket_expires_at
    into v_holder, v_epoch, v_exp, v_ticket, v_ticket_exp
    from public.operator_lease l
   where l.id = 1
     for update;
  if not found then
    -- 첫 클레임 — 🔴 복구 코드 해시가 같은 트랜잭션에 들어가야 리스가 선다.
    if p_recovery_code_hash is null
       or p_recovery_code_hash !~ '^sha256:[0-9a-f]{32}:[0-9a-f]{64}$' then
      return query select 'RECOVERY_CODE_REQUIRED'::text, null::bigint, null::timestamptz;
      return;
    end if;
    insert into public.operator_lease (id, device_id, epoch, expires_at, updated_at)
    values (1, p_device_id, 1, v_new_exp, now())
    on conflict (id) do nothing;
    get diagnostics v_rows = row_count;
    if v_rows <> 1 then
      -- CAS 실패(잠금을 쥔 채로는 생기지 않는다 · 생기면 거부 쪽).
      return query select 'LEASE_HELD_BY_OTHER'::text, null::bigint, null::timestamptz;
      return;
    end if;
    insert into public.recovery_secret (owner_uid, code_hash, algo, created_at, used_at)
    values (v_owner, p_recovery_code_hash, 'sha256', now(), null)
    on conflict (owner_uid) do update
      set code_hash = excluded.code_hash, algo = excluded.algo, created_at = excluded.created_at, used_at = null;
    v_new_epoch := 1;
  elsif v_ticket is not null then
    -- 🆕 넘김 티켓 대기(device_retire 뒤) — 논스를 쥔 기기만 · 맞으면 epoch+1 · 티켓 지움(한 번만 쓴다).
    if p_ticket_nonce is null or p_ticket_nonce = '' then
      return query select 'LEASE_TICKET_REQUIRED'::text, null::bigint, null::timestamptz;
      return;
    end if;
    if encode(sha256(convert_to(p_ticket_nonce, 'UTF8')), 'hex') <> v_ticket then
      return query select 'LEASE_TICKET_INVALID'::text, null::bigint, null::timestamptz;
      return;
    end if;
    if v_ticket_exp <= now() then
      return query select 'LEASE_TICKET_EXPIRED'::text, null::bigint, null::timestamptz;
      return;
    end if;
    v_new_epoch := v_epoch + 1;
    update public.operator_lease l
       set device_id = p_device_id, epoch = v_new_epoch, expires_at = v_new_exp, updated_at = now(),
           ticket_hash = null, ticket_expires_at = null
     where l.id = 1 and l.epoch = v_epoch and l.device_id = v_holder and l.ticket_hash = v_ticket;
    get diagnostics v_rows = row_count;
    if v_rows <> 1 then
      return query select 'LEASE_HELD_BY_OTHER'::text, v_epoch, v_exp;
      return;
    end if;
  elsif v_holder = p_device_id
     or (v_exp <= now()
         and not exists (
           select 1
             from public.app_device h
            where h.device_id = v_holder
              and h.status not in ('REVOKED', 'RETIRED'))) then
    v_new_epoch := case when v_holder = p_device_id then v_epoch else v_epoch + 1 end;
    update public.operator_lease l
       set device_id = p_device_id, epoch = v_new_epoch, expires_at = v_new_exp, updated_at = now()
     where l.id = 1 and l.epoch = v_epoch and l.device_id = v_holder;
    get diagnostics v_rows = row_count;
    if v_rows <> 1 then
      return query select 'LEASE_HELD_BY_OTHER'::text, v_epoch, v_exp;
      return;
    end if;
  else
    return query select 'LEASE_HELD_BY_OTHER'::text, v_epoch, v_exp;
    return;
  end if;
  update public.app_device d
     set role = 'operator', status = 'ACTIVE', last_seen_at = now()
   where d.device_id = p_device_id;
  return query select null::text, v_new_epoch, v_new_exp;
end;
$fn$;

-- ── lease_renew ──────────────────────────────────────────────────────────────
-- 보유 기기 = 이 기기 ∧ epoch = p_epoch ∧ 만료 전 → expires_at = now() + T(epoch 그대로) · 아니면 LEASE_LOST
-- (지금 epoch · expires_at — 행이 없으면 null). 🔴 만료 뒤 되찾기 = 클라이언트가 lease_claim 을 한 번 더(E11k-e1 · R215 E5).
create or replace function public.lease_renew(p_device_id text, p_epoch bigint)
returns table (code text, epoch bigint, expires_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_epoch bigint;
  v_exp timestamptz;
  v_new_exp timestamptz := now() + interval '30 minutes';
begin
  if v_uid is null then
    return query select 'LEASE_DEVICE_NOT_ELIGIBLE'::text, null::bigint, null::timestamptz;
    return;
  end if;
  perform pg_advisory_xact_lock(1094799692);
  perform 1
     from public.app_device d
    where d.device_id = p_device_id
      and d.auth_uid = v_uid
      and d.owner_uid = v_uid
      and d.status not in ('REVOKED', 'RETIRED');
  if not found then
    return query select 'LEASE_DEVICE_NOT_ELIGIBLE'::text, null::bigint, null::timestamptz;
    return;
  end if;
  -- 🆕 운영 사용자 고정(리뷰 3차 C-2 · 미결 236 ⓑ) — 첫 클레임을 한 사용자가 아니면 거부(첫 클레임 전 = 해시 0 = 통과).
  perform 1 from public.recovery_secret r where r.owner_uid <> v_uid;
  if found then
    return query select 'LEASE_DEVICE_NOT_ELIGIBLE'::text, null::bigint, null::timestamptz;
    return;
  end if;
  update public.operator_lease l
     set expires_at = v_new_exp, updated_at = now()
   where l.id = 1
     and l.device_id = p_device_id
     and l.epoch = p_epoch
     and l.expires_at > now()
  returning l.epoch into v_epoch;
  if not found then
    select l.epoch, l.expires_at into v_epoch, v_exp from public.operator_lease l where l.id = 1;
    return query select 'LEASE_LOST'::text, v_epoch, v_exp;
    return;
  end if;
  update public.app_device d set last_seen_at = now() where d.device_id = p_device_id;
  return query select null::text, v_epoch, v_new_exp;
end;
$fn$;

-- ── lease_revoke ─────────────────────────────────────────────────────────────
-- 비상(X1-3 ①) — 부르는 기기(새 폰)가 복구 코드를 낸다. 대조(틀림 · 쓴 코드 · 해시 없음 · 리스 행 없음 = RECOVERY_CODE_INVALID) →
-- 같은 트랜잭션: epoch+1 · device_id = 부른 기기 · expires_at = now()(즉시 만료 — 새 폰은 펜싱 대기 뒤 lease_claim) ·
-- 옛 보유 기기 status='REVOKED'(부른 기기 자신이면 그대로) · recovery_secret 해시 = p_new_recovery_code_hash(쓴 코드 = 그 뒤 «틀림»).
-- 🔴 p_new_recovery_code_hash 꼴 아님 = RECOVERY_CODE_REQUIRED(대조 전 · 아무것도 바꾸지 않는다).
-- 🔴 p_recovery_code(평문)는 대조에만 쓴다 — 저장 · 기록 0.
-- 🆕 v1.37(K325 · 미결 228 ⓐ · R339) 같은 트랜잭션에서 대기 넘김 티켓도 지운다(비상이 계획 이전 넘김 대기를 이긴다).
create or replace function public.lease_revoke(p_device_id text, p_recovery_code text, p_new_recovery_code_hash text)
returns table (code text, epoch bigint, expires_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_owner uuid;
  v_hash text;
  v_norm text;
  v_holder text;
  v_epoch bigint;
  v_rows int;
  v_now timestamptz := now();
begin
  if v_uid is null then
    return query select 'LEASE_DEVICE_NOT_ELIGIBLE'::text, null::bigint, null::timestamptz;
    return;
  end if;
  perform pg_advisory_xact_lock(1094799692);
  select d.owner_uid into v_owner
    from public.app_device d
   where d.device_id = p_device_id
     and d.auth_uid = v_uid
     and d.owner_uid = v_uid
     and d.status not in ('REVOKED', 'RETIRED');
  if not found then
    return query select 'LEASE_DEVICE_NOT_ELIGIBLE'::text, null::bigint, null::timestamptz;
    return;
  end if;
  -- 🆕 운영 사용자 고정(리뷰 3차 C-2 · 미결 236 ⓑ) — 첫 클레임을 한 사용자가 아니면 거부(첫 클레임 전 = 해시 0 = 통과).
  perform 1 from public.recovery_secret r where r.owner_uid <> v_uid;
  if found then
    return query select 'LEASE_DEVICE_NOT_ELIGIBLE'::text, null::bigint, null::timestamptz;
    return;
  end if;
  if p_new_recovery_code_hash is null
     or p_new_recovery_code_hash !~ '^sha256:[0-9a-f]{32}:[0-9a-f]{64}$' then
    return query select 'RECOVERY_CODE_REQUIRED'::text, null::bigint, null::timestamptz;
    return;
  end if;
  select r.code_hash into v_hash
    from public.recovery_secret r
   where r.owner_uid = v_owner
     for update;
  v_norm := upper(regexp_replace(coalesce(p_recovery_code, ''), '[^0-9A-Za-z]', '', 'g'));
  if v_hash is null
     or v_norm = ''
     or v_hash !~ '^sha256:[0-9a-f]{32}:[0-9a-f]{64}$'
     or encode(sha256(convert_to(split_part(v_hash, ':', 2) || ':' || v_norm, 'UTF8')), 'hex')
        <> split_part(v_hash, ':', 3) then
    return query select 'RECOVERY_CODE_INVALID'::text, null::bigint, null::timestamptz;
    return;
  end if;
  select l.device_id, l.epoch into v_holder, v_epoch
    from public.operator_lease l
   where l.id = 1
     for update;
  if not found then
    return query select 'RECOVERY_CODE_INVALID'::text, null::bigint, null::timestamptz;
    return;
  end if;
  update public.operator_lease l
     set device_id = p_device_id, epoch = v_epoch + 1, expires_at = v_now, updated_at = v_now,
         ticket_hash = null, ticket_expires_at = null
   where l.id = 1 and l.epoch = v_epoch and l.device_id = v_holder;
  get diagnostics v_rows = row_count;
  if v_rows <> 1 then
    return query select 'LEASE_HELD_BY_OTHER'::text, v_epoch, null::timestamptz;
    return;
  end if;
  update public.app_device d
     set status = 'REVOKED'
   where d.device_id = v_holder
     and d.device_id <> p_device_id;
  update public.recovery_secret r
     set code_hash = p_new_recovery_code_hash, algo = 'sha256', created_at = v_now, used_at = null
   where r.owner_uid = v_owner;
  return query select null::text, v_epoch + 1, v_now;
end;
$fn$;

-- ── device_retire ────────────────────────────────────────────────────────────
-- 🆕 v1.37(01 §46 K324 · 01 §8 미결 228 ⓐ · 설계 13 §8 R339 D9e1) 옛 폰 «RETIRED 서명» 단계(06 X1-2) — 한 트랜잭션:
-- 이 기기 app_device.status='RETIRED' · 리스 즉시 만료(expires_at = 이미 지난 값이면 그대로 · 아니면 now()) · 넘김 티켓 해시 ·
-- 만료(now() + p_ticket_ttl_minutes 분) 기록. epoch 는 그대로(올리는 쪽 = 논스를 쥔 새 폰의 lease_claim).
-- 조건 = 부르는 기기 판정(위 공통 · REVOKED 제외) ∧ 운영 사용자 고정 ∧ 리스 행 보유 기기 = 이 기기 ∧ epoch = p_epoch
-- (만료됐어도 그 뒤 아무도 안 가져갔으면) — 아니면 LEASE_LOST(지금 epoch · expires_at) · 행 없음 = LEASE_LOST(null · null).
-- 🔵 이미 RETIRED ∧ 보유 기기 = 이 기기 ∧ 같은 epoch(= 아직 아무도 클레임 안 함) = 티켓 교체(재발급 · 응답 잃은 재시도 — 새 논스 해시가
--    옛 것을 바꾼다 · 옛 논스 = 그 뒤 LEASE_TICKET_INVALID). 반환 expires_at = 티켓 만료 시각(엔진 `TransferTicket.exp` 원천).
-- 🔴 p_ticket_nonce_hash = sha256 16진 64(소문자 · 평문 0) · 꼴 아님 ∨ p_ticket_ttl_minutes ≤ 0 ∨ null = LEASE_TICKET_REQUIRED
--    (티켓을 세울 수 없다 · 아무것도 바꾸지 않는다). TTL 값 = 운영 설정 `migration.ticket_ttl_minutes`(잠정 · 서버 상수 0).
-- 🔴 RETIRED 쓰기 · 리스 놓기를 둘로 나누지 않는다(«RETIRED 인데 리스 보유» 중간 상태 0 · K324) · 클라이언트 update 정책 0 그대로.
create or replace function public.device_retire(
  p_device_id text,
  p_epoch bigint,
  p_ticket_nonce_hash text,
  p_ticket_ttl_minutes int
)
returns table (code text, epoch bigint, expires_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_holder text;
  v_epoch bigint;
  v_exp timestamptz;
  v_ticket_exp timestamptz;
  v_rows int;
  v_now timestamptz := now();
begin
  if v_uid is null then
    return query select 'LEASE_DEVICE_NOT_ELIGIBLE'::text, null::bigint, null::timestamptz;
    return;
  end if;
  perform pg_advisory_xact_lock(1094799692);
  -- 🔵 RETIRED 는 여기서 거르지 않는다(재발급) — 리스 보유 ∧ 같은 epoch 조건이 아래에서 거른다.
  perform 1
     from public.app_device d
    where d.device_id = p_device_id
      and d.auth_uid = v_uid
      and d.owner_uid = v_uid
      and d.status <> 'REVOKED';
  if not found then
    return query select 'LEASE_DEVICE_NOT_ELIGIBLE'::text, null::bigint, null::timestamptz;
    return;
  end if;
  -- 🆕 운영 사용자 고정(리뷰 3차 C-2 · 미결 236 ⓑ) — 첫 클레임을 한 사용자가 아니면 거부(첫 클레임 전 = 해시 0 = 통과).
  perform 1 from public.recovery_secret r where r.owner_uid <> v_uid;
  if found then
    return query select 'LEASE_DEVICE_NOT_ELIGIBLE'::text, null::bigint, null::timestamptz;
    return;
  end if;
  if p_ticket_nonce_hash is null
     or p_ticket_nonce_hash !~ '^[0-9a-f]{64}$'
     or p_ticket_ttl_minutes is null
     or p_ticket_ttl_minutes <= 0 then
    return query select 'LEASE_TICKET_REQUIRED'::text, null::bigint, null::timestamptz;
    return;
  end if;
  select l.device_id, l.epoch, l.expires_at into v_holder, v_epoch, v_exp
    from public.operator_lease l
   where l.id = 1
     for update;
  if not found then
    return query select 'LEASE_LOST'::text, null::bigint, null::timestamptz;
    return;
  end if;
  if v_holder <> p_device_id or v_epoch <> p_epoch then
    return query select 'LEASE_LOST'::text, v_epoch, v_exp;
    return;
  end if;
  v_ticket_exp := v_now + make_interval(mins => p_ticket_ttl_minutes);
  update public.operator_lease l
     set expires_at = least(l.expires_at, v_now), updated_at = v_now,
         ticket_hash = p_ticket_nonce_hash, ticket_expires_at = v_ticket_exp
   where l.id = 1 and l.epoch = v_epoch and l.device_id = v_holder;
  get diagnostics v_rows = row_count;
  if v_rows <> 1 then
    return query select 'LEASE_LOST'::text, v_epoch, v_exp;
    return;
  end if;
  update public.app_device d
     set status = 'RETIRED', last_seen_at = v_now
   where d.device_id = p_device_id;
  return query select null::text, v_epoch, v_ticket_exp;
end;
$fn$;

-- ── 실행 권한 — 🔴 로그인한 사용자만(anon · public 회수 · Supabase 기본 권한이 anon 에도 준다) ──────────
revoke all on function public.lease_claim(text, text, text) from public, anon;
revoke all on function public.lease_renew(text, bigint) from public, anon;
revoke all on function public.lease_revoke(text, text, text) from public, anon;
revoke all on function public.device_retire(text, bigint, text, int) from public, anon;
grant execute on function public.lease_claim(text, text, text) to authenticated;
grant execute on function public.lease_renew(text, bigint) to authenticated;
grant execute on function public.lease_revoke(text, text, text) to authenticated;
grant execute on function public.device_retire(text, bigint, text, int) to authenticated;

commit;
