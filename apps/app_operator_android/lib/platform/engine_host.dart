// operator 엔진 호스트 — 채널 · 알람 계획 · 깨어남 · FGS 알림의 조립(E11p2 · 설계 e11p-map P8 · P9 · P11 · 06 M1-11).
//
// 🔴 조립만 한다 — 알람 시각 = `nextOccurrence` · 문구 = `buildFgsNotice` · 갱신 = `shouldRepostFgs`(trading_runtime).
// 🔴 깨어나면: 주입된 [WakeHandler] 를 부르고(실제 잡 실행 = E11p3 조립) → 알람을 다시 건다 → CPU 붙잡기를 놓는다.
//    처리가 실패해도 재무장 · 놓기는 한다(다음 회차를 잃지 않게).
// 🆕 R362(01 §8 미결 248 ⓐ) — 명령만 당기기(`pullNow`)도 같은 줄(원장 단일 쓰기) · 받은 명령이 집행되면 깨어남 한 번을 잇는다.
// 🆕 R362(01 §8 미결 414) — 은퇴한 기기(`retire`) = 알람 비우기 → FGS 내리기 · 이 프로세스에서는 재무장 = 빈 목록.
// 🆕 미결 294 ⓐ(설계 13 §8 R369) — «상태를 새로 쓰지 못했다»는 서 있는 알림을 보고 덮는다(`FgsPresenter.showStale` · 판정 =
//    trading_runtime `staleMayReplace`).
// 🆕 미결 449 ⓐⓑ(설계 13 §8 R380) — 다음 알람이 걸리지 않으면(거는 일이 던짐 · 다음 시각을 못 정한 작업) 말한다: [AlarmTrouble] 하나를 재무장
//    할 때마다 정해 상시 알림(`FgsPresenter.showAlarms`)과 받는 곳(감시 보드)에 넘긴다 · 다시 걸리면 풀린다.
//    🔴 알람이 하나도 없으면 알람 깨어남도 오지 않는다 → 거는 일이 실패한 동안에는 명령 당김 · 화면 동작 뒤 깨어남이 끝날 때 다시 건다
//    (횟수 · 간격 0 — 이미 있는 주기에 얹는다) · 은퇴한 기기의 빈 목록은 탈이 아니다.
// 🆕 미결 486(설계 13 §8 R382) — `start` 가 던진 호스트는 앱이 앞으로 올 때마다 다시 `start` 한다(부르는 곳 = `host_restart.dart`) — 네 단계 모두
//    다시 불러도 같다(채널 · 알람 = 통째로 다시 · 서비스 = 이미 돌면 0 · 받기 = 모아 둔 깨어남이 그때 온다).

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart'
    show OperatingMode, RunMode;
import 'package:trading_runtime/trading_runtime.dart'
    show
        AlarmTrouble,
        FgsNotice,
        FgsStatus,
        JobCalendars,
        JobOccurrence,
        JobSpec,
        buildFgsAlarmNotice,
        buildFgsNotice,
        kJobTable,
        nextOccurrence,
        shouldRepostFgs,
        staleMayReplace;

import 'android_ops.dart';

/// 깨어남 처리기(E11p3 가 잡 실행기를 넣는다).
typedef WakeHandler = Future<void> Function(WakeEvent e);

/// 🆕 R362 — 명령만 당기기 한 번(조립 = 엔진 `pullCommands`) — 받은 명령이 원장을 바꿨으면 true(호스트가 깨어남 한 번을 잇는다) ·
/// 🆕 R375 실행 묶음이 아직 열리지 않았어도 true(그 깨어남이 다시 연다).
typedef CommandPullHandler = Future<bool> Function();

/// 알람 계획 — 잡마다 다음 회차 1개(예정 시각 순).
class AlarmPlan {
  /// 만든다.
  const AlarmPlan(this.items, this.unplannable);

  /// 걸 알람.
  final List<AlarmItem> items;

  /// 달력 범위 밖 등으로 회차를 못 정한 잡 — 🔴 조용히 빼지 않고 돌려준다(부르는 쪽이 알린다).
  final List<String> unplannable;
}

/// [nowUtc] 뒤 잡마다 다음 회차(R43 B4 `nextOccurrence`) → 알람 목록.
AlarmPlan alarmPlanFor({
  required DateTime nowUtc,
  required JobCalendars calendars,
  List<JobSpec> specs = kJobTable,
}) {
  final List<AlarmItem> items = <AlarmItem>[];
  final List<String> missing = <String>[];
  for (final JobSpec s in specs) {
    try {
      final JobOccurrence o = nextOccurrence(s, calendars, nowUtc);
      items.add(
        AlarmItem(tag: '${s.job}@${o.fireDay.yyyyMmDd}', atUtc: o.scheduledUtc),
      );
    } on StateError {
      missing.add(s.job);
    } on ArgumentError {
      missing.add(s.job);
    }
  }
  items.sort((AlarmItem a, AlarmItem b) => a.atUtc.compareTo(b.atUtc));
  return AlarmPlan(items, missing);
}

/// FGS 알림 — 🔴 전이 때만 다시 띄운다(앱 04 §5-6 ③).
class FgsPresenter {
  /// 만든다 — [clear] = 플랫폼이 기억한 알림까지 걷기(없음 = 걷기 0) · 🆕 R369 [standing] = 플랫폼이 기억한 알림 읽기(없음 = 모름).
  FgsPresenter(this._post, {this._clear, this._standing});

  final Future<void> Function(FgsNotice n) _post;
  final Future<void> Function()? _clear;
  final Future<FgsNotice?> Function()? _standing;
  FgsNotice? _shown;
  bool _cleared = false;

  /// 🆕 미결 449(R380) — 부르는 쪽이 마지막으로 띄우라고 한 알림과 그 모드(알람 글자가 덮고 있어도 여기 남는다 · 없음 = 이 프로세스가 아직
  /// 말하지 않았거나 걷었다).
  FgsNotice? _base;
  ({RunMode run, OperatingMode op})? _mode;
  AlarmTrouble _alarms = AlarmTrouble.none;

  /// [s] 를 띄운다 — 실제로 다시 띄웠으면 true.
  Future<bool> show(FgsStatus s) =>
      _set(buildFgsNotice(s), (run: s.runMode, op: s.operatingMode));

  /// 🆕 미결 275(설계 13 §8 R299) — 완성된 알림 [n] 을 띄운다(상태 없이 짓는 알림 = 원장을 열지 못한 기동) — 전이 때만.
  Future<bool> showNotice(FgsNotice n) => _set(n, null);

  /// 🆕 미결 449(설계 13 §8 R380) — 다음 알람의 탈 [t] 를 말한다(없음 = 그친다) · 실제로 다시 띄웠으면 true.
  /// 🔴 더 무거운 알림(P0 · 멈춤 · 원장 거부)은 덮지 않는다([staleMayReplace]) — 그것이 풀리면 그때 말한다.
  /// 🔴 이 프로세스가 아직 아무것도 말하지 않았으면(첫 깨어남 전 · 온보딩 미완) 띄우지 않는다 — 다음 [show] 가 함께 말한다.
  Future<bool> showAlarms(AlarmTrouble t) {
    _alarms = t;
    return _render();
  }

  Future<bool> _set(FgsNotice n, ({RunMode run, OperatingMode op})? mode) {
    _base = n;
    _mode = mode;
    return _render();
  }

  /// 띄울 것 하나를 골라 전이 때만 띄운다.
  Future<bool> _render() async {
    final FgsNotice? base = _base;
    if (base == null) return false;
    final FgsNotice n =
        _alarms.any && staleMayReplace(base, ledgerOpened: false)
        ? buildFgsAlarmNotice(mode: _mode)
        : base;
    if (!shouldRepostFgs(_shown, n)) return false;
    _forget();
    await _post(n);
    _shown = n;
    return true;
  }

  /// 🆕 미결 294 ⓐ(설계 13 §8 R369) — «상태를 새로 쓰지 못했다» [n] 을 띄운다 — 서 있는 알림이 덮어도 되는 것일 때만([ledgerOpened] =
  /// 이번 깨어남이 원장을 열었나 — 서 있는 원장 거부가 풀렸나를 가른다) · 실제로 띄웠으면 true · 🆕 R380 [mode] = [n] 이 말한 모드.
  /// 🔴 이 프로세스가 띄운 것이 없으면(새로 뜸 · 반쯤 실패한 띄우기) 플랫폼이 기억한 것을 본다 — 앞 프로세스의 P0 · 거부를 지우지 않게.
  ///    읽지 못하면 모름 = 띄운다(«정상»을 남겨 두는 쪽이 더 나쁘다).
  Future<bool> showStale(
    FgsNotice n, {
    required bool ledgerOpened,
    ({RunMode run, OperatingMode op})? mode,
  }) async {
    FgsNotice? standing = _shown;
    if (standing == null) {
      try {
        standing = await _standing?.call();
      } on Object {
        standing = null;
      }
    }
    if (!staleMayReplace(standing, ledgerOpened: ledgerOpened)) return false;
    return _set(n, mode);
  }

  /// 🆕 미결 275(R299) — 띄울 상태가 없다(온보딩 미완) → 플랫폼이 기억한 알림까지 걷고 앱 이름만 남긴다.
  /// 🔴 앞 프로세스가 띄운 알림은 여기서 모른다(Kotlin 이 기억한다) → 프로세스에서 처음 한 번은 늘 부른다 · 그 뒤로는 다시 띄운
  ///    것이 있을 때만(전이 때만). 실제로 걷었으면 true · 실패하면 다음에 다시.
  /// 🔴 시작한 적 있는 원장에서는 부르지 않는다(앞 경보를 지우지 않게 — 부르는 쪽 = `OperatorEngine`).
  Future<bool> clear() async {
    final Future<void> Function()? clear = _clear;
    if (clear == null || _cleared) return false;
    _forget();
    _base = null;
    _mode = null;
    await clear();
    _cleared = true;
    return true;
  }

  // 🔴 Kotlin 은 알림을 띄우기 **앞**에 기억(지우기)부터 한다 → 부름이 중간에 실패하면 무엇이 남았는지 모른다. 부르기 앞에 «모름»으로
  //    두어 다음 부름이 반드시 다시 간다(«이미 떴다» · «이미 걷었다»로 건너뛰지 않게).
  void _forget() {
    _shown = null;
    _cleared = false;
  }
}

/// 엔진 호스트.
class OperatorEngineHost {
  /// 만든다.
  OperatorEngineHost({
    required AndroidOps ops,
    required JobCalendars calendars,
    required Map<String, String> channelNames,
    DateTime Function()? nowUtc,
    WakeHandler? onWake,
    void Function(String link)? onLink,
    List<JobSpec> specs = kJobTable,
    List<AlarmItem> Function()? extraAlarms,
    Future<void> Function(WakeEvent e)? onAlarmProbe,
    CommandPullHandler? onPull,
    void Function(AlarmTrouble t)? onAlarms,
  }) : _ops = ops,
       _alarmSink = onAlarms,
       _pull = onPull,
       _extra = extraAlarms,
       _probe = onAlarmProbe,
       _cals = calendars,
       _names = channelNames,
       _now = nowUtc ?? (() => DateTime.now().toUtc()),
       _handler = onWake,
       _linkSink = onLink,
       _jobSpecs = specs,
       fgs = FgsPresenter(
         ops.postFgs,
         clear: ops.clearFgs,
         standing: ops.lastFgs,
       );

  final AndroidOps _ops;
  final JobCalendars _cals;
  final Map<String, String> _names;
  final DateTime Function() _now;
  final WakeHandler? _handler;
  final void Function(String link)? _linkSink;
  final List<JobSpec> _jobSpecs;

  /// 🆕 R306 — 잡 알람 위에 얹는 알람(o_11 5분 실측 · 목록을 통째로 갈아 끼우므로 다시 걸 때마다 얹는다 · 없음 = 잡만).
  final List<AlarmItem> Function()? _extra;

  /// 🆕 R306 — 깨어남마다 처리기보다 먼저 부르는 실측기(o_11 · 던져도 처리기 · 재무장은 그대로 간다 · 없음 = 0).
  final Future<void> Function(WakeEvent e)? _probe;

  /// 🆕 R362 — 명령만 당기기(없음 = 당김 0).
  final CommandPullHandler? _pull;

  /// 🆕 미결 449(R380) — 다음 알람의 탈을 받는 곳(감시 보드 · 재무장할 때마다 · 없음 = 상시 알림만).
  final void Function(AlarmTrouble t)? _alarmSink;

  AlarmTrouble _alarms = AlarmTrouble.none;

  /// 🆕 미결 449(R380) — 마지막 재무장의 탈(걸기 전 · 은퇴 = 없음).
  AlarmTrouble get alarms => _alarms;

  bool _retired = false;

  /// 🆕 R362(414) — 은퇴를 알았나(이 프로세스 · 재무장 = 빈 목록).
  bool get retired => _retired;

  /// FGS 알림(엔진 상태가 바뀔 때 부른다).
  final FgsPresenter fgs;

  /// 마지막 계획(시험 · 진단).
  AlarmPlan? lastPlan;

  /// 🆕 R306 — 마지막에 알람을 정확하게 걸었나(Kotlin 이 말한 값 · 걸기 전 = false).
  bool lastExact = false;

  Future<void> _tail = Future<void>.value();

  /// 채널 → 계획 → 서비스 → 받기 시작(모아 둔 깨어남이 이때 온다).
  Future<void> start() async {
    await _ops.ensureChannels(_names);
    await rearm();
    await _ops.startService();
    await _ops.listen(
      onWake: _enqueue,
      onLink: (String l) => _linkSink?.call(l),
    );
  }

  /// 알람을 다시 건다 — 🆕 R362(414) 은퇴한 기기 = 빈 목록(실측 알람도 0) · 🆕 미결 449(R380) 걸었든 던졌든 [alarms] 를 정해 말한다
  /// (던진 것은 그대로 나간다 · 은퇴한 기기의 빈 목록 = 탈 아님 — 알림을 띄우면 Kotlin 이 FGS 를 다시 세운다).
  Future<AlarmPlan> rearm() async {
    if (_retired) {
      lastExact = await _ops.arm(const <AlarmItem>[]);
      return lastPlan = const AlarmPlan(<AlarmItem>[], <String>[]);
    }
    final AlarmPlan p = alarmPlanFor(
      nowUtc: _now(),
      calendars: _cals,
      specs: _jobSpecs,
    );
    try {
      final List<AlarmItem> extra = _extra?.call() ?? const <AlarmItem>[];
      lastExact = await _ops.arm(
        extra.isEmpty
            ? p.items
            : (<AlarmItem>[...p.items, ...extra]..sort(
                (AlarmItem a, AlarmItem b) => a.atUtc.compareTo(b.atUtc),
              )),
      );
    } on Object {
      await _tellAlarms(AlarmTrouble(notSet: true, unplanned: p.unplannable));
      rethrow;
    }
    lastPlan = p;
    await _tellAlarms(AlarmTrouble(unplanned: p.unplannable));
    return p;
  }

  /// 🆕 미결 449(R380) — 탈을 적고 상시 알림 · 받는 곳에 넘긴다 · 던지지 않는다(알리기뿐 — 재무장의 결과를 바꾸지 않는다).
  Future<void> _tellAlarms(AlarmTrouble t) async {
    // 거는 사이 은퇴했으면 말하지 않는다(FGS 를 내렸다).
    if (_retired) return;
    _alarms = t;
    try {
      _alarmSink?.call(t);
    } on Object {
      // 받는 곳의 실패는 알람과 상관없다.
    }
    try {
      await fgs.showAlarms(t);
    } on Object {
      // 알림을 못 띄운 것뿐이다(다음 부름이 다시 띄운다).
    }
  }

  /// 🆕 미결 449(R380) — 마지막으로 거는 일이 실패했으면 다시 건다(걸려 있으면 0) · 던지지 않는다.
  Future<void> _rearmIfNotSet() async {
    if (!_alarms.notSet) return;
    try {
      await rearm();
    } on Object {
      // 또 실패 = 글자가 그대로 서 있다 · 다음 당김 · 깨어남이 다시 건다.
    }
  }

  /// 🔴 깨어남은 한 줄로 차례대로 — 두 처리가 겹치지 않는다(원장 단일 쓰기).
  void _enqueue(WakeEvent e) {
    _chain(() => handleWake(e));
  }

  /// 줄 끝에 [task] 를 잇는다 — 🆕 R261 앞 처리가 던졌어도(재무장 실패 등) 뒤 처리는 돈다(줄이 멈추지 않게).
  Future<void> _chain(Future<void> Function() task) {
    final Future<void> next = _tail.then(
      (_) => task(),
      onError: (Object _) => task(),
    );
    _tail = next;
    return next;
  }

  /// 🆕 리뷰 3차 H1-1~H1-3(설계 13 §8 R261 · 01 §8 미결 235) — 화면 동작(온보딩 마무리 · 모의 개시 · simToAuto 커밋 · 승격 ·
  /// 안전 명령) 뒤 깨어남 한 번을 **같은 줄**에 넣는다(알람 깨어남과 겹치지 않게 · 원장 단일 쓰기) — 처리기(기동 판정 → 회차 →
  /// FGS → 화면 상태)만 부르고 끝나면(성공 · 실패) 완료 · 던지지 않는다(실패의 기록 · 알림 = 처리기 몫).
  /// 🔴 재무장 · CPU 놓기 0 — 이 깨어남은 Kotlin 이 CPU 를 붙잡아 건넨 것이 아니다(그 사이 온 알람 깨어남의 붙잡기를 끊지 않게 ·
  ///    알람 계획은 모드와 무관) · 🆕 미결 449(R380) 알람이 걸리지 않은 동안만 끝에서 다시 건다.
  /// 🔴 합치기 — 줄에 아직 시작 안 한 화면 깨어남이 있으면 그것을 돌려준다(그 깨어남이 지금까지의 쓰기를 본다 · 연속 확인 ·
  ///    재개 문항에도 깨어남 · 신뢰 시각 잼 한 번).
  Future<void> wakeNow() {
    final Future<void>? queued = _queuedApp;
    if (queued != null) return queued;
    final Future<void> mine = _chain(() async {
      _queuedApp = null;
      try {
        await _handler?.call(
          WakeEvent(reason: WakeReason.app, firedAtUtc: _now()),
        );
      } on Object {
        // 처리 실패의 기록 · 알림은 처리기(잡 규약 `runJob`) 몫.
      }
      await _rearmIfNotSet();
    });
    return _queuedApp = mine;
  }

  /// 줄에 있으나 아직 시작 안 한 화면 깨어남(없음 = null).
  Future<void>? _queuedApp;

  /// 🆕 R362(01 §8 미결 248 ⓐ) — 명령만 당기기 한 번을 **같은 줄**에 넣는다(깨어남과 겹치지 않게 · 원장 단일 쓰기) — 끝나면 완료 ·
  /// 던지지 않는다 · 재무장 · CPU 놓기 0(Kotlin 이 붙잡아 건넨 깨어남이 아니다 · 🆕 미결 449(R380) 알람이 걸리지 않은 동안만 다시 건다 —
  /// 앱을 앞으로 가져오면 바로 한 번 당기므로 «앱을 열면 다시 겁니다»가 참이다).
  /// 🔴 합치기 — 줄에 아직 시작 안 한 당김 · 화면 깨어남이 있으면 그것을 돌려준다(깨어남도 회차 앞에서 당긴다).
  /// 🔴 받은 명령이 집행됐으면(킬스위치 등) 깨어남 한 번을 잇는다(FGS · 화면 상태 · push — 폰 버튼 뒤 `wakeNow` 와 같은 결 · 기다리지
  ///    않는다 — 같은 줄 안에서 기다리면 줄이 막힌다).
  Future<void> pullNow() {
    final Future<void>? queued = _queuedPull ?? _queuedApp;
    if (queued != null) return queued;
    final Future<void> mine = _chain(() async {
      _queuedPull = null;
      bool changed = false;
      try {
        changed = await _pull?.call() ?? false;
      } on Object {
        // 당김 실패의 기록 · 경보 = 소비 일 · 조립 몫.
      }
      await _rearmIfNotSet();
      if (changed) unawaited(wakeNow());
    });
    return _queuedPull = mine;
  }

  /// 줄에 있으나 아직 시작 안 한 당김(없음 = null).
  Future<void>? _queuedPull;

  /// 🆕 R362(01 §8 미결 414) — 은퇴한 기기(X1 8단계 끝 · 판정 = 엔진) — 알람을 비우고 FGS 를 내린다 · 이 프로세스의 재무장 = 빈 목록.
  /// 🔴 부를 때마다 둘 다 한다(화면이 다시 떠 Kotlin 이 FGS 를 다시 띄웠어도 내린다 · 멱등) · 엔진은 프로세스에 남는다(화면이 쓴다).
  Future<void> retire() async {
    _retired = true;
    // 🆕 미결 449(R380) — 은퇴한 기기의 빈 알람 = 탈 아님(상시 알림은 곧 내린다 — 여기서 다시 띄우지 않는다).
    _alarms = AlarmTrouble.none;
    try {
      _alarmSink?.call(_alarms);
    } on Object {
      // 받는 곳의 실패는 은퇴와 상관없다.
    }
    await _ops.arm(const <AlarmItem>[]);
    await _ops.stopService();
  }

  /// 깨어남 한 건 — 처리기 → 재무장 → 놓기(실패해도 뒤 둘은 한다).
  Future<void> handleWake(WakeEvent e) async {
    try {
      await _probe?.call(e);
    } on Object {
      // 🆕 R306 — 실측 실패는 잡 처리를 막지 않는다.
    }
    try {
      await _handler?.call(e);
    } on Object {
      // 처리 실패의 기록 · 알림은 처리기(잡 규약 `runJob`) 몫 — 여기서는 다음 회차를 지킨다.
    } finally {
      try {
        await rearm();
      } finally {
        await _ops.idle();
      }
    }
  }
}
