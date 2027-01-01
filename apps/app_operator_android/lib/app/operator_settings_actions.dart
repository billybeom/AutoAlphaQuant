// 설정 · 온보딩 «동작» operator 판 — 첫 칸 = 키 검증 1단(E11p3d-5c · 설계 13 §8 R118 · 06 M4-4 v1.20 · M4-12 ⑤⑦ · 앱 01 §4-3).
//
// 🔴 `credentialVerify{kind}` = 검증 1단 — 슬롯 위젯(`KisKeySetField`)이 쥔 값을 넘김([SecretHandoff])으로 받아
//    ① 모의 서버 토큰 발급 ② 잔고 1쪽 조회(계좌 · 상품코드가 이 키와 맞는가) ③ 둘 다 통과 = 금고 저장 → 칸 비움.
//    🔴 저장은 통과 뒤에만(05 §4 원칙 4) · 값은 args · 결과 · 로그 어디에도 없다 · 실패 = 칸 그대로(다시 붙여넣지 않아도 된다).
// 🔴 모의 칸 검증은 모의 서버만 부른다 — 실전 도메인 호출 0(«다른 환경의 키» 판정 = 실전 세트가 생길 때 · 그 전 = 거절로 보인다).
// 🔴 같은 세트 검증이 진행 중이면 같은 결과를 기다린다(토큰 발급 1분 1회 · 두 번 누름 = 한 번 발급).
// 🔴 나머지 동작 = 아직 구현 없음 → `UnsupportedError`(지어내지 않는다 — 그 동작을 쓰는 화면은 아직 레지스트리에 없다).
// 🆕 E11p4b(R125) — `onboardingOperatingModeSelect{operating_mode}`(sim 파일 `onboarding_choice` · 확정 뒤 = 거부) ·
//    키 검증 결과를 온보딩 진척에 적는다(통과 = o_02 VERIFIED · 거절 = FAILED `CREDENTIAL_REJECTED` · 재시도 갈래 = 그대로).
//    결과 문장 = 표본 글자(core `kOnboardingMode*Text`) — sim 파일이 없으면(시험 · 화면 없는 조립) 이 두 몫은 빠진다.
// 🆕 E11q-c2(R201) — M9 S09 «지금 백업»(`backupRunNow{}`) = X1 스냅숏 `take`(`OperatorBackup` · 기기 안만) · 결과 = 엔진 글자.
//    🆕 R353 — 바깥 올리기까지 한 번(`OperatorBackup.run` = 비동기 · 지점 + 비공개 아카이브 저장소 · 결과 = 엔진 `backupNowResultOf`).
// 🆕 E11k-c(R206 · 계약 v1.29 01 §39) — `connectionTest{target: SUPABASE}` = o_07 ② 연결 확인 1단: 슬롯 칸
//    (`SupabaseConnectField`)의 주소 · 공개 키를 넘김으로 받아 서버 시각 1회(data_sync `checkSupabaseConnection`) →
//    통과 = 금고 저장 → 칸 비움 → o_07 IN_PROGRESS(VERIFIED = 쓰기-읽기 왕복 뒤) → 신뢰 시각 바로 한 번 잼.
//    🔴 결과 글자 · 사유 코드 = 엔진(표본 그대로) · 금고 쓰기 = 통과 뒤에만 · 그 밖 대상 = 그대로 구현 없음.
// 🆕 E11k-d2(R216 · 계약 v1.31 01 §40) — `supabaseSignIn{}` = o_07 ③ 로그인 1단: 슬롯 칸(`SupabaseLoginPanel`)의 이메일 ·
//    비밀번호를 넘김으로 받아 `SupabaseAuth.signIn` → 🔴 통과 · 실패 모두 칸을 비운다(비밀번호를 오래 쥐지 않는다) ·
//    통과 = o_07 진행 중 그대로(VERIFIED 는 내리지 않음 · 확인 글자 «로그인됨» = 엔진 · 사실 = 세션) · 결과 = 엔진 표본 글자 ·
//    🆕 R276(미결 243 ⓔ · K349 ④) — 통과 뒤 공개 가입 확인 1회(열림 = `SUPABASE_SIGNUP_OPEN` · 결과 글자 = data_sync).
// 🆕 미결 249(설계 13 §8 R279 · K347 둘째 축) — 원장에 쓰는 동작(무결성 · 골든 · 월 납입 = 화면 원장 · 운영 방식 고름 · 모의 개시 ·
//    모의 파일 처리 = 모의 파일)이 쓸 원장이 닫혔으면 결과 `LEDGER_CLOSED`(쓰기 0) · 금고 · 원격 · 전환 시작/취소/확정 · 백업 · 승격 = 그대로.
// 🆕 E11q-s05(R252 · 01 §28 K4 · K6 · K7) — M9 S05 동작 2:
//    · `runtimeModeSwitchRequest{run_mode: LIVE}` = M5-11 위저드로 넘김만(상태 변경 0 · 판정 · 생체 = 위저드 · 결과 = 엔진 표본 글자) ·
//      위저드 본문이 등록됐을 때만([modeSwitch]).
//    · `runtimeLivePromotion{}` = 엔진 승격 저장(생체 1회 · 리스 · 관찰 재판정 — [OperatorLivePromotion]).
//    🔴 운영 방식 전환 요청 · 엔진 시작 · 중지 = 그대로 구현 없음(미결 173 · VM 이 버튼을 싣지 않는다).
// 🆕 R307(계약 v1.48 01 §56 K451 ~ K458) — 온보딩 o_10 · o_09([healthchecks] · sim 파일이 있을 때만):
//    · `connectionTest{target: HEALTHCHECKS}` = 슬롯 칸(`HealthchecksConnectField`)의 두 키를 넘김으로 받아 data_sync 흐름
//      (꼴 → 목록 → 시험 · 모의 잡 체크 만들기 → 첫 신호 → 시험 체크 멈춤) → 통과 = 금고 저장 → 칸 비움 → o_10 VERIFIED.
//    · `connectionTest{target: NOTIFY_CHANNEL}` = 저장된 키로 연동 수 → 체크 다시 만들기 → 시험 체크 `/fail` → o_09 IN_PROGRESS.
//    · `notifyTestConfirm{}` = o_09 가 진행 중일 때만(아님 = `NOTIFY_TEST_NOT_SENT` · 망 0) → 성공 핑 · 멈춤 → o_09 VERIFIED.
//    🔴 체크 축 = 지금 장부의 모드 × 운영 방식(🆕 R496 · 미결 746 — 전에는 늘 모의 · 처음 설정 = 모의 × 고른 방식 · 고르기 전 = 오류) · 결과 글자 · 사유 코드 = data_sync(표본 그대로) ·
//    FAILED = 사람이 고칠 사유만(키 거절 · 읽기 전용 · 상한 · 연동 0 — 입력 · 망 · 서버 = 진척 그대로) · 🔴 VERIFIED 는 내리지 않는다.
// 🆕 R308(계약 v1.48 01 §56 K451 · K455 ~ K457 · 01 §8 미결 270 ⓔ · 362 ⓐ) — 온보딩 o_08([github] · [githubRepo] · sim 파일이 있을 때만):
//    `connectionTest{target: GITHUB_ARCHIVE}` = 슬롯 칸(`GithubArchiveConnectField`)의 저장소 이름 · 토큰을 넘김으로 받아 data_sync 흐름
//    (꼴 → 저장소 읽기 · 공개 거부 → 빈 커밋 1회) → 통과 = 이름 파일 + 금고 토큰 저장 → 칸 비움 → o_08 VERIFIED(기한 = 토큰 만료일).
//    🔴 FAILED = 사람이 고칠 사유만(토큰 거절 · 저장소 없음 · 공개 · 빈 저장소 · 쓰기 권한 — 입력 · 망 · 서버 · 과속 · 응답 꼴 = 진척
//    그대로) · 🔴 VERIFIED 는 내리지 않는다 · 저장소 이름 = 금고 밖(이름 파일 — 금고 값 = 백업 시크릿 스캔의 정확 값).
// 🆕 미결 247 ⓑ(설계 13 §8 R323) — M9 S06 동작 2(`devicePairingTicketCreate{}` · `deviceTokenRevoke{device_id}`) = [OperatorPairing]
//    (없음 = 구현 없음) · 🆕 미결 342(R358) 조립 = 셸 `operatorPairingProvider`(S06 VM 카드 · QR 슬롯과 같은 인스턴스 — 뷰어 목록 = 미결 423).

import 'dart:async';

import 'package:broker_gateway/broker_gateway.dart'
    show
        KisCredentialRead,
        KisCredentials,
        KisCredentialsStored,
        KisEnvironment,
        KisKeySet,
        KisOrderBroker,
        KisRejected,
        KisRestClient,
        KisTokenError,
        KisUnavailable,
        readKisCredentials,
        storeKisCredentials;
import 'package:core_engine/core_engine.dart'
    show
        LiveAccountFacts,
        LiveCredentialFacts,
        LiveCredentialTexts,
        SecretVault,
        sameAccountCardsOf,
        WatchdogCheckSpec,
        contributionUpdateResultOf,
        kLiveKeyRegistryAlias,
        kOnboardingDryRunRolledBackText,
        kOnboardingDryRunStartedText,
        kOnboardingModeCommittedText,
        kOnboardingModeSelectedText,
        ledgerClosedActionResultOf,
        onboardingTestCheckSpec,
        p0sTierBCard,
        runModeSwitchRequestedResultOf,
        selftestGoldenResultOf,
        selftestIntegrityResultOf;
import 'package:data_sync/data_sync.dart'
    show
        ContributionChangeResult,
        ContributionSettingSource,
        GithubArchiveOnboarding,
        GithubArchiveOnboardingOutcome,
        GithubArchiveRepoFile,
        HealthchecksOnboarding,
        HealthchecksOnboardingOutcome,
        SupabaseAuth,
        SupabaseAuthResult,
        SupabaseConnectOutcome,
        SupabaseRelogin,
        SupabaseReloginState,
        SupabaseSecretIds,
        SupabaseServerTime,
        checkSupabaseConnection,
        kSupabaseReconnectOk,
        kSupabaseReloginOk,
        supabaseConnectionRejected,
        supabaseProjectUri,
        supabaseReloginStateOutcome,
        supabaseSignupOutcome,
        storeSupabaseConnection,
        LedgerIntegrityCheck,
        LedgerIntegrityReport,
        OnboardingOutcome,
        SqliteCredentialRegistry,
        SqliteLeaseGate,
        SqliteModeStore,
        SqliteOnboardingProgressStore,
        SqliteOnboardingStore,
        SqliteRecoveryCardStore,
        kGithubArchiveConnectFailedCodes,
        kHealthchecksConnectFailedCodes,
        kHealthchecksRekeyed,
        kNotifySendFailedCodes,
        kNotifyTestNotSent,
        storeGithubArchiveConnection,
        storeHealthchecksKeys;
import 'package:domain_contracts/domain_contracts.dart'
    show
        ActionResult,
        BrokerRawCodes,
        Clock,
        ConnectionTargetCodes,
        ContributionUpdateSubmission,
        LedgerFile,
        OnboardingResultCodes,
        OperatingMode,
        RunMode,
        RunModeIsSim,
        SettingsActionId,
        SettingsActions,
        StepState,
        UiLevel;
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart'
    show firstPingChecksFor, newKeyPingNote, watchdogCheckSpecsFor;

import '../secret/secret_handoff.dart';
import 'operator_backup.dart' show OperatorBackup;
import 'operator_golden.dart' show OperatorGolden;
import 'operator_handover.dart' show OperatorHandover, kOperatorHandoverActions;
import 'operator_ledger_gate.dart' show operatorLedgerClosed;
import 'operator_live_accounts.dart' show readLiveAccounts;
import 'operator_live_promotion.dart' show OperatorLivePromotion;
import 'operator_pairing.dart' show OperatorPairing;

/// 검증 결과 문구(엔진 몫 — 화면은 그대로 그린다).
abstract final class CredentialVerifyText {
  /// 통과 · 저장.
  static const String saved = '키를 확인하고 저장했습니다. 다음 주문부터 이 키를 씁니다.';

  /// 🆕 R464(미결 691) — 저장했지만 다른 카드와 같은 계좌다([others] = 그 카드 이름 · 번호 0 · 저장은 막지 않는다).
  static String savedSameAccount(List<String> others) =>
      '키를 확인하고 저장했습니다. 그런데 ${LiveCredentialTexts.sameAccount(others)}';

  /// 🆕 R129 — 금고 키 다시 검증 통과(표본 `m9/credential_action_results` ar_s02_02).
  static const String reverified = '다시 확인했습니다. 바뀐 내용은 없습니다.';

  /// 🆕 R196 — 실전 계좌 거절(실전 세트).
  static const String accountRejectedLive =
      '계좌번호가 이 키와 맞지 않습니다. 실전 종합계좌번호(8자리)를 다시 확인하세요.';

  /// 🆕 R196 — 실전 서버에 닿지 못함(실전 세트).
  static const String unreachableLive =
      '한국투자증권 실전 서버에 연결하지 못했습니다. 인터넷 연결을 확인한 뒤 다시 시도하세요.';

  /// 🆕 R196 — 실전 서버 응답을 읽지 못함(실전 세트).
  static const String unreadableLive =
      '한국투자증권 실전 서버의 응답을 읽지 못했습니다. 잠시 뒤 다시 시도하세요.';

  /// 칸이 화면에 없다.
  static const String noField = '이 화면에는 키 입력 칸이 없습니다. 키를 붙여 넣는 화면에서 확인하세요.';

  /// 칸이 덜 찼다.
  static const String incomplete =
      'APP Key, APP Secret, 계좌번호를 모두 붙여 넣은 뒤 다시 확인해 주세요.';

  /// 토큰 1분 1회.
  static const String rateLimited = '접근토큰은 1분에 한 번만 발급됩니다. 잠시 뒤 다시 시도하세요.';

  /// 앱키 거절.
  static const String keyRejected = '앱키가 거절되었습니다. 발급 화면에서 키를 다시 확인하세요.';

  /// 계좌 거절.
  static const String accountRejected =
      '계좌번호가 이 키와 맞지 않습니다. 모의투자 계좌번호를 다시 확인하세요.';

  /// 닿지 못함.
  static const String unreachable =
      '한국투자증권 모의투자 서버에 연결하지 못했습니다. 인터넷 연결을 확인한 뒤 다시 시도하세요.';

  /// 응답을 읽지 못함.
  static const String unreadable =
      '한국투자증권 모의투자 서버의 응답을 읽지 못했습니다. 잠시 뒤 다시 시도하세요.';

  /// 저장 실패.
  static const String saveFailed = '키는 맞지만 이 폰에 저장하지 못했습니다. 다시 시도하세요.';

  /// 아직 이 기기에 없는 세트.
  static const String setNotYet = '이 키 세트는 아직 이 기기에서 검증할 수 없습니다.';

  /// 🆕 R262(미결 233 ⓐ · 리뷰 3차 A-2) — 실전 칸에 위탁(01)이 아닌 상품코드를 붙여넣었다(서버 0 · 저장 0).
  static const String productNotGeneralLive =
      '이 칸에는 일반 위탁(끝이 -01) 계좌번호를 넣습니다. 연금저축(-22)은 연금저축 카드에 따로 넣으세요.';

  /// 🆕 R387(01 §66) — 연금저축 칸에 22 가 아닌 상품코드를 붙여넣었다(서버 0 · 저장 0).
  static const String productNotPension =
      '이 칸에는 연금저축(개인연금) 계좌번호를 넣습니다. 끝이 -22 인 번호를 다시 붙여넣으세요.';
}

/// 검증용 KIS 클라이언트를 만든다(시험 = 가짜 HTTP).
typedef KisVerifyClientOf = KisRestClient Function(KisCredentials credentials);

/// 🆕 R496 — 감시 체크 묶음(시험 체크 · 잡 체크 · 키를 바꾼 뒤 켤 체크 이름).
typedef _HcSpecs = ({
  WatchdogCheckSpec test,
  List<WatchdogCheckSpec> jobs,
  List<String> starts,
});

/// 설정 · 온보딩 «동작» operator 판.
class OperatorSettingsActions implements SettingsActions {
  /// 만든다.
  OperatorSettingsActions({
    required this.secrets,
    required this.vault,
    required this.clientOf,
    required this.clock,
    this.sim,
    this.ledger,
    this.golden,
    this.contribution,
    this.handover,
    this.backup,
    this.supabaseTime,
    this.refreshTrusted,
    this.supabaseAuth,
    this.modeSwitch = false,
    this.livePromotion,
    this.wake,
    this.pairing,
    this.healthchecks,
    this.github,
    this.githubRepo,
    this.keysStored,
    this.runMode,
    this.settled,
  });

  /// 🆕 R491(미결 743) — 처음 설정이 끝났나(o_07 을 «연결»에서 다시 하는 폰 · 없음 = 처음 설정 중).
  final bool Function()? settled;

  /// 🆕 R412(01 §69 · 미결 531) — 증권사 키를 금고에 저장한 뒤 한 번(X1 복구 화면이 다시 센다 · 없음 = 알림 0).
  final void Function()? keysStored;

  /// 🆕 R464 — 지금 실행 모드(모의 중에만 저장 뒤 «같은 계좌»를 말한다 · 없음 = 말하지 않는다).
  final RunMode Function()? runMode;

  /// 🆕 R307 — o_10 · o_09 healthchecks 흐름(없음 = 구현 없음).
  final HealthchecksOnboarding? healthchecks;

  /// 🆕 R308 — o_08 GitHub 연결 흐름(없음 = 구현 없음).
  final GithubArchiveOnboarding? github;

  /// 🆕 R308 — o_08 저장소 이름 자리(금고 밖 파일 · 없음 = 구현 없음).
  final GithubArchiveRepoFile? githubRepo;

  /// 🆕 미결 247 ⓑ(R323) — S06 페어링 발급 · 폐기(없음 = 구현 없음 · 🆕 R358 조립 = 셸 `operatorPairingProvider` 같은 인스턴스).
  final OperatorPairing? pairing;

  /// 🆕 리뷰 3차 H1-1(설계 13 §8 R261 · 01 §8 미결 235 ⓐ) — 엔진 깨어남 창구(실행 묶음 `wakeNow` · 없음 = 깨어남 0 — 시험 ·
  /// 화면 없는 조립).
  final Future<void> Function()? wake;

  /// 🆕 E11q-s05(R252) — 실전 전환 요청을 위저드로 넘기나(위저드 본문이 레지스트리에 있을 때만 · 아니면 구현 없음).
  final bool modeSwitch;

  /// 🆕 R252 — S05 승격(없음 = 생체 · 관찰 설정 없음 → 구현 없음).
  final OperatorLivePromotion? livePromotion;

  /// 🆕 E11k-d2(R216) — o_07 ③ 로그인(없음 = 로그인 구현 없음).
  final SupabaseAuth? supabaseAuth;

  /// 🆕 E11k-c(R206) — o_07 ② 연결 확인의 서버 시각(붙여 넣은 값으로 잼 · 없음 = 연결 확인 구현 없음).
  final SupabaseServerTime? supabaseTime;

  /// 🆕 R206 — 저장 뒤 신뢰 시각을 바로 한 번 잰다(실행 묶음 `refreshTrusted` · 없음 = 다음 주기에).
  final Future<bool> Function()? refreshTrusted;

  /// 🆕 R125 — 온보딩이 쓰는 sim 파일(없음 = 운영 방식 선택 · 진척 기록 없음).
  final Database? sim;

  /// 슬롯 위젯 ↔ 검증 넘김.
  final SecretHandoff secrets;

  /// 키 금고(저장 = 통과 뒤에만).
  final SecretVault vault;

  /// 검증 클라이언트.
  final KisVerifyClientOf clientOf;

  /// 결과 id 시각.
  final Clock clock;

  /// 🆕 E11p4k(R160) — 지금 화면이 읽는 원장(S10 무결성 자가진단 대상 · 화면 상태 없음 = null).
  final Database? Function()? ledger;

  /// 🆕 E11q3(R174) — S13 월 납입 쓰기 창구(지금 화면 원장 · 신뢰 시각 · 이 기기 id · 없으면 null = 화면 상태 · 기기 id 없음).
  final ContributionSettingSource? Function()? contribution;

  /// 🆕 E11o-d(R167) — 골든 기기 실행기(없음 = 바인딩 없음).
  final OperatorGolden? golden;

  /// 🆕 E11q-c1(R191) — M5-11 위저드 동작 4(S5 고름 · 세션 시작 · 취소 · 확정 관문 · 없음 = 바인딩 없음).
  final OperatorHandover? handover;

  /// 🆕 E11q-c2(R201) — M9 S09 «지금 백업»(없음 = 바인딩 없음).
  final OperatorBackup? backup;

  /// 🆕 R201 — «지금 백업»(X1 `take` · 결과 = 엔진 문장 · args = {} · 기록해 두고 `watch` 로 다시 준다).
  Future<ActionResult> _backupRun(
    OperatorBackup b,
    Map<String, String> args,
  ) async {
    // 🆕 R353 — 바깥 올리기까지 기다린다(결과 = 엔진 글자 · 실패 Future = 그대로).
    final ActionResult r = await b.run(_runId(), args);
    _results[r.actionRunId] = r;
    return r;
  }

  /// 🆕 R167 — M9 S10 골든벡터 셀프테스트(엔진 실행기 · 백그라운드 · 기록 = 지금 화면 원장 · 결과 = 엔진 문장 · args = {}).
  Future<ActionResult> _goldenRun(
    OperatorGolden g,
    Database? Function() book,
    Map<String, String> args,
  ) async {
    if (args.isNotEmpty) throw ArgumentError('selftestGoldenRun args = {}');
    final Database? db = book();
    if (db == null) throw StateError('골든: 화면 상태 없음(온보딩 전)');
    final ActionResult? closed = _closed(
      SettingsActionId.selftestGoldenRun,
      db,
    );
    if (closed != null) return closed;
    final ActionResult r = selftestGoldenResultOf(
      actionRunId: _runId(),
      result: await g.run(db),
    );
    _results[r.actionRunId] = r;
    return r;
  }

  /// 🆕 R160 — M9 S10 무결성 자가진단(정본 자가 대조 · 엔진 `LedgerIntegrityCheck.run` · 불일치 = `LEDGER_INTEGRITY` 차단 ·
  /// 결과 = 엔진 문장 · args = {}).
  Future<ActionResult> _integrityRun(
    Database? Function() book,
    Map<String, String> args,
  ) {
    if (args.isNotEmpty) {
      return Future<ActionResult>.error(
        ArgumentError('selftestIntegrityRun args = {}'),
      );
    }
    final Database? db = book();
    if (db == null) {
      return Future<ActionResult>.error(StateError('무결성: 화면 상태 없음(온보딩 전)'));
    }
    final ActionResult? closed = _closed(
      SettingsActionId.selftestIntegrityRun,
      db,
    );
    if (closed != null) return Future<ActionResult>.value(closed);
    final LedgerIntegrityReport rep = LedgerIntegrityCheck(
      db,
      clock: clock,
    ).run();
    final ActionResult r = selftestIntegrityResultOf(
      actionRunId: _runId(),
      reason: rep.verdict.reason,
    );
    _results[r.actionRunId] = r;
    return Future<ActionResult>.value(r);
  }

  final Map<String, ActionResult> _results = <String, ActionResult>{};
  final Map<KisKeySet, Future<ActionResult>> _inFlight =
      <KisKeySet, Future<ActionResult>>{};
  Future<ActionResult>? _supabaseInFlight;
  Future<ActionResult>? _signInInFlight;

  /// 🆕 R216 — o_07 ③ 로그인(🔴 비밀번호 = 이 호출에만 · 칸은 통과 · 실패 모두 비운다).
  Future<ActionResult> _supabaseSignIn(SupabaseAuth auth) async {
    const SettingsActionId id = SettingsActionId.supabaseSignIn;
    final ({String? email, String? password})? draft = secrets
        .supabaseLoginDraft();
    // 🆕 R491(미결 743) — 처음 설정이 끝난 폰의 다시 로그인: SQL 은 이미 끝났다(글자가 다르다).
    // 🆕 R505(미결 781 ⓑ) — 연결 값부터 넣어야 하는 실패 = o_07 FAILED(같은 화면이 주소 · 공개 키 칸으로 바뀐다) — 처음 설정
    //    중에도. 전에는 끝난 폰만 그래서, 처음 설정 중인 사람은 «연결 단계를 다시 확인하세요»만 보고 그 칸이 없었다.
    final bool again = settled?.call() ?? false;
    final SupabaseRelogin r = await _supabaseSession(
      auth,
      email: draft?.email ?? '',
      password: draft?.password ?? '',
      again: again,
    );
    final bool signedIn = r.state == SupabaseReloginState.ok;
    secrets.clearSupabaseLogin();
    // 🆕 미결 243 ⓔ(설계 13 §8 R276 · 계약 v1.39 K349 ④) — 로그인 통과 뒤 공개 가입 확인 1회(`/auth/v1/settings`):
    //    꺼짐 = 통과 글자 · 열림 = `SUPABASE_SIGNUP_OPEN` · 못 읽음 = 전송 글자(모름 = 통과 아님) · 🔴 로그인 상태 = 금고에 둔다(o_07 진행 중).
    SupabaseConnectOutcome o = signedIn
        ? supabaseSignupOutcome(await auth.readSignup())
        : supabaseReloginStateOutcome(r);
    final bool passed = signedIn && o.level == UiLevel.ok;
    final Database? db = sim;
    if (db != null) {
      final SqliteOnboardingProgressStore store = SqliteOnboardingProgressStore(
        db,
        clock: clock,
      );
      if (again && passed) {
        // 쓰기-읽기 왕복은 처음 설정에서 끝났다 — 확인 시각을 새로 적는다(«연결»의 그 줄).
        store.record('o_07', StepState.verified);
      } else if (r.state == SupabaseReloginState.signInFailed &&
          supabaseConnectionRejected(r.failure!)) {
        store.record('o_07', StepState.failed, failureReasonCode: o.reasonCode);
      } else if (signedIn &&
          store.lastRecord('o_07')?.state != StepState.verified) {
        // 진행 중 그대로 다시 적는다(읽기 모델이 다시 짓게) — 🔴 VERIFIED 는 내리지 않는다.
        store.record('o_07', StepState.inProgress);
      }
    }
    if (again && passed) o = kSupabaseReloginOk;
    return _result(
      id,
      o.level,
      o.headline,
      reasonCode: o.reasonCode,
      retryable: o.retryable,
    );
  }

  /// 🆕 R496(01 §8 미결 750) — 로그인 한 번. 처음 설정이 끝났고([again]) 이 폰이 운영 권한을 얻은 적이 있으면 그 계정으로 이 폰의
  /// 등록이 보일 때만 새 로그인을 쓴다(다른 계정 · 모름 = 쓰던 로그인 그대로). 처음 설정 · 기기 이전을 마치기 전 = 아직 등록이 끝나지
  /// 않았으니 묻지 않는다.
  Future<SupabaseRelogin> _supabaseSession(
    SupabaseAuth auth, {
    required String email,
    required String password,
    required bool again,
  }) async {
    if (again && _heldLease()) {
      return auth.signInAgain(email: email, password: password);
    }
    final SupabaseAuthResult r = await auth.signIn(
      email: email,
      password: password,
    );
    return (
      state: r.ok ? SupabaseReloginState.ok : SupabaseReloginState.signInFailed,
      failure: r.failure,
    );
  }

  /// 🆕 R496 — 이 폰이 운영 권한을 얻은 적이 있나(= 서버에 이 폰의 등록 행이 있다) — 장부의 기록만 본다(망 0 · 실전 = 지금 장부의
  /// 세대 · 실전 전 = 처음 설정의 첫 클레임 기록).
  bool _heldLease() {
    final Database? book = ledger?.call();
    final Database? first = sim;
    return (book != null &&
            SqliteLeaseGate(
                  book,
                  mode: runMode?.call() ?? RunMode.simInternal,
                  clock: clock,
                ).epoch() >
                0) ||
        (first != null &&
            SqliteRecoveryCardStore(first, clock: clock).claimedEpoch() > 0);
  }

  /// 🆕 R206 — o_07 ② 연결 확인(입력 문제 = 망 0 · 통과 = 저장 → 칸 비움 → IN_PROGRESS → 신뢰 시각 잼).
  Future<ActionResult> _supabaseConnect(SupabaseServerTime time) async {
    const SettingsActionId id = SettingsActionId.connectionTest;
    final ({String? url, String? key})? draft = secrets.supabaseDraft();
    SupabaseConnectOutcome o = await checkSupabaseConnection(
      time,
      url: draft?.url,
      key: draft?.key,
    );
    if (o.level == UiLevel.ok) {
      // 🆕 R491 — 처음 설정이 끝난 폰 = 다음은 같은 화면의 로그인(SQL 단계 없음).
      if (settled?.call() ?? false) o = kSupabaseReconnectOk;
      try {
        // 🆕 R505(미결 781 ⓓ) — 로그인은 그 프로젝트의 것이다: 처음 설정 중에 주소가 바뀌면 옛 주소가 금고에 있을 때 로그아웃한다(옛 토큰을
        //    새 주소로 보내지 않는다 · 철회가 안 돼도 이 폰에서는 지워진다). 같은 주소(키만 새로 만듦) = 로그인 그대로.
        final String? old = (settled?.call() ?? false)
            ? null
            : await vault.read(SupabaseSecretIds.projectUrl);
        if (old != null &&
            supabaseProjectUri(old) != supabaseProjectUri(draft!.url!)) {
          await supabaseAuth?.signOut();
        }
        await storeSupabaseConnection(vault, url: draft!.url!, key: draft.key!);
      } on Object {
        return _result(
          id,
          UiLevel.blocked,
          CredentialVerifyText.saveFailed,
          retryable: true,
        );
      }
      secrets.clearSupabaseAfterSave();
      final Database? db = sim;
      if (db != null) {
        final SqliteOnboardingProgressStore store =
            SqliteOnboardingProgressStore(db, clock: clock);
        // 🔴 끝난 폰의 VERIFIED(쓰기-읽기 왕복 — E11k-d · e 뒤)는 진행 중으로 내리지 않는다.
        // 🆕 R505(미결 781 ⓓ) — 처음 설정 중이면 내린다: 새 주소로는 아직 로그인도 SQL 확인도 하지 않았다(같은 주소면 왕복이 곧 다시 통과한다).
        if (!(settled?.call() ?? false) ||
            store.lastRecord('o_07')?.state != StepState.verified) {
          store.record('o_07', StepState.inProgress);
        }
      }
      await refreshTrusted?.call();
    }
    return _result(
      id,
      o.level,
      o.headline,
      reasonCode: o.reasonCode,
      retryable: o.retryable,
    );
  }

  /// 🆕 R307 — 걸음별 진행 중(같은 걸음 두 번 누름 = 같은 결과를 기다린다).
  final Map<_HcStep, Future<ActionResult>> _hcInFlight =
      <_HcStep, Future<ActionResult>>{};

  /// 🆕 R307 — 시험 체크 · 잡 체크 묶음 · 🆕 R496(01 §8 미결 746) 지금 장부의 모드 · 운영 방식 축([_hcAxis]) — 실전 폰에서 모의 묶음을
  /// 만들지 않는다(실전 확정이 만든 것과 같은 이름이라 겹쳐 생기지 않는다).
  ///
  /// 🔴 시험 체크 = 늘 모의 이름 하나다(처음 설정 · 새 폰의 키 재발급과 같다) — 키 확인에만 쓰고 바로 멈춘다. 실전 이름으로 하나 더
  ///    만들면 무료 계정의 체크 수(20)만 줄어든다.
  /// `starts` = 키를 바꾼 뒤 첫 신호로 켜도 되는 체크(실전 확정 때와 같은 표 `firstPingChecksFor` · 모의 = 없음).
  _HcSpecs _hcSpecs(Database db) {
    final (RunMode run, OperatingMode op) = _hcAxis(db);
    return (
      test: onboardingTestCheckSpec(RunMode.simInternal, op),
      jobs: watchdogCheckSpecsFor(run, op),
      starts: run.isSim
          ? const <String>[]
          : firstPingChecksFor(run, op).values.toList(),
    );
  }

  /// 🆕 R496 — 지금 장부의 모드 · 운영 방식(엔진이 신호를 보내는 이름과 같은 원천 = `SqliteModeStore`) · 처음 설정 중 = 모의 × 고른 방식
  /// (고르기 전 = [StateError] — o_09 · o_10 은 고른 뒤에만 보인다).
  ///
  /// 🔴 처음 설정이 끝난 폰인데 장부를 아직 못 읽음(켜지는 중 · 못 엶) = [StateError] — 모의로 갈음하면 실전 폰에 모의 체크가 생긴다.
  (RunMode, OperatingMode) _hcAxis(Database db) {
    final RunMode run = runMode?.call() ?? RunMode.simInternal;
    final Database? book = ledger?.call();
    if (book == null && ledger != null && (settled?.call() ?? false)) {
      throw StateError('healthchecks: 지금 장부를 아직 읽지 못함');
    }
    final OperatingMode? op =
        SqliteModeStore(
          book ?? db,
          run.isSim ? LedgerFile.sim : LedgerFile.live,
          clock: clock,
        ).operatingMode() ??
        SqliteOnboardingStore(db, clock: clock).choice()?.operatingMode;
    if (op == null) throw StateError('healthchecks: 운영 방식 고르기 전');
    return (run, op);
  }

  ActionResult _hcResult(
    SettingsActionId id,
    HealthchecksOnboardingOutcome o,
  ) => _result(
    id,
    o.level,
    o.headline,
    reasonCode: o.reasonCode,
    retryable: o.retryable,
  );

  /// 🆕 R307 — 사람이 고칠 사유([codes])만 FAILED · 🔴 이미 VERIFIED 면 내리지 않는다.
  void _hcFailed(
    SqliteOnboardingProgressStore store,
    String step,
    String? code,
    Set<String> codes,
  ) {
    if (code == null || !codes.contains(code)) return;
    if (store.lastRecord(step)?.state == StepState.verified) return;
    store.record(step, StepState.failed, failureReasonCode: code);
  }

  /// 🆕 R307 — o_10 연결 확인(입력 문제 = 망 0 · 통과 = 저장 → 칸 비움 → VERIFIED).
  ///
  /// 🆕 R496(미결 746) — 처음 설정이 끝난 폰([settled]) = 키 바꾸기: 알림 채널 없는 프로젝트로는 바꾸지 않는다 · 🔴 저장한 뒤에만 한 번도
  /// 신호를 못 받은 실전 체크를 켠다(저장 안 된 키로 켜면 폰이 다음 신호를 못 보내 거짓 «중단»이 온다).
  Future<ActionResult> _healthchecksConnect(
    HealthchecksOnboarding hc,
    Database db,
  ) async {
    const SettingsActionId id = SettingsActionId.connectionTest;
    final _HcSpecs specs = _hcSpecs(db);
    final bool again = settled?.call() ?? false;
    final ({String? apiKey, String? pingKey})? draft = secrets
        .healthchecksDraft();
    final HealthchecksOnboardingOutcome o = await hc.connect(
      apiKey: draft?.apiKey,
      pingKey: draft?.pingKey,
      testCheck: specs.test,
      checks: specs.jobs,
      needChannel: again,
    );
    final SqliteOnboardingProgressStore store = SqliteOnboardingProgressStore(
      db,
      clock: clock,
    );
    if (o.level != UiLevel.ok) {
      _hcFailed(store, 'o_10', o.reasonCode, kHealthchecksConnectFailedCodes);
      return _hcResult(id, o);
    }
    try {
      await storeHealthchecksKeys(
        vault,
        apiKey: draft!.apiKey!,
        pingKey: draft.pingKey!,
      );
    } on Object {
      return _result(
        id,
        UiLevel.blocked,
        CredentialVerifyText.saveFailed,
        retryable: true,
      );
    }
    secrets.clearHealthchecksAfterSave();
    store.record('o_10', StepState.verified);
    if (!again) return _hcResult(id, o);
    if (specs.starts.isNotEmpty) {
      await hc.startNewChecks(
        specs.starts,
        note: newKeyPingNote(clock.nowUtc()),
      );
    }
    return _hcResult(id, kHealthchecksRekeyed);
  }

  /// 🆕 R307 — o_09 시험 알림 보내기(통과 = 진행 중 · 다시 보내기도 같다 — 확인됐던 단계도 다시 진행 중).
  Future<ActionResult> _notifySend(
    HealthchecksOnboarding hc,
    Database db,
  ) async {
    const SettingsActionId id = SettingsActionId.connectionTest;
    final _HcSpecs specs = _hcSpecs(db);
    final HealthchecksOnboardingOutcome o = await hc.sendNotifyTest(
      testCheck: specs.test,
      checks: specs.jobs,
    );
    final SqliteOnboardingProgressStore store = SqliteOnboardingProgressStore(
      db,
      clock: clock,
    );
    if (o.level == UiLevel.ok) {
      store.record('o_09', StepState.inProgress);
    } else {
      _hcFailed(store, 'o_09', o.reasonCode, kNotifySendFailedCodes);
    }
    return _hcResult(id, o);
  }

  /// 🆕 R307 — o_09 받음 확인(진행 중 아님 = `NOTIFY_TEST_NOT_SENT` · 망 0 · 통과 = VERIFIED).
  Future<ActionResult> _notifyConfirm(
    HealthchecksOnboarding hc,
    Database db,
  ) async {
    const SettingsActionId id = SettingsActionId.notifyTestConfirm;
    final SqliteOnboardingProgressStore store = SqliteOnboardingProgressStore(
      db,
      clock: clock,
    );
    if (store.lastRecord('o_09')?.state != StepState.inProgress) {
      return _hcResult(id, kNotifyTestNotSent);
    }
    final HealthchecksOnboardingOutcome o = await hc.confirmNotifyTest(
      testCheck: _hcSpecs(db).test,
    );
    if (o.level == UiLevel.ok) store.record('o_09', StepState.verified);
    return _hcResult(id, o);
  }

  /// 🆕 R308 — o_08 진행 중(두 번 누름 = 같은 결과를 기다린다 · 빈 커밋 1회).
  Future<ActionResult>? _githubInFlight;

  /// 🆕 R308 — o_08 연결 확인(입력 문제 = 망 0 · 통과 = 저장 → 칸 비움 → VERIFIED(기한 = 토큰 만료일)).
  Future<ActionResult> _githubConnect(
    GithubArchiveOnboarding gh,
    GithubArchiveRepoFile repoFile,
    Database db,
  ) async {
    const SettingsActionId id = SettingsActionId.connectionTest;
    final ({String? repo, String? token})? draft = secrets.githubArchiveDraft();
    final GithubArchiveOnboardingOutcome o = await gh.connect(
      repo: draft?.repo,
      token: draft?.token,
    );
    final SqliteOnboardingProgressStore store = SqliteOnboardingProgressStore(
      db,
      clock: clock,
    );
    ActionResult out() => _result(
      id,
      o.level,
      o.headline,
      reasonCode: o.reasonCode,
      retryable: o.retryable,
    );
    if (o.level != UiLevel.ok) {
      _hcFailed(store, 'o_08', o.reasonCode, kGithubArchiveConnectFailedCodes);
      return out();
    }
    try {
      await storeGithubArchiveConnection(
        vault,
        repoFile,
        repo: draft!.repo!,
        token: draft.token!,
      );
    } on Object {
      return _result(
        id,
        UiLevel.blocked,
        CredentialVerifyText.saveFailed,
        retryable: true,
      );
    }
    secrets.clearGithubArchiveAfterSave();
    store.record('o_08', StepState.verified, verifiedUntil: o.tokenExpiresUtc);
    return out();
  }

  int _seq = 0;

  String _runId() => 'ar_op_${clock.nowUtc().microsecondsSinceEpoch}_${++_seq}';

  /// 🆕 미결 249(설계 13 §8 R279 · 계약 v1.39 K347 둘째 축) — 이 동작이 쓸 원장 [db] 가 닫혔으면(CLOSE · 전환 커밋 ~ 깨어남 끝 틈)
  /// 결과 `LEDGER_CLOSED`(쓰기 0 · `retryable` true · 결과에 남김) · 아니면 null(원장 없음 = 그 동작의 오류 그대로).
  ActionResult? _closed(SettingsActionId id, Database? db) {
    if (db == null || !operatorLedgerClosed(db, clock: clock)) return null;
    final ActionResult r = ledgerClosedActionResultOf(
      actionRunId: _runId(),
      id: id,
    );
    _results[r.actionRunId] = r;
    return r;
  }

  ActionResult _result(
    SettingsActionId id,
    UiLevel level,
    String headline, {
    String? reasonCode,
    bool retryable = false,
  }) {
    final ActionResult r = ActionResult(
      actionRunId: _runId(),
      id: id,
      level: level,
      headline: headline,
      reasonCode: reasonCode,
      retryable: retryable,
    );
    _results[r.actionRunId] = r;
    return r;
  }

  @override
  Future<ActionResult> run(
    SettingsActionId id, {
    Map<String, String> args = const <String, String>{},
  }) {
    if (id == SettingsActionId.credentialVerify) {
      return _credentialVerify(args);
    }
    final SupabaseAuth? auth = supabaseAuth;
    if (id == SettingsActionId.supabaseSignIn && auth != null) {
      if (args.isNotEmpty) {
        return Future<ActionResult>.error(
          ArgumentError('supabaseSignIn args = {}'),
        );
      }
      return _signInInFlight ??= _supabaseSignIn(auth).whenComplete(() {
        _signInInFlight = null;
      });
    }
    final SupabaseServerTime? supa = supabaseTime;
    if (id == SettingsActionId.connectionTest &&
        args['target'] == ConnectionTargetCodes.supabase &&
        supa != null) {
      if (args.length != 1) {
        return Future<ActionResult>.error(
          ArgumentError('connectionTest args = {target} 하나'),
        );
      }
      // 🔴 블록 몸통(KIS 와 같은 까닭 — 지운 Future 를 돌려주면 자기를 기다린다).
      return _supabaseInFlight ??= _supabaseConnect(supa).whenComplete(() {
        _supabaseInFlight = null;
      });
    }
    // 🆕 R307 — o_10 · o_09 세 걸음(흐름 · sim 파일이 있을 때만 · 그 밖 대상 = 그대로 구현 없음).
    final HealthchecksOnboarding? hc = healthchecks;
    final Database? hcDb = sim;
    if (hc != null && hcDb != null) {
      final String? target = id == SettingsActionId.connectionTest
          ? args['target']
          : null;
      final _HcStep? step = target == ConnectionTargetCodes.healthchecks
          ? _HcStep.connect
          : target == ConnectionTargetCodes.notifyChannel
          ? _HcStep.notifySend
          : id == SettingsActionId.notifyTestConfirm
          ? _HcStep.notifyConfirm
          : null;
      if (step != null) {
        if (step == _HcStep.notifyConfirm
            ? args.isNotEmpty
            : args.length != 1) {
          return Future<ActionResult>.error(
            ArgumentError(
              step == _HcStep.notifyConfirm
                  ? 'notifyTestConfirm args = {}'
                  : 'connectionTest args = {target} 하나',
            ),
          );
        }
        // 🔴 블록 몸통(지운 Future 를 돌려주면 자기를 기다린다) · 🔴 C-12 — 걸음 = enum(전부 받기 0).
        return _hcInFlight[step] ??=
            switch (step) {
              _HcStep.connect => _healthchecksConnect(hc, hcDb),
              _HcStep.notifySend => _notifySend(hc, hcDb),
              _HcStep.notifyConfirm => _notifyConfirm(hc, hcDb),
            }.whenComplete(() {
              _hcInFlight.remove(step);
            });
      }
    }
    // 🆕 R308 — o_08 연결 확인(흐름 · 이름 자리 · sim 파일이 있을 때만 · 그 밖 대상 = 그대로 구현 없음).
    final GithubArchiveOnboarding? gh = github;
    final GithubArchiveRepoFile? ghRepo = githubRepo;
    final Database? ghDb = sim;
    if (id == SettingsActionId.connectionTest &&
        args['target'] == ConnectionTargetCodes.githubArchive &&
        gh != null &&
        ghRepo != null &&
        ghDb != null) {
      if (args.length != 1) {
        return Future<ActionResult>.error(
          ArgumentError('connectionTest args = {target} 하나'),
        );
      }
      // 🔴 블록 몸통(지운 Future 를 돌려주면 자기를 기다린다).
      return _githubInFlight ??= _githubConnect(gh, ghRepo, ghDb).whenComplete(
        () {
          _githubInFlight = null;
        },
      );
    }
    final Database? db = sim;
    if (id == SettingsActionId.onboardingOperatingModeSelect && db != null) {
      return _modeSelect(db, args);
    }
    if (id == SettingsActionId.onboardingDryRunStart && db != null) {
      return _dryRunStart(db, args);
    }
    final Database? Function()? book = ledger;
    if (id == SettingsActionId.selftestIntegrityRun && book != null) {
      return _integrityRun(book, args);
    }
    final OperatorGolden? g = golden;
    if (id == SettingsActionId.selftestGoldenRun && g != null && book != null) {
      return _goldenRun(g, book, args);
    }
    final OperatorHandover? h = handover;
    if (kOperatorHandoverActions.contains(id) && h != null) {
      return _handoverRun(h, id, args);
    }
    final OperatorBackup? bk = backup;
    if (id == SettingsActionId.backupRunNow && bk != null) {
      return _backupRun(bk, args);
    }
    if (id == SettingsActionId.runtimeModeSwitchRequest && modeSwitch) {
      return _modeSwitchRequest(args);
    }
    final OperatorLivePromotion? lp = livePromotion;
    if (id == SettingsActionId.runtimeLivePromotion && lp != null) {
      return _promote(lp, args);
    }
    final OperatorPairing? pr = pairing;
    if (id == SettingsActionId.devicePairingTicketCreate && pr != null) {
      return _kept(pr.issue(_runId(), args));
    }
    if (id == SettingsActionId.deviceTokenRevoke && pr != null) {
      return _kept(pr.revoke(_runId(), args));
    }
    return Future<ActionResult>.error(
      UnsupportedError('${id.name}: operator 구현 없음(R118)'),
    );
  }

  /// 🆕 R252 — 실전 전환 요청(args = `{run_mode: LIVE}` 하나 · 그 밖 = [ArgumentError]) → 위저드로 넘김(상태 변경 0).
  Future<ActionResult> _modeSwitchRequest(Map<String, String> args) {
    if (args.length != 1 || args['run_mode'] != RunMode.live.wire) {
      return Future<ActionResult>.error(
        ArgumentError('runtimeModeSwitchRequest args = {run_mode: LIVE} 하나'),
      );
    }
    final ActionResult r = runModeSwitchRequestedResultOf(
      actionRunId: _runId(),
    );
    _results[r.actionRunId] = r;
    return Future<ActionResult>.value(r);
  }

  /// 🆕 R323 — 결과를 기록해 두고 `watch` 로 다시 준다(실패 Future = 그대로).
  Future<ActionResult> _kept(Future<ActionResult> run) async {
    final ActionResult r = await run;
    _results[r.actionRunId] = r;
    return r;
  }

  /// 🆕 R252 — 승격(엔진 저장 · 결과 = 엔진 글자 · 기록해 두고 `watch` 로 다시 준다).
  Future<ActionResult> _promote(
    OperatorLivePromotion lp,
    Map<String, String> args,
  ) async {
    final ActionResult r = await lp.run(_runId(), args);
    _results[r.actionRunId] = r;
    return r;
  }

  /// 🆕 R191 — 위저드 동작(결과 = 엔진 글자 · 기록해 두고 `watch` 로 다시 준다).
  Future<ActionResult> _handoverRun(
    OperatorHandover h,
    SettingsActionId id,
    Map<String, String> args,
  ) async {
    // 🆕 R279 — 모의 파일 처리 고름 = 모의 파일에 쓴다 · 닫힌 모의 파일 = 쓰기 0(시작 · 취소 · 확정 = 실전 쪽 · 세션 판정이 따로 막는다).
    if (id == SettingsActionId.handoverSimLedgerFate) {
      final ActionResult? closed = _closed(id, sim);
      if (closed != null) return closed;
    }
    final ActionResult r = await h.run(id, args);
    _results[r.actionRunId] = r;
    return r;
  }

  /// 🆕 계약 v1.23(01 §32 · K92) — `S13` 월 납입 제출 = 구현 없음(바인딩 = 06 `M4-12` ⑧ · 지어내지 않는다).
  @override
  Future<ActionResult> runContributionUpdate(
    ContributionUpdateSubmission submission,
  ) {
    // 🆕 E11q3(R174) — 판정 · 기록 · 문장 = 엔진(`ContributionSettingSource.change` · `contributionUpdateResultOf`) ·
    //    입력칸 글자 그대로 · 신뢰 시각을 모르면 `TRUSTED_TIME_UNKNOWN`(기기 시계로 대신 쓰지 않는다).
    final ActionResult? closed = _closed(
      SettingsActionId.settingsContributionUpdate,
      ledger?.call(),
    );
    if (closed != null) return Future<ActionResult>.value(closed);
    final ContributionSettingSource? src = contribution?.call();
    if (src == null) {
      return Future<ActionResult>.error(
        StateError('월 납입: 쓰기 창구 없음(화면 상태 · 기기 id)'),
      );
    }
    final String run = _runId();
    final ContributionChangeResult r = src.change(
      amountInput: submission.amountInput,
      actionRunId: run,
    );
    final ActionResult out = contributionUpdateResultOf(
      actionRunId: run,
      reasonCode: r.reasonCode,
      rejectedText: r.rejectedText,
    );
    _results[out.actionRunId] = out;
    return Future<ActionResult>.value(out);
  }

  @override
  Stream<ActionResult> watch(String actionRunId) {
    final ActionResult? r = _results[actionRunId];
    return r == null
        ? Stream<ActionResult>.error(StateError('모르는 동작 id'))
        : Stream<ActionResult>.value(r);
  }

  Future<ActionResult> _credentialVerify(Map<String, String> args) {
    final String? kind = args['kind'];
    if (kind == null || args.length != 1) {
      return Future<ActionResult>.error(
        ArgumentError('credentialVerify args = {kind} 하나'),
      );
    }
    KisKeySet? set;
    for (final KisKeySet s in KisKeySet.values) {
      if (s.wire == kind) set = s;
    }
    if (set == null) {
      return Future<ActionResult>.value(
        _result(
          SettingsActionId.credentialVerify,
          UiLevel.blocked,
          CredentialVerifyText.setNotYet,
        ),
      );
    }
    final KisKeySet target = set;
    final Future<ActionResult>? running = _inFlight[target];
    if (running != null) return running;
    // 🔴 블록 몸통 — `=> _inFlight.remove(..)` 는 지운 Future(자기 자신)를 돌려줘 whenComplete 가 자기를 기다린다(교착).
    final Future<ActionResult> f = _verify(target).whenComplete(() {
      _inFlight.remove(target);
    });
    _inFlight[target] = f;
    return f;
  }

  Future<ActionResult> _verify(KisKeySet set) async {
    const SettingsActionId id = SettingsActionId.credentialVerify;
    final KisCredentials? draft = secrets.draftOf(set);
    // 🆕 R464 — 채우다 만 칸 = 다 붙이라고 말한다(금고의 앞 키를 대신 검증하고 «바뀐 내용 없음»이라 하면 바뀐 줄 안다) · 서버 0.
    if (draft == null && secrets.isHalfFilled(set)) {
      return _result(id, UiLevel.act, CredentialVerifyText.incomplete);
    }
    // 🆕 E11p3d-5d(R129) — 새로 붙여넣은 값이 없으면 금고의 키를 «다시 검증»(저장 없음 · S02 OK 카드).
    final KisCredentials? creds = draft ?? await _stored(set);
    if (creds == null) {
      return secrets.isOnScreen(set)
          ? _result(id, UiLevel.act, CredentialVerifyText.incomplete)
          : _result(id, UiLevel.blocked, CredentialVerifyText.noField);
    }
    // 🆕 R262(A-2) — 실전 칸에 붙여넣은 키 = 위탁 01 만(칸이 먼저 막는다 · 여기는 다른 원천에도 지키는 두 번째 문) · 서버 0 · 저장 0 ·
    //    기록 0. 금고에 이미 든 키는 엔진이 일반 위탁 = 01 · 연금저축 = 22 로 갈음해 부른다(`liveAccountKeyOf`).
    //    🆕 R387(01 §66) — 연금저축 칸 = 22 만(같은 두 번째 문).
    final String? only = kisOnlyProductOf(set);
    if (draft != null && only != null && draft.productCode != only) {
      return _result(
        id,
        UiLevel.act,
        set == KisKeySet.pension
            ? CredentialVerifyText.productNotPension
            : CredentialVerifyText.productNotGeneralLive,
      );
    }
    final KisRestClient client = clientOf(creds);
    try {
      await client.token();
    } on KisTokenError catch (e) {
      if (e.rateLimited) {
        return _result(
          id,
          UiLevel.blocked,
          CredentialVerifyText.rateLimited,
          reasonCode: BrokerRawCodes.kisTokenRateLimited,
          retryable: true,
        );
      }
      // 🆕 미결 582 ⓑ(R430) — 서버 장애(5xx)와 증권사가 적은 까닭(오류 코드)이 없는 응답(점검 화면 등)은 키 거절이 아니다: 멀쩡한 키의
      //    기록을 거절로 바꾸면 주문이 멈춘다.
      final int? status = e.status;
      if (status == null || status >= 500 || e.errorCode == null) {
        return _result(id, UiLevel.blocked, _unreachable(set), retryable: true);
      }
      await _rejected(set, draft: draft != null);
      return _result(
        id,
        UiLevel.blocked,
        CredentialVerifyText.keyRejected,
        reasonCode: OnboardingResultCodes.credentialRejected,
      );
    }
    try {
      await KisOrderBroker(client).orderableCashKrw();
    } on KisRejected {
      await _rejected(set, draft: draft != null);
      return _result(
        id,
        UiLevel.blocked,
        _accountRejected(set),
        reasonCode: OnboardingResultCodes.credentialRejected,
      );
    } on KisTokenError {
      return _result(id, UiLevel.blocked, _unreachable(set), retryable: true);
    } on KisUnavailable {
      return _result(id, UiLevel.blocked, _unreachable(set), retryable: true);
    } on FormatException {
      return _result(id, UiLevel.blocked, _unreadable(set), retryable: true);
    }
    if (draft == null) {
      // 금고 키 다시 검증 — 저장 · 칸 비움 없음.
      _progress(set, StepState.verified, null);
      return _result(id, UiLevel.info, CredentialVerifyText.reverified);
    }
    // 🔴 🆕 R464 — 덮기 전에 앞의 키를 쥔다: 저장은 «넷 다 지우고 쓰기»라 도중에 실패하면 앞의 키까지 없어진다 → 되돌려 놓는다
    //    (되돌리기도 안 되거나 앱이 꺼지면 = «없음» → 미등록 카드 = 칸이 열린다 · 막다른 길 아님).
    final KisCredentials? before = await _stored(set);
    try {
      await storeKisCredentials(vault, set, draft);
    } on Object {
      if (before != null) {
        try {
          await storeKisCredentials(vault, set, before);
        } on Object {
          // 금고가 계속 거부한다 — 카드가 «미등록»으로 말한다.
        }
      }
      return _result(
        id,
        UiLevel.blocked,
        CredentialVerifyText.saveFailed,
        retryable: true,
      );
    }
    secrets.clearAfterSave(set);
    _progress(set, StepState.verified, null);
    keysStored?.call();
    final List<String> same = await _sameAccount(set);
    if (same.isNotEmpty) {
      return _result(
        id,
        UiLevel.watch,
        CredentialVerifyText.savedSameAccount(same),
      );
    }
    return _result(id, UiLevel.ok, CredentialVerifyText.saved);
  }

  /// 🆕 R464(미결 691) — 방금 저장한 [set] 과 같은 계좌를 가리키는 다른 실전 카드의 이름(모의 중만 · 못 읽음 = 빈 목록).
  /// 🔴 저장을 막지 않는다 — 막으면 맞바꿔 넣은 두 벌을 하나씩 고칠 때 첫 저장이 거절돼 영영 못 고친다(확정 관문이 막는다).
  Future<List<String>> _sameAccount(KisKeySet set) async {
    if (runMode?.call().isSim != true) return const <String>[];
    try {
      final List<LiveCredentialFacts> live = <LiveCredentialFacts>[
        for (final LiveAccountFacts a in await readLiveAccounts(vault)) a.key,
      ];
      for (final LiveCredentialFacts f in live) {
        if (f.kind == set.wire) return sameAccountCardsOf(f, live);
      }
      return const <String>[];
    } on Object {
      return const <String>[];
    }
  }

  /// 🆕 R129 — 금고에 저장된 그 세트의 키(없음 · 꼴 틀림 · 금고 오류 = null — 값은 검증 요청에만 쓰고 쥐지 않는다).
  Future<KisCredentials?> _stored(KisKeySet set) async {
    try {
      final KisCredentialRead r = await readKisCredentials(vault, set);
      return r is KisCredentialsStored ? r.credentials : null;
    } on Object {
      return null;
    }
  }

  /// 🆕 R125 — 세트 → 온보딩 단계(모의 = o_02 · 그 밖 = 단계 없음).
  static String? _stepOf(KisKeySet set) => switch (set) {
    KisKeySet.paper => 'o_02',
    KisKeySet.live || KisKeySet.isa || KisKeySet.pension => null,
  };

  /// 🆕 R196 — 세트 환경별 글자(모의 = 기존 표본 글자 그대로 · 실전 = 실전 글자).
  static String _accountRejected(KisKeySet set) =>
      set.environment == KisEnvironment.live
      ? CredentialVerifyText.accountRejectedLive
      : CredentialVerifyText.accountRejected;
  static String _unreachable(KisKeySet set) =>
      set.environment == KisEnvironment.live
      ? CredentialVerifyText.unreachableLive
      : CredentialVerifyText.unreachable;
  static String _unreadable(KisKeySet set) =>
      set.environment == KisEnvironment.live
      ? CredentialVerifyText.unreadableLive
      : CredentialVerifyText.unreadable;

  /// 🆕 R262(미결 233 ⓑ · 리뷰 3차 A-5) — 거절 기록. 금고 키 «다시 검증»의 거절 = 그 키가 거절됐다(INVALID) ·
  /// 새로 붙여넣은(저장 전) 키의 거절 = 금고에 쓸 키가 없을 때만 실전 기록을 적는다 — 금고에 키가 있거나 금고를 못 열어 모르면
  /// 그 키의 기록을 그대로 둔다(멀쩡한 금고 키를 INVALID 로 만들어 `LIVE_AWAITING_KEYS` 로 멈추지 않는다). 모의 o_02 = 그대로.
  Future<void> _rejected(KisKeySet set, {required bool draft}) async {
    const String code = OnboardingResultCodes.credentialRejected;
    final bool registry = !draft || await _vaultHasNoKey(set);
    _progress(set, StepState.failed, code, registry: registry);
  }

  /// 🆕 R262(A-5) — 금고에 그 세트의 쓸 키가 없다고 확실한가(칸 없음 · 꼴 틀림 = 참 · 금고 못 엶 = 모름 = 거짓).
  Future<bool> _vaultHasNoKey(KisKeySet set) async {
    try {
      return await readKisCredentials(vault, set) is! KisCredentialsStored;
    } on Object {
      return false;
    }
  }

  void _progress(
    KisKeySet set,
    StepState state,
    String? code, {
    bool registry = true,
  }) {
    if (registry) _registry(set, state);
    final Database? db = sim;
    final String? step = _stepOf(set);
    if (db == null || step == null || _isClosed(db)) return;
    SqliteOnboardingProgressStore(
      db,
      clock: clock,
    ).record(step, state, failureReasonCode: code);
  }

  /// 🆕 R196(미결 207 ⓑ) — 실전 세트 검증 결과 = 지금 운영 원장의 `credential_registry`(값 0 · 통과 = OK · 거절 = INVALID) ·
  /// 화면 원장 없음 = 적지 않는다(검증 결과 글자는 그대로).
  void _registry(KisKeySet set, StepState state) {
    final String? alias = kLiveKeyRegistryAlias[set.wire];
    final Database? db = ledger?.call();
    if (alias == null || db == null || _isClosed(db)) return;
    SqliteCredentialRegistry(db, clock: clock).recordVerification(
      alias: alias,
      kind: set.wire,
      keystoreRef: set.slotPrefix,
      passed: state == StepState.verified,
    );
  }

  /// 🔴 🆕 R483(미결 692 ⓓ) — 검증은 서버 답을 기다린다: 그 사이 실전 확정이 끝나면 모의 장부는 닫혀 있다 → 적지 않는다(닫힌 장부 =
  /// 쓰기 0 · K347). 적기 바로 앞에서 본다 · 결과 글 · 저장은 그대로(키 저장은 장부가 아니라 금고 — R279 가 뺀 까닭과 같다).
  bool _isClosed(Database db) => operatorLedgerClosed(db, clock: clock);

  Future<ActionResult> _modeSelect(Database db, Map<String, String> args) {
    const SettingsActionId id = SettingsActionId.onboardingOperatingModeSelect;
    final String? wire = args['operating_mode'];
    OperatingMode? mode;
    for (final OperatingMode m in OperatingMode.values) {
      if (m.wire == wire) mode = m;
    }
    if (mode == null || args.length != 1) {
      return Future<ActionResult>.error(
        ArgumentError(
          'onboardingOperatingModeSelect args = {operating_mode} 하나',
        ),
      );
    }
    final ActionResult? closed = _closed(id, db);
    if (closed != null) return Future<ActionResult>.value(closed);
    final OnboardingOutcome out = SqliteOnboardingStore(
      db,
      clock: clock,
    ).selectOperatingMode(mode);
    return Future<ActionResult>.value(
      out.ok
          ? _result(id, UiLevel.ok, kOnboardingModeSelectedText)
          : _result(
              id,
              UiLevel.blocked,
              out.reasonCode == OnboardingResultCodes.choiceCommitted
                  ? kOnboardingModeCommittedText
                  : out.headline,
              reasonCode: out.reasonCode,
            ),
    );
  }

  /// 🆕 E11p4c(R127) — `onboardingDryRunStart{}` = 엔진 `dryRunStart`(모드 행 · 시딩 · committed_at 한 트랜잭션 · 계층 B 카드 = 엔진 값) ·
  /// 통과 · 되돌림 문장 = 표본 글자 · 앞 조건 거부(마무리 VM 이 동작을 내기 전에 막는 것들) = 엔진 문장 · 코드 그대로.
  Future<ActionResult> _dryRunStart(Database db, Map<String, String> args) {
    const SettingsActionId id = SettingsActionId.onboardingDryRunStart;
    if (args.isNotEmpty) {
      return Future<ActionResult>.error(
        ArgumentError('onboardingDryRunStart args = {}'),
      );
    }
    final ActionResult? closed = _closed(id, db);
    if (closed != null) return Future<ActionResult>.value(closed);
    final OnboardingOutcome out = SqliteOnboardingStore(
      db,
      clock: clock,
    ).dryRunStart(card: p0sTierBCard());
    if (out.ok) {
      // 🆕 리뷰 3차 H1-1(R261 · 미결 235 ⓐ) — 엔진 깨어남 한 번(셸 플래그 · FGS — 다음 알람까지 뼈대로 두지 않는다 · 기다리지 않는다).
      final Future<void> Function()? w = wake;
      if (w != null) unawaited(w());
      return Future<ActionResult>.value(
        _result(id, UiLevel.ok, kOnboardingDryRunStartedText),
      );
    }
    final bool rolledBack =
        out.reasonCode == OnboardingResultCodes.dryRunStartRolledBack;
    return Future<ActionResult>.value(
      _result(
        id,
        UiLevel.blocked,
        rolledBack ? kOnboardingDryRunRolledBackText : out.headline,
        reasonCode: out.reasonCode,
      ),
    );
  }
}

/// 🆕 R307 — o_10 · o_09 걸음(겹침 막기 열쇠 · 🔴 C-12 — 문자열 switch 의 전부 받기 대신 빠짐없는 enum).
enum _HcStep {
  /// o_10 연결 확인.
  connect,

  /// o_09 시험 알림 보내기(다시 보내기 같음).
  notifySend,

  /// o_09 받음 확인.
  notifyConfirm,
}
