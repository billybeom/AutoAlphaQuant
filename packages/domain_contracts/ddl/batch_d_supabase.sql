-- ════════════════════════════════════════════════════════════════════════════
-- 배치 D — Supabase(Postgres) 공유 계층
-- 정본: 11_앱설계/01_M2_도메인계약_초안.md §6-4 (+ §6-6 말미 «배치 D 추가분»)
-- ════════════════════════════════════════════════════════════════════════════
-- 🔴 **여기가 정본이 아니다.** 정본은 폰의 로컬 SQLite 이고, Supabase 는
--    ① 읽기 모델 사본 ② 기기·리스 원장 ③ **뷰어 쓰기의 유일한 경로**(명령 표)를 담는다.
-- 🔴 스키마 부트스트랩은 앱이 이 SQL 텍스트를 표시하고 발주자가 SQL 에디터에 붙여넣는 방식이다
--    (X3 권고 ⑨ — `service_role` 키 미보관). 🔴 **이 SQL 이 그대로 운영 DB 다.**
-- 🔴 적용 순서(§6-5) = ④ Supabase RLS → ⑤ Supabase `mode` 키 + 전량 재push. 창의 마지막이다.
-- 🔴 이 파일은 **Postgres 전용**이다. 로컬 SQLite 는 batch_a~c·f 를 쓴다.

-- ── 기기 원장 (X3) ───────────────────────────────────────────────────────────
create table if not exists app_device (
  device_id     text primary key,
  label         text not null,                    -- 기기 표시 라벨(엔진·사람이 지은 별칭)
  role          text not null check (role in ('operator','viewer')),
  status        text not null check (status in ('PENDING','ACTIVE','RETIRED','REVOKED')),
  platform      text,
  paired_at     timestamptz not null default now(),
  last_seen_at  timestamptz,
  owner_uid     uuid not null references auth.users(id),
  -- 🆕 v1.29(01 §39 · 지도 D5) 기기마다 Auth 사용자 1명 — 이 기기의 로그인 사용자(`owner_uid` = 소유자 = operator 사용자).
  --    리스 · 페어링 RPC 는 `auth_uid = auth.uid()` 로 부르는 기기를 판정한다(JWT `app_metadata` 에 기대지 않음).
  -- 🆕 v1.34(01 §43 · 미결 214 닫음) not null · 🔴 **unique 아님** — X1 새 폰은 같은 운영 사용자로 로그인한다(설계 13 R197 T8 ·
  --    이메일 + 비밀번호) → 옛 폰 · 새 폰 두 행의 `auth_uid` 가 같다(unique 면 새 폰 행을 못 넣는다 · PGlite 실증 13 R221).
  --    기기 하나 = 행 하나는 `device_id` 가 지킨다. 뷰어 기기(`auth_uid` ≠ `owner_uid`) 행 = 페어링 RPC(E11m · 서버)만 넣는다.
--    🆕 v1.41(01 §50 · 미결 246) = `pairing_claim`(viewer · ACTIVE · 티켓 소유자 = `owner_uid`) · 폐기 = `pairing_revoke`(→ REVOKED).
  auth_uid      uuid not null references auth.users(id)
);
-- 🆕 v1.34 — RLS · 리스 RPC 가 `auth_uid = auth.uid()` 로 기기 행을 찾는다(unique 를 뺀 자리의 색인).
create index if not exists ix_app_device_auth_uid on app_device(auth_uid);
-- 🔴 최초 INSERT 는 role='viewer' · status='PENDING' 강제. operator 승격은 리스 RPC(서버)만
-- 🆕 v1.34 — 클라이언트가 넣는 행 = 운영 사용자 자기 기기(`auth_uid` = `owner_uid` = 부른 사용자)뿐이다.
--    뷰어 기기 행(소유자 ≠ 로그인 사용자)은 클라이언트가 못 넣는다 — 페어링 RPC(서버 · E11m) 몫(🆕 v1.41 `pairing_claim` · 아래 페어링 티켓 절).
-- 🆕 v1.39(01 §48 K349 ② · 13 R267 L4 · 리뷰 3차 C-2 = I-U2) — 첫 클레임 뒤(리스 행 있음)에는 운영 사용자만 넣는다:
--    리스를 쥔 기기 행이 부른 사용자 소유(`owner_uid = auth.uid()` — `device_select_own` 으로 보인다)일 때만 · 리스 행 없음(첫 클레임 전) =
--    아무 인증 사용자(그 틈 = 17 §3-7 공개 가입 끄기 · o_07 확인 `SUPABASE_SIGNUP_OPEN`). 공개 가입 사용자 = 자기 PENDING 행도 못 넣는다.
alter table app_device enable row level security;
-- 🆕 v1.39 — 정책 `device_insert_viewer_only` 는 `operator_lease` 를 읽어 그 표 뒤(아래 리스 절)에서 만든다.
-- 🆕 v1.34 — 소유자 = 자기 기기 전부 · 뷰어 = 자기 행만.
create policy device_select_own on app_device for select to authenticated
  using (owner_uid = auth.uid() or auth_uid = auth.uid());

-- ── operator 리스 (X1·X3) — 🔴 단일 행. 쓰기는 RPC(CAS)만, 직접 UPDATE 정책 없음 ─────
create table if not exists operator_lease (
  id            int primary key default 1 check (id = 1),
  device_id     text not null references app_device(device_id),
  epoch         bigint not null,                  -- 🔴 세대번호. 비상 펜싱 시 강제 +1
  expires_at    timestamptz not null,             -- TTL (Q-B 권고 T=30분)
  updated_at    timestamptz not null default now(),
  -- 🆕 v1.37(01 §46 · K324 · K325 · 미결 218 ⓕ) X1 계획 이전 넘김 티켓 — `device_retire` 가 쓰고 `lease_claim`(논스 대조) · `lease_revoke` 가 지운다.
  --    해시 = 티켓 논스 sha256(16진 64 · 평문 0) · 만료 = 서버 now() + 운영 설정 `migration.ticket_ttl_minutes`(잠정 값 · 서버 상수 0).
  ticket_hash        text,
  ticket_expires_at  timestamptz,
  check ((ticket_hash is null) = (ticket_expires_at is null))
);
alter table operator_lease enable row level security;
create policy lease_select on operator_lease for select to authenticated using (true);
-- 🆕 v1.39(01 §48 K349 ②) — `app_device` 넣기 정책(위 기기 원장 절 주석) — 리스 표를 읽으니 여기서 만든다.
create policy device_insert_viewer_only on app_device for insert to authenticated
  with check (auth_uid = auth.uid() and owner_uid = auth.uid() and role = 'viewer' and status = 'PENDING'
              and (not exists (select 1 from operator_lease)
                   or exists (select 1 from operator_lease l join app_device h on h.device_id = l.device_id
                              where h.owner_uid = auth.uid())));
-- 🔴 claim/renew/revoke/device_retire 네 RPC 는 security definer. 클라이언트 UPDATE·DELETE 정책은 만들지 않는다
--    (🆕 v1.51 정정 · 01 §59 · 01 §8 미결 380 — ~~claim/renew/revoke~~ → `device_retire` 포함 넷)
-- 🆕 v1.29(01 §39 · §6-4 RPC 표 · 지도 X18) — 이름 · 인자 · 반환 칸 = 계약 `schema/supabase_rpc.dart` · 거부 = `LeaseRpcResultCodes`.
--    본문(SQL) = data_sync `sql/supabase_lease_rpc.sql`(부트스트랩 둘째 조각 · 이 파일 밖 · 🔴 `server_now` 0 — 신뢰 시각 = 게이트웨이 `Date`)
--    (🆕 v1.51 정정 — ~~E11k-e 부트스트랩 묶음이 이 자리에 넣는다(지금 = 서명만)~~ · 아래 = 서명 · 규칙 요약).
--    반환 = 한 행 (code text, epoch bigint, expires_at timestamptz) · code = 거부 코드 또는 null · T = 30분(서버 상수 · R43 D3).
--    lease_claim (p_device_id text, p_recovery_code_hash text default null)
--      · 빈 행 = 첫 클레임 → 🔴 p_recovery_code_hash 필수(없으면 RECOVERY_CODE_REQUIRED) · recovery_secret 같은 트랜잭션 · epoch 1
--      · 같은 기기 → 이 기기(epoch 그대로) · 🆕 v1.39(01 §48 K349 ① · 13 R267 L1 · 리뷰 3차 C-1 = D-01) 다른 기기 보유 ∧ 만료 →
--        그 기기가 REVOKED · RETIRED 일 때만 이 기기(epoch+1) · 아직 자격 = LEASE_HELD_BY_OTHER(지금 epoch · 만료 시각) — 옛 «만료 ∨ 같은 기기»
--        정정(다른 기기 인계 = 첫 클레임 · 비상 회수 `lease_revoke` · 계획 이전 은퇴 `device_retire` 뒤에만) · 다른 기기 유효 = LEASE_HELD_BY_OTHER
--      · 성공 = 그 기기 role='operator' · status='ACTIVE' · 부른 사용자 ≠ 그 기기 auth_uid ∨ REVOKED · RETIRED = LEASE_DEVICE_NOT_ELIGIBLE
--      · 🆕 v1.39(13 R267 L4 · 리뷰 3차 C-2) 첫 클레임 뒤 세 RPC = 부른 사용자 ≠ `recovery_secret.owner_uid` = LEASE_DEVICE_NOT_ELIGIBLE(운영 사용자 고정)
--    lease_renew (p_device_id text, p_epoch bigint) — 보유 ∧ epoch 같음 ∧ 만료 전 → expires_at = now() + T · 아니면 LEASE_LOST
--    lease_revoke (p_device_id text, p_recovery_code text, p_new_recovery_code_hash text) — 비상(X1-3 ①)
--      · 복구 코드 대조(틀림 = RECOVERY_CODE_INVALID) → 같은 트랜잭션: epoch+1 · device_id = 부른 기기 · expires_at = now()(즉시 만료 —
--        새 폰은 펜싱 대기 뒤 lease_claim) · 옛 보유 기기 status='REVOKED' · recovery_secret 해시 교체(쓴 코드 = 그 뒤 «틀림»)
-- 🆕 v1.37(01 §46 · K324 · K325 · 13 §8 R244 넘김 (가)(나)(다)) X1 계획 이전 리스 넘김 — 본문 = 위 둘째 조각
--    (🆕 v1.51 정정 · 미결 380 — ~~🔵 엔진 예고(본문 = 01 §8 미결 228)~~ · 본문이 섰다 = D9c) ·
--    이름 · 인자 = 계약 `LeaseHandoverRpcNames` · `LeaseHandoverRpcParams` · 거부 += `LeaseHandoverResultCodes` · 반환 꼴 = 위와 같은 한 행.
--    device_retire (p_device_id text, p_epoch bigint, p_ticket_nonce_hash text, p_ticket_ttl_minutes int) — 옛 폰 «RETIRED 서명» 단계
--      · 부른 사용자 = 그 기기 auth_uid ∧ 리스 행 = 그 기기 ∧ epoch 같음(만료됐어도 그 뒤 아무도 안 가져갔으면) → 한 트랜잭션:
--        app_device.status='RETIRED' · operator_lease.expires_at = now()(즉시 만료) · ticket_hash · ticket_expires_at = now() + ttl
--      · 반환 expires_at = 티켓 만료 시각 · 다른 기기 · epoch 다름 = LEASE_LOST · 남의 기기 · REVOKED = LEASE_DEVICE_NOT_ELIGIBLE ·
--        해시 없음 = LEASE_TICKET_REQUIRED · 이미 RETIRED ∧ 같은 epoch ∧ 아직 클레임 없음 = 티켓 교체(재발급 · 멱등 재시도)
--    lease_claim 셋째 인자 p_ticket_nonce text default null — ticket_hash 가 있으면: 없음 = LEASE_TICKET_REQUIRED ·
--      sha256 다름 = LEASE_TICKET_INVALID · 만료 = LEASE_TICKET_EXPIRED · 맞음 = 클레임(epoch+1 · 티켓 지움) · 티켓 없음 = 위 규칙 그대로
--    lease_revoke — 같은 트랜잭션에서 ticket_hash · ticket_expires_at 도 지운다(비상이 넘김 대기를 이긴다)

-- ── 복구 코드 (X3) — 🔴 해시만. 평문은 종이(복구 카드)에만 존재 ─────────────────────
create table if not exists recovery_secret (
  owner_uid     uuid primary key references auth.users(id),
  code_hash     text not null,
  -- 🆕 v1.34(01 §43) 기본값 = 리스 RPC 가 적는 값(해시 꼴 `sha256:<소금>:<요약>` · 설계 13 R221 S6 · 확장 0) · 옛 기본값 argon2id 폐기.
  algo          text not null default 'sha256',
  created_at    timestamptz not null default now(),
  used_at       timestamptz
);
alter table recovery_secret enable row level security;
-- 🔴 SELECT 정책 없음 — 검증은 RPC 안에서만 수행한다

-- ── 🆕 v1.41 페어링 티켓 (X3 · S06 QR · V-01) — 🔴 해시만. 평문 논스는 QR 페이로드에만 존재 ───────────
-- 🆕 v1.41(01 §50 · K361 · 미결 246 · 178 · 13 §8 R272 Y2 ⓐ) 소유자(운영 사용자)당 1행 — 발급 = 바꿔 넣기(쓰지 않은 옛 티켓 무효) ·
--    클레임 성공 = 지움(한 번만 쓴다). 만료 = 서버 now() + 운영 설정 수명(미결 182 잠정 15분 · 받는 범위 = 계약 `PairingTicketLimits`).
create table if not exists pairing_ticket (
  owner_uid         uuid primary key references auth.users(id),
  ticket_hash       text not null check (ticket_hash ~ '^[0-9a-f]{64}$'),   -- 논스 sha256 16진(평문 0)
  issued_by_device  text not null references app_device(device_id),
  issued_at         timestamptz not null default now(),
  expires_at        timestamptz not null
);
alter table pairing_ticket enable row level security;
-- 🔴 정책 0(SELECT 포함) — 발급 결과 = RPC 반환 한 행 · 해시는 아무 클라이언트도 읽지 못한다 · 쓰기 = 아래 RPC 만.
-- 🆕 v1.41 — 이름 · 인자 · 반환 칸 = 계약 `schema/supabase_rpc.dart` `PairingRpc*` · 거부 = `LeaseRpcResultCodes`(공용 2) ∪ `PairingRpcResultCodes` ·
--    본문 = data_sync `sql/supabase_command_pairing_rpc.sql`(부트스트랩 여섯째 조각) · 반환 = 한 행 (code text, epoch bigint, expires_at timestamptz).
--    pairing_ticket_issue (p_device_id text, p_epoch bigint, p_ticket_nonce_hash text, p_ticket_ttl_minutes int)
--      · 부르는 기기 · 리스 판정 = op_push 와 같은 문장 · 해시 꼴 · 수명 범위 아님 = PAIRING_TICKET_INVALID · 성공 = 소유자 행 바꿔 넣기 ·
--        반환 expires_at = 티켓 만료 시각
--    pairing_claim (p_ticket_nonce text, p_device_id text, p_label text, p_platform text)
--      · 부른 사용자(뷰어 Auth 사용자)의 기기 행 0 ∧ 새 기기 id ∧ 라벨 · 논스 sha256 = 대기 티켓 ∧ 낸 기기 = 아직 operator ACTIVE ·
--        부른 사용자 ≠ 티켓 소유자 · 만료 전 →
--        한 트랜잭션: app_device(viewer · ACTIVE · owner_uid = 티켓 소유자 · auth_uid = 부른 사용자) + 티켓 지움
--    pairing_revoke (p_device_id text, p_epoch bigint, p_target_device_id text)
--      · 부르는 기기 · 리스 판정 = 발급과 같음 · 대상 = 같은 소유자 viewer 행 → REVOKED(이미 REVOKED = 성공 · 바뀜 0)

-- ── 명령·이벤트 테이블 (Q-C 권고 a) — 🔴 뷰어 쓰기의 유일한 경로. append-only ────────
-- 🔴 `kind` CHECK 는 §6-6 말미 «배치 D 추가분»의 X7 7종을 **이미 반영**한 형태다
--    (신규 생성이므로 재작성이 필요 없다 — 기존 표가 있는 설치는 이 파일 맨 아래 §D-add 를 쓴다).
-- 🔴 **명령 표의 모드 축은 `run_mode` 하나다**(N-02) — 규칙 5조 ①의 `mode` 컬럼은 `rm_*` 전용이며
--    `command_queue`·`command_ack` 에는 **붙이지 않는다**. 같은 축의 컬럼을 둘 두면 둘이 갈리는 날
--    SIM 명령이 LIVE 엔진에 소비된다.
create table if not exists command_queue (
  command_id        uuid primary key,             -- 클라이언트 생성(멱등키)
  kind              text not null check (kind in
                     ('KILL_SWITCH_ACTIVATE','JOURNAL_DRAFT','BLIND_REVIEW_SCORE',
                      'DISCLOSURE_VIEW','DEPOSIT_REGISTER',
                      -- 🆕 X7 7종 — 🔴 Dart 이름과 **어순이 뒤집혀 있다**
                      --    (`manualFillRecord` ↔ 'RECORD_MANUAL_FILL' · m2-8_naming B-3)
                      'RECORD_MANUAL_FILL','AMEND_MANUAL_FILL','VOID_MANUAL_FILL',
                      'SKIP_ADVICE','SELF_REPORT_BALANCE','ALERT_ACK',
                      'KILL_CHECKLIST_CONFIRM',
                      -- 🆕 v1.10 ㊲ 원장 사건(X7 8번째 · operator 전용 · 설계 13 §8 R21)
                      'LEDGER_EVENT_RECORD',
                      -- 🆕 계약 v1.12(01 §21 · K14 ⓐ) 만료 확인 카드 「내일 다시」(operator 전용 · 초안 영구 제외)
                      'DEFER_ADVICE_CONFIRM')),
  payload           jsonb not null,               -- 🔴 시크릿·계좌 전체번호 금지(CI 스캔 대상)
  issued_by_device  text not null references app_device(device_id),
  nonce             text not null,
  requested_at      timestamptz not null default now(),
  expires_at        timestamptz not null,
  owner_uid         uuid not null references auth.users(id),
  -- 🆕 A10 — 🔴 발행 시점 맥락 · 🆕 v1.41(01 §50 · K369 · H-6 · 13 §8 R272 Y3 ⓑ) not null + check — 소비 규칙(«runMode 불일치 = 예외 없이
  --    거부» · `RUN_MODE_MISMATCH`)의 입력이 비어서 들어오지 않게(전 명령 · `CommandContext` 4필드 필수 = C-28 ⑦).
  run_mode          text not null check (run_mode in ('LIVE','SIM_INTERNAL','SIM_BROKER')),
  operating_mode    text not null check (operating_mode in ('AUTO_TRADE','ADVISORY')),
  lease_epoch       bigint not null,
  unique (kind, nonce)
);
alter table command_queue enable row level security;
-- 🔴 RLS 는 **소유자가 아니라 `role` 기준**이다(청사진 X3 보강). owner_uid 만 보면 뷰어가
--    승인된 4종(Q-C: 킬스위치·저널 초안·blind 리뷰·열람 이벤트) 밖인 DEPOSIT_REGISTER 까지 넣을 수 있다.
-- 🆕 v1.34(01 §43 · 미결 214 · 13 닫음) `role` 자리 = **`app_device` 행**(JWT `app_metadata` 클레임 0) — 명령을 낸 기기
--    (`issued_by_device`)가 부른 사용자의 기기(`auth_uid = auth.uid()`) · 명령 `owner_uid` 의 기기 · ACTIVE 여야 한다.
--    뷰어 기기 = 소유자 ≠ 로그인 사용자라 `owner_uid = auth.uid()` 를 쓸 수 없다(기기마다 Auth 사용자 · 지도 D5).
--    행의 role = 페어링 RPC(뷰어 · E11m) · 리스 RPC(operator 승격)만 정한다 — 클라이언트 쓰기는 viewer · PENDING 뿐.
--    🔴 DEPOSIT_REGISTER 는 **폰(operator) 전용**이다 — 입금 등록은 계획 스냅샷 바인딩이라 뷰어 경로가 없다.
-- 🔴 신규 X7 7종 + 🆕 v1.10 `LEDGER_EVENT_RECORD`(㉕ 폰 전용) + 🆕 v1.12 `DEFER_ADVICE_CONFIRM`(K14 ⓐ 폰 전용)은
--    **`command_insert_operator` 정책에만** 들어간다.
--    `command_insert_viewer` 의 4종 화이트리스트는 **그대로 둔다**
--    (⚠️ `ALERT_ACK` 의 뷰어 허용만 §8-10 미결이며 m2-8_naming J-3 은 «허용하지 않는다» ⏸ 권고).
-- 🆕 v1.41(01 §50 · K369 · 06 M4-2 v1.3 ② · 13 §8 R272 Y3 ⓐ) 두 INSERT 정책 += `requested_at = now()` — 클라이언트가 접수 시각을 덮지 못한다
--    (기본값 now() 와 같은 트랜잭션 시각 · 다른 값 = 거부) · 집계 월 · 만료 판정의 «서버 시각» 원천.
create policy command_insert_viewer on command_queue for insert to authenticated
  with check (
    expires_at > now()
    and requested_at = now()
    and kind in ('KILL_SWITCH_ACTIVATE','JOURNAL_DRAFT','BLIND_REVIEW_SCORE','DISCLOSURE_VIEW')
    and exists (select 1 from app_device d
                 where d.device_id = command_queue.issued_by_device
                   and d.auth_uid = auth.uid() and d.owner_uid = command_queue.owner_uid
                   and d.role = 'viewer' and d.status = 'ACTIVE')
  );
create policy command_insert_operator on command_queue for insert to authenticated
  with check (
    expires_at > now()
    and requested_at = now()
    and exists (select 1 from app_device d
                 where d.device_id = command_queue.issued_by_device
                   and d.auth_uid = auth.uid() and d.owner_uid = command_queue.owner_uid
                   and d.role = 'operator' and d.status = 'ACTIVE')
  );
-- 🆕 v1.34 — 읽기 = 부른 사용자의 ACTIVE 기기가 그 명령 소유자의 기기일 때(뷰어 = 소유자의 명령 · PENDING 폰 = 0).
create policy command_select_own on command_queue for select to authenticated
  using (exists (select 1 from app_device d
                  where d.auth_uid = auth.uid() and d.owner_uid = command_queue.owner_uid
                    and d.status = 'ACTIVE'));
-- 🔴 UPDATE·DELETE 정책 없음 = append-only 가 DB 로 강제된다
-- 🔴 두 INSERT 정책의 **분리 자체**가 계약이다 — 하나로 합치면 Q-C 범위(뷰어 4종)가 무너진다.
--    ~~⚠️ `role` 클레임을 어디에 싣는가(app_metadata vs 커스텀 클레임 RPC)는 M4-2 에서 확정한다.~~
--    ✅ v1.34 = `app_device` 행(위 · 01 §8 미결 13 닫음).

create table if not exists command_ack (           -- 🆕 v1.40 쓰기 = op_push 만 · append-only(리스 보유 운영 폰 엔진)
  ack_id            uuid primary key,
  command_id        uuid not null references command_queue(command_id),
  state             text not null check (state in ('RECEIVED','EXECUTED','REJECTED','EXPIRED',
                    'STALE_CONTEXT','HELD_FOR_INTEGRITY','PENDING_LEASE_CONFIRM','NO_OPERATOR')),
  state_label       text not null,                -- 엔진 생성 문구
  reject_reason_code text,
  decision_id       text,
  lease_epoch       bigint not null,              -- 🔴 낮은 epoch 의 ack 거부
  acked_at          timestamptz not null default now()
);
-- ✅ **`command_ack.state` = batch_b `command_inbox.state` 와 같은 8값**(`CommandState` − `REQUESTED` ·
--    설계 13 §8 R19 E9-6 · R20 · 인벤토리 §10-2 ① 해소 · G-30). `command_queue` 에는 state 칸이 없다.
-- 🔵 이 배치의 실적용은 **E11**(Supabase 첫 부트스트랩 · 같은 `schema_version` — R19 E9-13).
-- 🆕 G-10 — 🔴 `command_ack` 위조는 「집행됨」을 조작한다. RLS 없이 부트스트랩 SQL 을 붙여넣으면
--    그 구멍이 그대로 운영 DB 가 된다.
alter table command_ack enable row level security;
-- 🆕 v1.34 — 보이는 명령(위 `command_select_own` 이 걸린 `command_queue`)의 ack 만 — 뷰어 = 소유자 명령의 ack.
-- 🆕 v1.40(01 §49 · 미결 229 · 13 R270 W4) — 쓰기 = RPC `op_push`(`OpsPushRpcNames` · security definer · 리스 epoch 검사) 만:
--    같은 `ack_id` = 건너뜀(바꾸지 않음) · `command_id` = 부른 사용자 소유 명령만 · `lease_epoch` = 인자 epoch · `acked_at` = 서버 now().
--    🔴 INSERT · UPDATE · DELETE 정책 0 = 클라이언트 직접 쓰기 0(append-only 가 DB 로 강제된다).
--    🆕 v1.41(01 §50 · 13 §8 R272 Y3 ⓓ · Y4) — op_push 는 `PENDING_LEASE_CONFIRM` · `NO_OPERATOR` ack 를 받지 않는다(OPS_PUSH_ROWS_INVALID) —
--    리스 보유자가 «리스 없음» 상태를 적을 수 없다 · `NO_OPERATOR` = 아래 `command_status` 의 서버 판정(ack 행 0).
create policy command_ack_select on command_ack for select to authenticated
  using (exists (select 1 from command_queue q where q.command_id = command_ack.command_id));
-- 🆕 v1.41(01 §50 · K369 · 13 §8 R272 Y3 ⓒ) — 당김 · 상태 읽기 · `command_ack_select` RLS 가 모두 이 칸으로 찾는다(FK 는 색인을 만들지 않는다).
create index if not exists ix_command_ack_command_id on command_ack(command_id);
-- 🆕 v1.41 — 명령 표 읽는 함수 둘(security invoker · stable · RLS 그대로 · 이름 · 인자 · 반환 칸 = 계약 `CommandReadRpc*` · 본문 = 여섯째 조각):
--    command_open (p_limit int) returns setof command_queue — 종단 ack(EXECUTED · REJECTED · EXPIRED) 없는 명령 · 킬스위치 먼저 → requested_at
--    command_status (p_command_ids uuid[]) returns table (command_id uuid, state text, state_label text, reject_reason_code text,
--      decision_id text, acked_at timestamptz) — 최신 ack 종단 = 그 ack · 아니면 유효 리스(서버 now()) 없음 = NO_OPERATOR ·
--      ack 없음 ∧ 유효 리스 = REQUESTED(보냄 · 수신 대기) · 서버 판정 두 상태의 글자 = 계약 `CommandStatusText`(G-26 ⓑ · SQL 글자 0)

-- ── 작업 원장 미러 (X2) — 🔴 계획 원문 금지. digest + 한 줄 요약만 ────────────────────
create table if not exists planned_work_mirror (
  work_id     text primary key,
  -- 🆕 N-03 모드 축은 Supabase **전 표**에 걸린다 — §9-2 격리표
  mode        text not null check (mode in ('LIVE','SIM_INTERNAL','SIM_BROKER')),
  digest      text not null,
  one_line    text not null,
  due_by      date not null,
  state       text not null,
  row_version bigint not null,
  lease_epoch bigint not null,
  updated_at  timestamptz not null default now()
);
create table if not exists resume_run_mirror (
  resume_run_id text primary key,
  gap_trading_days int not null,
  -- 🆕 N-03 — `mode` 컬럼은 이미 있었으나 **값 도메인을 여기서 못 박는다**(RunMode 3값).
  mode text not null check (mode in ('LIVE','SIM_INTERNAL','SIM_BROKER')),
  -- 🆕 v1.22(01 §31 · K62) — 재개 모드(로컬 `resume_run.mode` = `ResumeMode` 4값 · 위 `mode` = `RunMode` · 이름만 비슷한 두 축).
  --    엔진 미러 칸 = 숙제(ds `resume_status.dart` `mirrorPayload` · E11l2) · Supabase 부트스트랩 = E11k.
  resume_mode text not null check (resume_mode in ('NORMAL','CONSERVATIVE','RECOVERY_DRY','RECOVERY_FULL')),
  phase text not null,
  headline text,
  updated_at timestamptz not null default now()
);
-- 🆕 G-10 — 미러 2표도 RLS 대상이다. ~~단일 소유자 표라 `using (true)` 로 충분~~ 🆕 v1.40(01 §49 · 222 ⓕ · 13 R270 W5) select 본문 =
--    `rm_*` 와 같은 K311(부른 사용자의 ACTIVE 기기 · `ReadModelRls.selectUsing`) — `using (true)` 면 기기 없는 인증 사용자(공개 가입)가
--    미러를 읽는다(PGlite 재현). 읽는 쪽 = 운영 폰 · ACTIVE 뷰어 · 클레임 뒤 새 폰뿐이라 잃는 것 0.
-- 🆕 v1.40 쓰기 = RPC `op_push` 만(`planned_work_mirror` = `row_version` 큰 쪽 · `resume_run_mirror` = 덮음 · epoch · 시각 칸 = 서버) ·
--    클라이언트 쓰기 정책 0.
alter table planned_work_mirror enable row level security;
create policy planned_work_mirror_select on planned_work_mirror for select to authenticated
  using (exists (select 1 from app_device d where d.auth_uid = auth.uid() and d.status = 'ACTIVE'));
alter table resume_run_mirror enable row level security;
create policy resume_run_mirror_select on resume_run_mirror for select to authenticated
  using (exists (select 1 from app_device d where d.auth_uid = auth.uid() and d.status = 'ACTIVE'));

-- ── 정합 스탬프 (X5) · 캘린더 상태 (X4) ──────────────────────────────────────────
create table if not exists ledger_stamp (
  -- ~~authored_date date primary key~~ 🆕 N-03 정정
  mode           text not null check (mode in ('LIVE','SIM_INTERNAL','SIM_BROKER')),
  authored_date  date not null,
  chain_hash     text not null,
  operator_epoch bigint not null,
  stamped_at     timestamptz not null default now(),
  primary key (mode, authored_date)
);
-- 🆕 🔴 `mode` 가 없으면 SIM 스탬프가 **같은 날짜의 LIVE 스탬프를 덮어** `canonSupabase` 가 매일
--    불일치한다. 반대로 SIM 이 스탬프를 아예 쓰지 않으면 모의 기간 X5 대조가 조용히 한 축을 잃는다 —
--    둘 다 결함이므로 축을 나눠 **양쪽 다 쓴다**.
create table if not exists calendar_sync_status (
  -- ~~id int primary key default 1 check (id = 1)~~ 🆕 G-32 — 로컬 `calendar_link.mode` 와 같은 축
  mode text primary key check (mode in ('LIVE','SIM')),
  last_ok_date date,
  status text not null,
  quarantined_count int not null default 0,
  updated_at timestamptz not null default now()
);
-- 🆕 G-10 — 🔴 `ledger_stamp` 위조는 X5 대조를 무력화한다. 두 표 모두 select 전용 정책만 둔다.
-- 🆕 v1.40(01 §49 · 222 ⓕ · 13 R270 W5) select 본문 = K311(`ReadModelRls.selectUsing` · ~~`using (true)`~~) · 쓰기 = RPC `op_push` 만
--    (덮음 · `ledger_stamp` = 같은 날 다시 씀 · `operator_epoch` = 인자 epoch · 시각 칸 = 서버) · 클라이언트 쓰기 정책 0.
alter table ledger_stamp enable row level security;
create policy ledger_stamp_select on ledger_stamp for select to authenticated
  using (exists (select 1 from app_device d where d.auth_uid = auth.uid() and d.status = 'ACTIVE'));
alter table calendar_sync_status enable row level security;
create policy calendar_sync_status_select on calendar_sync_status for select to authenticated
  using (exists (select 1 from app_device d where d.auth_uid = auth.uid() and d.status = 'ACTIVE'));

-- ── 🆕 v1.51(01 §59 · K484 · 01 §8 미결 252) 운영 폰 «지금 실행 모드» — 🔴 단일 행 · 모드 행 밖 ───────────────
--    `rm_config_view.run_mode` = 그 모드 행 자신의 모드(행은 모드마다 따로)라 뷰어는 운영 폰이 지금 어느 모드로 도는지 몰랐다 →
--    뷰어 명령(맥락 실행 모드 = 화면 모드)이 지금 도는 원장에 닿는지 알 길이 없었다(소비 규칙 = 실행 모드 불일치 예외 없이 거부).
--    쓰기 = 리스 보유 운영 폰 엔진이 깨어날 때마다 RPC `op_push` 로 한 행을 덮는다(id = 1 고정 · `lease_epoch` = 인자 epoch ·
--    `updated_at` = 서버 now() — 클라이언트 값 0) · 클라이언트 쓰기 정책 0.
--    🔴 읽는 쪽(뷰어) 판정 = 행 있음 ∧ `lease_epoch` = `operator_lease.epoch` 일 때만 «안다» · 행 없음 · 세대 다름 = «모름»(명령 닫힘) —
--       리스가 옮겨 간 뒤 옛 폰이 쓴 값을 지금 값으로 읽지 않는다(새 보유 폰이 덮을 때까지) · 기각 = 가장 최근 push 된 모드 행.
--    select 본문 = K311(`ReadModelRls.selectUsing`) — 미러 · 스탬프와 같다.
create table if not exists operator_run_mode (
  id          int primary key default 1 check (id = 1),
  run_mode    text not null check (run_mode in ('LIVE','SIM_INTERNAL','SIM_BROKER')),
  lease_epoch bigint not null,
  updated_at  timestamptz not null default now()
);
alter table operator_run_mode enable row level security;
create policy operator_run_mode_select on operator_run_mode for select to authenticated
  using (exists (select 1 from app_device d where d.auth_uid = auth.uid() and d.status = 'ACTIVE'));

-- ════════════════════════════════════════════════════════════════════════════
-- 읽기 모델 `rm_*` 22표 — 🔴 이 파일에 손으로 적지 않는다
-- ════════════════════════════════════════════════════════════════════════════
-- 01 §6-4 는 「개별 DDL 은 아래 **규칙을 따라 로컬 표에서 기계적으로 파생**한다」고 정했다.
-- ✅ v1.36(01 §45 · K303 · 지도 D15 · 13 R230 L2) — 열 표의 정본 = 계약 Dart 상수
--    `lib/src/schema/read_model_tables.dart` `ReadModelTables`(표 · 키 · 열 · 형 · 결속 DTO · 제외 키 · RLS 본문).
--    열 = 결속 DTO `toJson()` 최상위 키(접두 · 제외 · 펼침 한 겹) + DTO 밖 열 + 아래 규칙 5조 4칸 — C-69 가 표본으로 대조한다.
-- 🔴 DDL 문장은 생성기(data_sync E11l1 · Dart 순수 함수 · 골든 `packages/data_sync/sql/supabase_read_models.sql`)가
--    그 상수에서 낸다 — 여기에 손으로 적으면 **두 번째 정본**이 된다.
--
-- 표 22: rm_journal · rm_holding · rm_performance_point · rm_performance_series · rm_rebalance_event ·
--        rm_alert · rm_safety_state · rm_config_view · rm_advice · rm_advice_summary · rm_monthly_report ·
--        rm_report_archive · rm_ledger_diff · rm_sleeve_allocation · rm_perf_context · rm_disclosure_view ·
--        rm_ops_summary · rm_ledger_trust · rm_execution_gap · rm_blind_review · rm_watchdog · rm_list_envelope
--   (~~18~~ · 06 M4-1 «19» · 01 §6-4 20 + `rm_watchdog`(미결 142) + 🆕 `rm_list_envelope`(ListResult 봉투 — K310))
-- 🔵 v1 필수(push 우선) = rm_monthly_report · rm_report_archive · rm_ledger_diff · rm_advice_summary ·
--    rm_sleeve_allocation(v1.8) · rm_ops_summary(N-07) · rm_list_envelope(목록 봉투) — 🔴 부트스트랩은 22표 **전부**(K314).
--    ✅ rm_ops_summary = 홈 블록 5·7 과 계약 v1.12 `H-02` 전체 리듬 목록(`OpsSummaryRepository.watchRhythm` · K29 → 열 `rhythm`)·
--       `resume_line`(K44)의 뷰어 원천.
--
-- **규칙 5조(+⑥)** — 파생 생성기가 표마다 반드시 지키는 것:
--   ① 전 `rm_*` 에 `row_version bigint` · `lease_epoch bigint` · `pushed_at timestamptz`
--      **+ `mode text not null check (mode in ('LIVE','SIM_INTERNAL','SIM_BROKER'))`**(G-31).
--      🔴 **증분 키에도 `mode` 가 들어간다**(예 rm_journal = (mode, trade_date, entry_id)).
--      🔴 viewer 쿼리는 `FeatureFlags.runMode` 가 아니라 **행의 `mode`** 로 거른다.
--      🔴 `rm_config_view` 는 **모드별 1행**이다.
--   ② upsert 는 (pk) 충돌 시 `row_version` 큰 쪽만 반영 — **정정은 새 행**(원본 수정 금지).
--      🔴 G-37 — `REVERSAL`·`RESTATEMENT` 는 **각자 고유한 `entry_id`** 를 가지므로 정정은
--      언제나 «새 행 추가»로 나타나고, 원본 행은 `superseded_by` 갱신 때만 row_version 이 오른다.
--   ③ 오프라인 후 백필은 증분 키 오름차순 재전송, 부분 동기는 `read_model_push.status` 로 표시.
--   ④ 🔴 RLS: 인증 사용자 `select` 전용, insert/update 는 operator 리스 epoch 보유자만(RPC).
--      🆕 **`rm_*` 도 예외가 아니다**(G-10) — 생성기는 표마다 `enable row level security` +
--      select 전용 정책을 **함께** 낸다. **RLS 미적용 표가 하나라도 있으면 부트스트랩 검수는 실패**다.
--      ✅ v1.36(K311) select 본문 = 부른 사용자의 ACTIVE 기기 행(`app_device` 조인 · JWT 클레임 0 — `ReadModelRls`).
--   ⑤ 🔴 **시크릿·계좌 전체번호·손익 원장 금지** — push 전 시크릿 스캔 게이트 통과.
--      🔵 예외(rm_monthly_report·rm_perf_context)의 성립 조건 4가지: 월 마감 스냅샷만 ·
--      종목 단위 행 0건 · 뷰어도 `S7-2G` 게이트를 그대로 통과 · 시크릿 스캔 통과.
--      🔴 넷 중 하나라도 깨지면 push 하지 않는다.
--   ⑥ 🔴 **버전 스탬프 동시 갱신**(G-36) — push 시 `rm_config_view` 의 세 값
--      (`schema_version`·`hash_format_version`·`contract_version`)을 **매번 함께** 갱신한다.
--      읽기 모델만 새 스키마로 가고 버전이 옛 값이면 뷰어가 **구 렌더러로 새 데이터를 그린다**.
--
-- 🔴 **읽기 모델 컬럼 목록은 DTO 필수 필드의 상위집합이어야 한다**(G-22). 필수 필드에 대응 컬럼이
--    없으면 viewer 구현체가 컴파일되지 않고, 그때 구현자는 축약 타입을 만들어 계약 3조 ①을 우회한다.
-- 🔴 `rm_advice` 는 **A6 마스킹** — `symbol`·`quantity`·`price_low/high/ref`·`recorded_quantity`·
--    `actions` 를 **싣지 않는다**(C-27). ✅ v1.36(K307) — 종목 · 방향 · 수량 · 가격 칸 10 = 열 0(뷰어 판 null · `actions` = []).
-- 🔴 **이 정책은 push 경로 변경을 동반한다**(§6-4 말미) — `rm_*`·명령 표 쓰기는 전량
--    security definer RPC(operator lease epoch 검사) **1개 창구**이고 클라이언트 upsert 0건이다.
--    정책만 넣고 push 를 RPC 로 바꾸지 않으면 부트스트랩 직후 동기화가 **전면 실패**한다.

-- ════════════════════════════════════════════════════════════════════════════
-- §D-add — «배치 D 추가분» (01 §6-6 말미) · **기존 표가 이미 있는 설치용**
-- ════════════════════════════════════════════════════════════════════════════
-- 위 `create table` 은 X7 7종·컬럼 3개를 이미 포함한다. 아래는 **구 스키마를 넓히는** 경로다.
-- 🔴 Postgres 는 CHECK 를 DROP/ADD 로 바꿀 수 있다(SQLite 와 다르다 — 테이블 재생성 불요).
--
-- alter table command_queue drop constraint command_queue_kind_check;
-- alter table command_queue add  constraint command_queue_kind_check check (kind in
--   ('KILL_SWITCH_ACTIVATE','JOURNAL_DRAFT','BLIND_REVIEW_SCORE','DISCLOSURE_VIEW',
--    'DEPOSIT_REGISTER','RECORD_MANUAL_FILL','AMEND_MANUAL_FILL','VOID_MANUAL_FILL',
--    'SKIP_ADVICE','SELF_REPORT_BALANCE','ALERT_ACK','KILL_CHECKLIST_CONFIRM',
--    'LEDGER_EVENT_RECORD','DEFER_ADVICE_CONFIRM'));
-- alter table command_queue add column if not exists run_mode       text;
-- alter table command_queue add column if not exists operating_mode text;
-- alter table command_queue add column if not exists lease_epoch    bigint;
--   (🆕 v1.41 — 새 설치 = 위 create table 의 not null + check · 옛 설치 = 빈 칸을 채운 뒤 `alter column … set not null` + check 추가)
--
-- alter table command_ack drop constraint command_ack_state_check;
-- alter table command_ack add  constraint command_ack_state_check check (state in
--   ('RECEIVED','EXECUTED','REJECTED','EXPIRED',
--    'STALE_CONTEXT','HELD_FOR_INTEGRITY','PENDING_LEASE_CONFIRM','NO_OPERATOR'));
-- 🔵 기존 설치가 없으므로(설계 13 §8 R19 E9-10 전제) 이 절은 **기록용**이다.
