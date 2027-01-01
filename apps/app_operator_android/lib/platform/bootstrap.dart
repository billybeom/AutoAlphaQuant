// operator 플랫폼 기동(E11p2 · 설계 e11p-map P9 · P11).
//
// `main()` 이 한 번 부른다 — 화면이 먼저 떴든 알람 · 부팅으로 FGS 가 먼저 엔진을 만들었든 같은 엔진 · 같은 `main()` 이다.
// 🔴 엔진 상태를 아직 모르면 FGS 알림 문구를 띄우지 않는다(«정상»을 지어내지 않는다 — Kotlin 이 앱 이름만 띄운다).
//    상태 문구는 p3b(엔진 상태 함수) 뒤 `fgs.show` 로 넣는다.
// 🆕 E11p3a(설계 e11p-map Q0 · Q1 · Q8) — 깨어남 = 엔진 조립 뿌리(`OperatorEngine.wake`). 엔진은 **처음 깨어날 때**
//    조립한다(폴더 · 원장) — 조립이 실패해도 호스트(알람 · FGS)는 이미 서 있고, 다음 깨어남에 다시 조립한다.
// 🆕 E11p3b-4(설계 13 §8 R95) — 기동 판정 «자격증명 환경» = 모드가 고르는 KIS 키 세트의 환경(`kisKeySetFits`).
// 🆕 E11p3c-1(설계 13 §8 R97) — 실물 잡 부품(`JobParts`): KIS 일봉 원천(금고 키 → 클라이언트 하나) · FRED · OFR · 국면 지문.
// 🆕 E11p3c-4(설계 13 §8 R102) — 깨어남이 끝나면 엔진 상태를 FGS 에 띄운다(호스트 `fgs.show` · 전이 때만 다시 띄움).
// 🆕 E11p3d-1(설계 13 §8 R104) — 화면과 엔진이 원장 하나를 함께 쓴다(`OperatorRuntime`) · 깨어남 보고 → 화면 상태.
// 🆕 E11k-a(설계 13 §8 R197 T6) — 신뢰 시각 = Supabase 서버 시각 기준점 하나(`operatorTrustedClock`) — 화면 · 엔진이 같이 쓰고,
//    깨어날 때마다 한 번 잰다. 금고에 연결 칸(o_07 ②)이 없으면 망에 가지 않고 늘 «모름»(지금과 같다).
// 🆕 E11k-e3(설계 13 §8 R229) — 리스 RPC 클라이언트 · O-04 ⑤ 첫 클레임 흐름 · 원격 리스 원천을 실행 묶음에 하나씩 — 엔진은 실행 묶음의
//    원천을 그대로 쓴다(같은 로그인 세션 · 같은 첫 클레임 기록) · 기기 id 가 없으면 셋 다 없음(⑤ 원천 없음 · 원격 0 = 지금과 같다).
// 🆕 미결 275(설계 13 §8 R299) — 원장을 열지 못한 것([LedgerOpenRefused])을 다른 실패와 가른다: 실행 묶음 = 까닭을 알리고 null ·
//    깨어남 = FGS BLOCKED + 화면 알림([LedgerRefusal]) 뒤 그대로 던진다 · 🔴 여는 길 · 쓰기 · 사건 기록 0(원장이 없다).
// 🆕 리뷰 3차 H1(설계 13 §8 R261) — 호스트가 서면 실행 묶음에 깨어남 창구(`host.wakeNow`)를 단다 · FGS 상태 = 이 기기 id 의 표시 hold 포함.
// 🆕 미결 342 ⓐ(설계 13 §8 R358) — S06 조회 기기 페어링 클라이언트(`operatorPairingRpc` · 같은 로그인 세션 · 기기 id 없음 = 없음).
// 🆕 미결 248 ⓐ(설계 13 §8 R362) — 깨어남 사이 뷰어 명령 당김: 엔진 하나를 깨어남 · 당김이 함께 쓰고(`engineWakeHandler` `onPull`) ·
//    호스트 줄 `pullNow` · 주기 = `CommandPullCadence`(앞 화면 2분 + 올 때 1회 · 뒤 T/3 · 앱 생명주기 — 실 기기만 · 시험 = 주입).
// 🆕 미결 414(설계 13 §8 R362) — 은퇴(X1 DEMOTED ∧ 8단계 끝)한 기기 = 엔진이 호스트 `retire` 를 부른다(알람 비우기 · FGS 내리기).
// 🆕 미결 294 ⓐ(설계 13 §8 R369) — 깨어남이 원장 거부 밖의 까닭으로 던지거나(엔진 조립 · 엔진 안 어느 단계든) 호스트가 서지 못하면
//    FGS = «마지막 상태를 새로 쓰지 못했습니다» · 🔴 더 무거운 알림(P0 · 멈춤 · 풀리지 않은 원장 거부)은 덮지 않는다 · 은퇴한 기기 = 말하지
//    않는다(띄우면 Kotlin 이 FGS 를 다시 세운다) · 화면 상태만 못 바꾼 것 = 말하지 않는다(FGS 는 이미 새것) · 다음 성공이 푼다.
// 🆕 미결 294 ⓒ(설계 13 §8 R375) — 첫 열기가 실패한 프로세스: 깨어날 때마다 실행 묶음의 자리([OperatorRuntimeSlot])로 먼저 다시 열고 그
//    묶음으로 엔진을 처음 조립한다(🔴 묶음 없는 엔진이 원장을 따로 열지 않는다 — 원격 리스 원천 · 뷰어 명령 없이 돌지 않게) · 못 열면
//    지금과 같은 글자 · 묶음이 붙어야 하는 플랫폼 창구(깨어남 · o_11 실측)는 열렸을 때 한 번 · 명령 당김 = 묶음이 없으면 깨어남 한 번을
//    잇는다(FGS 가 살아 있으면 앱을 다시 열어도 Kotlin 이 깨어남을 보내지 않는다 — «다시 켜 주세요»가 헛되지 않게).
// 🆕 미결 449 ⓐⓑ(설계 13 §8 R380) — 다음 알람이 걸리지 않은 것(호스트 `alarms`)을 실행 묶음에 넘긴다(감시 보드의 원천 · 뒤에 열린 묶음도
//    열릴 때 한 번) · 상시 알림은 호스트가 스스로 말한다.

import 'dart:io' show Platform;

import 'package:broker_gateway/broker_gateway.dart'
    show KisOrderBroker, KisQuoteFeed, KisQuotes, kisKeySetFits;
import 'package:core_engine/core_engine.dart'
    show
        AnchoredTrustedClock,
        LiveObservationConfig,
        Market,
        OperationsConfig,
        OrderBroker,
        SecretVault,
        TrustedClock,
        frozenExchangeCalendar,
        p0sRegimeConfigHash;
import 'package:data_sync/data_sync.dart'
    show
        FredClient,
        GithubArchiveOnboarding,
        GithubArchiveRepoFile,
        HealthchecksClient,
        HealthchecksOnboarding,
        OfrClient,
        P0sHumanDecision,
        PairingRpc,
        SupabaseAuth,
        SupabaseCommandOpen,
        SupabaseDeviceLedger,
        SupabaseFirstClaim,
        SupabaseLeaseGate,
        SupabaseLeaseRpc,
        SupabaseLedgerStampRead,
        SupabaseOpsPush,
        SupabasePairingRpc,
        SupabaseReadModelPush,
        SupabaseRoundTrip,
        SupabaseRoundTripState,
        SupabaseServerTime,
        SupabaseX1Emergency;
import 'package:domain_contracts/domain_contracts.dart'
    show Clock, RunMode, TradeDate;
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:http/http.dart' as http;
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart'
    show AlarmTrouble, FgsStatus, JobCalendars;

import '../app/operator_golden.dart' show OperatorGolden;
import '../app/operator_onboarding.dart' show OnboardingProbe;
import '../app/operator_runtime.dart';
import '../app/operator_runtime_slot.dart' show OperatorRuntimeSlot;
import '../app/operator_survival.dart'
    show OperatorSurvivalProbe, SurvivalAlarm;
import '../app/operator_view.dart' show OperatorView;
import '../app/operator_x1_plan.dart' show OperatorX1PlanPlatform;
import '../app/operator_x1_receive.dart'
    show OperatorX1PlanReceive, operatorX1ReceivePorts;
import '../app/secure_screen.dart' show SecureScreen;
import '../engine/command_pull.dart'
    show CommandPullCadence, kCommandPullForeground;
import '../engine/command_wiring.dart' show commandConsumeHookOf;
import '../engine/data_job_runners.dart' show JobParts;
import '../engine/engine_boot.dart' show BootInputs, registryLiveKeysVerified;
import '../engine/fgs_status_source.dart'
    show
        UnknownTrustedClock,
        WakeFailure,
        fgsNoticeForLedgerRefused,
        fgsNoticeForWakeFailed;
import '../engine/gap_rebuild_wiring.dart' show operatorGapRebuild;
import '../engine/job_runners.dart' show JobContext, composeJobRunners;
import '../engine/kill_cancel.dart'
    show killBrokersFor, killFollowUpOf, withKillFollowUp;
import '../engine/kis_sessions.dart';
import '../engine/lease_wiring.dart' show LeaseRemoteOf;
import '../engine/ledger_files.dart';
import '../engine/operations_loader.dart' show loadOperationsConfig;
import '../engine/operator_engine.dart';
import '../engine/repair_recon.dart' show operatorFreshReconIds;
import '../engine/seed_loader.dart';
import '../engine/system_clock.dart';
import 'android_ops.dart';
import 'android_secret_vault.dart';
import 'engine_host.dart';
import 'host_restart.dart';
import 'human_inputs_loader.dart' show loadP0sHumanDecision;
import 'operator_channels.dart';
import 'wake_retry.dart';

/// 🆕 미결 275(R299) — 화면이 보는 «원장을 열지 못했다»(없음 = null · 다음 깨어남이 열면 걷는다).
typedef LedgerRefusal = ValueNotifier<LedgerOpenRefused?>;

/// 🆕 R362 — 호스트 `pullNow` → 명령 당김 주기(시험 = 가짜 시계 주입).
typedef CommandPullCadenceOf = CommandPullCadence Function(
  Future<void> Function() pull,
);

/// 🆕 R362(248 ⓐ) — 실 기기의 명령 당김 주기: 지금 생명주기로 시작(앞 = 바로 한 번 + [foreground] · 그 밖 · 모름 = 뒤 T/3) ·
/// 바뀌면 따라간다. 🔵 앱이 살아 있는 동안 하나 — 떼어 낼 일이 없다(프로세스와 함께 사라진다).
CommandPullCadence operatorPullCadence(
  Future<void> Function() pull, {
  Duration foreground = kCommandPullForeground,
}) {
  final CommandPullCadence c = CommandPullCadence(pull, foreground: foreground);
  final AppLifecycleState? now = WidgetsBinding.instance.lifecycleState;
  c.onLifecycle(now);
  AppLifecycleListener(onStateChange: c.onLifecycle);
  return c;
}

/// 🆕 R366(01 §8 미결 434 ⓐ · SPEC 02 §4 v2.50) — 운영 설정의 앞 화면 명령 당김 간격(`commands.pull_foreground_seconds`) ·
/// 🔴 없음 · 자산 실패 · 꼴 틀림 · 0 이하 = 앱 상수 [kCommandPullForeground](주기를 끄지 않는다 · 던지지 않는다).
Future<Duration> operatorPullForeground([AssetBundle? bundle]) async {
  try {
    final OperationsConfig c = await loadOperationsConfig(bundle ?? rootBundle);
    return c.commandPullForeground ?? kCommandPullForeground;
  } on Object {
    return kCommandPullForeground;
  }
}

/// 플랫폼을 띄운다 — Android 가 아니면 null(시험 · 다른 타깃) · 🆕 R299 [refusal] = 원장을 열지 못했다는 것을 화면에 알리는 자리 ·
/// [platform] = 시험용 채널(넣으면 Android 로 본다) · 🆕 R362 [pullCadence] = 명령 당김 주기(없음 = 실 기기만 [operatorPullCadence] ·
/// 시험 채널 = 주기 0 · [onWake] 를 넣으면 엔진이 없어 당김 0) · 🆕 R375 [slot] = 실행 묶음의 자리(운영 — 못 열었으면 깨어남이 다시
/// 연다) · [runtime] = 이미 열린 묶음(시험) · 둘 다 없음 = 묶음 없는 조립(시험) · 🆕 R382 [foreground] = 앱이 앞으로 온 신호(없음 =
/// [operatorForegroundSignal]) — 호스트가 서지 못했을 때만 듣는다: 던진 뒤에도 앞으로 올 때마다 다시 세운다 ·
/// 🆕 미결 576 [nowUtc] = 알람을 거는 시계(없음 = 기기 시계 · 시험).
Future<OperatorEngineHost?> startOperatorPlatform({
  WakeHandler? onWake,
  void Function(String link)? onLink,
  OperatorRuntime? runtime,
  OperatorRuntimeSlot? slot,
  LedgerRefusal? refusal,
  AndroidOps? platform,
  CommandPullCadenceOf? pullCadence,
  ForegroundSignal? foreground,
  DateTime Function()? nowUtc,
}) async {
  if (platform == null && !Platform.isAndroid) return null;
  final AndroidOps ops = platform ?? AndroidOps();
  final JobCalendars cals = JobCalendars(
    kr: frozenExchangeCalendar(Market.kr),
    us: frozenExchangeCalendar(Market.us),
  );
  late final OperatorEngineHost host;
  // 🆕 R362 — 엔진 처리기가 건네는 명령 당김(엔진 없음 = null · 당김 0).
  CommandPullHandler? pull;
  final OperatorRuntimeSlot? at = _slotOf(slot, runtime);
  // 🆕 R306 — o_11 5분 실측(실행 묶음이 있을 때만) · 알람 = 호스트 목록에 얹고 깨어남마다 먼저 본다.
  OperatorSurvivalProbe? survival;
  // 🆕 미결 576(R430) — 주문 회차가 실패한 날에만 얹는 «그날 다시» 알람.
  final WakeRetry retry = WakeRetry(cals);
  final DateTime Function() now = nowUtc ?? (() => DateTime.now().toUtc());
  host = OperatorEngineHost(
    ops: ops,
    calendars: cals,
    channelNames: kOpsChannelNames,
    nowUtc: now,
    onWake:
        onWake ??
        hostWakeHandler(
          ops: ops,
          calendars: cals,
          fgs: () => host.fgs,
          slot: at,
          refusal: refusal,
          onPull: (CommandPullHandler p) => pull = p,
          retire: () => host.retire(),
          retired: () => host.retired,
          onReport: retry.onWake,
        ),
    onPull: () async => await pull?.call() ?? false,
    onLink: onLink,
    extraAlarms: () => <AlarmItem>[
      ...retry.alarms(now()),
      if (survival case final OperatorSurvivalProbe p) ...survivalAlarmItems(p),
    ],
    onAlarmProbe: (WakeEvent e) async =>
        await survival?.onAlarm(tag: e.tag, firedAtUtc: e.firedAtUtc),
    onAlarms: (AlarmTrouble t) => at?.runtime?.alarms.value = t,
  );
  at?.whenOpen((OperatorRuntime rt) => rt.alarms.value = host.alarms);
  at?.whenOpen(
    (OperatorRuntime rt) => survival =
        operatorSurvivalProbe(
            rt,
            diagnose: ops.diagnose,
            rearm: () async {
              await host.rearm();
              return host.lastExact;
            },
          )
          // 🔴 R306 — 알람을 처음 걸기 전에: «재는 중» 행이 남아 있으면 앞 프로세스가 죽은 것이다(🆕 R375 뒤에 열린 묶음도 같다 — 이
          //    프로세스는 아직 잰 적이 없다).
          ..onProcessStart(),
  );
  // 🆕 미결 486(R382) — 호스트가 선 뒤의 조립: 프로세스에 한 번(처음 섰든 앞으로 올 때 다시 섰든 같은 코드).
  Future<void> attach() async {
    // 🆕 리뷰 3차 H1(R261) — 화면 동작 뒤 깨어남 창구 = 이 호스트의 줄(알람 깨어남과 한 줄).
    at?.whenOpen((OperatorRuntime rt) => rt.attachWake(host.wakeNow));
    // 🆕 R362(248 ⓐ) — 깨어남 사이 명령 당김 주기(엔진이 있을 때만 · 같은 줄) · 🆕 R366(434 ⓐ) 실 기기 앞 화면 간격 = 운영 설정.
    CommandPullCadenceOf? cadenceOf = pullCadence;
    if (cadenceOf == null && platform == null && pull != null) {
      final Duration every = await operatorPullForeground();
      cadenceOf = (Future<void> Function() p) =>
          operatorPullCadence(p, foreground: every);
    }
    if (pull != null && cadenceOf != null) cadenceOf(host.pullNow);
    at?.whenOpen((OperatorRuntime rt) => rt.attachSurvival(survival!.start));
    await tellLedgerRefused(
      fgs: host.fgs,
      runtime: at?.runtime,
      refusal: refusal,
    );
  }

  // 🆕 미결 294 ⓐ(R369) — 이 프로세스에는 깨어남이 오지 않는다(알람 · 받기가 서지 못했다) → 앞 «정상»을 남기지 않는다.
  Future<void> tellDown() async {
    final bool refused = await tellLedgerRefused(
      fgs: host.fgs,
      runtime: at?.runtime,
      refusal: refusal,
    );
    await tellWakeFailed(
      host.fgs,
      WakeFailure(ledgerOpened: at?.runtime != null && !refused),
    );
  }

  try {
    await host.start();
  } on Object {
    // 🆕 미결 486(R382) — 말하고 그대로 던진다 · 앱이 앞으로 올 때 다시 세운다(말하기가 던져도 신호는 듣는다).
    try {
      await tellDown();
    } finally {
      restartOnForeground(
        foreground: foreground ?? operatorForegroundSignal,
        host: host,
        onStood: attach,
        onFailed: tellDown,
      );
    }
    rethrow;
  }
  await attach();
  return host;
}

/// 🆕 R375 — 받은 자리 · 없으면 이미 열린 묶음의 자리(시험) · 둘 다 없음 = null(묶음 없는 조립).
OperatorRuntimeSlot? _slotOf(
  OperatorRuntimeSlot? slot,
  OperatorRuntime? runtime,
) => slot ?? (runtime == null ? null : OperatorRuntimeSlot.opened(runtime));

/// 🆕 미결 275(R299) — 깨어남이 오지 않은 프로세스도 거부를 말한다(잡 0 · 판정 0): 실행 묶음이 못 열렸거나([refusal]) 있는 live 가
/// 열리지 않으면(🆕 R315 있어야 할 원장이 없어도) FGS BLOCKED · 열렸으면 아무 일 없음 · 던지지 않는다(알리기뿐 — 다음 깨어남이 다시
/// 말한다) · 🆕 R369 거부면 true.
///
/// 🔴 Kotlin 은 프로세스가 뜰 때 기억한 «정상» 을 다시 띄운다 — 깨어남이 오지 않거나(🆕 R369 부터 서비스 되살림도 깨어남을 보낸다) 거부
///    앞에서 멈춰도 거부가 «정상»으로 보이지 않게.
Future<bool> tellLedgerRefused({
  required FgsPresenter fgs,
  OperatorRuntime? runtime,
  LedgerRefusal? refusal,
}) async {
  LedgerOpenRefused? refused = refusal?.value;
  try {
    runtime?.files.liveForBoot();
  } on LedgerOpenRefused catch (live) {
    refused = live;
    refusal?.value = live;
  }
  if (refused == null) return false;
  try {
    await fgs.showNotice(fgsNoticeForLedgerRefused(refused));
  } on Object {
    // 알림을 못 띄운 것뿐이다.
  }
  return true;
}

/// 🆕 미결 294 ⓐ(설계 13 §8 R369) — 끝까지 가지 못한 깨어남을 FGS 로 말한다(덮어도 되는 알림일 때만 — [FgsPresenter.showStale]) ·
/// 던지지 않는다(알리기뿐 — 다음 실패 · 성공이 다시 띄운다).
Future<void> tellWakeFailed(FgsPresenter fgs, WakeFailure failure) async {
  try {
    await fgs.showStale(
      fgsNoticeForWakeFailed(failure),
      ledgerOpened: failure.ledgerOpened,
      mode: failure.mode,
    );
  } on Object {
    // 알림을 못 띄운 것뿐이다.
  }
}

/// 🆕 미결 275(R299) — 깨어남 처리기 + 호스트 FGS 표면 넷(엔진 상태 · 원장을 열지 못함 · 띄울 상태 없음 · 🆕 R369 끝까지 가지 못함) —
/// [fgs] = 호스트의 표면(호스트보다 처리기가 먼저 만들어진다 → 부를 때 읽는다) · 🆕 R362 [onPull] · [retire] = [engineWakeHandler]
/// 그대로 · 🆕 R369 [retired] = 은퇴를 알았나(없음 = 아니다) — 🔴 은퇴한 기기는 FGS 를 내렸다: 깨어남이 던져도 띄우지 않는다 ·
/// 🆕 R375 [slot] · [runtime] = [engineWakeHandler] 그대로 · 🆕 R430 [onReport] 도 같다.
WakeHandler hostWakeHandler({
  required AndroidOps ops,
  required JobCalendars calendars,
  required FgsPresenter Function() fgs,
  OperatorRuntime? runtime,
  OperatorRuntimeSlot? slot,
  LedgerRefusal? refusal,
  AnchoredTrustedClock? trusted,
  void Function(CommandPullHandler pull)? onPull,
  Future<void> Function()? retire,
  bool Function()? retired,
  void Function(EngineWakeReport? report)? onReport,
}) => engineWakeHandler(
  ops: ops,
  calendars: calendars,
  fgs: (FgsStatus s) => fgs().show(s),
  ledgerRefused: (LedgerOpenRefused refused) =>
      fgs().showNotice(fgsNoticeForLedgerRefused(refused)),
  wakeFailed: (WakeFailure failure) async {
    if (retired?.call() ?? false) return;
    await tellWakeFailed(fgs(), failure);
  },
  fgsClear: () => fgs().clear(),
  runtime: runtime,
  slot: slot,
  refusal: refusal,
  trusted: trusted,
  onPull: onPull,
  retire: retire,
  onReport: onReport,
);

/// 🆕 R306 — o_11 5분 실측기(읽기 = 플랫폼 자가진단의 두 칸).
OperatorSurvivalProbe operatorSurvivalProbe(
  OperatorRuntime runtime, {
  required Future<SurvivalFacts> Function() diagnose,
  required Future<bool> Function() rearm,
}) => OperatorSurvivalProbe(
  runtime,
  read: () async {
    final SurvivalFacts f = await diagnose();
    return (exactAlarm: f.exactAlarm, fgsRunning: f.fgsRunning);
  },
  rearm: rearm,
);

/// 🆕 R306 — 실측 알람 → 호스트 알람 목록의 칸.
List<AlarmItem> survivalAlarmItems(OperatorSurvivalProbe p) => <AlarmItem>[
  for (final SurvivalAlarm a in p.alarms) AlarmItem(tag: a.tag, atUtc: a.atUtc),
];

/// 깨어남 → 엔진(처음 깨어날 때 조립 · 실패하면 다음 깨어남에 다시).
///
/// 🆕 E11k-a(R197 T6) — 신뢰 시각 = 실행 묶음의 것(화면과 하나) · 묶음이 없으면(엔진만 뜬 프로세스) [trusted] · 그것도
/// 없으면 여기서 하나 만든다. 깨어날 때마다 조립 · 잡 앞에서 한 번 잰다(잠든 사이 기준점이 낡았다 · 실패 = 모름 그대로).
/// 🆕 R362(248 ⓐ) [onPull] = 같은 엔진의 명령만 당기기를 건넨다(조립 = 처음 부른 쪽 · 신뢰 시각 = 모를 때만 잰다 — 앞 화면은 갱신기가
/// 2분마다 잰다 · 뒤는 당김이 잰다) · 🆕 R362(414) [retire] = 은퇴한 기기의 알람 · FGS 내리기(조립 = 호스트 `retire`).
/// 🆕 미결 294 ⓐ(R369) [wakeFailed] = 깨어남이 원장 거부 밖의 까닭으로 던졌다 — 엔진까지 못 감(조립) = 여기서 · 엔진 안 = 엔진이 · 화면
/// 상태(`runtime.onWake`)만 던진 것 = 알리지 않는다(FGS 는 그 앞에서 새로 썼다).
/// 🆕 미결 294 ⓒ(R375) [slot] = 실행 묶음의 자리 — 아직 열리지 않았으면 깨어남마다 맨 먼저 다시 연다(열리면 그 묶음으로 엔진을 처음
/// 조립 · 거부 = 엔진의 거부와 같은 알림 · 그 밖 = [wakeFailed]) · [runtime] = 이미 열린 묶음(시험) · 둘 다 없음 = 엔진이 연다(시험).
/// 🆕 미결 576(R430) [onReport] = 깨어남마다 그 보고(끝까지 가지 못함 = null) — 그날 다시 깨어날지 정한다([WakeRetry]).
WakeHandler engineWakeHandler({
  required AndroidOps ops,
  required JobCalendars calendars,
  FgsSink? fgs,
  LedgerRefusedSink? ledgerRefused,
  WakeFailedSink? wakeFailed,
  Future<void> Function()? fgsClear,
  OperatorRuntime? runtime,
  OperatorRuntimeSlot? slot,
  LedgerRefusal? refusal,
  AnchoredTrustedClock? trusted,
  void Function(CommandPullHandler pull)? onPull,
  Future<void> Function()? retire,
  void Function(EngineWakeReport? report)? onReport,
}) {
  final OperatorRuntimeSlot? at = _slotOf(slot, runtime);
  OperatorEngine? engine;
  // 묶음 없는 조립의 신뢰 시각(묶음이 있으면 그 묶음의 것 — 화면과 하나).
  late final AnchoredTrustedClock own =
      trusted ??
      operatorTrustedClock(http: http.Client(), vault: AndroidSecretVault());
  Future<bool> Function()? refreshOf(OperatorRuntime? rt) =>
      rt == null ? own.refresh : rt.refreshTrusted;
  // 🆕 R299 — 화면에 먼저(FGS 가 실패해도 화면은 안다).
  Future<void> tellRefused(LedgerOpenRefused refused) async {
    refusal?.value = refused;
    at?.runtime?.onLedgerRefused();
    await ledgerRefused?.call(refused);
  }

  Future<OperatorEngine> engineOf(OperatorRuntime? rt) async =>
      engine ??= await _assemble(
        ops,
        calendars,
        fgs,
        tellRefused,
        wakeFailed,
        // 열리면 바로 걷는다(뒤 단계가 던져도 «열지 못했다»로 남지 않게).
        () => refusal?.value = null,
        fgsClear,
        rt,
        rt?.trusted ?? own,
        retire,
      );
  onPull?.call(() async {
    final OperatorRuntime? rt = at?.runtime;
    // 🆕 R375 — 묶음이 아직 없다: 당길 것이 없다 → 깨어남 한 번을 잇는다(호스트 `pullNow` — 그 깨어남이 다시 연다).
    if (at != null && rt == null) return true;
    if ((rt?.trusted ?? own).trustedNowUtc() == null) {
      await refreshOf(rt)?.call();
    }
    final EngineCommandPull r = await (await engineOf(rt)).pullCommands();
    return r.changed;
  });
  return (WakeEvent event) async {
    // 🔴 먼저 «모름» — 어디서 던지든 남는다(끝까지 가면 아래에서 보고로 바꾼다).
    onReport?.call(null);
    final OperatorRuntime? rt;
    final OperatorEngine e;
    try {
      rt = await at?.ensure();
      await refreshOf(rt)?.call();
      e = await engineOf(rt);
    } on LedgerOpenRefused catch (refused) {
      // 🆕 R375 — 다시 열어도 거부다: 엔진이 말하는 거부와 같다 · 알림의 실패가 까닭을 바꾸지 않는다.
      try {
        await tellRefused(refused);
      } on Object {
        // 알림을 못 띄운 것뿐이다 — 다음 깨어남이 다시 말한다.
      }
      rethrow;
    } on Object {
      // 🔴 받는 쪽([tellWakeFailed])은 던지지 않는다 — 처음 까닭이 그대로 나간다.
      await wakeFailed?.call(const WakeFailure());
      rethrow;
    }
    final ({bool booting, String? bootId}) b = wakeBootOf(event);
    final EngineWakeReport r = await e.wake(
      booting: b.booting,
      bootId: b.bootId,
    );
    onReport?.call(r);
    rt?.onWake(r);
  };
}

Future<OperatorEngine> _assemble(
  AndroidOps ops,
  JobCalendars cals,
  FgsSink? fgs,
  LedgerRefusedSink ledgerRefused,
  WakeFailedSink? wakeFailed,
  void Function() ledgerOpened,
  Future<void> Function()? fgsClear,
  OperatorRuntime? runtime,
  TrustedClock trusted,
  Future<void> Function()? retire,
) async {
  // 🔴 화면과 같은 원장(실행 묶음이 있으면 그 연결) — 없으면 엔진이 연다(🆕 R375 시험만 — 운영은 늘 묶음이 있다).
  // 🆕 미결 326(R346) — 화면 조립과 같은 여는 법([operatorLedgerFiles] — 원장 밖 표식 폴더까지).
  final OperatorPaths? paths = runtime == null ? await ops.paths() : null;
  const SystemClock clock = SystemClock();
  final http.Client net = http.Client();
  final AndroidSecretVault vault = AndroidSecretVault();
  // 🆕 E16t2b(R144 X1) — 이 기기 id = 실행 묶음의 값(화면과 같은 값) · 없으면 플랫폼에서(못 얻으면 null = X1 끼울 자리 꺼짐).
  final String? deviceId = runtime != null
      ? runtime.deviceId
      : await deviceIdOrNull(ops);
  final HealthchecksClient watch = HealthchecksClient(net, vault);
  final JobParts parts = _kisParts;
  return OperatorEngine(
    openFiles: () =>
        runtime?.files ?? operatorLedgerFiles(paths!, clock: clock),
    calendars: cals,
    heartbeat: watch,
    // 🆕 E16t3b(R149 AA5) — 같은 감시 클라이언트 = 창 재개 · 운영 설정 = data_sync 자산(SPEC 02 §4).
    watchdog: watch,
    operations: await loadOperationsConfig(rootBundle),
    // 🆕 R229 — 원격 리스 원천 = 실행 묶음의 것(화면과 같은 세션 · 첫 클레임 기록).
    bootInputs: operatorBootInputs(
      deviceId: deviceId,
      trusted: trusted,
      leaseRemote: runtime?.leaseRemote,
    ),
    runners: (JobContext c) => composeJobRunners(c, parts: parts),
    seed: () => loadSeedAssets(rootBundle),
    fgs: fgs,
    ledgerRefused: ledgerRefused,
    wakeFailed: wakeFailed,
    ledgerOpened: ledgerOpened,
    // 🆕 R465 — 첫 회차 앞에 화면 상태를 세운다(묶음 없음 = 화면 없음).
    onBoot: runtime?.onBoot,
    fgsClear: fgsClear,
    // 🆕 E11m-a(R274) — 회차 앞 뷰어 명령 소비(실행 묶음의 당김 · ack 포트 · 원격 리스 원천 — 없으면 소비 0).
    // 🆕 R309(01 §8 미결 239) — 그 뒤 킬스위치 이어서(실계좌 ∧ 켜짐 — 아직 안 부른 취소 · 원장 맞춤).
    commands: withKillFollowUp(
      commandConsumeHookOf(
        reader: runtime?.commandOpen,
        pusher: runtime?.opsPusher,
        leaseRemote: runtime?.leaseRemote,
        deviceId: deviceId,
        trusted: trusted,
        clock: clock,
        calendars: cals,
        killBrokersOf: _killBrokers,
        // 🆕 R484(미결 693 ⓑ) — 홈 큰 카드가 «정상» 대신 말할 까닭.
        onReport: runtime?.onCommandReport,
      ),
      killFollowUpOf(
        brokersOf: _killBrokers,
        clock: clock,
        trusted: trusted,
        calendars: cals,
      ),
    ),
    // 🆕 R362(414) — 은퇴한 기기의 알람 · FGS 내리기(호스트 `retire`).
    retire: retire,
  );
}

/// 조립 앱의 기동 판정 입력 — 🔴 자격증명 환경 = 모드가 고르는 키 세트의 환경(R95 · SIM = 모의 세트만).
/// 승인(SAF-405) = 🆕 R192 기본 실물(`startupConfigApprovalOf` — 원장 개시 판의 `approved`) · 🆕 R196 실키 검증 = 그 원장의
/// 키 검증 기록(`registryLiveKeysVerified` — 없음 · 거절 = `LIVE_AWAITING_KEYS` hold).
const BootInputs kOperatorBootInputs = BootInputs(
  credentialEnvironmentOk: kisKeySetFits,
  // 🆕 R196(207 ⓑ) — 실키 검증 = 그 원장의 키 검증 기록(P0S 실전 세트 둘 다 통과).
  liveKeysVerified: registryLiveKeysVerified,
);

/// 🆕 E16t2b(R144 X2) — 조립 앱의 기동 입력 + 이 기기 id(null = X1 끼울 자리 꺼짐 · 그 밖 = [kOperatorBootInputs] 와 같다) ·
/// 🆕 E11k-a(R197) [trusted] = 신뢰 시각(기본 = 모름) · 🆕 E11k-e3(R229) [leaseRemote] = 원격 리스 원천(없음 = 실물 전).
BootInputs operatorBootInputs({
  String? deviceId,
  TrustedClock trusted = const UnknownTrustedClock(),
  LeaseRemoteOf? leaseRemote,
}) => BootInputs(
  credentialEnvironmentOk: kisKeySetFits,
  liveKeysVerified: registryLiveKeysVerified,
  deviceId: deviceId,
  trusted: trusted,
  leaseRemote: leaseRemote,
);

/// 🆕 E11k-e3(R229) — 첫 클레임 흐름 · 원격 리스 원천(기기 id 없음 = 둘 다 null) — [sim] = 온보딩 원장(첫 클레임 기록) ·
/// 🔴 원격 판정의 «쥔 epoch» = 그 원장 행 · 없으면 첫 클레임 기록(같은 흐름 객체).
({SupabaseFirstClaim? firstClaim, LeaseRemoteOf? leaseRemote})
operatorLeaseParts({
  required SupabaseLeaseRpc rpc,
  required Database sim,
  required String? deviceId,
  required Clock clock,
}) {
  if (deviceId == null) return (firstClaim: null, leaseRemote: null);
  final SupabaseFirstClaim flow = SupabaseFirstClaim(
    rpc,
    sim,
    deviceId: deviceId,
    clock: clock,
  );
  return (
    firstClaim: flow,
    leaseRemote: (Database db) => SupabaseLeaseGate(
      rpc,
      db,
      deviceId: deviceId,
      clock: clock,
      claimedEpoch: flow.claimedEpoch,
    ),
  );
}

/// 🆕 E16t3c(R244) — X1-3 비상 시작 흐름(기기 id 없음 = null) — [sim] = 늘 열린 원장(회수 · 재발급 기록) · [rpc] = 첫 클레임과 같은 것.
SupabaseX1Emergency? operatorX1Emergency({
  required SupabaseLeaseRpc rpc,
  required Database sim,
  required String? deviceId,
  required Clock clock,
}) => deviceId == null
    ? null
    : SupabaseX1Emergency(rpc, sim, deviceId: deviceId, clock: clock);

/// 🆕 D9f2c(R355 · 미결 374 ⓐ) — X1 옛 폰 7 · 8 · 9단계 · 재발급 플랫폼 몫(기기 id 없음 = null) — 은퇴 · 티켓 · 재발급 = [rpc]
/// `device_retire`(첫 클레임 · 비상 · 받기와 같은 것) · 8단계 = 알람 비우기([AndroidOps.arm] 빈 목록) 다음 FGS 내리기
/// ([AndroidOps.stopService] · 엔진은 프로세스에 남는다 · 다시 열면 FGS 가 다시 뜬다 = 미결 414).
OperatorX1PlanPlatform? operatorX1PlanPlatform({
  required SupabaseLeaseRpc rpc,
  required AndroidOps ops,
  required String? deviceId,
}) => deviceId == null
    ? null
    : OperatorX1PlanPlatform(
        retire: rpc.retire,
        stopService: () async {
          await ops.arm(const <AlarmItem>[]);
          await ops.stopService();
        },
      );

/// 🆕 미결 342 ⓐ(설계 13 §8 R358) — S06 조회 기기 페어링 클라이언트(기기 id 없음 = null — 발급 · 폐기 둘 다 이 기기 id · 쥔 epoch 로
/// 부른다) · [auth] = 리스 RPC 와 같은 로그인 세션 · [vault] = 연결 값(주소 · 공개 키) · 🔴 논스 · QR 한 벌 = 메모리만(클라이언트 안 ·
/// 저장 0).
PairingRpc? operatorPairingRpc({
  required http.Client http,
  required SecretVault vault,
  required SupabaseAuth auth,
  required String? deviceId,
}) => deviceId == null ? null : SupabasePairingRpc(http, vault, auth);

/// 🆕 D9f2a(R344 · 미결 374 ⓒ) — X1 계획 이전 새 폰 받기(기기 id 없음 = null) — 원장 폴더 [ledgerDir] = 엔진 원장 폴더 ·
/// [rpc] = 첫 클레임 · 비상과 같은 것 · 원격 = o_08 저장소 이름 파일 [repo] + 금고 [vault] 토큰(받을 때마다 다시 읽는다).
OperatorX1PlanReceive? operatorX1PlanReceive({
  required SupabaseLeaseRpc rpc,
  required GithubArchiveRepoFile repo,
  required SecretVault vault,
  required String? deviceId,
  required String ledgerDir,
  required String? markerDirectory,
  required TrustedClock trusted,
  required Clock clock,
}) => deviceId == null
    ? null
    : OperatorX1PlanReceive(
        deviceId: deviceId,
        ledgerDir: ledgerDir,
        markerDirectory: markerDirectory,
        trusted: trusted,
        clock: clock,
        ports: operatorX1ReceivePorts(
          rpc: rpc,
          repo: repo,
          vault: vault,
          http: http.Client.new,
        ),
      );

/// 🆕 R287 — o_07 ④ 쓰기-읽기 왕복(기기 id 없음 = null · 같은 로그인 세션 · ⑤ 첫 클레임과 같은 기기 행).
Future<SupabaseRoundTripState> Function()? operatorRoundTrip({
  required SupabaseAuth auth,
  required SupabaseDeviceLedger ledger,
  required SupabaseLeaseRpc rpc,
  required String? deviceId,
}) => deviceId == null
    ? null
    : SupabaseRoundTrip(
        auth: auth,
        ledger: ledger,
        rpc: rpc,
        deviceId: deviceId,
      ).check;

/// 🆕 E11k-a(R197 T6) — 조립 앱의 신뢰 시각(Supabase 서버 시각 기준점 · 연결 칸 = [vault] · 없으면 망에 가지 않고 모름).
AnchoredTrustedClock operatorTrustedClock({
  required http.Client http,
  required SecretVault vault,
  Clock wall = const SystemClock(),
}) => AnchoredTrustedClock(source: SupabaseServerTime(http, vault), wall: wall);

/// 🆕 E16t3b(R149 AA6) — 깨어남 → (부팅인가 · 부팅 id) — 부팅(`WakeReason.boot`)만 · id = `boot-{울린 ms}`.
({bool booting, String? bootId}) wakeBootOf(WakeEvent e) =>
    e.reason == WakeReason.boot
    ? (booting: true, bootId: 'boot-${e.firedAtUtc.millisecondsSinceEpoch}')
    : (booting: false, bootId: null);

/// 🆕 E16t2b(R144 X3) — 이 기기 id(못 얻으면 null — 화면 · 엔진은 그대로 서고 기기 id 를 쓰는 칸만 꺼진다).
Future<String?> deviceIdOrNull(AndroidOps ops) async {
  try {
    return await ops.deviceId();
  } on Object {
    return null;
  }
}

/// 🆕 R309 — 🔴 KIS 부품은 프로세스에 하나(유량 문 · 토큰 = 앱키 하나에 하나 — 둘이면 유량을 넘는다): 엔진 회차 · 정정 직전 재대사 · 킬스위치
/// 취소가 같이 쓴다(처음 쓸 때 만든다 · 키는 쓸 때마다 금고에서 다시 읽는다).
final JobParts _kisParts = () {
  final http.Client net = http.Client();
  return operatorJobParts(
    KisSessions(vault: AndroidSecretVault(), http: net),
    net,
  );
}();

/// 🆕 R309 — 킬스위치 취소 브로커(부를 때마다 새 묶음 — 앞 실패를 물고 있지 않게).
Map<String, OrderBroker> _killBrokers(RunMode mode) =>
    killBrokersFor(mode, _kisParts);

/// 조립 앱의 실물 잡 부품(R97) — 일봉 원천 = 모드 세트의 KIS 클라이언트(하나) · FRED 는 키 없이 CSV ·
/// 🆕 E11q-c1d(R207 · 실전 개시) 실전 계좌 브로커 = 별칭 → 세트의 KIS 계좌 클라이언트(같은 앱키 = 유량 문 · 토큰 하나).
JobParts operatorJobParts(KisSessions kis, http.Client net) => JobParts(
  quoteFeed: (RunMode mode) async => KisQuoteFeed(await kis.clientFor(mode)),
  priceFetch: (RunMode mode) async =>
      KisQuotes(await kis.clientFor(mode)).domesticPrice,
  fred: FredClient(net),
  ofr: OfrClient(net),
  regimeConfigHash: p0sRegimeConfigHash(),
  liveAccountBroker: (String alias) async =>
      KisOrderBroker(await kis.liveAccountClient(alias)),
);

/// 🆕 R308 — o_08 저장소 이름 파일 자리(🔴 금고 밖 · 원장 폴더 밖 — `noBackup/settings/github_archive.json` · 01 §8 362 ⓐ).
String operatorGithubArchiveRepoPath(OperatorPaths paths) =>
    '${paths.noBackup}/settings/github_archive.json';

/// 🆕 미결 326(설계 13 §8 R346) — 운영 원장 묶음을 연다(화면 · 엔진 공용 한 자리) — 원장 폴더 = `noBackup/engine` · 원장 밖 표식
/// 폴더 = `noBackup`(원장 폴더 밖 · 앱은 지우지 않는다 — «앱 데이터 지우기» 만 원장과 함께 지운다).
LedgerFiles operatorLedgerFiles(OperatorPaths paths, {required Clock clock}) =>
    LedgerFiles.open(
      paths.engineDir,
      clock: clock,
      markerDirectory: paths.noBackup,
    );

/// 🔴 화면 · 엔진 공용 실행 묶음을 연다 — Android 가 아니거나 폴더를 못 얻으면 null(🆕 R375 — 깨어날 때마다 같은 자리로 다시 연다).
///
/// 🆕 미결 275(R299) — 원장을 열지 못해 null 이면 그 까닭을 [onRefused] 로 알린다(다른 까닭의 null 과 가른다) · [platform] = 시험용
/// 채널(넣으면 Android 로 본다).
Future<OperatorRuntime?> openOperatorRuntime({
  void Function(LedgerOpenRefused refused)? onRefused,
  AndroidOps? platform,
}) async {
  if (platform == null && !Platform.isAndroid) return null;
  try {
    const SystemClock clock = SystemClock();
    final AndroidOps ops = platform ?? AndroidOps();
    final OperatorPaths paths = await ops.paths();
    // 🆕 R154 — 발주자가 정한 사람 값(자산 · 못 읽으면 null — 화면은 선다 · 실린 자산 = data_sync 시험이 지킨다).
    P0sHumanDecision? human;
    try {
      human = await loadP0sHumanDecision(rootBundle);
    } on Object {
      human = null;
    }
    // 🆕 R142 — 이 기기 id(못 얻으면 null — 화면은 그대로 선다 · 기기 id 를 쓰는 칸만 «없음»).
    final String? deviceId = await deviceIdOrNull(ops);
    // 🆕 R191 — M5-11 위저드 관찰 일수(운영 설정 자산 · 못 읽으면 null — 위저드만 «운영 설정 없음»).
    // 🆕 E16j-b — 같은 운영 설정을 실행 묶음에도 싣는다(X1 관찰 일수 · 재개 사다리).
    LiveObservationConfig? observation;
    OperationsConfig? operations;
    try {
      operations = await loadOperationsConfig(rootBundle);
      observation = operations.liveObservation;
    } on Object {
      observation = null;
      operations = null;
    }
    // 🆕 E11k-a(R197 T6) — 신뢰 시각 하나(화면 · 엔진 공용 · 잼 = 앞 화면 갱신기 · 엔진 깨어남).
    // 🆕 E11k-d2(R216) — Supabase 로그인 · 세션 하나(o_07 ③ · 실측 «로그인됨» · 리스 RPC 의 접근 토큰 원천).
    final SupabaseAuth supabaseAuth = SupabaseAuth(
      http.Client(),
      AndroidSecretVault(),
      clock: clock,
      // 🆕 R496(미결 750) — 다시 로그인할 때 이 폰을 등록한 계정인지 본다.
      deviceId: deviceId,
    );
    final AnchoredTrustedClock trusted = operatorTrustedClock(
      http: http.Client(),
      vault: AndroidSecretVault(),
      wall: clock,
    );
    // 🆕 미결 326(R346) — 엔진 조립과 같은 여는 법([operatorLedgerFiles] — 원장 밖 표식 폴더까지).
    final LedgerFiles files = operatorLedgerFiles(paths, clock: clock);
    // 🆕 E11k-e3(R229) — 리스 RPC(같은 로그인 세션) · ⑤ 첫 클레임 · 원격 리스 원천 · 🆕 E16t3c X1-3 비상 시작(같은 RPC).
    final SupabaseLeaseRpc leaseRpc = SupabaseLeaseRpc(
      http.Client(),
      AndroidSecretVault(),
      supabaseAuth,
    );
    final ({SupabaseFirstClaim? firstClaim, LeaseRemoteOf? leaseRemote}) lease =
        operatorLeaseParts(
          rpc: leaseRpc,
          sim: files.sim,
          deviceId: deviceId,
          clock: clock,
        );
    // 🆕 R248 — R-01 기기 원장 읽기(같은 로그인 세션 · 읽기만) · 🆕 R287 o_07 ④ 왕복이 같은 읽기를 쓴다.
    final SupabaseDeviceLedger deviceLedger = SupabaseDeviceLedger(
      http.Client(),
      AndroidSecretVault(),
      supabaseAuth,
    );
    // 🆕 D9f2a(R344) — o_08 저장소 이름 파일 하나(연결 확인 · X1 새 폰 받기가 같이 읽는다).
    final GithubArchiveRepoFile githubRepo = GithubArchiveRepoFile(
      operatorGithubArchiveRepoPath(paths),
    );
    // 🆕 R457(미결 663 ㉮) — 바깥 감시 어댑터 하나 = 체크 목록(R109)과 첫 핑 창구(키는 부를 때마다 금고에서 읽는다).
    final HealthchecksClient watchdog = HealthchecksClient(
      http.Client(),
      AndroidSecretVault(),
    );
    return OperatorRuntime(
      files: files,
      clock: clock,
      secure: SecureScreen(ops.setSecure),
      openExternal: ops.openExternalUrl,
      // 🆕 R109 — 감시 보드의 바깥 대조(읽기 키 = 금고 · 없으면 보드가 «읽지 못했습니다»).
      watchdogRemote: watchdog,
      // 🆕 R457(미결 663 ㉮) — 실전 확정 직후 새 체크의 첫 핑(핑 키 = 금고 · 없으면 첫 핑 0 — 확정은 그대로).
      watchdogHeartbeat: watchdog,
      // 🆕 R307 — o_10 연결 확인(붙여 넣은 키 → 체크 만들기 · 첫 신호 → 통과 = 금고) · o_09 시험 알림 왕복(저장된 키).
      healthchecksOnboarding: HealthchecksOnboarding(
        http.Client(),
        AndroidSecretVault(),
      ),
      // 🆕 R308 — o_08 연결 확인(붙여 넣은 이름 · 토큰 → 저장소 읽기 · 공개 거부 → 빈 커밋 → 통과 = 저장) · 🔴 저장소 이름 자리 =
      //    금고 밖 · 원장 밖 파일(`noBackup/settings/github_archive.json` — 01 §8 362 ⓐ · 일일 아카이브 등록(365)이 같은 파일을 읽는다).
      githubArchiveOnboarding: GithubArchiveOnboarding(http.Client()),
      githubArchiveRepo: githubRepo,
      // 🆕 R118 — 키 검증 1단(통과 = 금고 저장) · 검증 HTTP = 모의 서버만.
      vault: AndroidSecretVault(),
      kisHttp: http.Client(),
      // 🆕 R125 — 온보딩 실측(Android 생존 사실의 두 칸).
      onboardingProbe: () async {
        final SurvivalFacts f = await ops.diagnose();
        return OnboardingProbe(
          notificationsEnabled: f.notificationsEnabled,
          batteryExempt: f.batteryExempt,
          // 🆕 R216 — o_07 ③ 로그인됨(금고 새로고침 토큰 · 망 0).
          supabaseSignedIn: await supabaseAuth.hasSession(),
        );
      },
      // 🆕 R501(미결 769) — o_05 를 열면 알림 권한을 묻는다 · 시스템 화면에서 돌아오면 바로 다시 잰다.
      askNotifications: () =>
          ops.requestPermission(OpsPermission.notifications),
      foreground: operatorForegroundSignal,
      // 🆕 R136 — H-03 기기 측정(값만 · 판정 = 엔진).
      deviceProbe: () => ops.deviceRisk(clock.nowUtc()),
      // 🆕 R159 — O-04 ③ 생체 서명(프레임워크 BiometricPrompt).
      biometricSign: ops.biometricSign,
      // 🆕 D9f2b2b(R349) — X1 넘김 QR 읽기(받기 스캔 칸).
      qrScan: ops.scanQr,
      deviceId: deviceId,
      humanDecision: human,
      // 🆕 R167 — 골든 기기 실행기(자산 = 엔진 패키지 · 읽기 · 실행 = 처음 부를 때 · 백그라운드 isolate) ·
      // 🆕 미결 237 — 지문 = 벡터 묶음 + 이 앱 설치 판(Kotlin 패키지 정보).
      golden: OperatorGolden(
        rootBundle.loadString,
        clock: clock,
        appBuild: ops.appBuild,
      ),
      liveObservation: observation,
      operations: operations,
      trusted: trusted,
      refreshTrusted: trusted.refresh,
      // 🆕 E11k-c(R206) — o_07 ② 연결 확인(붙여 넣은 값으로 서버 시각 1회 · 통과 = 금고).
      supabaseTime: SupabaseServerTime(http.Client(), AndroidSecretVault()),
      supabaseAuth: supabaseAuth,
      firstClaim: lease.firstClaim,
      x1Emergency: operatorX1Emergency(
        rpc: leaseRpc,
        sim: files.sim,
        deviceId: deviceId,
        clock: clock,
      ),
      // 🆕 D9f2a(R344) — X1 계획 이전 새 폰 받기(같은 리스 RPC · 받은 live = 엔진 원장 폴더).
      x1PlanReceive: operatorX1PlanReceive(
        rpc: leaseRpc,
        repo: githubRepo,
        vault: AndroidSecretVault(),
        deviceId: deviceId,
        ledgerDir: files.directory,
        // 🆕 D9f2b2a(R348) — 받다 꺼짐 표식 = 326 표식과 같은 원장 밖 폴더.
        markerDirectory: files.markerDirectory,
        trusted: trusted,
        clock: clock,
      ),
      // 🆕 D9f2c(R355) — X1 옛 폰 7 · 8 · 9단계 · 재발급(같은 리스 RPC · 8단계 = 알람 비우기 + FGS 내리기).
      x1PlanPlatform: operatorX1PlanPlatform(
        rpc: leaseRpc,
        ops: ops,
        deviceId: deviceId,
      ),
      // 🆕 R358(미결 342 ⓐ) — S06 조회 기기 페어링(같은 로그인 세션 · 발급 = 생체 뒤 · 폐기 · 처리기 = 셸 `operatorPairingProvider`).
      pairingRpc: operatorPairingRpc(
        http: http.Client(),
        vault: AndroidSecretVault(),
        auth: supabaseAuth,
        deviceId: deviceId,
      ),
      deviceLedger: deviceLedger,
      supabaseRoundTrip: operatorRoundTrip(
        auth: supabaseAuth,
        ledger: deviceLedger,
        rpc: leaseRpc,
        deviceId: deviceId,
      ),
      leaseRemote: lease.leaseRemote,
      // 🆕 E11l2c-2(R264) — 읽기 모델 push(같은 로그인 세션 · 시크릿 관문 · 실행 = 깨어남 뒤 · 조립 = main.dart).
      readModelPusher: SupabaseReadModelPush(
        http.Client(),
        AndroidSecretVault(),
        supabaseAuth,
      ),
      // 🆕 미결 244(R271 O8) — 운영 폰 공유 표 push(`op_push` · X2 미러 · X5 스탬프 · 같은 로그인 세션 · 시크릿 관문 · 실행 = 깨어남 뒤 ·
      //    조립 = main.dart) + X5 원격 스탬프 대조 읽기.
      opsPusher: SupabaseOpsPush(
        http.Client(),
        AndroidSecretVault(),
        supabaseAuth,
      ),
      ledgerStampReader: SupabaseLedgerStampRead(
        http.Client(),
        AndroidSecretVault(),
        supabaseAuth,
      ),
      // 🆕 E11m-a(R274) — 뷰어 명령 당김(`command_open` · 같은 로그인 세션 · 실행 = 엔진 깨어남 회차 앞 · ack = 위 opsPusher).
      commandOpen: SupabaseCommandOpen(
        http.Client(),
        AndroidSecretVault(),
        supabaseAuth,
      ),
      // 🆕 R309(01 §8 미결 239) — 킬스위치 미체결 취소의 브로커(실계좌만 · 엔진과 같은 KIS 부품).
      killBrokers: _killBrokers,
      // 🆕 R407(미결 375 ⓐ) — 새 폰 갭 재구성(주문 잡과 같은 계좌 브로커 · 조회만).
      gapRebuild: deviceId == null
          ? null
          : (Database live) => operatorGapRebuild(
              db: live,
              deviceId: deviceId,
              trusted: trusted,
              clock: clock,
              calendars: JobCalendars(
                kr: frozenExchangeCalendar(Market.kr),
                us: frozenExchangeCalendar(Market.us),
              ),
              parts: _kisParts,
            ),
      // 🆕 E16j-a(R227 · 미결 217 ⓒ) — 정정 직전 재대사(주문 잡과 같은 브로커 조립 · 쓰기 0 · 못 하면 null).
      freshRecon: (OperatorView v, TradeDate day) => operatorFreshReconIds(
        db: v.db,
        runMode: v.flags.runMode,
        clock: clock,
        calendars: JobCalendars(
          kr: frozenExchangeCalendar(Market.kr),
          us: frozenExchangeCalendar(Market.us),
        ),
        parts: _kisParts,
        tradeDate: day,
      ),
    );
  } on LedgerOpenRefused catch (refused) {
    onRefused?.call(refused);
    return null;
  } on Object {
    return null;
  }
}
