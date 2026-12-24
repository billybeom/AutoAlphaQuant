// X1 기기 이전 화면 VM 생산 · 결과 글자(E16j-b · 01 §42 K264~K281 · 미결 218 ⓐ · 표본 `x1/*`).
//
// 🔴 글자 = 엔진(표본 문장에서 «(합성)»만 뺀 것) · 표본에 없는 막힘 문장 = 무엇이 없어서 막혔는지 사실만.
// 🔴 수치 새로 정함 0 — 관찰 n/m = 게이트 판정(`migrationGateOf`) 글자 · 감시 창 = 열린 시각만(넘김 시간 0) · 티켓 = 만료 절대 시각.
// 🔴 옛 폰 진행 = [kX1PlanOpenThrough](3단계 «대사 0»)까지만 연다 — 4단계(체크섬 백업)가 끝나면 그만두기 길이 사라지고(저널 R117 B4 ·
//    DEMOTED 앞 FAILED 만) 5단계 DEMOTED = 되돌릴 수 없는 점인데 그 뒤 길(새 폰이 백업 바이트를 받는 곳 D9 · RETIRED 서명 E11k ·
//    티켓 논스 ↔ `lease_claim` 미결 218 ⓕ)이 아직 없다 → 4단계 행 = 막힘 문장 + 그만두기만.
// 🔴 새 폰 받기 = 복원 원천(D9) 전 = 막힘 문장 VM(시작 동작 · 슬롯 0).
// 🆕 E16t3c(R244) — 새 폰 비상 앞쪽이 열렸다: 시작 전 = 복구 코드 자리 + `x1EmergencyStart{}`(표본 `recovery_emergency_start`) ·
//    시작 뒤(복원 전) = 펜싱 대기 카드(REVOKED 서버 시각 + 펜싱 설정 · 신뢰 시각) + 재발급 6행(표본 `recovery_emergency_fencing` ·
//    시크릿 자리 = 남은 시크릿 항목 하나씩 · 같은 슬롯 이름이라 행이 둘이면 값이 어느 행 것인지 모른다) · 펜싱 통과 ∧ 재발급 끝 =
//    복원 막힘 문장(새 폰이 백업 바이트를 받을 곳 D9 전). 이 폰에 live 원장이 있으면 시작 0(`X1_LIVE_EXISTS`).
// 🔴 동작 = 엔진이 완성한 `SafetyActionCall`(args 의 `run_id` = 저널) · 잠김 · 끝 = 동작 · 슬롯 0.

import 'package:domain_contracts/domain_contracts.dart';

import '../onboarding/credential_list.dart' show LiveCredentialTexts;
import '../ops/ledger_views.dart' show kstDateText, kstMinuteText;
import 'backup_manifest.dart' show BackupManifest;
import 'fencing.dart' show FencingConfig, FencingVerdict, fencingVerdictOf;
import 'gap_rebuild.dart' show GapViolation, GapViolationKind;
import 'migration_gate.dart' show MigrationGateState, MigrationGateVerdict;
import 'migration_plan.dart'
    show
        MigrationKind,
        PlanAborted,
        PlanComplete,
        PlanEnter,
        PlanNext,
        PlanProgress,
        PlanResume,
        PlanStep,
        PlanStepFacts,
        planNextOf,
        planStepBlockCode;
import 'recovery_steps.dart' show RecoveryStep;
import 'reissue_checklist.dart' show ReissueChecklist, ReissueItem;
import 'x1_emergency.dart' show X1EmergencyFacts;
import 'x1_emergency_restore_codes.dart'
    show X1EmergencyRestoreCodes, kX1EmergencyRestoreOpen;

/// 🔴 옛 폰에서 지금 열린 마지막 단계(그 뒤 = 막힘 행 · 동작 = 그만두기만).
///
/// 여는 조건(미결 218 ⓑ ⓔ ⓕ) — 새 폰 백업 바이트 원천(D9) · RETIRED 서명(E11k) · 티켓 논스 ↔ `lease_claim`이 생긴 뒤 한꺼번에
/// [PlanStep.ticketIssued] 로 올린다(4단계만 따로 열면 되돌릴 수 없는 점 앞에서 멈출 길이 없다).
const PlanStep kX1PlanOpenThrough = PlanStep.reconZero;

/// [step] 을 이 앱에서 진행할 수 있나.
bool x1PlanStepOpen(PlanStep step) => step.index <= kX1PlanOpenThrough.index;

/// 이전 화면 기준 유효 시간(표본 26시간).
const Duration kX1ScreenStaleAfter = Duration(hours: 26);

/// X1 화면 글자(엔진 · 표본 `x1/*` 에서 «(합성)»만 뺀 것 + 막힘 문장).
abstract final class X1ScreenTexts {
  // ── 옛 폰 ──
  /// 시작 전 머리.
  static const String d03Headline = '이전을 시작하기 전에 긴급 정지 카드를 한 번 확인하세요';

  /// 시작 버튼.
  static const String start = '확인했습니다. 이전 시작';

  /// 모의 거부.
  static const String liveOnly = '모의투자 중에는 기기 이전을 하지 않습니다. 새 폰에서 새로 시작하세요.';

  /// 안내 모드 hold.
  static const String advisoryPending = '투자 안내 모드의 기기 이전은 아직 준비 중입니다';

  /// 저널 깨짐.
  static const String journalBroken =
      '이전 기록을 읽을 수 없습니다. 이 폰에서는 이전을 더 진행하지 않습니다.';

  /// 기기 id 없음.
  static const String noDevice = '이 기기를 확인하지 못해 기기 이전을 할 수 없습니다';

  /// 진행 중.
  static const String inProgress = '이전 중입니다. 다음 단계를 진행하세요.';

  /// 강등 뒤.
  static const String demoted = '이 폰은 운영 권한을 내려놓았습니다. 남은 단계를 마치세요.';

  /// 열린 단계를 다 마쳤다.
  static const String closedHeadline = '4단계부터는 아직 쓸 수 없습니다. 여기서 이전을 그만두세요.';

  /// 4단계 이후 막힘 줄.
  static const String closedLine =
      '검증 백업을 마치면 그만둘 수 없는데, 그다음 단계(운영 권한 내려놓기, 사용 종료 서명, 이전 QR 발급, 새 폰에서 백업 받기)가 아직 준비되지 않았습니다';

  /// 끝(티켓).
  static const String complete = '새 폰에서 이 QR을 읽으세요';

  /// 티켓 카드 머리.
  static const String ticketHeadline = '이전 QR';

  /// 티켓 만료(절대 시각).
  static String ticketExpires(String hhmm) => '$hhmm까지 유효';

  /// 티켓 줄.
  static String ticketLine(String backupDay, String chain8) =>
      '백업 $backupDay · 확인값 $chain8';

  // 🆕 D9f2c(R355 · 01 §8 미결 374 ⓑ ⓕ) — 넘김 QR 칸(운영 앱 플랫폼 칸 · 표본 없음 = 사실 문장 · 🔴 QR 에 실린 글자는 어디에도 싣지 않는다).
  /// QR 그림 읽어 주기 이름(실린 글자가 아니다).
  static const String ticketQrLabel = '이전 QR';

  /// 재발급 버튼(같은 `device_retire` · 새 논스 · 만료를 덮는다).
  static const String ticketReissueButton = 'QR 다시 받기';

  /// 이 폰 메모리에 티켓이 없다(앱을 다시 열었다 — 🔴 티켓은 원장 · 금고에 남기지 않는다).
  static const String ticketNotHeld = 'QR은 앱을 다시 열면 사라집니다. «QR 다시 받기»를 누르세요.';

  /// 만료(이 폰 시각으로 가린다 · 판정 = 서버).
  static const String ticketExpired = 'QR 유효 시간이 지났습니다. «QR 다시 받기»를 누르세요.';

  /// 재발급 접수.
  static const String ticketReissued = '새 QR을 받았습니다. 새 폰에서 이 QR을 읽으세요.';

  /// 재발급이 끝나지 않음(던짐 — 서버에 닿았는지 모른다 · 다시 = 새 논스).
  static const String ticketReissueUnfinished =
      'QR을 다시 받지 못했습니다. 연결을 확인하고 다시 누르세요.';

  /// 단계 이름(차례 = [PlanStep]).
  static const List<String> planStepNames = <String>[
    '주문 멈춤',
    '미체결 정리',
    '잔고 대조 0',
    '백업 · 확인값',
    '강등',
    '키 삭제',
    '사용 종료 서명',
    '서비스 종료',
    '이전 QR 발급',
  ];

  /// 단계 제목.
  static String stepTitle(int n, String name) => '$n $name';

  /// 끝.
  static const String stateDone = '끝';

  /// 막힘.
  static const String stateBlocked = '막힘';

  /// 대기.
  static const String stateWaiting = '대기';

  /// 차례.
  static const String stateTurn = '차례';

  /// 실패.
  static const String stateFailed = '실패';

  /// DEMOTED 줄.
  static const String noReturn = '여기부터 되돌릴 수 없습니다';

  /// 단계 진행 버튼.
  static const String stepRun = '이 단계 진행';

  /// 그만두기 버튼.
  static const String abort = '이전 그만두기';

  /// 미체결 머리.
  static const String openOrdersHeadline = '미체결 주문이 남아 있습니다';

  /// 미체결 줄.
  static String openOrdersLine(int n) => '미체결 $n건: 체결 또는 취소를 기다립니다';

  /// UNKNOWN 머리.
  static const String unknownOrdersHeadline = '체결됐는지 모르는 주문이 남아 있습니다';

  /// UNKNOWN 줄.
  static String unknownOrdersLine(int n) => '확인 중 주문 $n건: 결과가 정해지기를 기다립니다';

  /// 대사 머리.
  static const String reconHeadline = '증권사 잔고와 장부가 맞지 않습니다';

  /// 대사 줄.
  static const String reconLine = '잔고 차이가 해결되기를 기다립니다';

  /// 감시 창(열린 시각만).
  static String window(String openedMinute) =>
      '감시 일시정지: $openedMinute부터 · 시간을 넘기면 알림';

  /// D6 유예 경고.
  static const String graceLine = '정해진 시간 안에 새 폰 복원을 마치세요';

  /// 기준 글자.
  static String asOf(String minute) => '이전 기준 $minute';

  /// 신뢰 시각 모름(거부 · 펜싱 줄).
  static const String trustedUnknownLine =
      '정확한 시각을 확인하지 못했습니다. 인터넷에 연결한 뒤 다시 하세요.';

  // ── 새 폰 ──
  /// 계획 갈래.
  static const String planKind = '계획 이전';

  /// 비상 갈래.
  static const String emergencyKind = '비상 이전';

  /// 받기 막힘 머리.
  static const String planBlocked = '새 폰에서 받는 기능은 아직 준비 중입니다';

  /// 받기 막힘 고지.
  static const String planBlockedNotice =
      '기존 폰의 백업을 이 폰으로 받는 기능은 아직 없습니다. 백업을 올릴 곳이 정해지면 열립니다.';

  /// 🆕 D9f2a(R344) — 받기 준비 머리(받기 칸이 있을 때만 · 표본 없음 = 사실 문장).
  static const String planReceive = '기존 폰 화면에 뜬 이전 QR을 이 폰으로 읽으세요';

  /// 🆕 D9f2a(R344) — 받기 준비 고지.
  static const String planReceiveNotice =
      'QR을 읽으면 기존 폰의 백업을 받아 확인하고, 이 폰이 운영을 넘겨받습니다. 그 뒤로는 기존 폰에서 주문할 수 없습니다.';

  /// 🆕 D9f2b2a(R348 · 01 §8 미결 374 ⓔ) — 받다 꺼짐 머리(이 폰 받기가 클레임 앞까지 갔고 놓은 live 는 있는데 복구 행 0 · 표본 없음 =
  /// 사실 문장).
  static const String planReceiveInterrupted =
      '복구를 시작하기 전에 받기가 멈췄습니다. 이 폰에 받은 장부로는 이어서 진행할 수 없습니다.';

  /// 🆕 D9f2b2a(R348) — 받다 꺼짐 고지 · 🔴 «앱 데이터를 지우고 같은 QR» 은 안 된다(기기 id 가 앱 데이터와 함께 지워져 새 id 가 된다 →
  /// 서버 «같은 기기» 갈래 0 → 리스는 지우기 전 이 폰 id 가 쥔 채) → 비상 이전(종이 복구 코드 · 옛 폰이 올린 백업).
  static const String planReceiveInterruptedNotice =
      '앱 데이터를 지운 뒤 «기존 계정에서 다시 시작» → «잃어버렸어요: 비상 이전»에서 종이에 적어 둔 복구 '
      '코드로 이어서 진행하세요. 기존 폰이 올린 백업은 그대로 있습니다.';

  // 🆕 D9f2b2b(R349 · 01 §8 미결 374 ⓒ · 307) — 받기 스캔 칸(운영 앱 플랫폼 칸 · 표본 없음 = 사실 문장 · 🔴 QR 글자는 어디에도 싣지 않는다).
  /// 스캔 버튼.
  static const String scanButton = '이전 QR 읽기';

  /// 스캔을 그만둠(받은 것 · 바뀐 것 0).
  static const String scanCanceled = 'QR 읽기를 그만두었습니다. 바뀐 내용은 없습니다.';

  /// 스캐너를 열 수 없음(Google Play 서비스 · 처음 = 읽기 도구를 내려받는 중일 수 있다 · 바뀐 것 0).
  static const String scanUnavailable =
      'QR 읽기 도구를 열 수 없습니다. Google Play 서비스가 준비되면(처음이면 잠시 뒤) 다시 누르세요.';

  /// 307 — 이 폰에 GitHub 저장소 연결이 없다(받기 전 먼저 · o_08 과 같은 칸).
  static const String receiveGithubFirst =
      '먼저 이 폰에 기존 폰과 같은 GitHub 데이터 저장소를 연결하세요. 저장소 이름과 새로 만든 Fine-grained 토큰을 붙여 넣고 «연결 확인»을 누르세요.';

  /// 307 — 연결 확인 버튼(o_08 과 같은 글자).
  static const String receiveGithubConnectButton = '연결 확인';

  /// 받기 막힘 — 이 폰에 저장소 연결 없음(서버 · 원장 바뀐 것 0).
  static const String receiveNoGithub =
      'GitHub 저장소 연결이 없어 받지 않았습니다. 위 칸에서 먼저 연결하세요.';

  /// 받기 막힘 — 클레임 앞 표식을 쓸 수 없음(클레임 0 · 서버 · 원장 바뀐 것 0).
  static const String receiveMarkerFailed =
      '이 폰에 기록을 남길 수 없어 받지 않았습니다. 서버와 장부는 바뀌지 않았습니다. 저장 공간을 확인하고 QR을 다시 읽으세요.';

  /// 받기가 끝나지 않음(그 밖의 오류 — 클레임 뒤일 수 있다 · 같은 QR = 서버 «같은 기기» 갈래로 이어진다).
  static const String receiveUnfinished =
      '받기가 끝나지 않았습니다. 기존 폰 화면을 그대로 두고 같은 QR을 다시 읽으세요.';

  /// 비상 막힘 머리.
  static const String emergencyBlocked = '비상 복구는 아직 준비 중입니다';

  /// 비상 막힘 고지(🆕 E16t3c — 시작 조립이 없을 때만 · 기기 id · Supabase 연결 원천 0).
  static const String emergencyBlockedNotice =
      '이 폰에는 비상 복구에 필요한 기기 정보나 Supabase 연결이 없습니다';

  // 🆕 E16t3c — 비상 앞쪽(표본 `recovery_emergency_start` · `recovery_emergency_fencing` 에서 «(합성)»만 뺀 것 + 막힘 사실 문장).
  /// 비상 시작 전 머리.
  static const String emergencyStart = '기존 폰을 잃어버렸을 때의 복구입니다. 복구 코드를 붙여 넣으세요.';

  /// 비상 시작 버튼.
  static const String emergencyStartButton = '비상 복구 시작';

  /// 비상 시작 전 고지.
  static const String emergencyStartNotice = '시작하면 기존 폰에서는 주문할 수 없습니다';

  /// 펜싱 대기 · 재발급 남음 머리.
  static const String emergencyFencing = '기존 폰의 권한이 끝나기를 기다리는 동안 키를 다시 받으세요';

  /// 펜싱 대기 · 재발급 끝 머리.
  static const String emergencyFencingOnly = '기존 폰 권한이 끝나기를 기다립니다';

  /// 펜싱 통과 · 재발급 남음 머리.
  static const String emergencyReissue = '남은 키를 다시 받으세요';

  /// 펜싱 통과 · 재발급 끝 · 복원 막힘 머리.
  static const String emergencyRestoreBlocked = '복원은 아직 준비 중입니다';

  // 🆕 D9g3(설계 13 §8 R364 DG3 · DG4 · 표본 없음 = 사실 문장 · 하십시오체 · 줄표 0).
  /// 펜싱 통과 · 재발급 끝 · 문 열림 · 복원 조립 있음 머리.
  static const String emergencyRestoreTurn = '이제 확인된 백업으로 복원하면 됩니다';

  /// 복원 차례 고지.
  static const String emergencyRestoreNotice =
      '백업 저장소에서 가장 최근 백업을 받아 네 가지를 확인한 뒤 이 폰에 복원합니다. 이 폰에 손상된 장부가 '
      '있으면 지우지 않고 따로 옮겨 둡니다.';

  /// 문 열림 · 복원 조립 없음 머리(기기 id · 펜싱 설정 · 저장소 이름 · 금고 중 없는 것이 있다).
  static const String emergencyRestoreUnassembled = '복원하려면 백업 저장소 연결이 필요합니다';

  /// 펜싱 카드 머리(대기).
  static const String fencingHeadline = '기존 폰 권한 만료 대기';

  /// 펜싱 카드 머리(통과).
  static const String fencingPassedHeadline = '기존 폰 권한이 끝났습니다';

  /// 펜싱 끝 절대 시각(«MM-dd HH:mm 부터»).
  static String fencingEnds(String monthMinute) => '$monthMinute부터';

  /// 펜싱 대기 줄.
  static const String fencingLine = '그 전에는 복원을 시작하지 않습니다';

  /// 펜싱 설정 없음 줄.
  static const String fencingConfigMissing =
      '운영 설정을 읽지 못해 권한이 언제 끝나는지 계산할 수 없습니다';

  /// 재발급 상태 — 받음.
  static const String reissueDone = '받음';

  /// 재발급 상태 — 남음.
  static const String reissueRemaining = '남음';

  /// 🆕 R377(미결 446) — 기록한 뒤 이 폰 금고 값이 바뀌었다(다시 기록할 차례 · 하십시오체 · 줄표 0).
  static const String reissueChanged = '저장된 값이 바뀜';

  /// 재발급 상태 — 해당 없음.
  static const String reissueNotApplicable = '해당 없음';

  /// 재발급 기록 버튼.
  static const String reissueRecord = '새 값 기록';

  // 🆕 E16t3c — 조립 앱 슬롯 칸 글자(복구 코드 `SECRET_X1_RECOVERY_CODE` · 재발급 `SECRET_X1_REISSUE`).
  /// 옛 종이 코드 칸 이름.
  static const String oldCodeLabel = '예전 종이의 복구 코드';

  /// 새 카드 머리(서버가 회수와 같은 트랜잭션에서 옛 해시를 새 해시로 바꾼다).
  static const String newCardHeadline = '새 복구 카드입니다. 시작하면 예전 코드 대신 이 코드를 씁니다.';

  /// 새 카드 확인 칸 이름.
  static const String newCardInputLabel = '새 종이에 적은 복구 코드';

  /// 새 카드 확인 버튼.
  static const String newCardConfirmButton = '새 카드 확인';

  /// 새 카드 확인됨.
  static const String newCardConfirmed = '새 복구 카드를 확인했습니다';

  // 🆕 R367(미결 439) — 재발급 칸 = 확인을 통과한 새 값을 이 폰 금고에 먼저 넣고, 기록은 금고 값의 지문으로 한다(하십시오체 · 줄표 0).
  /// 재발급 칸 안내([item] = 지금 차례).
  static String reissueStoreGuide(ReissueItem item) {
    final String what = switch (item) {
      ReissueItem.kisAppKey => '실전 위탁 계좌의 새 앱키, 시크릿, 계좌번호를',
      ReissueItem.watchdogPingKey => 'healthchecks.io의 API 키와 새로 만든 핑 키를',
      ReissueItem.githubPat => '백업 저장소 이름과 새로 만든 토큰을',
      ReissueItem.messengerToken ||
      ReissueItem.supabaseSession ||
      ReissueItem.googleAccess => '새로 받은 값을',
    };
    return '$what 붙여 넣고 «$reissueStoreButton»을 누르세요. 확인을 통과한 값만 이 폰의 보안 '
        '저장소에 저장합니다.';
  }

  /// 재발급 칸 버튼.
  static const String reissueStoreButton = '확인하고 저장';

  /// 새 값이 이미 금고에 있다(기록할 차례).
  static const String reissueStored =
      '새 값이 이 폰의 보안 저장소에 있습니다. «$reissueRecord»을 누르세요.';

  /// 칸이 덜 찼다(망 0 · 저장 0).
  static const String reissueIncomplete = '빈 칸이 있습니다. 새로 받은 값을 모두 붙여 넣으세요.';

  /// 확인이 끝나지 않았다(그 밖의 오류).
  static const String reissueUnfinished = '확인을 끝내지 못했습니다. 다시 하세요.';

  /// 복원 카드 머리.
  static const String restored = '백업을 복원했습니다';

  /// 복원 카드 줄.
  static String restoreLine(BackupManifest m) =>
      '백업 ${m.authoredDate} · 장부 버전 ${m.schemaVersion} · 확인값 버전 ${m.hashFormatVersion} · 운영 번호 ${m.operatorEpoch}';

  /// RECOVERY_FULL 머리.
  static const String recoveryFull =
      '멈춘 기간이 너무 길어 기록을 이어 붙일 수 없습니다. 현재 잔고를 넘겨받아 새로 시작합니다.';

  /// RECOVERY_FULL 링크.
  static const String restart = '현재 잔고로 새로 시작하기';

  /// 새 폰 단계 이름(차례 = [RecoveryStep]).
  static const List<String> recoveryStepNames = <String>[
    '복원',
    '빈 기간 다시 계산',
    '계산 자가 검사',
    '확인 목록',
    '생체 인증',
  ];

  /// 갭 재구성 막힘 머리.
  static const String gapBlocked = '빈 기간 다시 계산은 아직 준비 중입니다';

  /// 갭 재구성 막힘 줄.
  static const String gapBlockedLine = '멈춘 동안의 체결 내역을 증권사에서 받아 오는 기능이 아직 없습니다';

  /// 🆕 R407(375 ⓐ) — 갭 재구성 차례 머리.
  static const String gapTurnHeadline = '빈 기간을 다시 계산합니다';

  /// 🆕 R407 — 갭 재구성 차례 줄.
  static const String gapTurnLine =
      '멈춘 동안의 체결 내역을 증권사에서 받아 장부에 더합니다. 주문은 내지 않습니다.';

  /// 🆕 R412(01 §69 K550 · 미결 531) — 증권사 키 화면 링크(표본 `x1/recovery_keys_missing`).
  static const String keysLink = '증권사 키 넣기 · 확인';

  /// 🆕 R412(K551) — 증권사 키 없음 머리.
  static const String gapKeysHeadline = '증권사 키를 먼저 넣어 주세요';

  /// 🆕 R412(K551) — 없는 키 이름 줄(이름 = 증권사 키 화면의 카드 제목 그대로 · 차례 = 그 화면의 카드 차례).
  static String gapKeysLine(Set<String> missing) =>
      '이 폰에 아직 없는 증권사 키: ${<String>[for (final String k in _liveKeyOrder)
        if (missing.contains(k)) LiveCredentialTexts.kindLabel(k)].join(', ')}';

  static const List<String> _liveKeyOrder = <String>[
    CredentialKindCodes.kisLive,
    CredentialKindCodes.kisIsa,
    CredentialKindCodes.kisPension,
  ];

  /// 🆕 R412(K551) — 할 일 줄.
  static const String gapKeysActionLine =
      '위의 «$keysLink»에서 넣고 확인까지 마치면 여기서 이어집니다.';

  /// 🆕 R407 — 갭 재구성 어긋남 머리(표본 `x1/recovery_gap_violation` 에서 «(합성)»만 뺀 것).
  static const String gapViolationHeadline = '공백 동안의 체결이 맞지 않습니다';

  /// 🆕 R407 — 갭 재구성 어긋남 종목 줄.
  static String gapViolationLine(GapViolation v) => switch (v.kind) {
    GapViolationKind.oversold => '${v.symbol}: 가진 것보다 많이 판 기록이 있습니다',
    GapViolationKind.mismatch =>
      '${v.symbol}: 다시 계산하면 ${v.ledgerAfter ?? 0}주인데 증권사에는 ${v.broker ?? 0}주가 있습니다',
    GapViolationKind.unmapped => '${v.symbol}: 어느 전략의 종목인지 알 수 없습니다',
  };

  /// 골든 실행기 없음 줄.
  static const String goldenAbsentLine = '이 폰에서 계산 자가 검사를 할 수 없습니다';

  /// 골든 실패 줄.
  static const String goldenFailedLine = '계산 자가 검사에 실패했습니다. 다시 해 볼 수 있습니다.';

  /// 관찰 머리.
  static const String observingHeadline = '실거래 재개 전 관찰 중입니다';

  /// 생체 머리.
  static const String biometricHeadline = '마지막으로 생체 인증을 합니다';

  /// 체크리스트 머리.
  static const String checklistHeadline = '관찰을 마쳤습니다. 확인 목록을 봅니다.';

  /// 골든 아직 머리.
  static const String goldenNotRunHeadline = '계산 자가 검사를 합니다';

  /// 골든 실패 머리.
  static const String goldenFailedHeadline = '계산 자가 검사에 실패했습니다';

  /// 게이트 통과 머리.
  static const String passedHeadline = '실거래를 다시 시작할 조건을 모두 채웠습니다';

  /// 게이트 상태 글자.
  static String gateStateLabel(MigrationGateState s) => switch (s) {
    MigrationGateState.blocked => '막힘',
    MigrationGateState.observing => '관찰 중',
    MigrationGateState.awaitingApproval => '승인 대기',
    MigrationGateState.passed => '통과',
  };

  /// 관찰 n/m.
  static String observe(int n, int m) => '$n/$m 거래일';

  /// 게이트 왜.
  static String gateWhy(String? code) => switch (code) {
    X1GateReasonCodes.goldenNotRun => '계산 자가 검사를 아직 하지 않았습니다',
    X1GateReasonCodes.goldenFailed => '계산 자가 검사에 실패했습니다',
    X1GateReasonCodes.reconNotZero => '증권사 잔고와 장부가 맞지 않습니다',
    X1GateReasonCodes.unknownOrders => '체결됐는지 모르는 주문이 남아 있습니다',
    X1GateReasonCodes.openOrders => '미체결 주문이 남아 있습니다',
    X1GateReasonCodes.observing => '새 폰에서 며칠 동안 주문 없이 지켜봅니다',
    X1GateReasonCodes.checklistPending => '관찰을 마쳤습니다',
    X1GateReasonCodes.biometricPending => '관찰과 확인 목록을 마쳤습니다',
    _ => '실거래를 다시 열 수 있습니다',
  };

  /// 게이트 할 일.
  static String? gateAction(String? code) => switch (code) {
    X1GateReasonCodes.checklistPending => '확인 목록을 보고 확인합니다',
    X1GateReasonCodes.biometricPending => '생체 인증으로 실거래를 다시 엽니다',
    _ => null,
  };

  /// 체크리스트 줄(🔴 발주자 문안 전 — 게이트가 이미 보는 두 사실 · 미결 218 ⓗ).
  static const List<String> checklistLines = <String>[
    '보유 종목이 증권사와 같습니다',
    '미체결 주문이 없습니다',
  ];

  // ── 결과 ──
  /// 접수 글자.
  static String accepted(SafetyActionId id) => switch (id) {
    SafetyActionId.x1PlanStart => '이전을 시작했습니다',
    SafetyActionId.x1PlanStep => '단계를 마쳤습니다',
    SafetyActionId.x1PlanAbort => '이전을 그만뒀습니다',
    SafetyActionId.x1EmergencyStart => '비상 복구를 시작했습니다',
    SafetyActionId.x1ReissueRecord => '새 값을 기록했습니다',
    SafetyActionId.x1RecoveryStep => '복구 단계를 마쳤습니다',
    _ => throw ArgumentError.value(id, 'id', 'X1 동작이 아니다'),
  };

  /// 거부 글자(코드 → 문장 · 모르는 코드 = 일반 문장).
  static String rejected(String code) => switch (code) {
    X1StartResultCodes.liveOnly => '모의투자 중에는 기기 이전을 하지 않습니다',
    X1StartResultCodes.advisoryPending => advisoryPending,
    X1StartResultCodes.d03NotConfirmed => '긴급정지 카드 확인이 없습니다',
    X1StartResultCodes.emergencyNotDeclared => '비상 선언이 확인되지 않았습니다',
    SafetyCommonResultCodes.trustedTimeUnknown => trustedUnknownLine,
    // 🆕 E16t3c — 비상 시작(`lease_revoke` 계약 글자 · 연결 · 인증 · 전송 = 계약 Supabase 사전 글자 그대로).
    LeaseRpcResultCodes.recoveryCodeInvalid => '복구 코드가 맞지 않습니다',
    LeaseRpcResultCodes.recoveryCodeRequired => '새 복구 카드를 종이에 적고 확인한 뒤 시작하세요',
    LeaseRpcResultCodes.deviceNotEligible => '이 기기는 운영 기기로 쓸 수 없습니다',
    LeaseRpcResultCodes.heldByOther => '그사이 다른 요청이 운영 권한을 바꿨습니다. 다시 하세요.',
    SupabaseAuthResultCodes.notSignedIn ||
    SupabaseTimeResultCodes.notConfigured ||
    SupabaseTimeResultCodes.badConfig => 'Supabase 연결과 로그인을 먼저 마치세요',
    SupabaseTimeResultCodes.network ||
    SupabaseTimeResultCodes.server ||
    SupabaseTimeResultCodes.badResponse ||
    SupabaseTimeResultCodes.unauthorized => '서버에 연결하지 못했습니다. 다시 하세요.',
    X1JournalResultCodes.runExists => '이 폰에 끝나지 않은 이전이 있습니다',
    X1JournalResultCodes.stepOutOfOrder => '지금 진행할 단계가 아닙니다',
    X1JournalResultCodes.pastNoReturn => '운영 권한을 내려놓은 뒤에는 되돌릴 수 없습니다',
    X1StepBlockCodes.openOrders => openOrdersHeadline,
    X1StepBlockCodes.unknownOrders => unknownOrdersHeadline,
    X1StepBlockCodes.reconNotZero => reconHeadline,
    X1StepBlockCodes.backupMissing => '검증 백업이 없습니다',
    X1StepBlockCodes.backupChainMismatch => '백업이 지금 기록과 다릅니다',
    X1ReissueResultCodes.keyReused => '예전 키를 다시 쓸 수 없습니다. 새로 발급하세요.',
    X1ReissueResultCodes.notApplicable => '이 계정에서 쓰지 않는 항목입니다',
    X1ReissueResultCodes.duplicate => '이미 받은 항목입니다',
    X1ReissueResultCodes.fingerprintRequired => '새 값이 필요합니다',
    X1ReissueResultCodes.fingerprintUnexpected => '값을 받지 않는 항목입니다',
    X1FencingResultCodes.notStarted => '기존 폰의 권한을 아직 회수하지 않았습니다',
    X1FencingResultCodes.waiting => '기존 폰 권한이 끝나기를 기다립니다',
    X1RecoveryResultCodes.notRestored => '아직 복원하지 않았습니다',
    X1RecoveryResultCodes.epochNotAdvanced => '새 운영 권한이 백업에 적힌 권한보다 최신이 아닙니다',
    X1RestoreResultCodes.liveExists => '이 폰에 이미 실전 기록이 있습니다',
    X1OrderSealCodes.inProgress => '빈 기간 다시 계산이 끝나지 않았습니다',
    X1OrderSealCodes.full => recoveryFull,
    // 🆕 R407(375 ⓐ) — 갭 재구성 어긋남(종목 줄 = 복구 화면).
    X1GapViolationCodes.holdingMismatch ||
    X1GapViolationCodes.oversold ||
    X1GapViolationCodes.unmappedStrategy => gapViolationHeadline,
    X1GateReasonCodes.goldenFailed => goldenFailedHeadline,
    BackupResultCodes.rollback => '이 백업은 쓸 수 없습니다',
    SettingsResultCodes.biometricUnavailable => '생체 인증을 쓸 수 없습니다',
    // 🆕 D9f2a(R344) — 새 폰 받기(받기 코드 = [X1ReceiveLocalCodes] · 티켓 클레임 = 계약 리스 글자 · 지점 판정 = 계약 복원 글자).
    X1ReceiveLocalCodes.ticketUnreadable =>
      '이전 QR이 아닙니다. 기존 폰 화면의 QR을 다시 읽으세요.',
    X1ReceiveLocalCodes.ticketBackupMismatch => '올라간 백업이 QR과 맞지 않습니다',
    X1ReceiveLocalCodes.backupFetchFailed => '백업을 받아 오지 못했습니다. 다시 하세요.',
    LeaseHandoverResultCodes.ticketExpired =>
      'QR 유효 시간이 지났습니다. 기존 폰에서 QR을 다시 받으세요.',
    LeaseHandoverResultCodes.ticketInvalid ||
    LeaseHandoverResultCodes.ticketRequired => '이 QR로는 넘겨받을 수 없습니다',
    X1RestoreResultCodes.shaMismatch ||
    X1RestoreResultCodes.manifestMismatch => '받은 백업이 올라간 것과 다릅니다',
    BackupResultCodes.unreadable ||
    BackupResultCodes.sqliteIntegrity ||
    BackupResultCodes.chainInvalid => '받은 백업을 읽을 수 없습니다',
    BackupResultCodes.schemaSkew => '이 앱 버전으로는 이 백업을 열 수 없습니다',
    // 🆕 D9f2c(R355 · 01 §8 미결 381 ⓑ) — 옛 폰 4 · 7 · 9단계 · 재발급 바깥 재료(표본 `x1/x1_plan_step_results` 에서 «(합성)»만 뺀 것).
    X1PlanStepResultCodes.backupPushFailed =>
      '백업을 외부 저장소에 올리지 못했습니다. 만든 백업은 이 폰에 남아 있습니다. 다시 하세요.',
    X1PlanStepResultCodes.backupNotUploaded => '이번 백업이 외부 저장소에 없습니다. 다시 하세요.',
    X1PlanStepResultCodes.backupNotConfirmed => '외부 저장소의 백업이 이 폰의 백업과 다릅니다',
    X1PlanStepResultCodes.retireNotMigrated =>
      '서버에 기기 사용 종료 기능이 아직 없습니다. 서버 업데이트 SQL을 실행한 뒤 다시 하세요.',
    // 🆕 D9g3(R364 DG3) — 비상 복원 코드(🆕 계약 v1.54 등록 · 표본 `x1/x1_emergency_restore_results` · 하십시오체 · 줄표 0).
    X1EmergencyRestoreCodes.closed => emergencyRestoreBlocked,
    X1EmergencyRestoreCodes.reissueIncomplete => '새로 받은 키를 모두 기록한 뒤 복원하세요',
    X1EmergencyRestoreCodes.liveRefused =>
      '이 폰의 장부는 손상된 것이 아니라 앱 버전이 맞지 않아 열리지 않았습니다. 앱을 업데이트하세요.',
    X1EmergencyRestoreCodes.dayStamped => '받은 백업에 이미 오늘 기록이 있습니다. 내일 다시 하세요.',
    X1EmergencyRestoreCodes.reissueNotInVault =>
      '재발급한 새 값이 이 폰의 보안 저장소에 없습니다. 새 값을 넣은 뒤 다시 하세요.',
    _ => '진행하지 않았습니다',
  };
}

/// 🔴 `D-03` 오프라인 긴급정지 카드 한 장(04 §6 · 표본 `m8/emergency_card` 글자 그대로 · 인쇄 = 자리 이름만).
const EmergencyCardVm kX1D03Card = EmergencyCardVm(
  title: '자동매매 긴급 정지 카드',
  steps: <RunbookStep>[
    RunbookStep(orderText: '1.', text: '증권사 앱에 로그인합니다.'),
    RunbookStep(orderText: '2.', text: '자동주문 설정이 켜져 있으면 끕니다.'),
    RunbookStep(orderText: '3.', text: '체결되지 않은 주문을 모두 취소합니다.'),
    RunbookStep(
      orderText: '3-1.',
      text: '가진 종목은 급히 팔지 않아도 됩니다. 멈추기만 해도 충분합니다.',
    ),
    RunbookStep(orderText: '4.', text: '그래도 주문이 나가면 고객센터에 전화해 자동주문 차단을 요청합니다.'),
  ],
  contactLine: '한국투자증권 고객센터 1544-5000 · 이 시스템을 아는 사람의 연락처는 종이에 직접 적어 둡니다.',
  keepOnPaperNotice: '이 카드는 인쇄해서 가족이 아는 곳에 종이로 보관하세요. 계좌번호와 앱키는 이 카드에 없습니다.',
  printSlotId: OpsSlotIds.emergencyCardPrint,
);

AsOf _asOf(DateTime nowUtc) => AsOf(
  observedAt: nowUtc.toUtc(),
  tradeDate: TradeDate(kstDateText(nowUtc)),
  source: AsOfSource.localSqlite,
  staleAfter: kX1ScreenStaleAfter,
  label: X1ScreenTexts.asOf(kstMinuteText(nowUtc)),
);

/// `MM-dd HH:mm`(한국).
String _monthMinute(DateTime utc) => kstMinuteText(utc).substring(5);

/// `HH:mm`(한국).
String _hourMinute(DateTime utc) => kstMinuteText(utc).substring(11);

/// 이전 티켓 표시 재료(🔴 페이로드 0 — 만료 · 백업 날 · 체인만).
class X1TicketFacts {
  /// 만든다.
  const X1TicketFacts({
    required this.expiresAtUtc,
    required this.backupAuthoredDate,
    required this.chainHash,
  });

  /// 만료.
  final DateTime expiresAtUtc;

  /// 백업 날.
  final String backupAuthoredDate;

  /// 체인(64자 — 화면엔 8자만).
  final String chainHash;
}

/// 옛 폰 마법사 재료(엔진 · 저장이 모은다).
class X1PlanWizardFacts {
  /// 만든다.
  const X1PlanWizardFacts({
    required this.runMode,
    required this.operatingMode,
    required this.deviceKnown,
    required this.nowUtc,
    this.journalBroken = false,
    this.runId,
    this.progress,
    this.stepFacts,
    this.windowOpenedAtUtc,
    this.ticket,
    this.lockedLabel,
  });

  /// 이 원장의 실행 모드.
  final RunMode runMode;

  /// 운영 방식.
  final OperatingMode operatingMode;

  /// 기기 id 를 아나(모르면 X1 꺼짐).
  final bool deviceKnown;

  /// 기준 시각(기기 시계 · 표시만).
  final DateTime nowUtc;

  /// 이 기기 이전 저널이 깨졌나.
  final bool journalBroken;

  /// 마지막 이전 id(없음 = null).
  final String? runId;

  /// 마지막 이전 진행(없음 = null).
  final PlanProgress? progress;

  /// 지금 단계 막음 재료(미체결 · UNKNOWN · 대사).
  final PlanStepFacts? stepFacts;

  /// 이 이전이 연 감시 창 열린 시각(열린 창 없음 = null).
  final DateTime? windowOpenedAtUtc;

  /// 티켓(발급 뒤만).
  final X1TicketFacts? ticket;

  /// 잠김 문장(생체 · 리스 · 뷰어).
  final String? lockedLabel;
}

SafetyActionCall _planStep(String runId, PlanStep s) => SafetyActionCall(
  id: SafetyActionId.x1PlanStep,
  args: <String, String>{'run_id': runId, 'step': s.wire},
  label: X1ScreenTexts.stepRun,
);

SafetyActionCall _planAbort(String runId, PlanStep s) => SafetyActionCall(
  id: SafetyActionId.x1PlanAbort,
  args: <String, String>{'run_id': runId, 'step': s.wire},
  label: X1ScreenTexts.abort,
);

/// 지금 단계 막음 줄(사실 = 엔진 · 막음 아님 = 빈 목록).
List<String> _blockLines(String code, PlanStepFacts f) => switch (code) {
  X1StepBlockCodes.openOrders => <String>[
    X1ScreenTexts.openOrdersLine(f.openOrders),
  ],
  X1StepBlockCodes.unknownOrders => <String>[
    X1ScreenTexts.unknownOrdersLine(f.unknownOrders),
  ],
  X1StepBlockCodes.reconNotZero => <String>[X1ScreenTexts.reconLine],
  _ => const <String>[],
};

String _blockHeadline(String code) => switch (code) {
  X1StepBlockCodes.openOrders => X1ScreenTexts.openOrdersHeadline,
  X1StepBlockCodes.unknownOrders => X1ScreenTexts.unknownOrdersHeadline,
  X1StepBlockCodes.reconNotZero => X1ScreenTexts.reconHeadline,
  _ => X1ScreenTexts.rejected(code),
};

X1PlanWizardVm _planEmpty(
  X1PlanWizardFacts f,
  String headline,
  UiLevel level,
  String? code,
) => X1PlanWizardVm(
  headline: headline,
  level: level,
  reasonCode: code,
  rows: const <X1StepRow>[],
  warningLines: const <String>[],
  lockedLabel: f.lockedLabel,
  asOf: _asOf(f.nowUtc),
);

/// 🔴 옛 폰 계획 교체 마법사 VM(`x1Migration`).
///
/// 차례 = 기기 id 없음 → 모의 → 안내 모드 → 저널 깨짐 → 이전 없음 · 중단 = `D-03` 한 장 + 시작 → 단계 9행.
X1PlanWizardVm x1PlanWizardVmOf(X1PlanWizardFacts f) {
  if (!f.deviceKnown) {
    return _planEmpty(f, X1ScreenTexts.noDevice, UiLevel.blocked, null);
  }
  if (f.runMode != RunMode.live) {
    return _planEmpty(
      f,
      X1ScreenTexts.liveOnly,
      UiLevel.info,
      X1StartResultCodes.liveOnly,
    );
  }
  if (f.operatingMode == OperatingMode.advisory) {
    return _planEmpty(
      f,
      X1ScreenTexts.advisoryPending,
      UiLevel.info,
      X1StartResultCodes.advisoryPending,
    );
  }
  if (f.journalBroken) {
    return _planEmpty(
      f,
      X1ScreenTexts.journalBroken,
      UiLevel.blocked,
      X1BootRefusalCodes.journalBroken,
    );
  }
  final PlanProgress? p = f.progress;
  final String? runId = f.runId;
  if (p == null || runId == null || p.failed != null) {
    final bool locked = f.lockedLabel != null;
    return X1PlanWizardVm(
      headline: X1ScreenTexts.d03Headline,
      level: UiLevel.act,
      d03Card: kX1D03Card,
      startAction: locked
          ? null
          : const SafetyActionCall(
              id: SafetyActionId.x1PlanStart,
              args: <String, String>{},
              label: X1ScreenTexts.start,
            ),
      rows: const <X1StepRow>[],
      warningLines: const <String>[],
      lockedLabel: f.lockedLabel,
      asOf: _asOf(f.nowUtc),
    );
  }
  final bool act = f.lockedLabel == null;
  final PlanNext next = planNextOf(p);
  final PlanStep? turn = switch (next) {
    PlanEnter(step: final PlanStep s) => s,
    PlanResume(step: final PlanStep s) => s,
    PlanAborted() || PlanComplete() => null,
  };
  final String? turnBlock = turn == null || !x1PlanStepOpen(turn)
      ? null
      : (f.stepFacts == null ? null : _previewBlock(turn, f.stepFacts!));
  final List<X1StepRow> rows = <X1StepRow>[
    for (final PlanStep s in PlanStep.values)
      _planRow(s, p, runId, turn, turnBlock, f.stepFacts, act),
  ];
  final (String headline, UiLevel level, String? code) = switch (next) {
    PlanComplete() => (X1ScreenTexts.complete, UiLevel.act, null),
    _ when turnBlock != null => (
      _blockHeadline(turnBlock),
      UiLevel.blocked,
      turnBlock,
    ),
    _ when p.pastNoReturn => (X1ScreenTexts.demoted, UiLevel.act, null),
    _ when turn != null && !x1PlanStepOpen(turn) => (
      X1ScreenTexts.closedHeadline,
      UiLevel.blocked,
      null,
    ),
    _ => (X1ScreenTexts.inProgress, UiLevel.act, null),
  };
  final X1TicketFacts? t = p.complete ? f.ticket : null;
  return X1PlanWizardVm(
    headline: headline,
    level: level,
    reasonCode: code,
    rows: rows,
    windowText: f.windowOpenedAtUtc == null
        ? null
        : X1ScreenTexts.window(_monthMinute(f.windowOpenedAtUtc!)),
    warningLines: p.pastNoReturn && !p.complete
        ? const <String>[X1ScreenTexts.graceLine]
        : const <String>[],
    ticket: t == null
        ? null
        : X1TicketCard(
            headline: X1ScreenTexts.ticketHeadline,
            ticketSlotId: act ? X1SlotIds.ticketQrDisplay : null,
            expiresText: X1ScreenTexts.ticketExpires(
              _hourMinute(t.expiresAtUtc),
            ),
            lines: <String>[
              X1ScreenTexts.ticketLine(
                t.backupAuthoredDate,
                t.chainHash.substring(0, 8),
              ),
            ],
          ),
    lockedLabel: f.lockedLabel,
    asOf: _asOf(f.nowUtc),
  );
}

/// 지금 단계를 끝낼 수 있나 미리 본다 — 백업 없음은 막음이 아니다(그 단계가 백업을 만든다).
String? _previewBlock(PlanStep s, PlanStepFacts f) {
  final String? c = planStepBlockCode(s, f);
  return c == X1StepBlockCodes.backupMissing ? null : c;
}

X1StepRow _planRow(
  PlanStep s,
  PlanProgress p,
  String runId,
  PlanStep? turn,
  String? turnBlock,
  PlanStepFacts? facts,
  bool act,
) {
  final String title = X1ScreenTexts.stepTitle(
    s.index + 1,
    X1ScreenTexts.planStepNames[s.index],
  );
  final List<String> noReturn = s == PlanStep.demoted
      ? const <String>[X1ScreenTexts.noReturn]
      : const <String>[];
  if (p.isDone(s)) {
    return X1StepRow(
      code: s.wire,
      title: title,
      stateLabel: X1ScreenTexts.stateDone,
      level: UiLevel.ok,
      lines: noReturn,
      actions: const <SafetyActionCall>[],
    );
  }
  if (s != turn) {
    return X1StepRow(
      code: s.wire,
      title: title,
      stateLabel: X1ScreenTexts.stateWaiting,
      level: UiLevel.info,
      lines: const <String>[],
      actions: const <SafetyActionCall>[],
    );
  }
  final bool mayAbort = act && s.mayFail;
  if (!x1PlanStepOpen(s)) {
    return X1StepRow(
      code: s.wire,
      title: title,
      stateLabel: X1ScreenTexts.stateBlocked,
      level: UiLevel.blocked,
      lines: <String>[X1ScreenTexts.closedLine, ...noReturn],
      actions: <SafetyActionCall>[if (mayAbort) _planAbort(runId, s)],
    );
  }
  if (turnBlock != null) {
    return X1StepRow(
      code: s.wire,
      title: title,
      stateLabel: X1ScreenTexts.stateBlocked,
      level: UiLevel.blocked,
      lines: _blockLines(turnBlock, facts!),
      blockCode: turnBlock,
      actions: <SafetyActionCall>[if (mayAbort) _planAbort(runId, s)],
    );
  }
  return X1StepRow(
    code: s.wire,
    title: title,
    stateLabel: X1ScreenTexts.stateTurn,
    level: UiLevel.act,
    lines: noReturn,
    actions: <SafetyActionCall>[
      if (act) _planStep(runId, s),
      if (mayAbort) _planAbort(runId, s),
    ],
  );
}

/// 새 폰 복구 한 판 재료(이 기기 · NEW_DEVICE 마지막 복구).
class X1RecoveryRunFacts {
  /// 만든다.
  const X1RecoveryRunFacts({
    required this.runId,
    required this.kind,
    required this.manifest,
    required this.gapRebuilt,
  });

  /// 이전 id.
  final String runId;

  /// 갈래.
  final MigrationKind kind;

  /// 복원한 매니페스트.
  final BackupManifest manifest;

  /// 갭 재구성이 끝났나.
  final bool gapRebuilt;
}

/// 새 폰 복구 화면 재료.
class X1RecoveryFacts {
  /// 만든다.
  const X1RecoveryFacts({
    required this.routeKind,
    required this.nowUtc,
    this.run,
    this.journalBroken = false,
    this.recoveryFull = false,
    this.gapRunnable = false,
    this.gapViolations = const <GapViolation>[],
    this.gapKeysMissing = const <String>{},
    this.goldenStates = const <String>{},
    this.gate,
    this.goldenRunnable = false,
    this.biometricRunnable = false,
    this.lockedLabel,
    this.emergency,
    this.emergencyRunnable = false,
    this.liveExists = false,
    this.fencing,
    this.trustedNowUtc,
    this.planReceiveRunnable = false,
    this.planReceiveClaimed = false,
    this.emergencyRestoreOpen = kX1EmergencyRestoreOpen,
    this.emergencyRestoreRunnable = false,
    this.liveDamaged = false,
    this.liveRefused = false,
  });

  /// 들어온 라우트의 갈래(복구가 있으면 복구 갈래가 이긴다).
  final MigrationKind routeKind;

  /// 기준 시각.
  final DateTime nowUtc;

  /// 이 기기 마지막 복구(없음 = null).
  final X1RecoveryRunFacts? run;

  /// 복구 저널이 깨졌나.
  final bool journalBroken;

  /// 백업 갭이 재개 사다리 기준 이상(RECOVERY_FULL).
  final bool recoveryFull;

  /// 🆕 R407(375 ⓐ) — 갭 재구성 실행기(증권사 체결 조회)가 있나.
  final bool gapRunnable;

  /// 🆕 R407 — 이 복구의 마지막 갭 재구성 어긋남(없음 · 아직 = 빈 목록).
  final List<GapViolation> gapViolations;

  /// 🆕 R412(01 §69 K551 · 미결 531) — 이 폰 금고에 없는 실전 증권사 키 세트(`CredentialKindCodes` · 다 있음 · 아직 모름 = 빈 집합).
  final Set<String> gapKeysMissing;

  /// 골든 단계 행 상태(`DONE` · `FAILED`).
  final Set<String> goldenStates;

  /// 재개 게이트 판정(갭 재구성 뒤만).
  final MigrationGateVerdict? gate;

  /// 골든 실행기가 있나.
  final bool goldenRunnable;

  /// 생체 확인을 띄울 수 있나.
  final bool biometricRunnable;

  /// 잠김 문장.
  final String? lockedLabel;

  /// 🆕 E16t3c — 이 기기 비상 회수 기록(복원 전 · 없음 = 시작 전).
  final X1EmergencyFacts? emergency;

  /// 🆕 E16t3c — 비상 시작 흐름이 조립돼 있나(기기 id · Supabase RPC — 없으면 시작 · 자리 0 · 막힘 문장).
  final bool emergencyRunnable;

  /// 🆕 E16t3c — 이 폰에 live 원장이 이미 있다(비상 시작 0 · 복원 = live 없음일 때만).
  final bool liveExists;

  /// 🆕 E16t3c — 펜싱 설정(운영 설정 잠정 값 · 없음 = 끝 시각을 셀 수 없다 → 대기).
  final FencingConfig? fencing;

  /// 🆕 E16t3c — 신뢰 시각(모름 = null → 펜싱 대기).
  final DateTime? trustedNowUtc;

  /// 🆕 D9f2a(R344) — 이 앱에 새 폰 받기가 조립됐다(받기 흐름 + 스캔 칸 · 없음 = 받기 막힘 문장 그대로).
  final bool planReceiveRunnable;

  /// 🆕 D9f2b2a(R348 · 01 §8 미결 374 ⓔ) — 이 폰의 계획 받기가 클레임 바로 앞까지 갔다(원장 밖 표식 — 받기가 live 없음을 본 뒤에만
  /// 쓴다) · 복구 없음 ∧ live 있음 ∧ 이것 = 받다 꺼짐(놓았는데 복구 행 0).
  final bool planReceiveClaimed;

  /// 🆕 D9g3(R364 DG4) — 비상 복원 문(기본 = core 문 상수 · 닫힘 — 시험만 true 로 길을 본다).
  final bool emergencyRestoreOpen;

  /// 🆕 D9g3(R364 DG4 · DG9) — 이 앱에 비상 복원 조립이 있다(기기 id · 펜싱 설정 · 저장소 이름 파일 · 금고 — 연결 자체는 누를 때 본다).
  final bool emergencyRestoreRunnable;

  /// 🆕 D9g3(R364 DG5 · 미결 322) — 이 폰 live 원장이 손상으로 열리지 않았다(여는 길이 붙인 이름표 · 원장 0 으로 읽는다).
  final bool liveDamaged;

  /// 🆕 D9g3(R364 DG5) — 이 폰 live 원장이 손상이 아닌 까닭으로 열리지 않았다(앱보다 새 판 · 이주 · 남의 파일 — 건드리지 않는다).
  final bool liveRefused;
}

X1StepRow _recoveryRow(
  RecoveryStep s, {
  required String state,
  required UiLevel level,
  List<String> lines = const <String>[],
  String? blockCode,
  SafetyActionCall? action,
}) => X1StepRow(
  code: s.wire,
  title: X1ScreenTexts.stepTitle(
    s.index + 1,
    X1ScreenTexts.recoveryStepNames[s.index],
  ),
  stateLabel: state,
  level: level,
  lines: lines,
  blockCode: blockCode,
  actions: <SafetyActionCall>[?action],
);

SafetyActionCall _recoveryStep(String runId, RecoveryStep s) =>
    SafetyActionCall(
      id: SafetyActionId.x1RecoveryStep,
      args: <String, String>{'run_id': runId, 'step': s.wire},
      label: X1ScreenTexts.stepRun,
    );

/// 🔴 새 폰 복구 VM(`x1MigrationPlan` · `x1MigrationEmergency` 공용).
///
/// 차례 = 복구 없음 → 갈래별 막힘 문장 · 저널 깨짐 → RECOVERY_FULL(링크) → 단계 5행 + 게이트.
X1RecoveryVm x1RecoveryVmOf(X1RecoveryFacts f) {
  final AsOf asOf = _asOf(f.nowUtc);
  final X1RecoveryRunFacts? r = f.run;
  final MigrationKind kind = r?.kind ?? f.routeKind;
  final String kindLabel = kind == MigrationKind.plan
      ? X1ScreenTexts.planKind
      : X1ScreenTexts.emergencyKind;
  if (f.journalBroken) {
    return X1RecoveryVm(
      headline: X1ScreenTexts.journalBroken,
      level: UiLevel.blocked,
      reasonCode: X1BootRefusalCodes.journalBroken,
      kindLabel: kindLabel,
      reissue: const <X1ReissueRow>[],
      steps: const <X1StepRow>[],
      lockedLabel: f.lockedLabel,
      asOf: asOf,
    );
  }
  if (r == null && kind == MigrationKind.emergency) {
    return _emergencyVm(f, kindLabel, asOf);
  }
  // 🆕 D9f2a — 받기 준비(비상 갈래 = 바로 위에서 끝 → 여기 = 계획 갈래).
  if (r == null && f.planReceiveRunnable) {
    return _planReceiveVm(f, kindLabel, asOf);
  }
  if (r == null) {
    final bool plan = kind == MigrationKind.plan;
    return X1RecoveryVm(
      headline: plan
          ? X1ScreenTexts.planBlocked
          : X1ScreenTexts.emergencyBlocked,
      level: UiLevel.blocked,
      kindLabel: kindLabel,
      reissue: const <X1ReissueRow>[],
      steps: const <X1StepRow>[],
      noticeText: plan
          ? X1ScreenTexts.planBlockedNotice
          : X1ScreenTexts.emergencyBlockedNotice,
      lockedLabel: f.lockedLabel,
      asOf: asOf,
    );
  }
  final X1RestoreCard restore = X1RestoreCard(
    headline: X1ScreenTexts.restored,
    level: UiLevel.ok,
    lines: <String>[X1ScreenTexts.restoreLine(r.manifest)],
    chainHashText: r.manifest.chainHash.substring(0, 8),
  );
  if (f.recoveryFull) {
    return X1RecoveryVm(
      headline: X1ScreenTexts.recoveryFull,
      level: UiLevel.blocked,
      reasonCode: X1OrderSealCodes.full,
      kindLabel: kindLabel,
      reissue: const <X1ReissueRow>[],
      restore: restore,
      steps: const <X1StepRow>[],
      restartLink: f.lockedLabel != null
          ? null
          : const LinkAction(
              label: X1ScreenTexts.restart,
              deepLink: AppRoutes.onboardingRestart,
            ),
      lockedLabel: f.lockedLabel,
      asOf: asOf,
    );
  }
  final bool act = f.lockedLabel == null;
  // 🆕 R407(375 ⓐ) — 지금 차례 = 실행기 있음 ∧ 마지막 어긋남 0.
  // 🆕 R412(01 §69 K551 · 미결 531) — 실행기가 있어도 이 폰에 실전 키가 없으면 먼저 키(어긋남보다 앞 — 키 없이는 다시 셀 수 없다).
  final bool keysMissing = f.gapKeysMissing.isNotEmpty;
  final bool gapTurn = f.gapRunnable && !keysMissing && f.gapViolations.isEmpty;
  final MigrationGateVerdict? g = r.gapRebuilt ? f.gate : null;
  final String? gc = g?.code;
  final bool goldenDone = f.goldenStates.contains('DONE');
  final bool goldenFailed = !goldenDone && f.goldenStates.contains('FAILED');
  final bool checklistDone =
      g != null &&
      (g.state == MigrationGateState.passed ||
          gc == X1GateReasonCodes.biometricPending);
  final bool biometricDone = g?.state == MigrationGateState.passed;
  X1StepRow waiting(RecoveryStep s) =>
      _recoveryRow(s, state: X1ScreenTexts.stateWaiting, level: UiLevel.info);
  X1StepRow done(RecoveryStep s) =>
      _recoveryRow(s, state: X1ScreenTexts.stateDone, level: UiLevel.ok);
  final List<X1StepRow> steps = <X1StepRow>[
    done(RecoveryStep.restored),
    if (r.gapRebuilt)
      done(RecoveryStep.gapRebuilt)
    else
      _recoveryRow(
        RecoveryStep.gapRebuilt,
        state: gapTurn ? X1ScreenTexts.stateTurn : X1ScreenTexts.stateBlocked,
        level: gapTurn ? UiLevel.act : UiLevel.blocked,
        lines: <String>[
          if (!f.gapRunnable)
            X1ScreenTexts.gapBlockedLine
          else if (keysMissing) ...<String>[
            X1ScreenTexts.gapKeysLine(f.gapKeysMissing),
            X1ScreenTexts.gapKeysActionLine,
          ] else if (gapTurn)
            X1ScreenTexts.gapTurnLine
          else
            for (final GapViolation v in f.gapViolations)
              X1ScreenTexts.gapViolationLine(v),
        ],
        blockCode: f.gapRunnable && !keysMissing
            ? f.gapViolations.firstOrNull?.kind.wire
            : null,
        action: act && f.gapRunnable && !keysMissing
            ? _recoveryStep(r.runId, RecoveryStep.gapRebuilt)
            : null,
      ),
    if (!r.gapRebuilt)
      waiting(RecoveryStep.goldenSelfTest)
    else if (goldenDone)
      done(RecoveryStep.goldenSelfTest)
    else
      _recoveryRow(
        RecoveryStep.goldenSelfTest,
        state: goldenFailed
            ? X1ScreenTexts.stateFailed
            : X1ScreenTexts.stateTurn,
        level: goldenFailed ? UiLevel.blocked : UiLevel.act,
        lines: <String>[
          if (goldenFailed) X1ScreenTexts.goldenFailedLine,
          if (!f.goldenRunnable) X1ScreenTexts.goldenAbsentLine,
        ],
        blockCode: goldenFailed ? X1GateReasonCodes.goldenFailed : null,
        action: act && f.goldenRunnable
            ? _recoveryStep(r.runId, RecoveryStep.goldenSelfTest)
            : null,
      ),
    if (checklistDone)
      done(RecoveryStep.checklistConfirmed)
    else if (goldenDone && g != null && g.state != MigrationGateState.blocked)
      _recoveryRow(
        RecoveryStep.checklistConfirmed,
        state: X1ScreenTexts.stateTurn,
        level: UiLevel.act,
        action: act && gc == X1GateReasonCodes.checklistPending
            ? _recoveryStep(r.runId, RecoveryStep.checklistConfirmed)
            : null,
      )
    else
      waiting(RecoveryStep.checklistConfirmed),
    if (biometricDone)
      done(RecoveryStep.biometricConfirmed)
    else if (gc == X1GateReasonCodes.biometricPending)
      _recoveryRow(
        RecoveryStep.biometricConfirmed,
        state: X1ScreenTexts.stateTurn,
        level: UiLevel.act,
        action: act && f.biometricRunnable
            ? _recoveryStep(r.runId, RecoveryStep.biometricConfirmed)
            : null,
      )
    else
      waiting(RecoveryStep.biometricConfirmed),
  ];
  final (String headline, UiLevel level, String? code) = !r.gapRebuilt
      ? (
          !f.gapRunnable
              ? X1ScreenTexts.gapBlocked
              : keysMissing
              ? X1ScreenTexts.gapKeysHeadline
              : gapTurn
              ? X1ScreenTexts.gapTurnHeadline
              : X1ScreenTexts.gapViolationHeadline,
          gapTurn ? UiLevel.act : UiLevel.blocked,
          X1OrderSealCodes.inProgress,
        )
      : switch (gc) {
          null when g?.state == MigrationGateState.passed => (
            X1ScreenTexts.passedHeadline,
            UiLevel.ok,
            null,
          ),
          X1GateReasonCodes.goldenNotRun => (
            X1ScreenTexts.goldenNotRunHeadline,
            UiLevel.act,
            gc,
          ),
          X1GateReasonCodes.goldenFailed => (
            X1ScreenTexts.goldenFailedHeadline,
            UiLevel.blocked,
            gc,
          ),
          X1GateReasonCodes.observing => (
            X1ScreenTexts.observingHeadline,
            UiLevel.watch,
            gc,
          ),
          X1GateReasonCodes.checklistPending => (
            X1ScreenTexts.checklistHeadline,
            UiLevel.act,
            gc,
          ),
          X1GateReasonCodes.biometricPending => (
            X1ScreenTexts.biometricHeadline,
            UiLevel.act,
            gc,
          ),
          final String c? => (X1ScreenTexts.gateWhy(c), UiLevel.blocked, c),
          null => (X1ScreenTexts.goldenNotRunHeadline, UiLevel.act, null),
        };
  return X1RecoveryVm(
    headline: headline,
    level: level,
    reasonCode: code,
    kindLabel: kindLabel,
    reissue: const <X1ReissueRow>[],
    restore: restore,
    steps: steps,
    gate: g == null ? null : _gateCard(g),
    // 🆕 R412(01 §69 K550 · 미결 531) — 생체 인증 전 = 온보딩 밖으로 나가지 못한다 → 키 화면으로 가는 하나뿐인 길.
    keysLink: !act || biometricDone
        ? null
        : const LinkAction(
            label: X1ScreenTexts.keysLink,
            deepLink: AppRoutes.settingsCredentials,
          ),
    lockedLabel: f.lockedLabel,
    asOf: asOf,
  );
}

/// 🆕 E16t3c — 새 폰 비상 앞쪽(복원 전) VM.
///
/// 차례 = 기록 없음 → (live 있음 = 시작 0 · 조립 없음 = 막힘 문장 · 아니면 복구 코드 자리 + 시작) · 기록 있음 → 펜싱 카드 + 재발급 6행 ·
/// 머리 = 펜싱 × 재발급.
/// 🆕 D9f2a(R344) — 받기 준비(복구 없음 · 받기 조립 있음): 이 폰에 live 원장이 이미 있으면 `X1_LIVE_EXISTS`(받기 = live 없음일 때만 —
/// data_sync `SqliteX1PlanReceiver` 와 같은 판정) · 아니면 스캔 칸(동작 = 칸이 받기를 부른다 · [X1RecoveryVm.startAction] null — 계약 K273).
/// 🆕 D9f2b2a(R348 · 374 ⓔ) — live 있음 ∧ 이 폰 받기가 클레임 앞까지 갔음 = 받다 꺼짐(이 폰이 놓은 live · 복구 행 0) → 같은 코드 · 머리 ·
/// 고지 = 비상 이전 안내(🔴 놓은 원장을 지우는 길 0 그대로).
X1RecoveryVm _planReceiveVm(X1RecoveryFacts f, String kindLabel, AsOf asOf) {
  // 🆕 D9g3(R364 DG5) — 열리지 않은 live 도 «live 있음»(받기 = live 파일이 없을 때만).
  if (f.liveExists || f.liveDamaged || f.liveRefused) {
    final bool cut = f.planReceiveClaimed;
    return X1RecoveryVm(
      headline: cut
          ? X1ScreenTexts.planReceiveInterrupted
          : X1ScreenTexts.rejected(X1RestoreResultCodes.liveExists),
      level: UiLevel.blocked,
      reasonCode: X1RestoreResultCodes.liveExists,
      kindLabel: kindLabel,
      reissue: const <X1ReissueRow>[],
      steps: const <X1StepRow>[],
      noticeText: cut ? X1ScreenTexts.planReceiveInterruptedNotice : null,
      lockedLabel: f.lockedLabel,
      asOf: asOf,
    );
  }
  return X1RecoveryVm(
    headline: X1ScreenTexts.planReceive,
    level: UiLevel.act,
    kindLabel: kindLabel,
    scanSlotId: f.lockedLabel == null ? X1SlotIds.ticketQrScan : null,
    reissue: const <X1ReissueRow>[],
    steps: const <X1StepRow>[],
    noticeText: X1ScreenTexts.planReceiveNotice,
    lockedLabel: f.lockedLabel,
    asOf: asOf,
  );
}

X1RecoveryVm _emergencyVm(X1RecoveryFacts f, String kindLabel, AsOf asOf) {
  final bool act = f.lockedLabel == null;
  final X1EmergencyFacts? e = f.emergency;
  if (e == null) {
    if (f.liveExists) {
      return X1RecoveryVm(
        headline: X1ScreenTexts.rejected(X1RestoreResultCodes.liveExists),
        level: UiLevel.blocked,
        reasonCode: X1RestoreResultCodes.liveExists,
        kindLabel: kindLabel,
        reissue: const <X1ReissueRow>[],
        steps: const <X1StepRow>[],
        lockedLabel: f.lockedLabel,
        asOf: asOf,
      );
    }
    // 🆕 D9g3(R364 DG5 · DG6) — 손상 아닌 거부 = 막힘(앱 갱신이 답) · 손상 = 문 열림일 때만 시작(문 닫힘 = 회수 뒤 받침 없는 길 0).
    final String? refusedCode = f.liveRefused
        ? X1EmergencyRestoreCodes.liveRefused
        : f.liveDamaged && !f.emergencyRestoreOpen
        ? X1EmergencyRestoreCodes.closed
        : null;
    if (refusedCode != null) {
      return X1RecoveryVm(
        headline: X1ScreenTexts.rejected(refusedCode),
        level: UiLevel.blocked,
        reasonCode: refusedCode,
        kindLabel: kindLabel,
        reissue: const <X1ReissueRow>[],
        steps: const <X1StepRow>[],
        lockedLabel: f.lockedLabel,
        asOf: asOf,
      );
    }
    if (!f.emergencyRunnable) {
      return X1RecoveryVm(
        headline: X1ScreenTexts.emergencyBlocked,
        level: UiLevel.blocked,
        kindLabel: kindLabel,
        reissue: const <X1ReissueRow>[],
        steps: const <X1StepRow>[],
        noticeText: X1ScreenTexts.emergencyBlockedNotice,
        lockedLabel: f.lockedLabel,
        asOf: asOf,
      );
    }
    return X1RecoveryVm(
      headline: X1ScreenTexts.emergencyStart,
      level: UiLevel.act,
      kindLabel: kindLabel,
      startAction: act
          ? const SafetyActionCall(
              id: SafetyActionId.x1EmergencyStart,
              args: <String, String>{},
              label: X1ScreenTexts.emergencyStartButton,
            )
          : null,
      recoveryCodeSlotId: act ? X1SlotIds.recoveryCode : null,
      reissue: const <X1ReissueRow>[],
      steps: const <X1StepRow>[],
      noticeText: X1ScreenTexts.emergencyStartNotice,
      lockedLabel: f.lockedLabel,
      asOf: asOf,
    );
  }
  final FencingConfig? cfg = f.fencing;
  final FencingVerdict? v = cfg == null
      ? null
      : fencingVerdictOf(
          revokedAtUtc: e.revokedAtUtc,
          trustedNowUtc: f.trustedNowUtc,
          config: cfg,
        );
  final bool passed = v?.passed ?? false;
  final String? fencingCode = v == null ? X1FencingResultCodes.waiting : v.code;
  final bool reissued = e.checklist.complete;
  // 🆕 D9g3(R364 DG4) — 복원 차례 = 펜싱 통과 ∧ 재발급 끝 ∧ 문 열림 ∧ 조립 있음 ∧ 손상 아닌 거부 아님.
  final bool restoreTurn =
      passed &&
      reissued &&
      f.emergencyRestoreOpen &&
      f.emergencyRestoreRunnable &&
      !f.liveRefused;
  final (String headline, UiLevel level, String? code) = switch ((
    passed,
    reissued,
  )) {
    (false, false) => (
      X1ScreenTexts.emergencyFencing,
      UiLevel.watch,
      fencingCode,
    ),
    (false, true) => (
      X1ScreenTexts.emergencyFencingOnly,
      UiLevel.watch,
      fencingCode,
    ),
    (true, false) => (X1ScreenTexts.emergencyReissue, UiLevel.act, null),
    (true, true) when restoreTurn => (
      X1ScreenTexts.emergencyRestoreTurn,
      UiLevel.act,
      null,
    ),
    (true, true) when f.emergencyRestoreOpen && f.liveRefused => (
      X1ScreenTexts.rejected(X1EmergencyRestoreCodes.liveRefused),
      UiLevel.blocked,
      X1EmergencyRestoreCodes.liveRefused,
    ),
    (true, true) when f.emergencyRestoreOpen => (
      X1ScreenTexts.emergencyRestoreUnassembled,
      UiLevel.blocked,
      null,
    ),
    (true, true) => (
      X1ScreenTexts.emergencyRestoreBlocked,
      UiLevel.blocked,
      null,
    ),
  };
  return X1RecoveryVm(
    headline: headline,
    level: level,
    reasonCode: code,
    kindLabel: kindLabel,
    fencing: _fencingCard(v),
    reissue: x1ReissueRowsOf(e.runId, e.checklist, act: act),
    // 🆕 D9g3(R364 DG4) — 복원 차례 = 복원 단계 행 하나(동작 = 계약 `x1RecoveryStep` · run_id = 비상 회수 판 · step = RESTORED).
    steps: <X1StepRow>[
      if (restoreTurn)
        _recoveryRow(
          RecoveryStep.restored,
          state: X1ScreenTexts.stateTurn,
          level: UiLevel.act,
          action: act ? _recoveryStep(e.runId, RecoveryStep.restored) : null,
        ),
    ],
    noticeText: restoreTurn
        ? X1ScreenTexts.emergencyRestoreNotice
        : passed && reissued
        ? X1ScreenTexts.planBlockedNotice
        : null,
    lockedLabel: f.lockedLabel,
    asOf: asOf,
  );
}

X1FencingCard _fencingCard(FencingVerdict? v) {
  if (v == null) {
    return const X1FencingCard(
      headline: X1ScreenTexts.fencingHeadline,
      level: UiLevel.blocked,
      code: X1FencingResultCodes.waiting,
      lines: <String>[X1ScreenTexts.fencingConfigMissing],
    );
  }
  final DateTime? end = v.endsAtUtc;
  final String? ends = end == null
      ? null
      : X1ScreenTexts.fencingEnds(_monthMinute(end));
  if (v.passed) {
    return X1FencingCard(
      headline: X1ScreenTexts.fencingPassedHeadline,
      level: UiLevel.ok,
      endsAtText: ends,
      lines: const <String>[],
    );
  }
  return X1FencingCard(
    headline: X1ScreenTexts.fencingHeadline,
    level: UiLevel.watch,
    endsAtText: ends,
    code: v.code,
    lines: <String>[
      v.code == SafetyCommonResultCodes.trustedTimeUnknown
          ? X1ScreenTexts.trustedUnknownLine
          : X1ScreenTexts.fencingLine,
    ],
  );
}

/// 🆕 E16t3c — 재발급 6행(`X1ReissueItemCodes.ordered` 차례 = [ReissueItem] 정의 차례).
///
/// 🔴 시크릿 자리 = 남은 시크릿 항목 가운데 첫 하나만(같은 슬롯 이름 — 둘을 함께 열면 값이 어느 행 것인지 모른다) · 확인만 항목 =
/// 기록 동작만 · 받음 · 해당 없음 = 동작 0 · 잠김 = 동작 · 자리 0 · 🆕 R377 다시 열린 항목 = 남은 항목과 같은 차례(글자만 «금고 값이 바뀜»).
List<X1ReissueRow> x1ReissueRowsOf(
  String runId,
  ReissueChecklist c, {
  required bool act,
}) {
  final ReissueItem? secretTurn = c.secretTurn;
  // 🆕 R377 — 다시 열린 항목 = 까닭이 보이는 상태 글자.
  String left(ReissueItem i) => c.reopened.contains(i)
      ? X1ScreenTexts.reissueChanged
      : X1ScreenTexts.reissueRemaining;
  X1ReissueRow row(
    ReissueItem i,
    String state,
    UiLevel level, {
    bool slot = false,
    bool record = false,
  }) => X1ReissueRow(
    code: i.wire,
    label: i.label,
    stateLabel: state,
    level: level,
    reissueSlotId: act && slot ? X1SlotIds.reissueSecret : null,
    recordAction: act && record
        ? SafetyActionCall(
            id: SafetyActionId.x1ReissueRecord,
            args: <String, String>{'run_id': runId, 'item': i.wire},
            label: X1ScreenTexts.reissueRecord,
          )
        : null,
  );
  return <X1ReissueRow>[
    for (final ReissueItem i in ReissueItem.values)
      if (!c.applicable.contains(i))
        row(i, X1ScreenTexts.reissueNotApplicable, UiLevel.info)
      else if (c.entries.containsKey(i) && !c.reopened.contains(i))
        row(i, X1ScreenTexts.reissueDone, UiLevel.ok)
      else if (!i.hasSecret)
        row(i, X1ScreenTexts.reissueRemaining, UiLevel.act, record: true)
      else if (i == secretTurn)
        row(i, left(i), UiLevel.act, slot: true, record: true)
      else
        row(i, left(i), UiLevel.info),
  ];
}

X1GateCard _gateCard(MigrationGateVerdict g) => X1GateCard(
  stateLabel: X1ScreenTexts.gateStateLabel(g.state),
  level: switch (g.state) {
    MigrationGateState.blocked => UiLevel.blocked,
    MigrationGateState.observing => UiLevel.watch,
    MigrationGateState.awaitingApproval => UiLevel.act,
    MigrationGateState.passed => UiLevel.ok,
  },
  gateStateCode: g.state.wire,
  code: g.code,
  observeText: X1ScreenTexts.observe(
    g.observedTradingDays,
    g.requiredTradingDays,
  ),
  whyLine: X1ScreenTexts.gateWhy(g.code),
  actionLine: X1ScreenTexts.gateAction(g.code),
  checklistLines:
      g.code == X1GateReasonCodes.checklistPending ||
          g.code == X1GateReasonCodes.biometricPending
      ? X1ScreenTexts.checklistLines
      : const <String>[],
);

/// 거부 코드 가운데 다시 하면 풀릴 수 있는 것(사실이 바뀌기를 기다리는 막음).
const Set<String> _retryable = <String>{
  X1StepBlockCodes.openOrders,
  // 🆕 D9f2a(R344) — 받기 전송 실패(바뀐 것 0 · 같은 QR 로 다시).
  X1ReceiveLocalCodes.backupFetchFailed,
  // 🆕 D9f2c(R355 · 381 ⓑ · 표본 retryable) — 4단계 전송 실패 · 원격 없음(지점은 이 폰에 남는다 · 다시).
  X1PlanStepResultCodes.backupPushFailed,
  X1PlanStepResultCodes.backupNotUploaded,
  X1StepBlockCodes.unknownOrders,
  X1StepBlockCodes.reconNotZero,
  SafetyCommonResultCodes.trustedTimeUnknown,
  // 🆕 E16t3c — 비상 시작의 경합 · 전송(서버가 바꾸지 않았거나 같은 손 · 다시 = 같은 새 카드).
  LeaseRpcResultCodes.heldByOther,
  SupabaseTimeResultCodes.network,
  SupabaseTimeResultCodes.server,
  SupabaseTimeResultCodes.badResponse,
  SupabaseTimeResultCodes.unauthorized,
  // 🆕 R407(375 ⓐ) — 갭 재구성 어긋남(복구 행 0 · 바로잡은 뒤 다시 = 다시 센다).
  X1GapViolationCodes.holdingMismatch,
  X1GapViolationCodes.oversold,
  X1GapViolationCodes.unmappedStrategy,
};

/// 🆕 D9f2a(R344) — 새 폰 받기 거부 코드 · 🆕 계약 v1.52(01 §60 K494 · 01 §8 미결 376) 값 = 계약 [X1PlanReceiveResultCodes]
/// (엔진 지역 글자 0 · 이름은 그대로 — 글자 사전 `X1ScreenTexts.rejected` 의 갈래 이름) · data_sync `X1PlanReceiveCodes` 도 계약을 가리킨다.
abstract final class X1ReceiveLocalCodes {
  /// QR 페이로드가 이전 티켓이 아니다.
  static const String ticketUnreadable =
      X1PlanReceiveResultCodes.ticketUnreadable;

  /// 원격 지점이 티켓과 같지 않다.
  static const String ticketBackupMismatch =
      X1PlanReceiveResultCodes.ticketBackupMismatch;

  /// 원격 아카이브 읽기 전송 실패(바뀐 것 0 · 다시).
  static const String backupFetchFailed =
      X1PlanReceiveResultCodes.backupFetchFailed;

  /// 전량.
  static const Set<String> values = <String>{
    ticketUnreadable,
    ticketBackupMismatch,
    backupFetchFailed,
  };
}

/// 🔴 X1 동작 결과 — 접수(코드 null) · 거부(코드 · 글자 = 엔진) · 모의 거부 = INFO.
SafetyActionResult x1ActionResultOf({
  required SafetyActionId id,
  required String actionRunId,
  required String? code,
}) {
  final String accepted = X1ScreenTexts.accepted(id);
  if (code == null) {
    return SafetyActionResult(
      actionRunId: actionRunId,
      id: id,
      level: UiLevel.ok,
      headline: accepted,
      retryable: false,
    );
  }
  return SafetyActionResult(
    actionRunId: actionRunId,
    id: id,
    level: code == X1StartResultCodes.liveOnly ? UiLevel.info : UiLevel.blocked,
    headline: X1ScreenTexts.rejected(code),
    reasonCode: code,
    retryable: _retryable.contains(code),
  );
}
