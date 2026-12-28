// 알림 코드 49종(🆕 v1.39 킬스위치 확인 1 · 읽기 모델 push 2 — 01 §48 K344 · K348 · 🆕 v1.49 킬스위치 취소 1 — 01 §57 · 🆕 v1.51 월간 리포트 발행 2 — 01 §59 · 🆕 v1.52 바깥 백업 올리기 거부 3 — 01 §60 · 🆕 v1.53 뷰어 명령 소비 2 — 01 §61 · 🆕 v1.62 빠진 주문 1 — 01 §70 · 🆕 v1.66 운영 권한 없음 1 — 01 §74) — 04 §5-1b(X7 9 + 전환 2) · §5-1c(자동 매매 11 + 유지보수 2) · §5-1d(운영 1)(🆕 v1.17 `STALE_ORDERS_HELD` · 엔진 D11) ·
// 🆕 v1.18 안전 3(E13 · 04 §5-3 v2.40·v2.41 제안) · 재개 3(E14 · 04 §5-3 v2.42 제안) ·
// 🆕 v1.27 SAF 경고 4(E3d · 04 §1 Level 3 · §5-3 v2.46 제안) · 파생 동기 1(E16 · 04 §5-3 v2.45 제안 · 01 §36).
// 인벤토리 §6-9 의 분류를 그대로 쓴다.
//
// 🔴 **등급(P0/P1/P2)을 이 파일에 사전으로 만들지 않는다.** 등급의 런타임 정본은
//    `AlertItem.level` 하나이고(01 §2-10 · 결정 7c 표시 계층의 사적 재분류 금지),
//    최종 정본은 엔진 `06_시스템설계/04_안전장치.md` 의 notify 등급이다.
//    아래 각 코드의 주석에 적은 등급은 04 의 **잠정 카탈로그 기록**이며,
//    «앱 알림 코드 ↔ 엔진 등급 대조 1회»(06 §4 ③)를 통과하기 전에는 유효하지 않다.
// 🔴 **등재 전에는 화면이 `code` 로 아이콘·색도 고르지 않는다**(픽스처 고정) — 04 §5-1b·§5-1c 말미.
// 🔴 **알림을 만들지 않는 것** — 키 미등록 · `ADVICE_SELECTIVE_EXECUTION` ·
//    `SELF_AUDIT_PATTERN_UNVERIFIED`(전부 상태 표식·월간 리포트로만).

/// 알림 코드(04 §5-1b·§5-1c·§5-1d).
abstract final class AlertCodes {
  // ── X7 안내 9 (04 §5-1b) ──────────────────────────────────────────────────
  /// 잠정 P1 · 🔴 **배치당 1건**(항목별 발송 금지).
  static const String adviceIssued = 'ADVICE_ISSUED';

  /// 잠정 P0 · 🔴 **ack 승급 사다리 미적용** — 대신 T-90분 [adviceDueSoon] 이 한 번 더 온다.
  /// 🆕 v1.15 — 이 코드의 `AlertItem.ack` = 늘 null(C-49 ⑥).
  static const String adviceExitUrgent = 'ADVICE_EXIT_URGENT';

  /// 잠정 P1 · 유효기한 당일 장 마감 T-90분, 미기록 잔존. 1건으로 묶음.
  static const String adviceDueSoon = 'ADVICE_DUE_SOON';

  /// 잠정 P2 · 만료 스윕 직후. 일 1건 묶음.
  static const String adviceExpired = 'ADVICE_EXPIRED';

  /// 잠정 P0 · 🔴 **독립 `AlertItem`** 이며 킬스위치 알림과 **엔진 순서로 인접**해 온다
  /// (`groupKey` 필드 없음 · 🆕 v1.15 · 화면은 받은 차례 그대로)
  /// («동봉»은 세 번째 발송 형태라 만들지 않는다 · C13).
  static const String adviceRevoked = 'ADVICE_REVOKED';

  /// 잠정 P0 · 골든벡터 재검증 실패 등으로 안내가 눌렸을 때.
  static const String adviceSuppressed = 'ADVICE_SUPPRESSED';

  /// 잠정 P1 · 신뢰 등급 하향 시 **1회**.
  static const String ledgerTrustDowngrade = 'LEDGER_TRUST_DOWNGRADE';

  /// 잠정 P2 · 월 1회 원장 실사 요구. 🔴 같은 이름의 `flag_id` 와 **다른 축**이다.
  static const String selfAuditDue = 'SELF_AUDIT_DUE';

  /// 잠정 P1 · 가격 범위·거래일 검증 거부. 즉시.
  static const String manualFillRejected = 'MANUAL_FILL_REJECTED';

  // ── 전환 2 (04 §5-1b) ─────────────────────────────────────────────────────
  /// 잠정 P1 · 전환 냉각 24h 동안 **1일 1건**. 🔴 조르지 않는다(경보 피로 규칙).
  static const String handoverCoolingActive = 'HANDOVER_COOLING_ACTIVE';

  /// 잠정 P1 · 전환 커밋 성공 직후 **1회** — 띠·탭이 바뀐 이유를 말하는 유일한 자리.
  static const String handoverCommitted = 'HANDOVER_COMMITTED';

  // ── 자동 매매 11 (04 §5-1c) ───────────────────────────────────────────────
  /// 잠정 P1 · 주문 거부. 배치당 묶음.
  static const String orderRejected = 'ORDER_REJECTED';

  /// 잠정 P0 · 결과 불명(UNKNOWN) 잔존. 🔴 배치당 1건으로 묶음.
  static const String orderOutcomeUnknown = 'ORDER_OUTCOME_UNKNOWN';

  /// 잠정 P0 · 재대사 후에도 잔존하는 불일치. 🔴 재대사 전에는 발행하지 않는다.
  /// 🔴 같은 이름의 `flag_id` 와 **다른 축**이다.
  static const String reconMismatch = 'RECON_MISMATCH';

  /// 잠정 P2 · 월말 리밸런싱 D-7 예고. 🔴 회차당 1건.
  static const String rebalanceD7 = 'REBALANCE_D7';

  /// 잠정 P1 · 월말 리밸런싱 D-1 통보. advisory 에서는 [adviceIssued] 에 **묶여** 온다.
  /// 🔴 묶는 주체는 엔진이며 화면이 두 알림을 발견해 합치지 않는다.
  static const String rebalanceD1 = 'REBALANCE_D1';

  /// 잠정 P1 · 워치독 유예 초과. 체크당 1건.
  static const String watchdogLate = 'WATCHDOG_LATE';

  /// 잠정 P0 · 브로커 인증 실패(토큰·앱키).
  static const String brokerAuthFailed = 'BROKER_AUTH_FAILED';

  /// 잠정 P1 · 시세·데이터 소스 장애. 소스당 1건.
  static const String dataSourceDown = 'DATA_SOURCE_DOWN';

  /// 잠정 P1 · 백업 나이 26h 초과. 일 1건.
  static const String backupStale = 'BACKUP_STALE';

  /// 잠정 P2 · 월 납입 리마인더(`H-02` 행과 같은 트리거). 일일 다이제스트.
  static const String depositReminder = 'DEPOSIT_REMINDER';

  /// 🆕 v1.17(01 §26 · 엔진 D11 · 13 §8 R33 D11 · R38 Z8) — 잠정 P1 · **다음 날 가드 보류**: 그날 계좌 첫 주문 앞 체결조회에
  /// 지난 거래일 원주문 행이 보이거나(`STALE_ORDERS`) 그 조회가 실패해(`STALE_GUARD_UNAVAILABLE` · fail-closed) **그 계좌의
  /// 그날 배치를 보류**했다(이중 매수 방지 · 04_안전장치 §3-1 ③ 5). 🔴 계좌·날 1건 · 등급 정본 등재(§5-3 표) = 엔진 다음 SPEC 판.
  static const String staleOrdersHeld = 'STALE_ORDERS_HELD';

  // ── 유지보수 창 2 (04 §5-1c · S7 재추적 N-2) ────────────────────────────────
  /// 잠정 P1 · X1 유지보수 창이 T시간을 넘겨 열려 있음. 🔴 창 1개당 1건.
  /// ⚠️ 코드명 M2-3 확정 대기.
  static const String maintenanceWindowOverdue = 'MAINTENANCE_WINDOW_OVERDUE';

  /// 잠정 P0 · 부팅 시 미종료 창을 감지해 `/resume` 을 시도했으나 실패. 부팅 1회당 1건.
  /// ⚠️ 코드명 M2-3 확정 대기.
  static const String maintenanceResumeFailed = 'MAINTENANCE_RESUME_FAILED';

  // ── 운영 파라미터 1 (04 §5-1d) ─────────────────────────────────────────────
  /// 잠정 P2 · 월 납입 운영값 변경 명령이 집행된 직후.
  /// 🔴 변경 1건당 1건(멱등 키 = `operating_param_log.row_id`) · **일일 다이제스트에만** 실린다.
  /// 🔴 앱이 은행을 대신 바꾸지 않으므로 «지금 변경» 버튼·딥링크를 만들지 않는다.
  /// ⚠️ 코드명 M2-3 확정 대기.
  static const String contributionChanged = 'CONTRIBUTION_CHANGED';

  // ── 🆕 v1.18 안전 3 (01 §27 · K-z · 엔진 E13d1·E13c1 상수 = 등재 · 등급 = 엔진 `kAlertLevels`) ──────────
  /// 잠정 P0 · 서킷브레이커 STOPPED 진입(신규 주문 전면 중단 · 보유 그대로 · postmortem 3일 · 엔진 `kBreakerStoppedAlertCode`).
  static const String breakerStopped = 'BREAKER_STOPPED';

  /// 잠정 P0 · 원장 자가 무결성 실패(지난 날 해시 불일치 → 전 신규 주문 차단 · 엔진 `kLedgerIntegrityAlertCode` · E13c1).
  static const String ledgerIntegrityBroken = 'LEDGER_INTEGRITY_BROKEN';

  /// 잠정 P1 · STOPPED 재개 자격 충족(v2.29 · 자동으로 풀리지 않는다 · 에피소드당 1회 · 엔진 `kStoppedReleaseEligibleAlertCode` ·
  /// 🔵 E11f1 `equity_snapshot` 보고 «재개 자격» 과 **같은 사건** — 한 코드).
  static const String stoppedReleaseEligible = 'STOPPED_RELEASE_ELIGIBLE';

  // ── 🆕 v1.18 재개 3 (01 §27 · K-z · 엔진 E14b `resume_alerts.dart` · 회차 끝 묶음 · 한국 날 ≤ 1) ──────────
  /// 잠정 P0 · 재개 뒤 매매 정지 유지(`RESUME_INCOMPLETE` 유지 · [resumeCompleted] 와 배타).
  static const String resumeTradingHalted = 'RESUME_TRADING_HALTED';

  /// 잠정 P1 · 재개 완료(해제 · 주문은 다음 `kr_order` 회차가 낸다).
  static const String resumeCompleted = 'RESUME_COMPLETED';

  /// 잠정 P2 · 되살릴 수 없는 기록 공백(복구 불가 갭이 있을 때 더한다).
  static const String resumeDataGap = 'RESUME_DATA_GAP';

  // ── 🆕 v1.27 SAF 경고 4 (01 §36 K189 · 04 §1 Level 3 · §5-3 v2.46 · 엔진 E3d `p0s_warn.dart` · 주문을 막지 않는다) ──────────
  /// 잠정 P1 · SAF-302 방어 자산(슬리브 C) 비중이 하한 밑 — 넘은 첫날 1건(엣지 · 머무는 동안 다시 내지 않는다 ·
  /// 엔진 `kDefensiveFloorAlertCode`).
  static const String defensiveFloorBreached = 'DEFENSIVE_FLOOR_BREACHED';

  /// 잠정 P1 · SAF-308 금 총비중이 감시선을 넘음 — 넘은 첫날 1건 · 강제 매도 0(엔진 `kGoldShareAlertCode`).
  static const String goldShareHigh = 'GOLD_SHARE_HIGH';

  /// 잠정 P1 · SAF-306 일반계좌 과세연도 금융소득 누계가 기준을 넘음 — 첫 초과 월 1건(월간 잡 · 엔진 `kFinancialIncomeAlertCode`).
  static const String financialIncomeCapExceeded =
      'FINANCIAL_INCOME_CAP_EXCEEDED';

  /// 잠정 P2 · SAF-307 부속 원화 유동성(원화 현금 + 파킹)이 하한 밑 — 넘은 첫날 1건(엔진 `kKrwLiquidityAlertCode`).
  /// 🔴 SAF-307 의 달러 노출 기준선 초과는 알림 코드가 없다 — 월간 리포트 `D2_ALLOCATION` 메모(01 §36 K192).
  static const String krwLiquidityLow = 'KRW_LIQUIDITY_LOW';

  // ── 🆕 v1.27 파생 동기 1 (01 §36 K188 · 04 §5-3 v2.45 · 엔진 E16 `derived_sync.dart` · E16i 의 알림 몫) ──────────
  /// 잠정 P0 · 사본(아카이브 등)이 원장과 갈라져 그 사본 쓰기를 멈춤 — 대상마다 1건(끈적) · 주문은 막지 않는다 ·
  /// 할 일 = X1 복원 또는 새 기준점(사람만 · 엔진 `kDerivedForkAlertCode`).
  static const String derivedFork = 'DERIVED_FORK';

  // ── 🆕 v1.39 킬스위치 확인 1 (01 §48 K348 · 13 §8 R261 H7 · 리뷰 3차 B-03 · 04 §5-3 등급 행 = 이 판 제안) ──────────
  /// 🔴 계약 먼저 등재 — 엔진 등급(`kAlertLevels`) · 글자(`kAlertTexts`) · 내는 자리 = 미결 243(그 전 = 알림 0).
  /// 잠정 P0 · 킬스위치 발동 뒤 기록 확인이 엔진이 본 미체결 수와 어긋남(core `KillChecklistVerdict` `KILL_ACK_MISMATCH` · `p0: true` —
  /// 조립이 이 코드로 P0 경보 1건 · 🔴 알림 코드 ≠ 확인 결과 코드(`KillSwitchResultCodes.ackMismatch` = 화면 결과 축) — 같은 사건 두 축).
  static const String killSwitchAckMismatch = 'KILL_SWITCH_ACK_MISMATCH';

  // ── 🆕 v1.49 킬스위치 취소 1 (01 §57 · 13 §8 R325 · 미결 310 · SPEC 04 §3-6 ⑤ · 04 §5-3 등급 행 = 이 판 제안) ──────────
  /// 잠정 P0 · 실계좌(live) 킬스위치가 미체결 주문을 다 취소하지 못했다 — 취소 보고(발동 · 다시 누름 · 깨어남 이어서)에 실패 · 결과 불명 ·
  /// 의도 불명(취소하지 않음) · 후보를 못 읽음이 하나라도 있으면 그 보고에 1건(core `killCancelAlertCodes` · 같은 한국 날 다시 = 새 행 0).
  /// 🔴 다 접수 · 제출 중뿐(이어서가 처음 부른다) · 모의(가상 취소는 원장에 남지 않는다 — R178 Y3) = 0 · 접수 성공은 알리지 않는다
  /// (건별 결과 = `M5-1` · `kill_switch_event` — 경보 피로) · 🔴 본문에 건수 · 종목 · 계좌 0.
  static const String killSwitchCancelIncomplete =
      'KILL_SWITCH_CANCEL_INCOMPLETE';

  // ── 🆕 v1.39 읽기 모델 push 2 (01 §48 K344 · 13 §8 R263 C3 · C7 · 미결 230 ⓓ · 04 §5-3 등급 행 = 이 판 제안) ──────────
  // 🆕 v1.41(01 §50 K372 · 미결 245 · 13 §8 R271 O9) — 두 코드 = **공유 계층 push**(`rm_push` · `op_push`) 실패 — 조치가 같아 한 원인이
  //    두 RPC 에서 따로 울리지 않게 묶는다 · 어느 RPC 인지 = 본문 표 이름(`rm_*` ↔ `OpsPushTables` 서로소) · 와이어 · 등급 · 표본 0.
  /// 🔴 계약 먼저 등재 — 엔진 등급 · 글자 · 내는 자리(push 보고서 실패 목록 → 알림) = 미결 243(그 전 = 알림 0).
  /// 잠정 P1 · 공유 계층 push(`rm_push` · `op_push`)가 시크릿 꼴 글자를 찾아 그 표를 보내지 않았다(PUSH_FAILED · 시크릿 차단 — 뷰어 사본이
  /// 멈춘다 · 조치 = 원인 확인).
  /// 🔴 본문에 찾은 글자 · 값 0(표 이름 · 종류만).
  static const String readModelPushSecretBlocked =
      'READ_MODEL_PUSH_SECRET_BLOCKED';

  /// 잠정 P1 · 서버 표와 앱이 어긋나 공유 계층 push 가 거부됐다(PUSH_FAILED · `READ_MODEL_ROWS_INVALID` · `READ_MODEL_TABLE_UNKNOWN` ·
  /// 🆕 v1.41 `OPS_PUSH_ROWS_INVALID` · `OPS_PUSH_TABLE_UNKNOWN`(미결 245) · 응답 꼴 ·
  /// 행을 못 만듦 — 조치 = 앱 업데이트 · 부트스트랩 다시). 🔴 망 · 서버 · 로그인 · 리스(PUSH_LAG)는 알림 0(다음 깨우기에 다시 — 경보 피로).
  static const String readModelPushRejected = 'READ_MODEL_PUSH_REJECTED';

  // ── 🆕 v1.51 월간 리포트 발행 2 (01 §59 · 01 §8 미결 321 · v1.7 K23 · 04 §1-2 · 04 §5-1c 등재 = 이 판) ──────────
  // 🔵 K23 = 닫힌 달마다 알림 **1건** · 목적지 = 그 순간 blind 리뷰 대기 ≥ 1 이면 `J-4` · 0 이면 그 달 `S7-1` — 갈래는 엔진이 고른다
  //    (셸 · 알림 렌더는 받은 링크를 열 뿐 · 대기 건수를 세지 않는다). 🔵 두 코드 = 할 일이 달라 글이 다르다(리뷰 먼저 / 리포트 열기) —
  //    한 달에 둘 중 **하나만**(낸 곳 = 그 달 · 이미 낸 달 = 새 행 0). 🔴 금액 · 수익률 · 건수 0(본문 = 고정 글자).
  /// 잠정 P2 · 닫힌 달(한국 오늘 > 그 달 마지막 KR 세션 · 개시 달부터)의 월간 리포트를 이제 볼 수 있고 blind 리뷰 대기가 없다 —
  /// 목적지 = 그 달 `S7-1`(`reportMonthly` 를 그 달로 채운 링크 · 알림 행에 붙는다 · 못 붙이면 문구 사전의 `reportArchive`).
  static const String monthlyReportPublished = 'MONTHLY_REPORT_PUBLISHED';

  /// 잠정 P2 · 같은 사건인데 그 순간 blind 리뷰 대기(`J-4` 큐 — K24 실전 원장만)가 1건 이상 — 목적지 = `journalBlindReview`
  /// (손익을 가린 리뷰가 리포트 열람보다 먼저 · 03 월간 절차).
  static const String monthlyReportReviewPending =
      'MONTHLY_REPORT_REVIEW_PENDING';

  // ── 🆕 v1.52 바깥 백업 올리기 거부 3 (01 §60 · 01 §8 미결 409 · 13 §8 R353 Z9 · 04 §5-1c 등재 = 이 판) ──────────────
  // 🔵 낸 곳 = 매일 아카이브 돌기(data_sync `DailyArchiveRun` · 원천 `derived_github`)의 스냅숏 거부 그 순간 · «지금 백업» · X1 4단계 =
  //    화면 결과 줄(알림 0). 🔵 세 코드 = 할 일이 달라 글이 다르다(크기 = 혼자 못 고침 · 시크릿 = 붙여 넣은 키 확인 · 충돌 = 다른 쓰는 곳 확인).
  // 🔴 경보 피로 — 같은 코드는 **바깥 지점이 새로 생길 때까지 한 번**(날이 바뀌어도 다시 0 · 26h 뒤 `BACKUP_STALE` 이 따로 닫는다).
  //    목적지 = `S09` `settingsBackup`(R356 `BACKUP_STALE` 과 같은 곳). 🔴 [BackupUploadResultCodes] 와 다른 축(글자 겹침 0 · C-82 ②).
  /// 잠정 P1 · 원장 백업 스냅숏이 아카이브 저장소의 한 파일 상한(플랫폼 사실)을 넘어 올리지 못했다(`BACKUP_TOO_LARGE`).
  static const String backupUploadTooLarge = 'BACKUP_UPLOAD_TOO_LARGE';

  /// 잠정 P1 · 시크릿 스캔이 바깥 올리기를 막았다(스냅숏 `BACKUP_SECRET_BLOCKED` · 아카이브 기록 줄 막음 — 할 일이 같다).
  /// 🔴 찾은 글자 · 건수 0(본문 = 고정 글자).
  static const String backupUploadSecretBlocked =
      'BACKUP_UPLOAD_SECRET_BLOCKED';

  /// 잠정 P1 · 원격에 같은 이름 · 다른 매니페스트가 있어 덮지 않았다(`BACKUP_REMOTE_CONFLICT` · force 0).
  static const String backupUploadConflict = 'BACKUP_UPLOAD_CONFLICT';

  // ── 🆕 v1.53 뷰어 명령 소비 2 (01 §61 · 01 §8 미결 433 · 13 §8 R362 CP9 · CP10 · R366 · 04 §5-1c 등재 = 이 판) ──────────
  // 🔵 낸 곳 = 운영 앱 명령 소비(엔진 깨어남 · 명령만 당기는 주기 R362)의 보고 그 순간(낸 곳 `command_consume`). 🔵 두 코드 = 할 일이
  //    달라 글이 다르다(받지 못함 = 연결 · 로그인 확인 / 처리 못 함 = 폰에서 직접) — K344 `READ_MODEL_PUSH_REJECTED`(«주문은 막지 않습니다»)와
  //    조치가 달라 묶지 않는다. 🔴 경보 피로 — 낸 곳 · 코드 · 한국 날 하나(같은 날 다시 0) · 망 · 서버 오류(일시) = 알림 0(주문 잡 실패가 따로).
  /// 잠정 P1 · 리스를 쥐었는데 뷰어 명령 표를 구조적으로 읽지 못했다(연결 칸 · 로그인 · 401/403 · 함수 없음 · 응답 꼴 — 사람이 손봐야
  /// 풀린다). 이 깨어남의 주문 잡은 돌지 않는다(R274 A5) — 주문 시각까지 이어지면 그 회차 주문이 0. 목적지 = `settingsConnections`.
  static const String viewerCommandPullBlocked = 'VIEWER_COMMAND_PULL_BLOCKED';

  /// 잠정 P2 · 받은 뷰어 명령을 이 폰의 처리기가 처리하지 못했다(던짐 · 수신함 0 · ack 0 · 다음 당김에 다시). v1 = 일지 메모 ·
  /// blind 채점(뷰어 킬스위치 발동 = v1 없음 · 01 §8 412) — 목적지 = `journalTimeline`(폰에서 직접 적기). 🔴 명령 내용 · id 0.
  static const String viewerCommandHandlerFailed =
      'VIEWER_COMMAND_HANDLER_FAILED';

  // ── 🆕 v1.62 빠진 주문 1 (01 §70 · 01 §8 미결 515 ⓐ · 535 · 536 · 13 §8 R417 · 04 §5-1c 등재 = 이 판) ──────────
  // 🔵 낸 곳 = 잡 앞 가드(`ResumeJob` · 출처 재개 묶음 이름) 하나. 뜻 하나 = «계획한 주문 일부가 끝내 나가지 못했고 앱이 다시 내지 않는다»:
  //    ⓐ 이월 상한(첫 세션 포함 3세션) 동안 다 못 산 · 못 판 몫을 버림 ⓑ 증권사에 닿지 않은 주문을 닫음(부르기 전에 끊김 · «접수 안 됨»으로 확인)
  //    ⓒ 오래 쉰 뒤 재개가 그달 월말 계획을 다음 정기 회차로 넘김. 셋 다 할 일이 같다(없음 — 다음 월말 계획이 차이를 맞춘다) → 코드 하나.
  // 🔴 경보 피로 — 낸 곳 · 코드 · 한국 날 하나 · ⓐ 는 버림이 정해진 뒤 한 번(날마다 다시 0). 🔴 종목 · 수량 · 금액 0(본문 = 고정 글자).
  /// 잠정 P1 · 계획한 주문 일부가 나가지 못해 이번 계획에서 빠졌다(위 셋) — 목적지 = `journalTimeline`(어느 주문인지 보기).
  static const String plannedOrdersMissed = 'PLANNED_ORDERS_MISSED';

  // ── 🆕 v1.66 운영 권한 없음 1 (01 §74 · 01 §8 미결 644 ⓐ · 13 §8 R458 · 04 §5-1c 등재 = 이 판) ──────────
  // 🔵 낸 곳 = 운영 앱 명령 소비(`command_consume` — 엔진 깨어남 · 명령만 당기는 주기)의 보고 그 순간. 뜻 하나 = «서버가 이 폰의 리스를
  //    거부했다»: 다른 기기가 쥠 · 이 기기 자격 없음 · 세대가 다름(이 원장 봉인). 셋 다 할 일이 같다(기기 화면에서 확인) → 코드 하나.
  //    로그인 · 연결이 풀려 «모르는» 것은 이 코드가 아니다 — 할 일이 [viewerCommandPullBlocked] 와 같아 그 코드를 쓴다.
  // 🔴 경보 피로 — 낸 곳 · 코드 · 한국 날 하나 · 망 · 서버 오류 · 과속(일시) = 알림 0 · 첫 클레임 전(세대 0) · 모의 내부 = 0.
  // 🔴 기기 id · 이름 · 세대 숫자 0(본문 = 고정 글자).
  /// 잠정 P1 · 이 폰에 운영 권한(리스)이 없다 — 주문을 내지 않고 뷰어 명령도 받지 않는다. 목적지 = `settingsDevices`.
  static const String operatorLeaseRefused = 'OPERATOR_LEASE_REFUSED';

  /// X7 안내 9종.
  static const Set<String> x7Advice = <String>{
    adviceIssued,
    adviceExitUrgent,
    adviceDueSoon,
    adviceExpired,
    adviceRevoked,
    adviceSuppressed,
    ledgerTrustDowngrade,
    selfAuditDue,
    manualFillRejected,
  };

  /// 집행 주체 전환 2종.
  static const Set<String> handover = <String>{
    handoverCoolingActive,
    handoverCommitted,
  };

  /// 자동 매매 11종.
  static const Set<String> autoTrade = <String>{
    orderRejected,
    orderOutcomeUnknown,
    reconMismatch,
    rebalanceD7,
    rebalanceD1,
    watchdogLate,
    brokerAuthFailed,
    dataSourceDown,
    backupStale,
    depositReminder,
    staleOrdersHeld,
  };

  /// 유지보수 창 2종.
  static const Set<String> maintenance = <String>{
    maintenanceWindowOverdue,
    maintenanceResumeFailed,
  };

  /// 운영 파라미터 1종.
  static const Set<String> operatingParam = <String>{contributionChanged};

  /// 🆕 v1.18 안전 3종.
  static const Set<String> safety = <String>{
    breakerStopped,
    ledgerIntegrityBroken,
    stoppedReleaseEligible,
  };

  /// 🆕 v1.18 재개 3종.
  static const Set<String> resume = <String>{
    resumeTradingHalted,
    resumeCompleted,
    resumeDataGap,
  };

  /// 🆕 v1.27 SAF 경고 4종.
  static const Set<String> safetyWarn = <String>{
    defensiveFloorBreached,
    goldShareHigh,
    financialIncomeCapExceeded,
    krwLiquidityLow,
  };

  /// 🆕 v1.27 파생 동기 1종.
  static const Set<String> derivedSync = <String>{derivedFork};

  /// 🆕 v1.39 킬스위치 확인 1종 · 🆕 v1.49 취소 1종(01 §57) = 2종.
  static const Set<String> killSwitch = <String>{
    killSwitchAckMismatch,
    killSwitchCancelIncomplete,
  };

  /// 🆕 v1.39 읽기 모델 push 2종.
  static const Set<String> readModelPush = <String>{
    readModelPushSecretBlocked,
    readModelPushRejected,
  };

  /// 🆕 v1.51 월간 리포트 발행 2종(01 §59 · K23 — 한 달에 하나만).
  static const Set<String> monthlyReport = <String>{
    monthlyReportPublished,
    monthlyReportReviewPending,
  };

  /// 🆕 v1.52 바깥 백업 올리기 거부 3종(01 §60 · 미결 409 — 바깥 지점마다 코드당 한 번).
  static const Set<String> backupUpload = <String>{
    backupUploadTooLarge,
    backupUploadSecretBlocked,
    backupUploadConflict,
  };

  /// 🆕 v1.53 뷰어 명령 소비 2종(01 §61 · 미결 433 — 낸 곳 · 코드 · 한국 날 하나).
  static const Set<String> viewerCommand = <String>{
    viewerCommandPullBlocked,
    viewerCommandHandlerFailed,
  };

  /// 🆕 v1.62 빠진 주문 1종(01 §70 · 미결 515 ⓐ · 535 · 536 — 낸 곳 · 코드 · 한국 날 하나).
  static const Set<String> missedOrders = <String>{plannedOrdersMissed};

  /// 🆕 v1.66 운영 권한 없음 1종(01 §74 · 미결 644 ⓐ — 낸 곳 · 코드 · 한국 날 하나).
  static const Set<String> operatorLease = <String>{operatorLeaseRefused};

  /// 전량 49종(🆕 v1.39 +3 · 🆕 v1.49 +1 · 🆕 v1.51 +2 · 🆕 v1.52 +3 · 🆕 v1.53 +2 · 🆕 v1.62 +1 · 🆕 v1.66 +1).
  static const Set<String> values = <String>{
    ...x7Advice,
    ...handover,
    ...autoTrade,
    ...maintenance,
    ...operatingParam,
    ...safety,
    ...resume,
    ...safetyWarn,
    ...derivedSync,
    ...killSwitch,
    ...readModelPush,
    ...monthlyReport,
    ...backupUpload,
    ...viewerCommand,
    ...missedOrders,
    ...operatorLease,
  };
}
