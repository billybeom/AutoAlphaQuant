// o_11 Android 권한 실측 — 상시 알림(FGS) 5분 생존 · 정확 알람 1회(설계 13 §8 R306 · 01 §8 미결 270 ⓓ).
//
// 🔴 조립만 한다 — 판정 · 코드 = 엔진(core `survivalDue` · `survivalRejectOf` · `survivalResultOf`) · 글자 = 단계 카탈로그.
// 🔴 시작 = o_11 상세를 열 때(사람이 누르는 동작 0 — 계약에 이 단계의 동작이 없다) · 재는 중이면 그대로 둔다 ·
//    예정 시각이 지났는데 알람이 안 왔으면 다시 연 화면이 새로 잰다(꼬리표가 달라 늦게 온 앞 알람은 버린다).
// 🔴 재는 중 = 메모리에만 있다 — 프로세스가 바뀌면 사라지고, 다음 기동이 «재는 중» 행을 실패로 바꾼다(알람이 다시 띄운 앱 ≠ 생존).
// 🔴 알람 = 호스트의 알람 목록에 얹는다([alarms] — 호스트가 목록을 통째로 갈아 끼우므로 다른 깨어남의 재무장에도 남는다).
// 🔴 쓰는 것 = 온보딩 진척 o_11 한 행뿐 — 엔진 · 주문 · 원장은 건드리지 않는다.

import 'package:core_engine/core_engine.dart'
    show
        SurvivalProbeCodes,
        SurvivalReading,
        kSurvivalProbeLength,
        kSurvivalProbeStepId,
        kSurvivalProbeTagPrefix,
        survivalDue,
        survivalRejectOf,
        survivalResultOf;
import 'package:data_sync/data_sync.dart'
    show OnboardingChoice, SqliteOnboardingProgressStore, SqliteOnboardingStore;
import 'package:domain_contracts/domain_contracts.dart' show StepState;

import 'operator_runtime.dart';

/// 재는 중인 한 번(이 프로세스).
class _Run {
  const _Run(this.tag, this.dueAtUtc);
  final String tag;
  final DateTime dueAtUtc;
}

/// 걸 알람 한 개(호스트가 알람 목록에 얹는다).
typedef SurvivalAlarm = ({String tag, DateTime atUtc});

/// o_11 실측기(프로세스에 하나).
class OperatorSurvivalProbe {
  /// 만든다 — read = 플랫폼 실측(정확 알람 · 상시 알림 · 못 읽으면 던진다) · rearm = 알람을 다시 건다(정확하게 걸었으면 true).
  OperatorSurvivalProbe(this._rt, {required this._read, required this._rearm});

  final OperatorRuntime _rt;
  final Future<SurvivalReading> Function() _read;
  final Future<bool> Function() _rearm;

  _Run? _run;
  Future<void>? _starting;

  SqliteOnboardingProgressStore get _progress =>
      SqliteOnboardingProgressStore(_rt.files.sim, clock: _rt.clock);

  StepState? get _state => _progress.lastRecord(kSurvivalProbeStepId)?.state;

  bool get _due {
    final OnboardingChoice? c = SqliteOnboardingStore(
      _rt.files.sim,
      clock: _rt.clock,
    ).choice();
    return survivalDue(
      modePicked: c != null,
      committed: c?.committed ?? false,
      state: _state,
    );
  }

  Future<SurvivalReading?> _measure() async {
    try {
      return await _read();
    } on Object {
      return null;
    }
  }

  void _fail(String code) => _progress.record(
    kSurvivalProbeStepId,
    StepState.failed,
    failureReasonCode: code,
  );

  /// 호스트가 알람 목록에 얹을 것(재는 중이 아니면 빈 목록).
  List<SurvivalAlarm> get alarms => switch (_run) {
    final _Run r => <SurvivalAlarm>[(tag: r.tag, atUtc: r.dueAtUtc)],
    null => const <SurvivalAlarm>[],
  };

  /// 🔴 프로세스가 떴다(알람을 처음 걸기 전) — «재는 중» 행이 남아 있으면 앞 프로세스가 죽은 것이다.
  /// 🔴 던지지 않는다 — 이 한 줄을 못 고쳤다고 엔진 기동(알람 · 상시 알림)을 막지 않는다.
  void onProcessStart() {
    try {
      if (_run == null && _due && _state == StepState.inProgress) {
        _fail(SurvivalProbeCodes.processRestarted);
      }
    } on Object {
      // «재는 중» 행 그대로 — o_11 상세를 다시 열면 새로 잰다.
    }
  }

  /// 재기 시작(o_11 상세를 열 때 · 겹쳐 부르면 하나).
  Future<void> start() =>
      _starting ??= _start().whenComplete(() => _starting = null);

  Future<void> _start() async {
    final _Run? now = _run;
    if (!_due) return;
    if (now != null && _rt.clock.nowUtc().isBefore(now.dueAtUtc)) return;
    final String? code = survivalRejectOf(await _measure());
    // 🔴 재는 사이 확정됐거나 통과했으면 적지 않는다.
    if (!_due) return;
    if (code != null) {
      _run = null;
      _fail(code);
      return;
    }
    // 🔴 밀리초로 맞춘다 — 알람 · 울린 시각이 밀리초라 마이크로초가 남으면 제때 울린 알람이 «예정 전»이 된다.
    final DateTime at = DateTime.fromMillisecondsSinceEpoch(
      _rt.clock.nowUtc().millisecondsSinceEpoch,
      isUtc: true,
    );
    final _Run run = _Run(
      '$kSurvivalProbeTagPrefix${at.millisecondsSinceEpoch}',
      at.add(kSurvivalProbeLength),
    );
    _run = run;
    _progress.record(kSurvivalProbeStepId, StepState.inProgress);
    bool exact;
    try {
      exact = await _rearm();
    } on Object {
      exact = false;
    }
    if (exact || !identical(_run, run)) return;
    // 🔴 부정확하게 걸렸다(그 사이 권한이 꺼졌다) — 재지 않는다.
    _run = null;
    if (_due) _fail(SurvivalProbeCodes.exactAlarmDenied);
  }

  /// 깨어남 한 건([tag] = 알람 꼬리표) — 이 프로세스가 건 실측 알람이면 판정한다.
  Future<void> onAlarm({
    required String? tag,
    required DateTime firedAtUtc,
  }) async {
    final _Run? run = _run;
    if (run == null || tag != run.tag) return;
    final ({StepState state, String? code})? r = survivalResultOf(
      dueAtUtc: run.dueAtUtc,
      firedAtUtc: firedAtUtc,
      reading: await _measure(),
    );
    if (r == null || !identical(_run, run)) return;
    _run = null;
    // 🔴 재는 사이 확정됐으면 적지 않는다.
    if (!_due) return;
    _progress.record(kSurvivalProbeStepId, r.state, failureReasonCode: r.code);
  }
}
