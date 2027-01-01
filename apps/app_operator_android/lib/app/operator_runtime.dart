// operator 실행 묶음(E11p3d-1 · 설계 13 §8 R104) — 엔진과 화면이 함께 쓰는 원장 · 화면 상태 · 딥링크 중계.
//
// 🔴 원장 연결은 프로세스에 하나 — 엔진(깨어남)과 화면(읽기 모델)이 같은 `LedgerFiles` 를 쓴다(갱신 알림 = 같은 연결).
// 🔴 화면 상태 = 마지막 깨어남의 기동 판정(`operatorViewOf`) — 깨어남마다 다시 정한다(모드 전환 뒤 낡은 파일을 보지 않게).
// 🔴 딥링크(FGS 탭 등)는 화면이 설 때까지 기다렸다가 연다 — 차가운 시작에서 내비게이터가 없으면 잃지 않게 맨 마지막 하나를 쥔다.
// 🆕 리뷰 3차 H1(설계 13 §8 R261 · 01 §8 미결 235) — 화면 동작 뒤 엔진 깨어남 창구(`wakeNow` · 조립 = 호스트 `wakeNow`) — 화면 상태 ·
//    FGS 가 다음 알람까지 옛 상태로 남지 않게 · 커밋 뒤 닫힌 모의 원장을 화면 상태로 쥐지 않는다.
// 🆕 미결 244(설계 13 §8 R271 O8) — 깨어남 뒤 push 칸 = 읽기 모델(`rm_push`) → 운영 폰 공유 표(`op_push` · X2 미러 · X5 스탬프) 차례로
//    한 칸(겹침 0 · 하나가 던져도 다음은 간다).

import 'dart:async';

import 'package:core_engine/core_engine.dart'
    show
        BiometricOutcome,
        DeviceRiskFacts,
        ExchangeCalendar,
        JobHeartbeat,
        LiveObservationConfig,
        Market,
        OperationsConfig,
        OrderBroker,
        OrderStop,
        ReissueItem,
        SecretVault,
        TrustedClock,
        WatchdogRemote,
        WhatIfConfig,
        contributionKstDay,
        contributionSettingOf,
        frozenExchangeCalendar,
        journalSleeveCatalogOf;
import 'package:data_sync/data_sync.dart'
    show
        CommandConsumeReport,
        CommandOpenReader,
        GapRebuildReport,
        LedgerStampReader,
        OpsPusher,
        GithubArchiveOnboarding,
        GithubArchiveRepoFile,
        HealthchecksOnboarding,
        P0sHumanDecision,
        PairingRpc,
        ReadModelPusher,
        SqliteJournalSource,
        SqliteModeStore,
        SupabaseAuth,
        SupabaseDeviceLedger,
        SupabaseFirstClaim,
        SupabaseRoundTripState,
        SupabaseServerTime,
        SupabaseX1Emergency,
        contributionRowsOf,
        journalRangePresetsFromLedger,
        watchLedgerQuery;
import 'package:domain_contracts/domain_contracts.dart'
    show
        AppLinkOpener,
        BiometricPurpose,
        Clock,
        ConfigRepository,
        ContributionSetting,
        DateRange,
        FeatureFlags,
        LedgerFile,
        RunMode,
        SleeveCatalogEntry,
        TradeDate;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart'
    show AlarmTrouble, JobCalendars;

import '../engine/command_wiring.dart' show orderStopAfter;
import '../engine/engine_boot.dart' show EngineBoot;
import '../engine/fgs_status_source.dart' show UnknownTrustedClock;
import '../engine/lease_wiring.dart' show LeaseRemoteOf;
import '../engine/ledger_files.dart';
import '../engine/operator_engine.dart' show EngineWakeReport;
import '../platform/android_ops.dart'
    show PermissionRequestOutcome, QrScanResult;
import '../secret/secret_handoff.dart' show ClipboardJanitor, SecretHandoff;
import 'operator_golden.dart' show OperatorGolden;
import 'operator_onboarding.dart' show OnboardingProbe;
import 'operator_view.dart';
import 'operator_x1_plan.dart' show OperatorX1PlanPlatform;
import 'operator_x1_receive.dart' show OperatorX1PlanReceive;
import 'secure_screen.dart';
import 'view_stream.dart';

/// 🆕 미결 243 ⓑ(설계 13 §8 R276 · 계약 v1.39 K350) — 생체 확인 창구(플랫폼 `AndroidOps.biometricSign`) · [BiometricPurpose] = 무엇에
/// 동의하는가(대화상자 글자만 고른다 · 🔴 게이트 판정 = 결과뿐 · 목적 무관).
typedef BiometricAsk = Future<BiometricOutcome> Function(
  BiometricPurpose purpose,
);

/// operator 실행 묶음.
class OperatorRuntime {
  /// 만든다 — [files] = 엔진 원장 폴더의 원장(열린 채로 넘긴다) · [secure] · [openExternal] = 플랫폼(시험 = 기본값 · 아무것도 안 함).
  OperatorRuntime({
    required this.files,
    required this.clock,
    SecureScreen? secure,
    Future<bool> Function(String url)? openExternal,
    JobCalendars? calendars,
    this.watchdogRemote,
    this.watchdogHeartbeat,
    SecretHandoff? secrets,
    ClipboardJanitor? clipboard,
    this.vault,
    this.kisHttp,
    this.onboardingProbe,
    this.askNotifications,
    this.foreground,
    this.deviceProbe,
    this.deviceId,
    this.humanDecision,
    TrustedClock? trusted,
    this.refreshTrusted,
    this.supabaseTime,
    this.supabaseAuth,
    this.healthchecksOnboarding,
    this.githubArchiveOnboarding,
    this.githubArchiveRepo,
    this.firstClaim,
    this.x1Emergency,
    this.x1PlanReceive,
    this.x1PlanPlatform,
    this.pairingRpc,
    this.deviceLedger,
    this.supabaseRoundTrip,
    this.leaseRemote,
    this.biometricSign,
    this.qrScan,
    this.golden,
    this.liveObservation,
    this.operations,
    this.freshRecon,
    this.gapRebuild,
    this.killBrokers,
    this.readModelPusher,
    this.opsPusher,
    this.ledgerStampReader,
    this.commandOpen,
  }) : secure = secure ?? SecureScreen(_noSecure),
       trusted = trusted ?? const UnknownTrustedClock(),
       secrets = secrets ?? SecretHandoff(),
       clipboard = clipboard ?? ClipboardJanitor(),
       openExternal = openExternal ?? _noExternal,
       calendars =
           calendars ??
           JobCalendars(
             kr: frozenExchangeCalendar(Market.kr),
             us: frozenExchangeCalendar(Market.us),
           ) {
    // 🆕 D9f2b2a(설계 13 §8 R348 · 01 §8 미결 374 ⓔ) — 받기 접수 = 놓은 원장으로 엔진 깨어남 한 번(기동 판정이 live 를 다시 찾는다 ·
    //    다음 알람을 기다리지 않는다 · 기다리지 않는다).
    x1PlanReceive?.received.addListener(_wakeAfterReceive);
    // 🆕 D9g3(설계 13 §8 R364 DG10 · 01 §8 미결 429) — 비상 복원 접수도 같은 깨어남(놓은 live 로 기동 판정 · 화면 상태를 다시 세운다).
    x1EmergencyRestored.addListener(_wakeAfterReceive);
  }

  void _wakeAfterReceive() => unawaited(wakeNow());

  /// 🆕 D9g3(R364 DG10) — X1 비상 복원이 접수될 때마다 하나 오른다(엔진 깨어남 · 복구 화면이 live 원장을 다시 찾는 신호 · 원장 쓰기 0).
  final ValueNotifier<int> x1EmergencyRestored = ValueNotifier<int>(0);

  /// 🆕 R377(설계 13 §8 R377 · 01 §8 미결 446) — 재발급을 기록한 뒤 이 폰 금고 값이 바뀐 항목(비상 화면이 읽을 때마다 다시 센다 · 화면 행 ·
  /// 재발급 칸의 차례가 같은 값을 본다 · 🔴 항목 이름만 — 값 · 지문 0 · 원장 쓰기 0).
  final ValueNotifier<Set<ReissueItem>> x1ReissueStale =
      ValueNotifier<Set<ReissueItem>>(const <ReissueItem>{});

  /// 🆕 R412(01 §69 K551 · 미결 531) — 복원한 이 폰 금고에 없는 실전 키 세트(`CredentialKindCodes` · 복구 화면이 읽을 때마다 다시 센다 ·
  /// 🔴 세트 이름만 — 값 0 · 원장 쓰기 0).
  final ValueNotifier<Set<String>> x1KeysMissing = ValueNotifier<Set<String>>(
    const <String>{},
  );

  /// 🆕 R412 — 증권사 키를 금고에 저장할 때마다 하나 오른다(복구 화면이 곧바로 다시 센다 — 1분 주기를 기다리지 않는다).
  final ValueNotifier<int> kisKeysStored = ValueNotifier<int>(0);

  /// 🆕 E11p3d-2(R109) — 시장 달력(감시 보드 · 엔진과 같은 동결 달력).
  final JobCalendars calendars;

  /// 🆕 R109 — 바깥 감시 체크 목록(없음 = 보드가 «바깥을 읽지 못했습니다»).
  final WatchdogRemote? watchdogRemote;

  /// 🆕 R457(01 §8 미결 663 ㉮ · 설계 13 §8 R106 AK8) — 바깥 감시에 신호를 보내는 창구(실전 확정 직후 새 체크의 첫 핑 · 엔진의 잡 핑과 같은
  /// 포트 · 없음 = 첫 핑 0 — 확정은 그대로).
  final JobHeartbeat? watchdogHeartbeat;

  static Future<void> _noSecure(bool on) async {}
  static Future<bool> _noExternal(String url) async => false;

  /// 🆕 E11p3d-5(R107) — 캡처 막기 겹침 세기(FLAG_SECURE).
  final SecureScreen secure;

  /// 🆕 E11p3d-5b(R115) — 시크릿 칸 ↔ 검증 동작 넘김(값은 위젯 상태에만).
  final SecretHandoff secrets;

  /// 🆕 R115 — 붙여넣은 뒤 60초 클립보드 정리.
  final ClipboardJanitor clipboard;

  /// 🆕 E11p3d-5c(R118) — 키 금고(검증 통과 뒤 저장 · 없음 = 설정 동작 부재).
  final SecretVault? vault;

  /// 🆕 R118 — 키 검증용 HTTP(모의 서버만 · 없음 = 설정 동작 부재).
  final http.Client? kisHttp;

  /// 🆕 E11p4b(R125) — 온보딩 실측(알림 권한 · 배터리 예외 · 없음 = 진척 행만).
  final Future<OnboardingProbe?> Function()? onboardingProbe;

  /// 🆕 R501(01 §8 미결 769) — 알림 권한을 묻는다(시스템 화면을 띄운 결과 · 허용 여부는 [onboardingProbe] 로 다시 잰다 · 없음 = 묻지 않는다).
  final Future<PermissionRequestOutcome> Function()? askNotifications;

  /// 🆕 R501 — 앱이 앞으로 올 때마다 부른다(돌려주는 것 = 그만 듣기) · 시스템 화면에서 돌아오면 [onboardingProbe] 를 바로 다시 잰다 ·
  /// 없음 = 주기(1분)만.
  final void Function() Function(void Function() onFront)? foreground;

  /// 🆕 E11p3d-5g(R142) — 이 기기 id(백업 제외 자리 · `AndroidOps.deviceId` · 없음 = 못 얻음 · 플랫폼 밖).
  /// 🔴 X1 «이 기기» 판정 재료 — 엔진 기동 입력(`BootInputs.deviceId`)은 엔진 E16t2b 가 넣는다.
  final String? deviceId;

  /// 🆕 E11p4e(R154) — 발주자가 정한 사람 값(A 종목 · 전략 → 계좌 별칭 · 표시 글자 — R153 · 자산 `p0s_human.json`) ·
  /// 없음 = 못 읽음 · 플랫폼 밖. 🔴 «정한 값»이지 «지금 설정»이 아니다 — 지금 설정 = 모의 개시 판(`currentP0sOpsConfig`).
  final P0sHumanDecision? humanDecision;

  /// 🆕 E11p4h(R157) — 신뢰 시각(서약 쓰기 · 12월 창 판정 — 기기 시계 아님). 🔴 실물 = 🆕 E11k-a(R197) Supabase 서버 시각
  /// 기준점(`AnchoredTrustedClock` · 조립 = `platform/bootstrap.dart`) — 연결 전(o_07 ②) · 못 잼 = «모름»(쓰기는 엔진이
  /// `TRUSTED_TIME_UNKNOWN` 으로 거부한다). 🔴 화면 · 엔진이 이 하나를 같이 쓴다(프로세스에 하나).
  final TrustedClock trusted;

  /// 🆕 E11k-a(R197) — [trusted] 를 서버 시각으로 한 번 다시 잰다(새 기준점 = true · 던지지 않는다) · 없음 = 잴 것 없음
  /// (시험 · 플랫폼 밖). 부르는 곳 = 앞 화면 갱신(`TrustedTimeKeeper`) · 엔진 깨어남.
  final Future<bool> Function()? refreshTrusted;

  /// 🆕 E11k-c(R206) — o_07 ② 연결 확인의 서버 시각(붙여 넣은 값으로 잼 · 없음 = 연결 확인 구현 없음 · 시험 · 플랫폼 밖).
  final SupabaseServerTime? supabaseTime;

  /// 🆕 R307 — o_10 healthchecks.io 연결 · o_09 시험 알림 왕복(붙여 넣은 키 · 저장된 키 · 없음 = 구현 없음 · 시험 · 플랫폼 밖).
  final HealthchecksOnboarding? healthchecksOnboarding;

  /// 🆕 R308 — o_08 GitHub 데이터 저장소 연결(붙여 넣은 이름 · 토큰 → 저장소 읽기 · 빈 커밋 · 없음 = 구현 없음 · 시험 · 플랫폼 밖).
  final GithubArchiveOnboarding? githubArchiveOnboarding;

  /// 🆕 R308 — o_08 저장소 이름 자리(🔴 금고 밖 · 원장 밖 파일 — 01 §8 362 ⓐ · 없음 = 구현 없음).
  final GithubArchiveRepoFile? githubArchiveRepo;

  /// 🆕 E11k-d2(R216) — o_07 ③ 로그인 · 세션(접근 토큰 = 메모리 · 새로고침 토큰 = 금고 · 없음 = 로그인 구현 없음).
  final SupabaseAuth? supabaseAuth;

  /// 🆕 E11k-e3(R229) — O-04 ⑤ 복구 카드 · 첫 클레임 흐름(프로세스에 하나 — 발급한 카드를 메모리에 쥔다 · 없음 = 기기 id 없음 ·
  /// 플랫폼 밖 → ⑤ 원천 없음).
  final SupabaseFirstClaim? firstClaim;

  /// 🆕 E16t3c(R244) — X1-3 비상 시작 흐름(새 복구 카드를 메모리에 쥔다 · 프로세스에 하나 · 없음 = 기기 id 없음 · 플랫폼 밖 →
  /// 비상 시작 = 오류 · 복구 코드 자리 부재).
  final SupabaseX1Emergency? x1Emergency;

  /// 🆕 D9f2a(R344 · 미결 374 ⓒ) — X1 계획 이전 새 폰 받기(없음 = 기기 id 없음 · 플랫폼 밖 → 받기 준비 화면 0 · 막힘 문장 그대로).
  final OperatorX1PlanReceive? x1PlanReceive;

  /// 🆕 D9f2c(R355 · 미결 374 ⓐ) — X1 옛 폰 7 · 8 · 9단계 · 재발급 플랫폼 몫(`device_retire` · 알람 비우기 + FGS 내리기 · 없음 = 기기 id
  /// 없음 · 플랫폼 밖 → 4단계부터 재료 없음 = «아직 열리지 않았다»).
  final OperatorX1PlanPlatform? x1PlanPlatform;

  /// 🆕 미결 342 ⓐ(설계 13 §8 R358) — S06 조회 기기 페어링 클라이언트(`SupabasePairingRpc` · 같은 로그인 세션 · 발급 · 폐기 · 없음 = 기기 id
  /// 없음 · 플랫폼 밖 → S06 QR 카드 · 발급 · 폐기 동작 부재).
  final PairingRpc? pairingRpc;

  /// 🆕 R248 — R-01 기기 원장 읽기(`app_device` · `operator_lease` · 같은 로그인 세션 · 읽기만 · 없음 = 로그인 구현 없음 ·
  /// 플랫폼 밖 → O-00 «기존 계정에서 다시 시작하기» 링크 없음).
  final SupabaseDeviceLedger? deviceLedger;

  /// 🆕 R287(01 §8 미결 250 · 270) — o_07 ④ 쓰기-읽기 왕복 한 번(던지지 않는다 · 없음 = 기기 id 없음 · 플랫폼 밖 → o_07 · o_01 은
  /// 그대로 · SQL 칸 부재). 부르는 곳 = 처음 시작하기 단계 화면뿐(R-01 = 쓰기 0).
  final Future<SupabaseRoundTripState> Function()? supabaseRoundTrip;

  /// 🆕 E11k-e3(R229 F8) — 원격 리스 원천(live · simBroker 판정에만 끼운다 · 엔진과 같은 하나 · 없음 = 실물 전과 같다).
  final LeaseRemoteOf? leaseRemote;

  /// 🆕 E11o-d(R167) — 골든 기기 실행기(자산 = 엔진 패키지 · 없음 = 플랫폼 밖 → S10 «판정 보류» · ④ 원천 없음).
  final OperatorGolden? golden;

  /// 🆕 E11q-c1(R191) — M5-11 위저드 커밋 창 판정의 관찰 일수(운영 설정 `live_dry_run_observation_trading_days` ·
  /// 없음 = 못 읽음 · 플랫폼 밖 → 위저드 = «운영 설정 없음» 오류 · 지어내지 않는다).
  final LiveObservationConfig? liveObservation;

  /// 🆕 E16j-b — 운영 설정(자산 `operations.json` · X1 관찰 일수 · 재개 사다리 — 🔴 잠정 값 그대로 읽기만 · 없음 = 못 읽음 ·
  /// 플랫폼 밖 → X1 게이트 · RECOVERY_FULL 판정 0).
  final OperationsConfig? operations;

  /// 🆕 E16j-a(R227 · 01 §8 미결 217 ⓒ) — 정정 직전 재대사(화면 상태의 원장 · 그 집행일 → diff id 들 · 못 하면 null ·
  /// 없음 = 플랫폼 밖 → 정정 = «잠시 뒤 다시» · 지어내지 않는다).
  final Future<Set<String>?> Function(OperatorView view, TradeDate tradeDate)?
  freshRecon;

  /// 🆕 R407(01 §8 미결 375 ⓐ) — 새 폰 갭 재구성(복원한 live 원장 → 증권사 체결 · 잔고 조회 · 주문 0 · 못 하면 던진다 · 없음 =
  /// 플랫폼 밖 · 기기 id 없음 → 화면 = 막힘 문장).
  final Future<GapRebuildReport> Function(Database live)? gapRebuild;

  /// 🆕 R309(01 §8 미결 239) — 킬스위치 미체결 취소의 브로커(계좌 별칭 → 브로커 · 실행 모드마다 · 부를 때마다 새로) — 실계좌(live)만 비어 있지
  /// 않다 · 엔진과 같은 KIS 부품(유량 문 · 토큰 하나) · 없음 = 플랫폼 밖 → 취소 경로 0(엔진이 «그대로 남습니다» 보고).
  final Map<String, OrderBroker> Function(RunMode mode)? killBrokers;

  /// 🆕 E11p4j(R159) — 생체 확인(플랫폼 · `AndroidOps.biometricSign` · 없음 = 할 수 없음) · 🆕 R276 — 부르는 곳이 목적을 넘긴다
  /// (서약 서명 · 실전 전환 시작 · 실제 주문 켜기 · X1 이어받기).
  final BiometricAsk? biometricSign;

  /// 🆕 D9f2b2b(설계 13 §8 R349 · 01 §8 미결 374 ⓒ) — X1 넘김 QR 읽기(플랫폼 `AndroidOps.scanQr` · Google 코드 스캐너) · 없음 = 받기
  /// 스캔 칸 0(받기 준비 화면 대신 막힘 문장 그대로).
  final Future<QrScanResult> Function()? qrScan;

  /// 🆕 E11p3d-2c(R136) — H-03 기기 측정(저장공간 · 배터리 · 보안 패치 · 온도 — 값만 · 없음 = 기기 리스크 원천 없음).
  final Future<DeviceRiskFacts> Function()? deviceProbe;

  /// 🆕 R107 — 바깥 링크 열기(https 만).
  final Future<bool> Function(String url) openExternal;

  /// 엔진 · 화면 공용 원장.
  final LedgerFiles files;

  /// 기기 시계.
  final Clock clock;

  /// 화면 상태(온보딩 미완 · 첫 깨어남 전 = null).
  final ValueNotifier<OperatorView?> view = ValueNotifier<OperatorView?>(null);

  /// 🆕 미결 449(설계 13 §8 R380) — 다음 알람의 탈(적는 곳 = 플랫폼 호스트 · 재무장할 때마다 · 읽는 곳 = 감시 보드 · 플랫폼 밖 = 없음) —
  /// 메모리뿐이다(원장 쓰기 0 — 프로세스가 새로 뜨면 알람부터 다시 건다).
  final ValueNotifier<AlarmTrouble> alarms = ValueNotifier<AlarmTrouble>(
    AlarmTrouble.none,
  );

  /// 🆕 E11l2c-2(설계 13 §8 R264 · 01 §8 미결 241 ⓐ) — 읽기 모델 push 포트(`SupabaseReadModelPush` · 같은 로그인 세션 ·
  /// 시크릿 관문 · 없음 = 플랫폼 밖 → push 0).
  final ReadModelPusher? readModelPusher;

  /// 🆕 미결 244(설계 13 §8 R271 O1 · O8) — 운영 폰 공유 표 push 포트(`SupabaseOpsPush` · 같은 로그인 세션 · 시크릿 관문 ·
  /// 없음 = 플랫폼 밖 → X2 미러 · X5 스탬프 push 0).
  final OpsPusher? opsPusher;

  /// 🆕 E11m-a(설계 13 §8 R274) — 뷰어 명령 당김 포트(`SupabaseCommandOpen` · 같은 로그인 세션 · 실행 = 엔진 깨어남의 회차 앞 ·
  /// ack = [opsPusher] · 없음 = 플랫폼 밖 → 소비 0).
  final CommandOpenReader? commandOpen;

  /// 🆕 미결 244 ⓑ(R271 O5) — X5 원격 스탬프 대조 읽기(`ledger_stamp` · 없음 = 플랫폼 밖 → 스탬프 실행기 0).
  final LedgerStampReader? ledgerStampReader;

  /// 🆕 R465(설계 13 §8 · 리뷰 6차 L1-01) — 기동 판정 직후(명령 소비 · 회차 앞): 화면 상태가 아직 없으면 먼저 세운다 — 앱이 새로 뜬 뒤
  /// 첫 깨어남이 주문 회차여도 그동안 화면과 킬스위치가 있다.
  /// 🔴 이미 서 있으면 그대로 둔다(바꾸는 것 = 깨어남 끝의 [onWake] 한 번) · push 0(올리기도 끝에서 한 번) · 온보딩 미완 = 없음 그대로.
  void onBoot(EngineBoot boot) => view.value ??= operatorViewOf(boot, files);

  /// 깨어남 보고 → 화면 상태 → 🆕 E11l2c-2 읽기 모델 push 한 번(기다리지 않는다 · 겹침 0).
  void onWake(EngineWakeReport report) {
    view.value = operatorViewOf(report.boot, files);
    unawaited(pushReadModelsOnce());
  }

  /// 🔴 🆕 R315(미결 295) — 깨어남이 원장을 거부했다: 화면이 쓰던 원장의 파일이 사라졌으면 화면 상태를 비운다(그 연결에 쓰는 것은
  /// 프로세스와 함께 사라진다 — 킬스위치가 «됐다»고 하고 남지 않는 일이 없게) · 그 밖의 거부 = 그대로(R299 LR12).
  void onLedgerRefused() {
    if (files.lost(view.value?.db)) view.value = null;
  }

  /// 🆕 R484(01 §8 미결 693 ⓑ) — 마지막 명령 확인이 남긴, 사람이 풀 때까지 모든 회차가 막히는 까닭(없음 = null · 메모리뿐 — 프로세스가
  /// 새로 뜨면 첫 깨어남의 확인이 다시 채운다 · 읽는 곳 = `operatorOrderStopOf`).
  final ValueNotifier<OrderStop?> commandStop = ValueNotifier<OrderStop?>(null);

  /// 🆕 R484 — 명령 확인 한 번의 보고(엔진 깨어남 · 사이 당김) → [commandStop].
  void onCommandReport(
    CommandConsumeReport report, {
    required bool needsHand,
  }) => commandStop.value = orderStopAfter(
    report,
    needsHand: needsHand,
    before: commandStop.value,
  );

  Future<void> Function()? _readModelPush;
  Future<void> Function()? _opsPush;
  bool _pushing = false;

  /// 🆕 E11l2c-2 — 읽기 모델 push 한 번을 단다(조립 = `main.dart` · 화면과 같은 루트 컨테이너의 창구).
  void attachReadModelPush(Future<void> Function() push) =>
      _readModelPush = push;

  /// 🆕 미결 244(R271 O8) — 운영 폰 공유 표 push 한 번을 단다(조립 = `main.dart` · 읽기 모델 push 뒤 같은 칸).
  void attachOpsPush(Future<void> Function() push) => _opsPush = push;

  Future<void> Function()? _archive;

  /// 🆕 R353(미결 365 · Z2) — 일일 아카이브 한 번을 단다(조립 = `main.dart` · 운영 폰 공유 표 push 뒤 같은 칸 · 셋째 차례 ·
  /// 잡 표 등록 = 미결 408).
  void attachArchive(Future<void> Function() run) => _archive = run;

  /// 🆕 E11l2c-2 — 단 push 를 한 번 돌린다(앞 push 가 돌고 있으면 건너뜀 · 던지지 않는다 · 끝나면 완료) ·
  /// 🆕 R271 — 읽기 모델 → 운영 폰 공유 표 차례(하나가 던져도 다음은 간다) · 🆕 R353 → 일일 아카이브.
  Future<void> pushReadModelsOnce() async {
    final List<Future<void> Function()> pushes = <Future<void> Function()>[
      ?_readModelPush,
      ?_opsPush,
      ?_archive,
    ];
    if (pushes.isEmpty || _pushing) return;
    _pushing = true;
    try {
      for (final Future<void> Function() push in pushes) {
        try {
          await push();
        } on Object {
          // push 실패의 기록 = data_sync 로컬 상태(PUSH_LAG · PUSH_FAILED) · 보고서 — 화면 · 깨어남 · 다음 push 는 그대로 간다.
        }
      }
    } finally {
      _pushing = false;
    }
  }

  Future<void> Function()? _wake;

  /// 🆕 리뷰 3차 H1(설계 13 §8 R261 · 01 §8 미결 235) — 엔진 깨어남 창구를 단다(조립 = 플랫폼 호스트 `wakeNow` · 프로세스에 하나).
  void attachWake(Future<void> Function() wake) => _wake = wake;

  Future<void> Function()? _survival;
  bool _survivalAsked = false;

  /// 🆕 R306 — o_11 5분 실측의 시작 창구를 단다(조립 = 플랫폼 호스트 · 화면이 먼저 물었으면 그때 한 번 시작한다).
  void attachSurvival(Future<void> Function() start) {
    _survival = start;
    if (!_survivalAsked) return;
    _survivalAsked = false;
    unawaited(startSurvival());
  }

  /// 🆕 R306 — o_11 5분 실측을 시작한다(o_11 상세를 열 때 · 차례 · 재는 중 판정 = 실측기 · 던지지 않는다 · 창구 없음 = 단 뒤에).
  Future<void> startSurvival() async {
    final Future<void> Function()? start = _survival;
    if (start == null) {
      _survivalAsked = true;
      return;
    }
    try {
      await start();
    } on Object {
      // 실측 실패 = 진척 행 그대로(다시 열면 다시 잰다).
    }
  }

  /// 🆕 R261 — 화면 상태를 바꾸는 동작(온보딩 마무리 · 모의 개시 · simToAuto 커밋 · 승격 · 안전 명령) 뒤 엔진 깨어남 한 번
  /// (기동 판정 → 회차 → FGS → [onWake] — 다음 알람을 기다리지 않는다) · 끝나면 완료 · 던지지 않는다 · 창구 없음(플랫폼 밖 · 시험) =
  /// 깨어남 0.
  /// 🔴 끝난 뒤에도 화면 상태가 닫힌(CLOSE) 모의 원장이면 비운다 — 커밋 뒤 깨어남이 실패해도 닫힌 원장에 조용히 쓰지 않게(다음
  ///    깨어남까지 쓰기 = «화면 상태 없음» 오류 · H1-2) · 🆕 R276(미결 243 ⓓ · K347) — 커밋 ~ 깨어남 끝 틈의 명령 = 명령 창구가
  ///    거부 접수증 `LEDGER_CLOSED`(쓰기 0).
  Future<void> wakeNow() async {
    final Future<void> Function()? wake = _wake;
    if (wake != null) {
      try {
        await wake();
      } on Object {
        // 깨어남 실패의 기록 · 알림 = 엔진 몫(호스트 줄) — 화면 동작은 이미 끝났다.
      }
    }
    final OperatorView? v = view.value;
    if (v != null &&
        identical(v.db, files.sim) &&
        SqliteModeStore(files.sim, LedgerFile.sim, clock: clock).closed()) {
      view.value = null;
    }
  }
}

/// 🔴 셸 설정 원천 — 플래그 = 화면 상태 · 🆕 월 납입 = 엔진 운영값(R120) · 🆕 E11q-q4a 슬리브 목록 = 엔진 P0S 이름표(새틀라이트 행 0) ·
/// 기간 프리셋 = 엔진 거래일 달력(전체 = 원장 첫 의도 날 · 날이 바뀌면 주기가 다시 낸다).
class OperatorConfigRepository implements ConfigRepository {
  /// 만든다 — [clock] · [kr] = 월 납입 읽기(오늘 · 적용 회차) · [tick] = 시간만 흐를 때 다시 계산하는 주기.
  OperatorConfigRepository(
    this._view, {
    required this.clock,
    required this.kr,
    this.tick = const Duration(minutes: 1),
  });

  final ValueListenable<OperatorView?> _view;

  /// 기기 시계(🔴 읽기는 신뢰 시각을 모르면 기기 시계 — 엔진 R54 J6 · 읽기는 상태를 바꾸지 않는다).
  final Clock clock;

  /// 국내 달력(적용 회차).
  final ExchangeCalendar kr;

  /// 다시 계산하는 주기(달이 바뀌어 예정 값이 지금 값이 되는 몫).
  final Duration tick;

  @override
  Stream<FeatureFlags> watchFlags() {
    late final StreamController<FeatureFlags> c;
    void push() {
      final OperatorView? v = _view.value;
      if (v != null && !c.isClosed) c.add(v.flags);
    }

    c = StreamController<FeatureFlags>(
      onListen: () {
        push();
        _view.addListener(push);
      },
      onCancel: () {
        _view.removeListener(push);
        return c.close();
      },
    );
    return c.stream;
  }

  /// 🆕 E11q-q4a — 슬리브 목록(엔진 P0S 이름표 · A · B · C · POT(A 소속) — 원장 무관 · 한 번).
  @override
  Stream<List<SleeveCatalogEntry>> watchSleeves() =>
      Stream<List<SleeveCatalogEntry>>.value(
        journalSleeveCatalogOf(WhatIfConfig.defaults),
      );

  List<DateRange> _presetsOf(OperatorView v) =>
      journalRangePresetsFromLedger(v.db, kr: kr, nowUtc: clock.nowUtc());

  /// 🆕 E11q-q4a — 기간 프리셋(엔진 · 거래일 달력) — 의도가 쌓이면(전체 = 첫 날) · 주기마다(날이 바뀜) · 화면 상태마다 ·
  /// 🔴 바뀐 목록만(목록은 값 비교 — 같은 프리셋을 다시 내면 J-1 기본 조건이 다시 서 목록이 뼈대로 깜빡인다) ·
  /// 화면 상태 없음 = 오류.
  @override
  Stream<List<DateRange>> watchRangePresets() => followView<List<DateRange>>(
    view: _view,
    changes: (OperatorView v) => watchLedgerQuery<List<DateRange>>(
      v.db,
      SqliteJournalSource.presetTables,
      () => _presetsOf(v),
    ),
    now: _presetsOf,
    tick: tick,
    noView: () => StateError('기간 프리셋: 화면 상태 없음(온보딩 전)'),
    equals: listEquals,
  );

  /// 🆕 R120 — 화면 상태 원장의 월 납입(엔진 `contributionSettingOf` · 기록 없음 = P0S 기본값).
  ContributionSetting _contributionOf(OperatorView v) {
    final DateTime now = clock.nowUtc();
    return contributionSettingOf(
      rows: contributionRowsOf(v.db),
      todayKst: contributionKstDay(now),
      observedAtUtc: now,
      kr: kr,
    );
  }

  /// 🆕 R120 — 월 납입 = 엔진 운영값(`operating_param_log`) · 기록마다 · 주기마다 · 화면 상태마다 · 바뀐 값만 ·
  /// 화면 상태 없음 = 오류.
  @override
  Stream<ContributionSetting> watchContributionSetting() =>
      followView<ContributionSetting>(
        view: _view,
        changes: (OperatorView v) => watchLedgerQuery<ContributionSetting>(
          v.db,
          const <String>{'operating_param_log'},
          () => _contributionOf(v),
        ),
        now: _contributionOf,
        tick: tick,
        noView: () => StateError('월 납입: 화면 상태 없음(온보딩 전)'),
      );
}

/// 🔴 딥링크 중계 — 화면이 설 때까지 맨 마지막 링크 하나를 쥐었다가 연다.
class LinkRelay {
  /// 만든다 — [opener] = 셸 링크 열기(내비게이터가 없으면 아무것도 안 한다) · [ready] = 화면이 섰나.
  LinkRelay({required this.opener, required this.ready});

  /// 링크 열기.
  final AppLinkOpener Function() opener;

  /// 화면(내비게이터)이 섰나.
  final bool Function() ready;

  String? _pending;

  /// 받은 링크 — 섰으면 바로 · 아니면 쥔다.
  void receive(String link) {
    _pending = link;
    deliver();
  }

  /// 쥔 링크를 연다(화면이 섰을 때만).
  void deliver() {
    final String? l = _pending;
    if (l == null || !ready()) return;
    _pending = null;
    opener().open(l);
  }

  /// 쥐고 있는 링크(시험).
  String? get pending => _pending;
}
