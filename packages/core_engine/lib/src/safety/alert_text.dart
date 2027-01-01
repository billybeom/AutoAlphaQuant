// 알림 문구 사전 · `AckState` 글자 · 인박스 · 센터 · 상세 VM 조립
// (앱 01 §2-10 `AlertItem` · §24 `AlertCenterVm` · C-49 · 앱 04 §5-1b~§5-3 · 06 M2-3 · 설계 13 §8 R69).
//
// 🔴 문구 · 등급 · 묶음 · 차례 = 엔진 — 화면은 받은 그대로 그린다(재분류 · 재정렬 · 건수 집계 0).
// 🔴 «조치가 다르면 다르게 말한다» — 같은 할 일 문장 = 같은 조치.
// 🔴 모르는 코드 = 오류(문구를 지어내지 않는다).

import 'package:domain_contracts/domain_contracts.dart'
    show
        AckState,
        AlertCenterVm,
        AlertDetailVm,
        AlertItem,
        AlertLevel,
        AlertSection,
        AppRoutes,
        AsOf,
        AsOfSource,
        TradeDate;

import '../ops/ledger_views.dart'
    show kReconStaleAfter, kstDateText, kstMinuteText;
import 'alert_rules.dart' show alertHasLadder;

/// 알림 한 코드의 글자(R69 I1).
class AlertText {
  /// 글자를 만든다.
  const AlertText(this.title, this.body, this.action, [this.deepLink]);

  /// 제목 · 무슨 일인가 · 지금 할 일.
  final String title, body, action;

  /// 근거 링크(`AppRoutes` 상수 · null = 부재).
  final String? deepLink;
}

/// 문구 사전(R69 I1) — 픽스처 14코드 = 픽스처 글자(구체값만 일반화) · 나머지 = 초안.
const Map<String, AlertText> kAlertTexts = <String, AlertText>{
  // ── X7 안내 9 · 전환 2(앱 04 §5-1b) ──
  'ADVICE_ISSUED': AlertText(
    '오늘의 안내가 도착했습니다',
    '새 안내가 있습니다.',
    '안내함을 여세요.',
    AppRoutes.adviceInbox,
  ),
  'ADVICE_EXIT_URGENT': AlertText(
    '즉시 확인이 필요한 청산 안내',
    '손절선에 닿은 종목이 있습니다.',
    '지금 안내함을 여세요.',
    AppRoutes.adviceInbox,
  ),
  'ADVICE_DUE_SOON': AlertText(
    '유효기한이 오늘까지인 안내',
    '오늘 장 마감까지 유효한 안내가 있습니다.',
    '기한 전에 기록하세요.',
    AppRoutes.adviceInbox,
  ),
  'ADVICE_EXPIRED': AlertText(
    '만료된 안내',
    '기한이 지난 안내가 있습니다.',
    '지난 안내를 확인하세요.',
    AppRoutes.adviceHistory,
  ),
  'ADVICE_REVOKED': AlertText(
    '보냈던 안내를 거둬들였습니다',
    '운영 방식이 바뀌어 아직 따르지 않은 안내를 거둬들였습니다.',
    '회수 목록을 확인하세요.',
    AppRoutes.adviceHistory,
  ),
  'ADVICE_SUPPRESSED': AlertText(
    '안내를 보내지 않았습니다',
    '장부를 확인하기 전이라 새로 사라는 안내를 보내지 않았습니다.',
    '장부를 먼저 확인하세요.',
    AppRoutes.m5SelfAuditResolve,
  ),
  'LEDGER_TRUST_DOWNGRADE': AlertText(
    '장부 신뢰 등급이 내려갔습니다',
    '자가 보고 상태로 내려왔습니다.',
    '잔고 점검을 마치면 등급이 회복됩니다.',
    AppRoutes.ledgerTrust,
  ),
  'SELF_AUDIT_DUE': AlertText(
    '잔고 점검 기한',
    '이달 잔고 점검 기한이 다가옵니다.',
    '잔고 점검 일정을 확인하세요.',
    AppRoutes.ledgerTrust,
  ),
  'MANUAL_FILL_REJECTED': AlertText(
    '직접 입력한 기록이 거부되었습니다',
    '입력한 가격이 그날 범위 밖입니다.',
    '입력값을 확인하고 다시 제출하세요.',
    AppRoutes.adviceInbox,
  ),
  'HANDOVER_COOLING_ACTIVE': AlertText(
    '주문 방식 전환을 기다리는 중입니다',
    '24시간이 지나야 전환을 마칠 수 있습니다.',
    '대기가 끝난 뒤 전환 상태를 확인하세요.',
    AppRoutes.handoverStatus,
  ),
  'HANDOVER_COMMITTED': AlertText(
    '주문 방식이 바뀌었습니다',
    '전환이 확정되어 화면 위 표시와 탭이 바뀌었습니다.',
    '바뀐 주문 방식을 확인하세요.',
    AppRoutes.handoverStatus,
  ),
  // ── 자동 매매 11 · 유지보수 2(앱 04 §5-1c) ──
  'ORDER_REJECTED': AlertText(
    '주문이 거부되었습니다',
    // 🆕 R503(미결 740) — 이 코드는 증권사의 거부와 앱이 보내기 전에 막은 것(안전 한도 · 킬스위치 · 접속 실패)에 함께 쓴다 → 둘 다에 맞는 글.
    '오늘 주문 일부가 접수되지 않았습니다. 증권사가 거부했거나, 앱이 안전 한도 등의 이유로 보내기 전에 멈춘 주문입니다.',
    '일지에서 그 주문의 이유를 먼저 확인하세요. 앱이 멈춘 주문이라면 증권사에 문의하지 않아도 됩니다.',
    AppRoutes.journalTimeline,
  ),
  'ORDER_OUTCOME_UNKNOWN': AlertText(
    '주문 결과를 확인하지 못했습니다',
    '증권사 응답이 끊겨 체결 여부를 모르는 주문이 있습니다.',
    '미확인 주문 화면을 여세요.',
    AppRoutes.journalUnknownBoard,
  ),
  'RECON_MISMATCH': AlertText(
    '장부 대조가 어긋났습니다',
    '다시 대조해도 증권사 잔고와 장부가 맞지 않습니다.',
    '잔고 대조 화면을 여세요.',
    AppRoutes.ledgerDiffs,
  ),
  'REBALANCE_D7': AlertText(
    '월말 리밸런싱 일주일 전입니다',
    '7일 뒤 정기 리밸런싱이 있습니다.',
    '지금 할 일은 없습니다. 전날 다시 알립니다.',
    AppRoutes.rebalancePreview,
  ),
  'REBALANCE_D1': AlertText(
    '내일 월말 리밸런싱입니다',
    '내일 오전에 정기 리밸런싱 주문이나 안내가 나갑니다.',
    '리밸런싱 미리보기를 확인하세요.',
    AppRoutes.rebalancePreview,
  ),
  'WATCHDOG_LATE': AlertText(
    '자동 작업이 제때 실행되지 않았습니다',
    // 🆕 R503 — 돌았지만 실패한 회차(월말 계획 · 계절 판정)도 이 코드다 · 월말 계획은 작업 감시 화면에 줄이 없다(`kWatchdogSpecExcluded`).
    '자동 작업이 정해진 시각에 실행되지 않았거나, 실행됐지만 끝까지 마치지 못했습니다.',
    '작업 감시 화면을 확인하세요. 월말 계획은 그 화면에 나오지 않으니 더보기의 «운용 관리»에서 확인하세요.',
    AppRoutes.opsWatchdog,
  ),
  'BROKER_AUTH_FAILED': AlertText(
    '증권사 인증에 실패했습니다',
    '토큰 또는 앱키 인증이 거부되어 주문을 낼 수 없습니다.',
    '더보기의 «증권사 키»에서 키를 확인하세요.',
    AppRoutes.settingsCredentials,
  ),
  'DATA_SOURCE_DOWN': AlertText(
    // 🆕 R503(미결 766 · 593) — 이 코드의 까닭 넷(못 받음 · 받았는데 새 값이 없음 · 지표 하나가 멈춤 · 주식 분할로 눈금이 바뀜)에 다 맞는 글.
    '시세나 지표가 평소처럼 들어오지 않았습니다',
    '시세나 시장 지표를 받지 못했거나, 새 값이 올라오지 않았거나, 주식 분할 등으로 가격 기준이 바뀌었습니다. 빠진 값은 다음 수집 때 다시 받아 봅니다. 꼭 필요한 시세가 없으면 그 계산은 하지 않습니다.',
    '하루만 왔다면 지금 할 일은 없습니다. 며칠 이어지면 폰의 인터넷 연결과 작업 감시 화면을 확인하세요.',
    AppRoutes.opsWatchdog,
  ),
  // 🆕 R356(01 §8 미결 410 ⓐ) — 목적지 = S09 백업·복원(«지금 백업» · 바깥 지점이 보이는 자리). 옛 `opsArchive` = 운영 앱 본문 0.
  'BACKUP_STALE': AlertText(
    '백업이 오래됐습니다',
    '마지막 백업이 26시간보다 오래됐습니다.',
    '백업 기록을 확인하세요.',
    AppRoutes.settingsBackup,
  ),
  'DEPOSIT_REMINDER': AlertText(
    '월 납입 날입니다',
    '이번 달 납입이 아직 기록되지 않았습니다.',
    '납입을 마쳤는지 확인하세요.',
    AppRoutes.planDeposit,
  ),
  'STALE_ORDERS_HELD': AlertText(
    // 🆕 R417(미결 537 · 538) — 까닭 셋(계좌를 못 읽음 · 지난 날 주문이 보임 · 앞서 낸 주문의 체결을 아직 모름)이 할 일은 같다.
    '계좌를 확인하지 못해 오늘 주문을 미뤘습니다',
    '계좌 상태나 앞서 낸 주문의 결과를 증권사에서 확인하지 못했거나, 지난 거래일에 낸 주문이 아직 남아 있는 것으로 보입니다. 같은 종목을 두 번 사지 않도록, 확인되지 않은 계좌에는 주문을 내지 않았습니다. 확인되면 다음 주문 시간에 다시 시도합니다.',
    '증권사 앱에서 지난 주문이 남아 있는지 확인하세요.',
  ),
  'MAINTENANCE_WINDOW_OVERDUE': AlertText(
    '예정한 유지보수 시간이 지났습니다',
    '유지보수를 마치기로 한 시간이 지났습니다.',
    // 🆕 R503 — 유지보수를 여는 일은 기기 이전뿐이고 유지보수 화면은 운영 앱에 없다.
    '기기를 옮기는 중이라면 더보기의 «백업·복원»에서 기기 이전을 열어 마치거나 그만두세요.',
    AppRoutes.opsMaintenance,
  ),
  'MAINTENANCE_RESUME_FAILED': AlertText(
    '유지보수 뒤 재개에 실패했습니다',
    '앱을 켤 때 끝나지 않은 유지보수가 있어 다시 시작하려 했지만 실패했습니다.',
    '작업 감시 화면에서 일시정지로 남은 작업이 있는지 확인하세요.',
    AppRoutes.opsMaintenance,
  ),
  // ── 운영 파라미터 1(앱 04 §5-1d) ──
  'CONTRIBUTION_CHANGED': AlertText(
    '월 납입 설정이 바뀌었습니다',
    '매달 넣을 금액이 바뀌었습니다.',
    '은행 자동이체 금액도 바꿔 주세요.',
  ),
  // ── 등재 대기 제안 3(R68 H2) ──
  'BREAKER_STOPPED': AlertText(
    '서킷브레이커가 정지 단계에 들어갔습니다',
    '자산이 최고점에서 정지 기준까지 떨어져 새 주문을 모두 중단했습니다. 보유 종목은 그대로입니다.',
    '3일 안에 사후 검토를 쓰세요.',
    AppRoutes.m5BlockBoard,
  ),
  'LEDGER_INTEGRITY_BROKEN': AlertText(
    '장부 검사에서 이상이 나왔습니다',
    '지난 기록이 마감 때의 확인값과 맞지 않아 모든 신규 주문을 막았습니다.',
    '주문 차단 화면에서 복구 절차를 여세요.',
    AppRoutes.m5BlockBoard,
  ),
  'STOPPED_RELEASE_ELIGIBLE': AlertText(
    '정지 상태에서 재개할 조건을 채웠습니다',
    '회복 조건을 채워 재개 결정을 할 수 있습니다. 자동으로 풀리지 않습니다.',
    '재개를 결정하기 전에 사후 검토와 가족 합의를 확인하세요.',
    AppRoutes.m5BlockBoard,
  ), // ── 🆕 E14b 재개 묶음 제안 3(04 §5-3 v2.42 · R72 J9) ──
  'RESUME_COMPLETED': AlertText(
    '재개를 마쳤습니다',
    // 🆕 R417(미결 515 ⓐ) — 다시 판정한 결과가 «할 일 없음»일 수도 있다 → 주문이 나간다고 못 박지 않는다.
    '멈춰 있던 동안의 계획을 다시 검토했습니다. 아직 낼 주문이 있으면 다음 주문 시간에 나갑니다.',
    '재개 리포트에서 항목별 결과를 확인하세요.',
    AppRoutes.x2ResumeReport,
  ),
  'RESUME_TRADING_HALTED': AlertText(
    '재개 뒤 매매를 멈춰 두었습니다',
    '재개 점검이 끝나지 않아 모든 신규 주문을 막아 두었습니다.',
    '재개 화면에서 막힌 이유와 할 일을 확인하세요.',
    AppRoutes.x2ResumeGate,
  ),
  'RESUME_DATA_GAP': AlertText(
    '복구할 수 없는 빈 기록이 있습니다',
    '멈춰 있던 동안의 기록 가운데 다시 구할 수 없는 부분은 비워 둡니다.',
    '재개 리포트에서 빈 구간을 확인하세요.',
    AppRoutes.x2ResumeReport,
  ),
  // ── 🆕 E16f3a 파생 FORK 제안 1(04 §5-3 v2.45 · R130 L6) ──
  'DERIVED_FORK': AlertText(
    '사본 기록이 장부와 달라졌습니다',
    '보관 사본의 기록이 장부와 달라 그 사본에 쓰기를 멈췄습니다. 주문은 막지 않습니다.',
    '잔고 대조 화면에서 어디가 다른지 확인하세요. 기기를 복원하거나 새 기준점을 만드는 일은 앱이 대신 하지 않습니다.',
    AppRoutes.ledgerDiffs,
  ),
  // ── 🆕 E3d-1 SAF 경고 제안 4(04 §1 Level 3 · §5-3 v2.46 · R177) — 주문은 막지 않는다 · 넘은 첫날 1건 ──
  'DEFENSIVE_FLOOR_BREACHED': AlertText(
    '방어 자산 비중이 최저 기준보다 낮아졌습니다',
    '슬리브 C(채권·금)의 비중이 정해 둔 최저 비중보다 낮아졌습니다. 주문은 막지 않습니다.',
    '슬리브 배분을 확인하고 다음 리밸런싱에서 바로잡을지 검토하세요.',
    AppRoutes.holdingsAllocation,
  ),
  'GOLD_SHARE_HIGH': AlertText(
    '금 비중이 감시 기준을 넘었습니다',
    '슬리브 B와 C의 금 ETF를 합친 비중이 감시 기준을 넘었습니다. 강제 매도는 하지 않습니다.',
    '슬리브 배분을 확인하고 다음 점검 때 다룰지 정하세요.',
    AppRoutes.holdingsAllocation,
  ),
  'FINANCIAL_INCOME_CAP_EXCEEDED': AlertText(
    '올해 금융소득이 종합과세 기준을 넘었습니다',
    '일반계좌의 올해 누계 금융소득이 기준을 넘었습니다. 주문은 막지 않습니다.',
    // 🆕 R503 — 세후 리포트 화면은 아직 없다.
    '올해 금융소득은 증권사 앱에서 확인하고 내년 5월 종합소득세 신고 때 챙기세요.',
    AppRoutes.reportAfterTax,
  ),
  'KRW_LIQUIDITY_LOW': AlertText(
    '원화 유동성이 아주 적습니다',
    '원화 현금과 파킹 자산을 합친 비중이 정해 둔 최저 비중보다 낮아졌습니다.',
    '다음 납입 · 리밸런싱 때 원화 현금이 모자라지 않은지 보세요.',
    AppRoutes.holdingsAllocation,
  ),
  // ── 🆕 미결 243 ⓒ 킬스위치 기록 확인 불일치(K348 · 설계 13 §8 R276 · 리뷰 3차 B-03) — 🔴 건수 · 종목 · 계좌 0 ──
  'KILL_SWITCH_ACK_MISMATCH': AlertText(
    '킬스위치 기록과 실제 미체결 주문이 다릅니다',
    '킬스위치 기록에서는 미체결 주문을 모두 취소했다고 확인했지만, 앱이 조회해 보니 미체결 주문이 남아 있습니다. 그래서 기록 확인을 접수하지 않았고, 킬스위치는 켜진 상태입니다.',
    '증권사 앱에서 미체결 주문을 다시 조회해 남은 주문을 취소한 뒤 킬스위치 화면에서 기록을 다시 확인하세요.',
    AppRoutes.m5KillSwitch,
  ),
  // ── 🆕 미결 310 킬스위치 취소를 끝내지 못함(계약 v1.49 · 01 §57 · 설계 13 §8 R325) — 🔴 건수 · 종목 · 계좌 0 · 실패 · 불명 · 의도 불명 ·
  //    후보 못 읽음 = 할 일이 같다(증권사 앱에서 조회해 직접 취소) → 한 문장 ──
  'KILL_SWITCH_CANCEL_INCOMPLETE': AlertText(
    '킬스위치가 미체결 주문을 다 취소하지 못했습니다',
    '새 주문은 막혀 있지만 증권사에 낸 미체결 주문 가운데 취소가 거절됐거나 결과를 모르는 주문이 있습니다. 그대로 두면 체결될 수 있습니다.',
    '증권사 앱에서 미체결 주문을 조회해 남은 주문을 직접 취소한 뒤 킬스위치 화면에서 건별 결과를 확인하세요.',
    AppRoutes.m5KillSwitch,
  ),
  // ── 🆕 미결 243 ⓒ 공유 계층 push 실패 2(K344 · K372 · 설계 13 §8 R273) — 조치가 다르면 다르게 말한다 · 🔴 찾은 글자 · 값 0 ──
  'READ_MODEL_PUSH_SECRET_BLOCKED': AlertText(
    '원격 사본으로 보내지 않은 기록이 있습니다',
    '보낼 내용에 키처럼 보이는 글자가 있어 원격 사본에 보내지 않았습니다. 찾은 글자는 따로 남기지 않았습니다. 조회 기기의 해당 화면은 새로 바뀌지 않습니다. 주문은 막지 않습니다.',
    '최근 메모 · 기록 칸에 키나 토큰을 붙여 넣지 않았는지 확인하세요.',
  ),
  'READ_MODEL_PUSH_REJECTED': AlertText(
    '원격 사본이 이 앱과 맞지 않습니다',
    '원격 사본(Supabase)이 이 앱이 보낸 표 형식을 받아들이지 않았습니다. 조회 기기 화면이 멈춰 있을 수 있습니다. 주문은 막지 않습니다.',
    // 🆕 R503(미결 747) — 서버 표를 고치는 일(SQL)은 앱 안에서 할 수 없다 → 시키지 않는다.
    '앱이 오래된 버전이면 새 버전으로 업데이트하세요. 새 버전으로 바꾼 뒤에 온 알림이라면 원격 사본의 표를 새 버전에 맞춰야 합니다. 이 작업은 앱 안에서 할 수 없으니 앱을 받은 곳에 문의하세요.',
    AppRoutes.settingsConnections,
  ),
  // ── 🆕 미결 321 월간 리포트 발행 2(계약 v1.51 · 01 §59 · K23) — 닫힌 달마다 하나 · 할 일이 달라 글이 다르다(리뷰 먼저 / 리포트 열기) ·
  //    🔴 금액 · 수익률 · 건수 · 달 글자 0(달 = 알림 행의 링크 · 발생 시각) ──
  'MONTHLY_REPORT_PUBLISHED': AlertText(
    '월간 리포트가 나왔습니다',
    '지난달 운용을 정리한 월간 리포트를 이제 볼 수 있습니다. 주문 · 운용에는 영향이 없습니다.',
    '월간 리포트를 열어 지난달 성과와 계획 대비 이행을 확인하세요.',
    AppRoutes.reportArchive,
  ),
  'MONTHLY_REPORT_REVIEW_PENDING': AlertText(
    '월간 리포트 전에 남은 리뷰가 있습니다',
    '지난달 월간 리포트를 이제 볼 수 있습니다. 다만 결과를 가린 채 하는 리뷰가 아직 남아 있어, 리포트의 손익을 먼저 보면 리뷰가 결과에 영향을 받을 수 있습니다. 주문 · 운용에는 영향이 없습니다.',
    '리뷰 대기 화면에서 남은 리뷰를 먼저 마친 뒤 월간 리포트를 여세요.',
    AppRoutes.journalBlindReview,
  ),
  // ── 🆕 미결 409 바깥 백업 올리기 거부 3(계약 v1.52 · 01 §60 · 13 §8 R359) — 할 일이 달라 글이 다르다(크기 = 혼자 못 고침 · 시크릿 =
  //    붙여 넣은 키 확인 · 충돌 = 다른 쓰는 곳 확인) · 목적지 = S09(R356 `BACKUP_STALE` 과 같은 곳) · 🔴 크기 · 건수 · 이름 · 찾은 글자 0 ──
  //    🆕 R475(667 ⓐ) 거부된 회차는 백업도 매일 기록도 올리지 않는다(전에 올린 백업이 그대로 복원되게) — 글이 그대로 말한다.
  'BACKUP_UPLOAD_TOO_LARGE': AlertText(
    '백업이 너무 커서 외부 저장소에 올리지 못했습니다',
    '오늘 만든 장부 백업의 크기가 기록 저장소에 올릴 수 있는 한도를 넘어, 백업과 매일 기록을 올리지 않았습니다. 전에 올린 백업이 있으면 그대로 남아 있지만, 새 폰에서는 그 백업까지만 되살릴 수 있습니다. 이 폰의 장부는 그대로이고 주문은 막지 않습니다.',
    '혼자 고칠 수 있는 문제가 아닙니다. 기기 이전은 미루고 백업 화면에서 외부 저장소의 마지막 지점을 확인하세요. 새 지점이 올라가기 전에는 같은 이유로 다시 알리지 않습니다.',
    AppRoutes.settingsBackup,
  ),
  'BACKUP_UPLOAD_SECRET_BLOCKED': AlertText(
    '키처럼 보이는 글자가 있어 외부 저장소에 올리지 않았습니다',
    '외부 저장소에 올릴 기록이나 백업에서 키 · 토큰 · 계좌번호로 보이는 글자를 찾아, 백업과 매일 기록을 올리지 않았습니다. 찾은 글자는 기록하지 않았습니다. 전에 올린 백업이 있으면 그대로 남아 있지만, 새 폰에서는 그 백업까지만 되살릴 수 있습니다. 이 폰의 장부는 그대로이고 주문은 막지 않습니다.',
    '최근 메모 · 기록 칸에 키 · 토큰 · 계좌번호를 붙여 넣지 않았는지 확인하세요. 붙여 넣은 키가 있으면 그 키를 폐기하고 새로 발급하세요.',
    AppRoutes.settingsBackup,
  ),
  'BACKUP_UPLOAD_CONFLICT': AlertText(
    '외부 저장소에 같은 이름의 다른 지점이 있습니다',
    '올리려던 백업과 이름은 같지만 내용이 다른 백업이 기록 저장소에 이미 있어 덮어쓰지 않았습니다. 다른 기기나 사람이 같은 저장소에 쓰고 있을 수 있습니다. 이번에는 백업과 매일 기록을 올리지 않았고, 다음 확인 때 새 이름으로 다시 올립니다. 주문은 막지 않습니다.',
    '기록 저장소에 이 폰 말고 다른 기기나 사람이 쓰고 있지 않은지 확인하세요. 이 폰은 다른 백업을 덮어쓰지 않습니다.',
    AppRoutes.settingsBackup,
  ),
  // ── 🆕 미결 433 뷰어 명령 소비 2(계약 v1.53 · 01 §61 · 13 §8 R366) — 할 일이 달라 글이 다르다(받지 못함 = 연결 · 로그인 확인 /
  //    처리 못 함 = 폰에서 직접) · K344 push 거부(«주문은 막지 않습니다»)와 조치가 다르다 · 받지 못함 = 주문 시각까지 이어지면 그 회차 주문이
  //    돌지 않음을 말한다 · 🔴 명령 내용 · id · 건수 · 코드 · 줄표 0 ──
  'VIEWER_COMMAND_PULL_BLOCKED': AlertText(
    '조회 기기에서 보낸 요청을 받지 못하고 있습니다',
    '이 폰이 원격 사본(Supabase)에서 조회 기기의 요청을 읽지 못했습니다. 연결이나 로그인이 풀렸을 수 있습니다. 요청을 확인하지 못한 동안에는 안전을 위해 주문을 내지 않으므로, 주문 시각까지 이어지면 그날 주문은 나가지 않습니다.',
    '더보기의 «연결»에서 원격 사본(Supabase)의 상태를 보고 로그인이 풀렸으면 다시 로그인하세요. 고쳐지면 다음 확인 때 저절로 다시 받습니다.',
    AppRoutes.settingsConnections,
  ),
  'VIEWER_COMMAND_HANDLER_FAILED': AlertText(
    '조회 기기에서 보낸 요청을 이 폰이 처리하지 못했습니다',
    '조회 기기에서 보낸 일지 메모나 채점을 받았지만 이 폰에서 반영하지 못했습니다. 요청은 지우지 않았고 다음 확인 때 다시 시도합니다.',
    '같은 알림이 계속되면 폰의 일지 화면에서 그 메모나 채점을 직접 하세요.',
    AppRoutes.journalTimeline,
  ),
  // ── 🆕 미결 515 ⓐ · 535 · 536 빠진 주문 1(계약 v1.62 · 01 §70 · 13 §8 R417) — 이월 상한 · 접수 전에 끊김 · 신중 재개, 셋 다 할 일이
  //    같다(없음) → 한 문장 · 🔴 종목 · 수량 · 금액 · 건수 0 ──
  'PLANNED_ORDERS_MISSED': AlertText(
    '계획한 주문 일부가 나가지 못했습니다',
    '정해진 기간 안에 계획한 만큼 사거나 팔지 못했거나, 주문이 증권사에 전달되지 않았습니다. 같은 종목을 두 번 사지 않도록 앱이 이 주문을 다시 내지는 않습니다. 남은 차이는 다음 월말 계획에서 맞춥니다.',
    '지금 따로 할 일은 없습니다. 어떤 주문인지는 일지에서 볼 수 있습니다.',
    AppRoutes.journalTimeline,
  ),
  // ── 🆕 미결 644 ⓐ 운영 권한 없음 1(계약 v1.66 · 01 §74 · 13 §8 R458) — 다른 기기가 쥠 · 이 기기 자격 없음 · 세대 다름(봉인), 셋 다 할 일이
  //    같다(기기 화면에서 확인) → 한 글 · 연결 · 로그인이 풀린 것은 `VIEWER_COMMAND_PULL_BLOCKED` · 🔴 기기 id · 이름 · 숫자 0 ──
  'OPERATOR_LEASE_REFUSED': AlertText(
    '이 폰에 운영 권한이 없어 주문을 내지 않습니다',
    '서버가 이 폰의 운영 권한을 인정하지 않습니다. 운영을 다른 폰으로 옮겼거나, 서버에서 이 폰의 등록이 풀렸을 수 있습니다. 운영 권한이 돌아올 때까지 이 폰은 주문을 내지 않고, 조회 기기에서 보낸 요청도 받지 않습니다.',
    '운영을 다른 폰으로 옮긴 뒤라면 이 폰에서는 앱을 더 쓰지 않으셔도 됩니다. 옮긴 적이 없다면 기기·접근 화면에서 이 폰의 운영 권한 상태를 확인하세요.',
    AppRoutes.settingsDevices,
  ),
};

/// 코드의 글자 — 🔴 모르는 코드 = [ArgumentError](지어내지 않는다).
AlertText alertTextOf(String code) {
  final AlertText? t = kAlertTexts[code];
  if (t == null) throw ArgumentError.value(code, 'code', '문구 사전에 없는 알림 코드');
  return t;
}

/// 센터 기간(R69 I2 — 한국 날 기준 오늘 포함).
const int kAlertWindowDays = 7;

/// 빈 센터 문장(R69 I4 · 픽스처 `alert_center_empty`).
const String kAlertEmptyLabel = '새 알림이 없습니다. 이상이 생기면 바로 알립니다.';

/// 상세 없음 문장(R69 I4 · 픽스처 `alert_detail_missing`).
const String kAlertMissingLabel = '이 알림은 더 이상 없습니다. 알림 센터에서 최근 알림을 확인하세요.';

/// 저장된 알림 한 건(+ 확인 · 사다리 단계).
class StoredAlert {
  /// 알림을 만든다.
  const StoredAlert({
    required this.alertId,
    required this.code,
    required this.level,
    required this.raisedAtUtc,
    this.ackedAtUtc,
    this.escalationSteps = 0,
    this.deepLink,
  });

  /// id · 코드.
  final String alertId, code;

  /// 🆕 E11q-q6c(R240 · 02 §3-10 · K45) — 이 알림의 목적지(null = 문구 사전의 링크). 저장소가 붙인다:
  /// `SELF_AUDIT_DUE` = 지금 서 있는 실사 표식의 그 달 · 그 계좌 `L-3`.
  final String? deepLink;

  /// 등급(저장 값).
  final AlertLevel level;

  /// 발생 시각.
  final DateTime raisedAtUtc;

  /// 확인 시각(null = 미확인).
  final DateTime? ackedAtUtc;

  /// 적힌 사다리 단계 수(0~2).
  final int escalationSteps;
}

/// `AckState`(R69 I7) — 사다리가 걸린 P0 만 · 아니면 null.
AckState? ackStateOf(StoredAlert a) {
  if (!alertHasLadder(a.code)) return null;
  final bool acked = a.ackedAtUtc != null;
  final String label = acked
      ? '수신 확인함'
      : switch (a.escalationSteps) {
          0 => '수신 확인 전',
          1 => '수신 확인 전 · 백업 채널로 보냈습니다',
          _ => '수신 확인 전 · 반복 알람을 울렸습니다',
        };
  return AckState(
    acked: acked,
    ackedAt: a.ackedAtUtc,
    stateLabel: label,
    escalationStep: a.escalationSteps,
  );
}

/// 알림 한 건의 VM(R69 I6).
AlertItem alertItemOf(StoredAlert a) {
  final AlertText t = alertTextOf(a.code);
  return AlertItem(
    alertId: a.alertId,
    level: a.level,
    raisedAt: a.raisedAtUtc,
    code: a.code,
    title: t.title,
    bodyText: t.body,
    actionLine: t.action,
    groupedCount: 1,
    deepLink: a.deepLink ?? t.deepLink,
    ack: ackStateOf(a),
    raisedAtText: kstMinuteText(a.raisedAtUtc).substring(11),
    detailDeepLink: AppRoutes.alertDetail.replaceFirst(':alertId', a.alertId),
  );
}

String _windowStart(DateTime nowUtc) {
  final String today = kstDateText(nowUtc);
  final DateTime d = DateTime.utc(
    int.parse(today.substring(0, 4)),
    int.parse(today.substring(5, 7)),
    int.parse(today.substring(8, 10)),
  ).subtract(const Duration(days: kAlertWindowDays - 1));
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

int _recentFirst(StoredAlert a, StoredAlert b) {
  final int t = b.raisedAtUtc.compareTo(a.raisedAtUtc);
  return t != 0 ? t : a.alertId.compareTo(b.alertId);
}

class _Visible {
  _Visible(Iterable<StoredAlert> rows, DateTime nowUtc) {
    final String start = _windowStart(nowUtc);
    bool inWindow(StoredAlert a) =>
        kstDateText(a.raisedAtUtc).compareTo(start) >= 0;
    final List<StoredAlert> unacked = <StoredAlert>[], acked = <StoredAlert>[];
    for (final StoredAlert a in rows) {
      if (a.level == AlertLevel.p0) {
        if (a.ackedAtUtc == null) {
          unacked.add(a);
        } else if (inWindow(a)) {
          acked.add(a);
        }
      } else if (inWindow(a)) {
        (a.level == AlertLevel.p1 ? p1 : p2).add(a);
      }
    }
    pinned = <StoredAlert>[
      ...unacked..sort(_recentFirst),
      ...acked..sort(_recentFirst),
    ];
    p1.sort(_recentFirst);
    p2.sort(_recentFirst);
  }

  late final List<StoredAlert> pinned;
  final List<StoredAlert> p1 = <StoredAlert>[], p2 = <StoredAlert>[];

  Iterable<StoredAlert> get all => <StoredAlert>[...pinned, ...p1, ...p2];
}

/// 알림 기준(R69 I8).
AsOf alertAsOf(DateTime nowUtc) {
  final String day = kstDateText(nowUtc);
  return AsOf(
    observedAt: nowUtc.toUtc(),
    tradeDate: TradeDate(day),
    source: AsOfSource.localSqlite,
    staleAfter: kReconStaleAfter,
    label: '알림 기준 $day',
  );
}

/// 인박스(R69 I5) — 고정 P0 → P1 → P2 · [min] = 그 등급까지.
List<AlertItem> alertInboxOf({
  required Iterable<StoredAlert> rows,
  required DateTime nowUtc,
  AlertLevel? min,
}) => <AlertItem>[
  for (final StoredAlert a in _Visible(rows, nowUtc).all)
    if (min == null || a.level.index <= min.index) alertItemOf(a),
];

/// 센터(R69 I2 · I3 · I4).
AlertCenterVm alertCenterOf({
  required Iterable<StoredAlert> rows,
  required DateTime nowUtc,
  required bool p0Only,
}) {
  final _Visible v = _Visible(rows, nowUtc);
  final String today = kstDateText(nowUtc);
  final List<AlertSection> sections = <AlertSection>[];
  if (!p0Only) {
    final Set<String> days = <String>{
      for (final StoredAlert a in <StoredAlert>[...v.p1, ...v.p2])
        kstDateText(a.raisedAtUtc),
    };
    for (final String day
        in days.toList()..sort((String a, String b) => b.compareTo(a))) {
      final List<AlertItem> rows1 = <AlertItem>[
        for (final StoredAlert a in v.p1)
          if (kstDateText(a.raisedAtUtc) == day) alertItemOf(a),
      ];
      final List<AlertItem> rows2 = <AlertItem>[
        for (final StoredAlert a in v.p2)
          if (kstDateText(a.raisedAtUtc) == day) alertItemOf(a),
      ];
      sections.add(
        AlertSection(
          headerText: day == today ? '오늘' : day,
          rows: rows1,
          digestLabel: rows2.isEmpty ? null : 'P2 ${rows2.length}건',
          digestRows: rows2,
        ),
      );
    }
  }
  final List<AlertItem> pinned = <AlertItem>[
    for (final StoredAlert a in v.pinned) alertItemOf(a),
  ];
  return AlertCenterVm(
    asOf: alertAsOf(nowUtc),
    pinned: pinned,
    sections: sections,
    emptyLabel: pinned.isEmpty && sections.isEmpty ? kAlertEmptyLabel : null,
  );
}

/// 상세(R69 I4) — 센터 · 인박스에 보이는 알림만 · 아니면 없음 문장.
AlertDetailVm alertDetailOf({
  required Iterable<StoredAlert> rows,
  required DateTime nowUtc,
  required String alertId,
}) {
  for (final StoredAlert a in _Visible(rows, nowUtc).all) {
    if (a.alertId == alertId) {
      return AlertDetailVm(asOf: alertAsOf(nowUtc), item: alertItemOf(a));
    }
  }
  return AlertDetailVm(
    asOf: alertAsOf(nowUtc),
    missingLabel: kAlertMissingLabel,
  );
}
