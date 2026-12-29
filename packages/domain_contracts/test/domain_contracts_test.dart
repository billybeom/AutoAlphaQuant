import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

// 배럴 연기(smoke) 테스트 — 「패키지가 컴파일되고 배럴이 계약 버전을 노출한다」까지.
//
// ✅ G3 확정(2026-09-08): 01 §7 의 계약 회귀 테스트 C-1~C-32 는 `test/contracts/` 에
//    실물로 들어왔다(33파일). 이 파일은 그것들에 «대체»된 것이 아니라, 배럴
//    `lib/domain_contracts.dart` 하나만 import 해도 계약 버전이 보이는지를 지키는 가장 바깥
//    껍데기로 남는다 — C-1·C-15 는 봉투와 상수를 대조할 뿐 배럴 노출 여부를 보지 않는다.
void main() {
  test('배럴이 계약 버전을 노출하고, 값이 확정판이다', () {
    // 🔴 이 상수와 전 픽스처 봉투(v1.32 = 375건 — v1.31 367 + v1.32 신설 8)의 `meta.contract_version` 은
    //    같은 축이며 한쪽만 올리지 않는다(C-1 · C-15 ④ 가 전량 대조한다).
    // 🔵 '1.1.0'(2026-09-17 · M2 보강) — 내비게이션 계약·표시 문자열·J-2/J-3/J-5 읽기 창구.
    // 🔵 '1.2.0'(R2b 선행 M2 보강 · 01 §12) — 초안 포트 `DraftStore` · `watchDecisionJournal` ·
    //    라우트 `journalRead`.
    // 🔵 '1.3.0'(R10 선행 M2 보강 · 01 §13) — 성과 시리즈 표시 필드 · 아카이브 머리글 ·
    //    열람 이벤트 기본값 · `series(range:)` nullable.
    // 🔵 '1.4.0'(R11 선행 M2 보강 · 01 §14) — 입금 미리보기 `DepositPreviewResult` · 목표 경로
    //    `goalPath(yyyyMm)`·`GoalPathVm` 재설계 · `MonthlyReport.goalDeepLink` · `DepositRegistration(planId:)`.
    // 🔵 '1.5.0'(R12 선행 M2 보강 · 01 §15-3) — 라우트 `journalRebalance` · `RebalanceEvent` 버튼·행 링크 ·
    //    `JournalRebalanceScope`·`watchRebalanceScope` · `watchEvent` · `watchEvents` 봉투.
    //    S7-5 는 인출 규칙 결정 뒤 첫 minor(번호는 그때).
    // 🔵 '1.6.0'(R12 선행 M2 보강 · 01 §15-4) — `RebalancePreviewResult`·`ExecutionGapResult` 래퍼 ·
    //    `watchEvents({range})`·`annualReview({year})`·`monthly({yyyyMm})` · R12 표시 필드 · 라우트
    //    `ledgerExecutionGapMonth`·`rebalanceHistory`(45) · `ThresholdCompare` → `common.dart`.
    // 🔵 '1.7.0'(J-4 선행 M2 보강 · 01 §16 · §8 미결 46) — `BlindReviewChoice`·`BlindReviewResult` ·
    //    `BlindReviewCard` 표시 필드 · `watchBlindReviewQueue({mode})`·`watchBlindReviewCard` ·
    //    `BlindReviewRejectCodes` · 라우트 45 그대로.
    // 🔵 '1.8.0'(R4 선행 M2 보강 · 01 §17 · 화면 ID `H6-*`) — `watchHoldingsOverview`·`watchHoldingDetail`·
    //    `watchAllocation` · 보유 VM 4 · `SleeveAllocationRow` 밴드 축(`SleeveBandState`·`SleeveBandGauge`) ·
    //    `StopTierCodes` · 라우트 48.
    // 🔵 '1.9.0'(E9a · 단계 1b) — 스키마 v1 결정 반영(`mode` 3값 + 파일별 CHECK · 명령 state 8값 ·
    //    `CORPORATE_ACTION` 통합) · `schemaVersion`·`hashFormatVersion` = 1 · `LedgerFile`·`ledgerDdlFor`.
    // 🔵 '1.10.0'(E9a2 · ㊲) — 원장 사건 `recordLedgerEvent` · `LedgerEventKind` · `CashFlowKind.isExternal` ·
    //    `ledger_event` 표 · `cash_flow` 5값.
    // 🔵 '1.11.0'(E7b0 · M3-2·M3-4) — `DepositRegisterRejectCodes` · `DEPOSIT_REGISTERED` ·
    //    `cash_flow.account_alias` · 접수증 `_5`(거부 행) · `depositReceiptViolations`.
    // 🔵 '1.12.0'(R5·R13 선행 M2 보강 · 01 §21) — X7 제출 DTO 3 · `deferAdviceConfirm` · `L-3` 세션 VM·창구 ·
    //    `L-1`·`L-2` 표시 필드 · `watchRepairs` · `watchRhythm` · 라우트 52 · 픽스처 174 · C-46·C-47.
    // 🔵 '1.13.0'(R13b 선행 M2 보강 · 01 §23) — `DiagnosticCell.level` · `headline` «늘 엔진 문장» ·
    //    `m8/recon_board_ok`·`m8/ops_home_advice_suppressed_due` · 픽스처 176 · C-47 ⑩⑪.
    // 🔵 '1.14.0'(E8a · M1-7) — `MarketDataSource` · `GapReasonCodes` +5 · 배치 G(`market_series`·`fetch_log`) · C-48.
    // 🔵 '1.15.0'(R14 선행 · 01 §24) — `AlertCenterVm`·`AlertSection`·`AlertDetailVm` · `watchCenter`·`watchAlert` ·
    //    `acknowledgeAlert(String alertId)` · 라우트 54 · `WatchdogBoardVm` · `WatchdogCheck` −slug +checkId +level ·
    //    받침대 2 · 픽스처 187 · C-49.
    // 🔵 '1.16.0'(R15 선행 · 01 §25) — 온보딩 VM 7 · 라우트 64 · 사전 3 · 받침대 2 · 픽스처 219 · C-50.
    // 🔵 '1.17.0'(R16 선행 + E10 D11 · 01 §26) — 장애·런북·카드·핸드북·기기 리스크 · 라우트 69 · 사전 2 · 받침대 3+1 · 픽스처 240 · C-51.
    // 🔵 '1.18.0'(R6 선행 + 엔진 등재형 7 · 01 §27) — S01 설정 홈 · S07 연결 관리 · 라우트 80 · 사전 3 · 받침대 1 · 픽스처 248 · C-52.
    // 🔵 '1.19.0'(R6c 선행 + 엔진 E15i 굳은 몫 · 01 §28) — S05 운용 관리 `OperationsVm` · 승격 동작 · 사전 7 · 받침대 1 ·
    //    픽스처 256 · C-53 · 엔진 다음 판 = 1.20.0.
    // 🔵 '1.20.0'(R7 선행 + 엔진 겹침 · 01 §29) — S02·S06·S03 · 사전 2 · 받침대 2 · 픽스처 271 · C-54 · 엔진 다음 판 = 1.21.0.
    // 🔵 '1.21.0'(엔진 예고 1/2 · 01 §30) — `SafetyActions` · 킬스위치 기록·재개 · 서약 · 게이지 · 라우트 84 · 픽스처 283 · C-55 ·
    //    엔진 다음 판 = 1.22.0.
    // 🔵 '1.22.0'(엔진 예고 2/2 · 01 §31) — E13 나머지 · 사다리 · E14i · E15i · fill-origin 글자 · F8 · 픽스처 298 · C-56 ·
    //    엔진 다음 판 = 1.23.0+.
    // 🔵 '1.23.0'(R8a 선행 · 01 §32) — S13 월 납입(투영 · 제출 · 사전) · 픽스처 305 · C-57 · 다음 판 = 1.24.0.
    // 🔵 '1.24.0'(R9 선행 · 01 §33) — S09 · S10 · S12 · 결과 사전 2 · 픽스처 322 · C-58 · 다음 판 = 1.25.0.
    // 🔵 '1.25.0'(트랙 B 선행 · 01 §34) — M5-1 화면·폼 · M5-5 보드 · X2 리포트 감싸개 · 발동 인자 0 · 픽스처 339 · C-59 · 다음 판 = 1.26.0.
    // 🔵 '1.26.0'(트랙 C 선행 · 01 §35) — M5-11 위저드 VM · SAF-405 첫 승인 최소판 · RECON 해제 · 사전 저널 꼴 · 픽스처 359 · C-60 ·
    //    다음 판 = 1.27.0.
    // 🔵 '1.27.0'(E3d 계약 창 · 01 §36) — 엔진 등재 대기 알림 5(SAF 경고 4 · `DERIVED_FORK`) · 픽스처 360 · C-61 · 다음 판 = 1.28.0.
    // 🔵 '1.28.0'(S04 첫 판 · 01 §37) — `AllocationEditorVm` · `watchAllocationEditor` · 행 코드 사전 · 배분 7열 · 픽스처 362 · C-62 ·
    //    다음 판 = 1.29.0.
    // 🔵 '1.29.0'(E11k-b 계약 창 · 01 §39) — o_07 Supabase 연결 슬롯 · 결과 사전 2 · 리스 사전 2 · RPC 표 · `auth_uid` · 픽스처 365 ·
    //    C-64 · 다음 판 = 1.30.0(E16i 사전 · 01 §38).
    // 🔵 '1.30.0'(E16i 계약 창 · 01 §38) — X1 · X5 엔진 글자 사전 25무리 · 103 · hold `MIGRATION_IN_PROGRESS` · 픽스처 365(신설 0) ·
    //    C-63 · 다음 판 = 1.31.0(E16j 화면 계약 첫 후보).
    // 🔵 '1.31.0'(E11k-d2 계약 창 · 01 §40) — o_07 ③ 로그인 슬롯 · `supabaseSignIn` · 인증 사전 6 · 픽스처 367 · C-65 ·
    //    다음 판 = 1.32.0(E16j 화면 계약 첫 후보).
    // 🔵 '1.32.0'(E16j-a 계약 창 · 01 §41) — X5 정정 마법사 VM 5 · 창구 · 라우트 85 · 제출 3 · 동작 4 · 픽스처 375 · C-66 ·
    //    다음 판 = 1.33.0(E16j-b X1).
    // 🔵 '1.33.0'(E16j-b 계약 창 · 01 §42) — X1 기기 이전 VM 2 · 카드 6 · 창구 · 동작 6 · 슬롯 사전 · 픽스처 390 · C-67 ·
    //    다음 판 = 1.34.0.
    // 🔵 '1.34.0'(미결 214 작은 계약 창 · 01 §43) — batch_d `auth_uid` not null · unique 0 · RLS «app_device 조인» · algo sha256 ·
    //    C-64 ③ · ⑨ · 픽스처 390(버전 줄만) · 다음 판 = 1.35.0.
    // 🔵 '1.35.0'(쌓인 계약 숙제 창 · 01 §44) — 217 꼬리 4 · hold 짝 문장 · J-3 키 = 저널 id · 거부 3 · 저널 kind 8 · 인용 규칙 3 ·
    //    픽스처 393(신설 3 · 개정 1) · C-68 · 다음 판 = 1.36.0(D15 읽기 모델 열 표).
    // 🔵 '1.36.0'(D15 읽기 모델 열 표 · 01 §45) — `ReadModelTables` 22 · 열 = 결속 DTO toJson 키 · 목록 봉투 표 · RLS 본문 ·
    //    픽스처 393(버전 줄만) · C-69 · 다음 판 = 1.37.0(M5-13 해소 게이트 · L-3 현금 축 — 미결 224 · 225).
    // 🔵 '1.37.0'(M5 판 · 01 §46) — `M5-13` 해소 게이트 VM · 보관 일괄 확정 · L-3 현금 축 · X1 리스 넘김 · 결정 사유 2 ·
    //    픽스처 398(신설 5) · C-70 · 다음 판 = 1.38.0(postmortem 쓰기 — 미결 188 · 13 R243).
    // 🔵 '1.38.0'(읽기 모델 push RPC 표 · 01 §47) — `rm_push` 이름 · 인자 4 · 반환 4 · 거부 사전 2 · 픽스처 398(버전 줄만) · C-71 ·
    //    다음 판 = 1.39.0(뷰어 행 표 목록 열 · postmortem).
    // 🔵 '1.39.0'(01 §48) — 목록 열 · 봉투 +3 · 기간 프리셋 · postmortem 목록 · 리뷰 3차 등재 · 생체 목적 · 픽스처 402(신설 4 · 개정 1) · C-72 ·
    //    다음 판 = 1.40.0(미결 229 `op_push`).
    // 🔵 '1.40.0'(운영 폰 공유 표 push RPC · 01 §49) — `op_push` 이름 · 인자 4 · 반환 4 · 표 5 · 거부 사전 2 · 배치 D 옛 4표 select = K311 ·
    //    픽스처 402(버전 줄만) · C-73 · 다음 판 = 1.41.0(미결 246 페어링 · 명령 표 읽기).
    // 🔵 '1.41.0'(뷰어 페어링 · 명령 표 읽기 · 01 §50) — 페어링 RPC 3 · 읽는 함수 2 · 거부 사전 3 · `RUN_MODE_MISMATCH` · 카탈로그 2 ·
    //    뷰어 TTL 4 · 배치 D(`pairing_ticket` · 맥락 not null · `requested_at = now()` · ack 색인) · 픽스처 402(버전 줄만) · C-74 ·
    //    다음 판 = 1.42.0(미결 256 실사 현금 판정 칸).
    // 🔵 '1.42.0'(실사 현금 판정 원장 기록 · 01 §51) — 배치 F `self_report_balance` 판정 칸 2 · `SelfReportCashCheck` 3 · C-15 축 +1 ·
    //    픽스처 402(버전 줄만) · C-75.
    // 🔵 '1.43.0'(보관 명령 확정의 조건 · M5-13 글자 · 01 §52) — 생체 목적 +1 · 거부 +2 · 픽스처 403(신설 1 · 개정 4) · C-76 · 여는 것 0.
    // 🔵 '1.45.0'(뷰어 페어링 글자 · 01 §53) — QR 페이로드 쓰기 · 읽기 · 거절 3 · V-01 글자 카탈로그 · 픽스처 403(버전 줄만) · C-77 ·
    //    1.44.0 = R304 자리(비어 있음).
    // 🔵 '1.46.0'(원장을 열지 못한 까닭의 종류별 글자 · 01 §54) — 거부 사전 5 · 글자 카탈로그 · «모드 모름» · 픽스처 403(버전 줄만) · C-78.
    // 🔵 '1.47.0'(수기 체결이 스스로 말하는 칸 · 01 §55) — 배치 F `executions` += 10(해시 안) · 픽스처 403(버전 줄만) · C-79.
    // 🔵 '1.48.0'(온보딩 남은 셋의 입력 칸 · 01 §56) — 슬롯 +3 · `notifyTestConfirm` · 결과 사전 5 · 픽스처 410(신설 7) · C-80.
    // 🔵 '1.49.0'(킬스위치가 미체결을 다 취소하지 못했다는 경보 · 01 §57) — `AlertCodes` +1(잠정 P0 · 40) · 픽스처 410(버전 줄만) · C-81.
    // 🔵 '1.50.0'(D9 올리기 묶음 · X1 진행기 결과 · S06 QR 생체 · 뷰어 게이트 글자 · 01 §58) — 사전 2 · 생체 +1 · 글자 카탈로그 ·
    //    픽스처 415(신설 5) · C-82 · 계약만.
    // 🔵 '1.51.0'(운영 폰 «지금 실행 모드» · 뷰어 명령 막힘 문장 · 월간 리포트 발행 알림 · o_08 머리 움직임 · 01 §59) — 배치 D 표 +1 ·
    //    op_push 표 +1 · 글자 카탈로그 2 · 알림 +2(42) · GitHub 결과 +1 · 픽스처 415(개정 1) · C-83 · 엔진 · 조립 한 PR.
    // 🔵 '1.52.0'(X1 새 폰 받기 거부 등재 · 바깥 백업 올리기 거부 알림 · 뷰어 시각 까닭 글자 · 01 §60) — 사전 +1 · 알림 +3(45) ·
    //    글자 카탈로그 1 · 주석 정정 · 픽스처 416(신설 1) · C-84 · core · data_sync 한 PR.
    // 🔵 '1.53.0'(뷰어 명령 소비 알림 · 01 §61) — 알림 +2(47) · 픽스처 416(버전 줄만) · C-85 · core 등급 · 글자 · 운영 앱 발행 한 PR.
    // 🔵 '1.54.0'(X1 비상 복원 거부 등재 · S06 QR 연결 결과 머리 · 01 §62) — 사전 +1(5) · 픽스처 418(신설 2) · C-86 · core · 운영 앱 한 PR.
    // 🔵 '1.55.0'(S06 조회 기기 목록 읽기 실패 칸 · 01 §63) — DTO +1 · 칸 +1 · 픽스처 420(신설 2 · 개정 6) · C-87 · core · 운영 앱 · ui_settings 한 PR.
    // 🔵 '1.56.0'(실전 POT 계좌 확인 안 됨 = 주문 hold 표시 · 01 §64) — hold 코드 +1 · 픽스처 420(개정 1) · C-88 · core 한 PR.
    // 🔵 '1.57.0'(다음 알람이 걸리지 않음 · 01 §65) — 글자 +5 · 픽스처 420(버전 줄만) · C-89 · trading_runtime · 운영 앱 한 PR.
    // 🔵 '1.58.0'(연금저축 전용 실전 앱키 · 01 §66) — 키 세트 +1 · 자리 +1 · 픽스처 421(신설 1 · 개정 5) · C-90 · 엔진 · 운영 앱 한 PR.
    // 🔵 '1.59.0'(L-4 입출금 · 분배금 기록 · 01 §67) — 제출 DTO +1 · VM +3 · 창구 +1 · 라우트 87 · 픽스처 425(신설 4) · C-91 · 엔진 · 화면 · 운영 앱 한 PR.
    // 🔵 '1.60.0'(화면 · 알림 글자를 쉬운 말로 · 01 §68) — 글자만 · 픽스처 425(한글 글자 값만 개정) · C-92 · 엔진 · 화면 · 운영 앱 한 PR.
    // 🔵 '1.61.0'(X1 새 폰 복구의 «증권사 키» 링크 · 01 §69) — 칸 +1 · 픽스처 426(신설 1 · 개정 8) · C-93 · core · data_sync · 운영 앱 · ui_safety 한 PR.
    // 🔵 '1.62.0'(빠진 주문 알림 · 01 §70) — 알림 +1(48) · 글자 2 · 픽스처 426(개정 2) · C-94 · core · data_sync · trading_runtime 한 PR.
    // 🔵 '1.63.0'(실제와 다르게 말하던 화면 글 · 01 §71) — 예외 +1 · 픽스처 426(개정 17) · C-95 · core · data_sync · ui_analytics · 운영 앱 한 PR.
    // 🔵 '1.64.0'(1.60.0 뒤에 더해진 글자를 쉬운 말로 · 01 §72) — 새 이름 0 · 픽스처 427(글자 개정 11) · C-96 · 엔진 · 화면 · 운영 앱 한 PR.
    // 🔵 '1.65.0'(안전 정지 확인 단추 · 01 §73) — 동작 id +1 · 게이트 칸 +2 · 사전 +1 · 저널 kind +1 · 픽스처 431(신설 4 · 개정 8) · C-97 ·
    //    core · data_sync · ui_safety · 운영 앱 한 PR.
    // 🔵 '1.66.0'(운영 권한이 없어 주문을 못 내면 말한다 · 01 §74) — 알림 +1(49) · 픽스처 431(버전 줄만) · C-98 · core 등급 · 글자 ·
    //    data_sync · 운영 앱 발행 한 PR.
    // 🔵 '1.67.0'(모의에서 통과한 실전 키를 확정 전에 바꾸는 길 · 01 §75) — 키 카드 칸 +3 · DTO +1 · 틀린 안내 글 셋 · 픽스처 432
    //    (신설 1 · 개정 21) · C-99 · 창구 · 라우트 · 동작 id · 사전 · DDL 0 · 배포 0.
    expect(contractVersion, '1.67.0');
    expect(schemaVersion, 1);
    expect(hashFormatVersion, 1);
    // 🔴 draft 표식이 남아 있으면 화면이 «필드명을 굳혀도 되는가»를 판단할 수 없다.
    expect(contractVersion, isNot(contains('draft')));
  });
}
