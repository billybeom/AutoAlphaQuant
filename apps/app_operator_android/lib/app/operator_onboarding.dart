// 온보딩 읽기 모델 operator 판(E11p4b · 설계 13 §8 R125 · 앱 01 §25 · 06 M4-11 ②⑥⑦ · 01 §8 미결 155 · 158).
//
// 🔴 원장 = sim 파일(온보딩은 모의에서 시작한다 · 화면 상태가 없는 동안에도 읽는다 — `operatorDbProvider` 와 같은 갈래).
// 🔴 VM 짓기 · 글자 = 엔진(core `onboardingStartVmOf` · `onboardingModeChoiceVmOf` · `onboardingStepsVmOf` · `onboardingStepDetailVmOf`)
//    · 여기는 사실만 모은다 — 진척 행(`SqliteOnboardingProgressStore`) + Android 실측(알림 권한 o_05 · 배터리 예외 o_06).
// 🔴 다시 낸다 = 들을 때 · 진척 · 선택 표 변경(같은 연결) · [OperatorOnboardingRepository.tick] 마다(실측 다시 · 날짜 넘김) · 바뀐 값만.
// 🆕 R248 — 재시작(R-01) = 엔진 `restartVmOf` · 사실 = Supabase 기기 원장 읽기(`SupabaseDeviceLedger` · 읽기만) + 신뢰 시각 +
//    재개 사다리 백업 기준(운영 설정) + 이 폰의 비상 회수 기록(sim `X1_EMERGENCY_REVOKE`) · 첫 화면 링크 = 읽기 조립이 있을 때만.
//    다시 읽기 = 진척 · 받은편지 표 변경(연결 · 로그인 · 비상 기록) · 로그인 자리의 `poke` · 주기(리스 남은 시간).
// 🆕 E11p4c(R127) — 마무리(O-04) = 엔진 `onboardingFinishVmOf` · 사실 = 선택 · 서약(`pledge`) · 시작 선언(개시 결정) ·
//    설정 해시(모의 개시 뒤) · ③ 생체 · ④ 셀프테스트 · ⑤ 복구 카드 = 원천 0(null — 엔진이 막힘으로 그린다) · 고르기 전 = 오류.
// 🆕 R287(01 §8 미결 250 · 270) — o_07 ④ 쓰기-읽기 왕복: 처음 시작하기 단계 화면이 듣는 동안 · 방식을 골랐고 확정 전 · o_07 진행 중 ·
//    로그인됨일 때만 돈다(들을 때 · 표가 바뀔 때 · 주기) · 통과 = o_01 · o_07 을 VERIFIED 로 한 번 적는다 · 그 밖 = 확인 글자만.
//    🔴 R-01(재시작) · 로그인 동작에는 걸지 않는다 — R-01 은 쓰기 0(새 폰은 거기서 아무것도 바꾸지 않는다).
// 🆕 R305(01 §8 미결 270 ⓒ) — o_03 절세계좌 판정 = 저장하지 않고 그때그때 판정한다(o_02 통과 ∧ 사람 값 있음 → SAF-309 시작 시 검사
//    · 실전 잣대 · 사람이 누르는 동작 0) · 사람 값 못 읽음 = 원천 없음 그대로(막힘).
// 🆕 R306(미결 270 ⓓ) — o_11 상세를 열면 5분 실측을 시작한다(실측기 = `operator_survival.dart` · 진척 행 = 실측기가 적는다).
// 🆕 R501(미결 769) — o_05 상세를 열면 알림 권한을 한 번 묻는다(처음 설정 동안 · 꺼져 있을 때만) · 물은 기록 = 진척 행
//    `FAILED · PERMISSION_DENIED` · 앱이 앞으로 오면 실측을 바로 다시 잰다(시스템 화면에서 돌아온 사람이 1분을 기다리지 않는다).
// 🔴 첫 실행 판정(미결 158) = [watchOnboardingDone] — `committed_at` 전이면 조립 앱 루트가 온보딩을 띄운다 ·
//    🆕 미결 325 ⓑ(설계 13 §8 R346) X1 로 넘겨받은 새 폰(모의 커밋 0) = 실전 모드 행 ∧ 복구의 X1 게이트 승인 끝([operatorX1HandedOver]).

import 'dart:async';

import 'package:core_engine/core_engine.dart'
    show
        OnboardingFinishFacts,
        OnboardingStepFact,
        P0sStrategyIds,
        Saf309Decision,
        Saf309Verdict,
        kSurvivalProbeStepId,
        saf309StartupCheck,
        kOnboardingStageDeviceBlocked,
        kOnboardingStageRejected,
        kOnboardingStageSignedIn,
        kOnboardingStageSignupOpen,
        kOnboardingStageUnreachable,
        goldenSelftestFactOf,
        kDeviceGoldenSuite,
        MigrationKind,
        RestartFacts,
        onboardingFinishVmOf,
        onboardingModeChoiceVmOf,
        onboardingStartVmOf,
        onboardingStepDetailVmOf,
        onboardingStepsVmOf,
        restartVmOf;
import 'package:data_sync/data_sync.dart'
    show
        DeviceLedgerRead,
        OnboardingChoice,
        OpsConfigRead,
        OpsConfigReady,
        P0sHumanDecision,
        RecoveryCardFact,
        RecoveryCardState,
        SqliteOnboardingProgressStore,
        SqliteOnboardingStore,
        SqlitePledgeStore,
        SqliteRecoveryCardStore,
        SqliteModeStore,
        SqliteX1EmergencyStore,
        SupabaseDeviceLedger,
        SupabaseFirstClaim,
        SupabaseRoundTripState,
        currentP0sOpsConfig,
        latestRecoveryOf,
        recoveryApprovedOf,
        watchLedgerQuery;
import 'package:domain_contracts/domain_contracts.dart'
    show
        LedgerFile,
        OnboardingFinishVm,
        OnboardingModeChoiceVm,
        OnboardingRepository,
        OnboardingStartVm,
        OnboardingStep,
        OnboardingStepDetailVm,
        OnboardingStepsVm,
        OnboardingTrack,
        RestartVm,
        RunMode,
        StepState;
import 'package:flutter/foundation.dart' show Listenable;
import 'package:sqlite3/sqlite3.dart' show Database;

import '../platform/android_ops.dart' show PermissionRequestOutcome;
import 'operator_biometric.dart';
import 'operator_golden.dart' show OperatorGolden;
import 'operator_runtime.dart';
import 'operator_x1_receive.dart' show x1ReceiveClaimed;

/// 온보딩 실측(Android) — 모르면 null.
class OnboardingProbe {
  /// 만든다.
  const OnboardingProbe({
    required this.notificationsEnabled,
    required this.batteryExempt,
    this.supabaseSignedIn = false,
  });

  /// 알림 권한(o_05).
  final bool notificationsEnabled;

  /// 배터리 최적화 예외(o_06).
  final bool batteryExempt;

  /// 🆕 E11k-d2(R216) — 이 기기에 Supabase Auth 세션이 있다(금고 새로고침 토큰 · o_07 ③ 로그인됨).
  final bool supabaseSignedIn;
}

/// 🆕 미결 325 ⓑ(설계 13 §8 R346) — X1 로 넘겨받은 새 폰이 복구를 마쳤나 = 실전 원장에 실전 모드 행 ∧ 이 기기 마지막 복구의 X1 게이트
/// 승인 끝(data_sync `recoveryApprovedOf`) · 🔴 닫힌 쪽(아니다) = 기기 id 없음 · 실전 원장 없음 · 열지 못함 · 읽지 못함 · 깨진 저널 —
/// 온보딩 그대로(복구 화면 입구 R-01 은 온보딩에만 있다 · 그동안 주문 = 복구 봉인 · 재개 E14 가 막는다).
bool operatorX1HandedOver(OperatorRuntime rt) {
  final String? device = rt.deviceId;
  if (device == null) return false;
  try {
    final Database? live = rt.files.liveIfExists();
    if (live == null) return false;
    return SqliteModeStore(live, LedgerFile.live, clock: rt.clock).current() !=
            null &&
        recoveryApprovedOf(live, device);
  } on Object {
    return false;
  }
}

/// 🆕 D9f2b2a(설계 13 §8 R348 · 01 §8 미결 389) — 이 폰 실전 원장의 이 기기 마지막 복구가 계획 이전인가(계획 받기가 원장을 놓고 복구를
/// 시작했다 — R-01 «계획 이전 이어 하기») · 기기 id · 실전 원장 없음 · 열지 · 읽지 못함 · 깨진 저널 = 아니다(R-01 그대로 — 복구 화면이
/// 깨짐을 말한다).
bool operatorX1PlanRecovery(OperatorRuntime rt) {
  final String? device = rt.deviceId;
  if (device == null) return false;
  try {
    final Database? live = rt.files.liveIfExists();
    if (live == null) return false;
    return latestRecoveryOf(live, device)?.kind == MigrationKind.plan;
  } on Object {
    return false;
  }
}

/// 🆕 미결 325 ⓑ(R346) — 실전 원장에서 [operatorX1HandedOver] 를 다시 낼 표.
const Set<String> kX1HandedOverTables = <String>{
  'mode_transition',
  'migration_run',
  'migration_step',
};

/// 🔴 첫 실행 판정 — 온보딩이 끝났나 = 모의 `onboarding_choice.committed_at` ∨ 🆕 미결 325 ⓑ(R346) [operatorX1HandedOver].
/// 🆕 R491(미결 743) — «연결»에서 다시 여는 단계 화면 · 동작도 이 판정을 쓴다.
bool operatorOnboardingDone(OperatorRuntime rt) =>
    (SqliteOnboardingStore(rt.files.sim, clock: rt.clock).choice()?.committed ??
        false) ||
    operatorX1HandedOver(rt);

/// 🆕 R505(미결 781) — 처음 설정 중에 «주소와 키 다시 넣기»를 둘 수 있나.
///
/// 🔴 끝난 폰 = 없음(다른 프로젝트로 옮기면 기록이 갈라진다) · 🔴 복구 코드를 등록한 폰(첫 클레임 끝) = 없음 — 운영 권한과 복구 코드는
/// 그 프로젝트에 있다. 바꾸면 새 프로젝트에는 둘 다 없는데 앱은 끝난 줄 안다.
bool operatorSupabaseReconnectAllowed(OperatorRuntime rt) =>
    !operatorOnboardingDone(rt) && !(rt.firstClaim?.fact().done ?? false);

/// [operatorOnboardingDone] 을 같은 연결로 바뀔 때마다(모의 · 실전 · 같은 값 = 한 번) · 🆕 X1 받기가 끝나면 실전 원장을 다시
/// 찾는다(그 전엔 없던 파일).
Stream<bool> watchOnboardingDone(OperatorRuntime rt) {
  bool read() => operatorOnboardingDone(rt);
  final Listenable? reload = rt.x1PlanReceive?.received;
  late final StreamController<bool> out;
  StreamSubscription<bool>? sim;
  StreamSubscription<bool>? live;
  bool? last;
  void emit(bool v) {
    if (out.isClosed || v == last) return;
    last = v;
    out.add(v);
  }

  void fail(Object e, StackTrace st) {
    if (!out.isClosed) out.addError(e, st);
  }

  void watchLive() {
    final StreamSubscription<bool>? old = live;
    live = null;
    unawaited(old?.cancel());
    if (out.isClosed) return;
    Database? db;
    try {
      db = rt.files.liveIfExists();
    } on Object {
      db = null; // 🔴 실전 원장을 못 열면 모의만 본다(그 거부는 화면 · 엔진의 몫 — 여기서 «끝» 으로 읽지 않는다).
    }
    if (db == null) return;
    live = watchLedgerQuery<bool>(
      db,
      kX1HandedOverTables,
      read,
    ).listen(emit, onError: fail);
  }

  out = StreamController<bool>(
    onListen: () {
      sim = watchLedgerQuery<bool>(rt.files.sim, const <String>{
        'onboarding_choice',
      }, read).listen(emit, onError: fail);
      watchLive();
      reload?.addListener(watchLive);
    },
    onCancel: () async {
      reload?.removeListener(watchLive);
      await sim?.cancel();
      await live?.cancel();
      await out.close();
    },
  );
  return out.stream;
}

/// 온보딩 읽기 모델(operator).
class OperatorOnboardingRepository implements OnboardingRepository {
  /// 만든다 — [tick] = 실측 · 날짜를 다시 보는 주기.
  OperatorOnboardingRepository(
    this._rt, {
    this.tick = const Duration(minutes: 1),
  });

  final OperatorRuntime _rt;

  /// 다시 보는 주기.
  final Duration tick;

  OnboardingProbe? _probe;

  Database get _db => _rt.files.sim;

  OnboardingChoice? _choice() =>
      SqliteOnboardingStore(_db, clock: _rt.clock).choice();

  /// 사실 — 진척 행 + 실측(실측이 이긴다 · 실측 모름 = 진척 행 그대로).
  Map<String, OnboardingStepFact> _facts() {
    final Map<String, OnboardingStepFact> f = <String, OnboardingStepFact>{
      ...SqliteOnboardingProgressStore(_db, clock: _rt.clock).facts(),
    };
    final OnboardingProbe? p = _probe;
    if (p != null) {
      // 🆕 R501(미결 769) — 꺼짐 = 물은 기록이 있으면 그대로(글이 남는다) · 켜짐이 늘 이긴다.
      final OnboardingStepFact? asked = f['o_05'];
      f['o_05'] = p.notificationsEnabled
          ? const OnboardingStepFact(state: StepState.verified)
          : asked?.failureReasonCode == _permissionDenied
          ? asked!
          : const OnboardingStepFact(state: StepState.notStarted);
      f['o_06'] = OnboardingStepFact(
        state: p.batteryExempt ? StepState.verified : StepState.notStarted,
      );
    }
    // 🆕 R305 — o_03 = 그때그때 판정(저장 0).
    final OnboardingStepFact? o3 = _taxFact(f['o_02']);
    if (o3 != null) f['o_03'] = o3;
    // 🆕 E11k-d2(R216) — o_07 진행 중(② 통과)에서 로그인됨 = 안쪽 지점만(상태 · 슬롯 그대로 · 확인 글자 = 엔진).
    //    원천 = 실측(금고 세션) 또는 이 프로세스의 로그인(실측 주기 전에도 바로 보이게).
    final OnboardingStepFact? o7 = f['o_07'];
    if (o7 != null && o7.state == StepState.inProgress && _signedIn) {
      f['o_07'] = OnboardingStepFact(
        state: o7.state,
        verifiedUntil: o7.verifiedUntil,
        failureReasonCode: o7.failureReasonCode,
        stage: _stageOf(_lastTrip),
      );
    }
    return f;
  }

  /// 🆕 R305 — o_03 절세계좌 판정(앞 단계 전 · 사람 값 못 읽음 = null — 원천 없음 그대로).
  /// 🔴 P0S 는 POT 를 늘 싣는다(`kP0sMappedStrategies`) → POT 켜짐 · 실전 잣대(모의라고 «경고만»으로 통과시키지 않는다).
  OnboardingStepFact? _taxFact(OnboardingStepFact? o2) {
    final P0sHumanDecision? human = _rt.humanDecision;
    if (human == null || o2?.state != StepState.verified) return null;
    final Saf309Verdict v = saf309StartupCheck(
      potEnabled: true,
      potAccount: human.taxTypeOf(P0sStrategyIds.pot),
    );
    return v.decision == Saf309Decision.allow
        ? const OnboardingStepFact(state: StepState.verified)
        : OnboardingStepFact(
            state: StepState.failed,
            failureReasonCode: v.code,
          );
  }

  bool get _signedIn =>
      (_probe?.supabaseSignedIn ?? false) || _rt.supabaseAuth?.userId != null;

  /// 🆕 R287 — 왕복이 아직 통과하지 못한 까닭(확인 글자 키 · SQL 전 · 아직 안 돎 = 로그인됨).
  static String _stageOf(SupabaseRoundTripState? s) => switch (s) {
    SupabaseRoundTripState.signupOpen => kOnboardingStageSignupOpen,
    SupabaseRoundTripState.deviceBlocked => kOnboardingStageDeviceBlocked,
    SupabaseRoundTripState.unreachable => kOnboardingStageUnreachable,
    SupabaseRoundTripState.rejected => kOnboardingStageRejected,
    SupabaseRoundTripState.sqlMissing ||
    SupabaseRoundTripState.notSignedIn ||
    SupabaseRoundTripState.passed ||
    null => kOnboardingStageSignedIn,
  };

  SupabaseRoundTripState? _lastTrip;
  Future<void>? _tripInFlight;

  /// 🆕 R287 — 왕복을 돌 차례인가(처음 시작하기 · 방식 고름 ∧ 확정 전 ∧ o_07 진행 중 ∧ 로그인됨).
  bool get _tripDue {
    if (_rt.supabaseRoundTrip == null) return false;
    final OnboardingChoice? c = _choice();
    if (c == null || c.committed) return false;
    final StepState? s = SqliteOnboardingProgressStore(
      _db,
      clock: _rt.clock,
    ).lastRecord('o_07')?.state;
    return s == StepState.inProgress && _signedIn;
  }

  /// 🆕 R287 — 왕복 한 번(도는 중이면 그것을 기다린다).
  Future<void> _trip() =>
      _tripInFlight ??= _runTrip().whenComplete(() => _tripInFlight = null);

  Future<void> _runTrip() async {
    final SupabaseRoundTripState s;
    try {
      s = await _rt.supabaseRoundTrip!();
    } on Object {
      return;
    }
    // 🔴 도는 사이 확정됐거나 다른 상태가 됐으면 적지 않는다.
    if (!_tripDue) return;
    _lastTrip = s;
    if (s != SupabaseRoundTripState.passed) return;
    SqliteOnboardingProgressStore(_db, clock: _rt.clock)
      // 🔴 o_01 먼저 — o_07 이 VERIFIED 가 되면 더 돌지 않는다.
      ..record('o_01', StepState.verified)
      ..record('o_07', StepState.verified);
  }

  Future<void> _measure() async {
    final Future<OnboardingProbe?> Function()? probe = _rt.onboardingProbe;
    if (probe == null) return;
    try {
      _probe = await probe();
    } on Object {
      _probe = null;
    }
  }

  static const String _notifyStepId = 'o_05';

  /// o_05 실패 코드(카탈로그 `failureTexts` 의 키).
  static const String _permissionDenied = 'PERMISSION_DENIED';

  /// 🆕 R501(미결 769) — 알림 권한을 한 번 묻는다(처음 설정 동안 · 꺼져 있다고 잰 때만).
  /// 🔴 답을 기다리지 않는다 — 시스템 화면을 띄우면 «물었다»로 적고, 허용 여부는 실측이 정한다(허용 = 실측이 이긴다).
  Future<void> _askNotifications() async {
    final Future<PermissionRequestOutcome> Function()? ask =
        _rt.askNotifications;
    final OnboardingChoice? c = _choice();
    if (ask == null || c == null || c.committed) return;
    final SqliteOnboardingProgressStore progress =
        SqliteOnboardingProgressStore(_db, clock: _rt.clock);
    if (progress.lastRecord(_notifyStepId)?.failureReasonCode ==
        _permissionDenied) {
      return;
    }
    await _measure();
    if (_probe?.notificationsEnabled ?? true) return;
    try {
      // 띄울 화면이 없었다 = 묻지 못했다 → 다음에 열 때 다시.
      if (await ask() == PermissionRequestOutcome.noActivity) return;
      progress.record(
        _notifyStepId,
        StepState.failed,
        failureReasonCode: _permissionDenied,
      );
    } on Object {
      // 묻지 못했거나 적지 못했다 — 화면은 그대로 서고 다음에 열 때 다시 묻는다.
    }
  }

  /// 진척 · 선택 표 + 실측 + 주기를 따라 다시 짓는 흐름(바뀐 값만).
  Stream<T> _live<T>(
    T Function() build, {
    Set<String> tables = SqliteOnboardingProgressStore.watchedTables,
    bool golden = false,
    bool trip = false,
    Listenable? also,
    void Function()? onOpen,
  }) {
    late final StreamController<T> c;
    StreamSubscription<T>? sub;
    Timer? timer;
    void Function()? stopFront;
    bool has = false;
    T? last;

    void put(T v) {
      if (c.isClosed || (has && v == last)) return;
      has = true;
      last = v;
      c.add(v);
    }

    // 🆕 R287 — 차례일 때만 왕복 → 까닭(확인 글자)이 바뀌었으면 다시 낸다(통과 = 표 변경이 낸다).
    Future<void> roundTrip() async {
      try {
        if (c.isClosed || !_tripDue) return;
        await _trip();
        if (!c.isClosed) put(build());
      } on Object catch (e, st) {
        if (!c.isClosed) c.addError(e, st);
      }
    }

    Future<void> refresh() async {
      await _measure();
      // 🆕 R167 — 마무리 ④ = 골든 자산 지문 · 전체 수(처음 한 번 · 못 읽으면 원천 없음).
      if (golden) {
        try {
          await _rt.golden?.prepare();
        } on Object {
          // 원천 없음 그대로(④ 게이트 UNKNOWN).
        }
      }
      if (c.isClosed) return;
      try {
        put(build());
        if (trip) unawaited(roundTrip());
      } on Object catch (e, st) {
        if (!c.isClosed) c.addError(e, st);
      }
    }

    // 🆕 R501 — 앞으로 옴 = 실측만 다시(망 0).
    Future<void> remeasure() async {
      await _measure();
      if (c.isClosed) return;
      try {
        put(build());
      } on Object catch (e, st) {
        if (!c.isClosed) c.addError(e, st);
      }
    }

    // 🆕 R505 — 표에 없는 사실([also] — 사람이 누른 것)이 바뀌면 바로 다시.
    void rebuild() {
      try {
        put(build());
      } on Object catch (e, st) {
        if (!c.isClosed) c.addError(e, st);
      }
    }

    c = StreamController<T>(
      onListen: () {
        also?.addListener(rebuild);
        sub = watchLedgerQuery<T>(_db, tables, build).listen((T v) {
          put(v);
          // 🆕 R287 — 로그인 동작이 진척을 적으면 주기를 기다리지 않고 돈다.
          if (trip) unawaited(roundTrip());
        }, onError: c.addError);
        timer = Timer.periodic(tick, (_) => unawaited(refresh()));
        unawaited(refresh());
        stopFront = _rt.foreground?.call(() => unawaited(remeasure()));
        onOpen?.call();
      },
      onCancel: () async {
        also?.removeListener(rebuild);
        stopFront?.call();
        timer?.cancel();
        await sub?.cancel();
        await c.close();
      },
    );
    return c.stream;
  }

  @override
  Stream<OnboardingStartVm> watchStart() => Stream<OnboardingStartVm>.value(
    // 🆕 R248 — 재시작(R-01) 링크 = 기기 원장 읽기가 조립돼 있을 때만(생산자 있음) · 조회 전용 카드 = operator 앱엔 없음.
    onboardingStartVmOf(
      reconnectReady: _rt.deviceLedger != null,
      viewerTrack: false,
    ),
  );

  @override
  Stream<OnboardingModeChoiceVm> watchModeChoice() =>
      watchLedgerQuery<OnboardingModeChoiceVm>(
        _db,
        const <String>{'onboarding_choice'},
        () {
          final OnboardingChoice? c = _choice();
          return onboardingModeChoiceVmOf(
            selected: c?.operatingMode,
            committed: c?.committed ?? false,
          );
        },
      );

  @override
  Stream<OnboardingStepsVm> watchStepList() => _live<OnboardingStepsVm>(
    () => onboardingStepsVmOf(
      mode: _choice()?.operatingMode,
      facts: _facts(),
      nowUtc: _rt.clock.nowUtc(),
    ),
    trip: true,
  );

  @override
  Stream<OnboardingStepDetailVm> watchStep(String stepId) =>
      _live<OnboardingStepDetailVm>(
        () {
          // 🆕 R491(미결 743) — «연결»에서 연 단계 화면. X1 로 넘겨받은 새 폰에는 처음 설정의 고름이 없다 → 지금 방식을 쓴다.
          final bool settled = operatorOnboardingDone(_rt);
          return onboardingStepDetailVmOf(
            stepId: stepId,
            mode:
                _choice()?.operatingMode ??
                (settled ? _rt.view.value?.flags.operatingMode : null),
            facts: _facts(),
            nowUtc: _rt.clock.nowUtc(),
            settled: settled,
            // 🆕 R505(미결 781) — «주소와 키 다시 넣기»를 눌렀다.
            reconnect:
                stepId == 'o_07' &&
                _rt.secrets.supabaseReconnect.value &&
                operatorSupabaseReconnectAllowed(_rt),
          );
        },
        trip: true,
        also: stepId == 'o_07' ? _rt.secrets.supabaseReconnect : null,
        // 🆕 R306 — o_11 = 여는 것이 시작이다(주기 · 표 변경으로는 다시 시작하지 않는다 — 실패를 말한 화면이 스스로 다시 재지 않게).
        onOpen: stepId == kSurvivalProbeStepId
            ? () => unawaited(_rt.startSurvival())
            : stepId == _notifyStepId
            ? () => unawaited(_askNotifications())
            : null,
      );

  /// 🆕 R127 — 마무리가 다시 읽는 표(선택 · 서약 · 개시 결정 · 설정 판).
  static const Set<String> finishTables = <String>{
    'onboarding_choice',
    'pledge',
    'decision_log',
    'config_versions',
    // 🆕 R159 — ③ 생체 서명 기록.
    'command_inbox',
    // 🆕 R167 — ④ 골든 셀프테스트 기록.
    'reconciliation_log',
  };

  /// 🆕 R127 — 마무리 사실(고르기 전 = [StateError]).
  OnboardingFinishFacts _finishFacts() {
    final SqliteOnboardingStore store = SqliteOnboardingStore(
      _db,
      clock: _rt.clock,
    );
    final OnboardingChoice? c = store.choice();
    if (c == null) throw StateError('마무리: 운영 방식을 먼저 고르십시오');
    // 온보딩 = 모의 파일 → 모의 개시 판(🆕 R265 모드를 밝힌다).
    final OpsConfigRead cfg = currentP0sOpsConfig(_db, RunMode.simInternal);
    // 🆕 E11k-e3(R229) — ⑤ 복구 카드 = 첫 클레임 흐름(없음 = 원천 없음 · 카드 줄 = 열렸을 때만 엔진이 부른다 — 그때 발급).
    final SupabaseFirstClaim? claim = _rt.firstClaim;
    final RecoveryCardFact? card = claim?.fact();
    return OnboardingFinishFacts(
      mode: c.operatingMode,
      committed: c.committed,
      pledged:
          SqlitePledgeStore(
            _db,
            clock: _rt.clock,
            trusted: _rt.trusted,
          ).currentPledge() !=
          null,
      openingDeclared: store.openingDecisionId() != null,
      configHash: cfg is OpsConfigReady ? cfg.configHash : null,
      // 🆕 R159 — ③ 생체 서명(기기 id 없음 = 원천 없음 · 서약 없음 = 아직).
      biometricSigned: OperatorBiometricSign(_rt).fact(),
      // 🆕 R167 — ④ 골든 셀프테스트 = 지금 지문과 같은 마지막 기록(없으면 0/전체) · 실행기 «전량» 전 · 자산 전 = 원천 없음.
      selftest: kDeviceGoldenSuite.complete
          ? goldenSelftestFactOf(
              currentDigest: _rt.golden?.prepared?.digest,
              total: _rt.golden?.prepared?.total,
              last: OperatorGolden.lastRecord(_db),
            )
          : null,
      recoveryCardDone: card?.done,
      recoveryCardPending: card?.pending ?? false,
      recoveryCardLines: card?.lines ?? const <String>[],
      recoveryCardIssue: claim?.issueLines,
    );
  }

  @override
  Stream<OnboardingFinishVm> watchFinish() => _live<OnboardingFinishVm>(
    () => onboardingFinishVmOf(_finishFacts()),
    tables: finishTables,
    golden: true,
  );

  /// 🆕 R248 — R-01 이 다시 읽는 표(o_07 진척 = 연결 · 로그인 · 비상 회수 기록 = 받은편지).
  static const Set<String> restartTables = <String>{
    ...SqliteOnboardingProgressStore.watchedTables,
    'command_inbox',
  };

  final StreamController<void> _pokes = StreamController<void>.broadcast();

  /// 🆕 R248 — R-01 을 지금 다시 읽게 한다(로그인 자리의 연결 · 로그인 동작이 끝난 뒤).
  void poke() => _pokes.add(null);

  /// 🆕 R248 — R-01 사실(망 = 기기 원장 읽기 · 원장을 읽었는데 신뢰 시각 모름 = 한 번 다시 잰다).
  Future<RestartFacts> restartFacts(SupabaseDeviceLedger ledger) async {
    final DeviceLedgerRead read = await ledger.read();
    if (!read.signedIn) return const RestartFacts(signedIn: false);
    DateTime? now = _rt.trusted.trustedNowUtc();
    final Future<bool> Function()? measure = _rt.refreshTrusted;
    if (now == null && read.ledger != null && measure != null) {
      try {
        await measure();
      } on Object {
        // 못 잼 = 모름 그대로(엔진이 게이트 UNKNOWN).
      }
      now = _rt.trusted.trustedNowUtc();
    }
    bool emergency;
    try {
      // 🔵 복원을 끝낸 판도 센다(R412) — 남은 단계가 있는 동안 «비상 이전 이어 하기»가 사라지면 안 된다.
      emergency = SqliteX1EmergencyStore(_db).latest() != null;
    } on FormatException {
      // 기록은 있는데 꼴이 깨졌다 — 이어 하기 링크를 주고 X1 화면이 깨짐을 말한다.
      emergency = true;
    }
    // 🆕 리뷰 3차 D-04(01 §8 미결 236 ⓓ · R267) — 이 폰의 첫 클레임 기록(⑤ 복구 카드 실행됨 · 대기) — 둘 다 없는데 이 폰이 쥐었으면
    //    회수 응답 유실(엔진이 «비상 이전 이어 하기»를 낸다) · 못 읽음 = 없음 쪽(링크를 주고 X1 화면이 판정).
    bool claimed;
    try {
      final RecoveryCardState? st = SqliteRecoveryCardStore(
        _db,
        clock: _rt.clock,
      ).latest()?.state;
      claimed =
          st == RecoveryCardState.claimed || st == RecoveryCardState.pending;
    } on Object {
      claimed = false;
    }
    return RestartFacts(
      signedIn: true,
      ledger: read.ledger,
      thisDeviceId: _rt.deviceId,
      trustedNowUtc: now,
      backupGapDays: _rt.operations?.resumeLadder?.backupGapDays,
      emergencyStarted: emergency,
      firstClaimRecorded: claimed,
      // 🆕 D9f2b2a(R348 · 미결 389) — 계획 받기 뒤(복구 · 받다 꺼짐 표식) = «계획 이전 이어 하기».
      planRecovery: operatorX1PlanRecovery(_rt),
      planReceiveClaimed: x1ReceiveClaimed(_rt.files.markerDirectory),
    );
  }

  @override
  Stream<RestartVm> watchRestart() {
    final SupabaseDeviceLedger? ledger = _rt.deviceLedger;
    if (ledger == null) {
      // 첫 화면 링크도 없다(같은 조건) — 지어내지 않는다.
      return Stream<RestartVm>.error(
        UnsupportedError('watchRestart: 기기 원장 읽기 조립 없음'),
      );
    }
    late final StreamController<RestartVm> c;
    StreamSubscription<int>? changes;
    StreamSubscription<void>? pokes;
    Timer? timer;
    bool running = false;
    bool again = false;
    bool has = false;
    RestartVm? last;
    int seq = 0;

    // 겹쳐 부르면 한 번 더만(망 읽기는 한 줄로).
    Future<void> refresh() async {
      if (running) {
        again = true;
        return;
      }
      running = true;
      try {
        do {
          again = false;
          try {
            final RestartVm vm = restartVmOf(await restartFacts(ledger));
            if (c.isClosed) return;
            if (!has || vm != last) {
              has = true;
              last = vm;
              c.add(vm);
            }
          } on Object catch (e, st) {
            if (!c.isClosed) c.addError(e, st);
          }
        } while (again && !c.isClosed);
      } finally {
        running = false;
      }
    }

    c = StreamController<RestartVm>(
      onListen: () {
        // 처음 한 번(들을 때) + 표 변경마다.
        changes = watchLedgerQuery<int>(
          _db,
          restartTables,
          () => seq++,
        ).listen((_) => unawaited(refresh()), onError: c.addError);
        pokes = _pokes.stream.listen((_) => unawaited(refresh()));
        timer = Timer.periodic(tick, (_) => unawaited(refresh()));
      },
      onCancel: () async {
        timer?.cancel();
        await changes?.cancel();
        await pokes?.cancel();
        await c.close();
      },
    );
    return c.stream;
  }

  @override
  Stream<List<OnboardingStep>> watchSteps(OnboardingTrack track) =>
      Stream<List<OnboardingStep>>.error(
        UnsupportedError('watchSteps: 옛 창구 — v1.16 화면은 watchStepList(미결 149)'),
      );
}
