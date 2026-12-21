// 🆕 R362 — 뷰어 명령 당김 주기(설계 13 §8 R362 · 01 §8 미결 248 ⓐ · R272 Y6 ⓒⓓ · R274 A8).
//
// 🔵 지금까지 = 엔진 깨어남(잡 알람 · 화면 동작 뒤 `wakeNow`)마다만 당겼다 — 가장 긴 틈 09:10 → 15:45 · 20:45 → 07:00.
//    이 장치가 그 사이를 메운다: 앞 화면 = 올 때 1회 + [kCommandPullForeground] 마다 · 뒤(FGS 가 프로세스를 살려 두는 동안) =
//    [kCommandPullBackground] 마다(리스 갱신 주기 T/3 — 당김이 곧 리스 원격 확인 `lease_renew` 이라 따로 갱신 타이머를 두지 않는다).
// 🔴 당김만 한다(호스트 줄 `pullNow` — 회차 · 감시 창 · FGS 0) — 2분마다 깨어남을 통째로 돌리면 늦은 끝 안의 실패 회차가 2분마다 다시
//    돌아 실패 핑이 쏟아진다(경보 피로). 받은 명령이 집행되면 호스트가 깨어남 한 번을 잇는다(FGS · 화면 · push).
// 🔴 안전 보장은 그대로 주문 잡 앞 한 번(R274 A5) — 이 주기는 뷰어가 보는 «보냄 · 수신 대기» 시간만 줄인다.
// 🔵 Doze(충전 아님 · 화면 꺼짐)에서는 Dart 타이머가 CPU 와 함께 멈춘다 — 깨어난 뒤 밀린 틱이 돈다(최선 노력 · 알람 0 · Kotlin 0줄).
// 🔵 주기 값 = 운영 설정 잠정 값(발주자 위임 — 권고대로 · 2분 = 앞 화면 신뢰 시각 갱신과 같은 값 · T/3 = core `kLeaseRenewEvery`).
// 🆕 R366(01 §8 미결 434 ⓐ · SPEC 02 §4 v2.50) — 앞 화면 간격 = 운영 설정 `commands.pull_foreground_seconds`(실 기기 bootstrap 이 읽는다 ·
//    없음 · 실패 = [kCommandPullForeground]) · 뒤 간격 = 리스 갱신 T/3 그대로(설정 아님 — 당김이 곧 리스 원격 확인).

import 'dart:async';

import 'package:core_engine/core_engine.dart' show kLeaseRenewEvery;
import 'package:flutter/widgets.dart' show AppLifecycleState;

/// 🔴 앞 화면 당김 주기(잠정 · 2분 · 운영 설정이 없거나 못 읽을 때 — 🆕 R366).
const Duration kCommandPullForeground = Duration(minutes: 2);

/// 🔴 뒤(FGS) 당김 주기 = 리스 갱신 주기 T/3(잠정 · core 상수).
const Duration kCommandPullBackground = kLeaseRenewEvery;

/// 주기 타이머 만들기(시험 = 가짜 시계).
typedef CommandPullTimerFactory = Timer Function(
  Duration every,
  void Function(Timer) tick,
);

Timer _realPeriodic(Duration every, void Function(Timer) tick) =>
    Timer.periodic(every, tick);

/// 지금 주기(꺼짐 · 앞 화면 · 뒤).
enum CommandPullPhase {
  /// 꺼짐.
  off,

  /// 앞 화면.
  foreground,

  /// 뒤(FGS 가 프로세스를 살려 두는 동안).
  background,
}

/// 🆕 명령 당김 주기 — [pull] = 호스트 `pullNow`(같은 줄 · 겹치지 않는다 · 던지지 않는다).
class CommandPullCadence {
  /// 만든다.
  CommandPullCadence(
    this._pull, {
    this.foreground = kCommandPullForeground,
    this.background = kCommandPullBackground,
    CommandPullTimerFactory? periodic,
  }) : _periodic = periodic ?? _realPeriodic;

  final Future<void> Function() _pull;
  final CommandPullTimerFactory _periodic;
  Timer? _timer;
  CommandPullPhase _phase = CommandPullPhase.off;

  /// 앞 화면 주기.
  final Duration foreground;

  /// 뒤 주기.
  final Duration background;

  /// 지금 주기.
  CommandPullPhase get phase => _phase;

  /// 앞으로 왔다 — 바로 한 번 당기고 앞 화면 주기로(이미 앞이면 당기기만 · 주기는 그대로).
  void toForeground() {
    unawaited(_pullQuietly());
    if (_phase == CommandPullPhase.foreground) return;
    _arm(CommandPullPhase.foreground, foreground);
  }

  /// 뒤로 갔다 — 뒤 주기로(바로 당기지 않는다 · 이미 뒤면 그대로).
  void toBackground() {
    if (_phase == CommandPullPhase.background) return;
    _arm(CommandPullPhase.background, background);
  }

  /// 끈다.
  void stop() {
    _timer?.cancel();
    _timer = null;
    _phase = CommandPullPhase.off;
  }

  /// 앱 생명주기 → 주기 바꾸기 · 🔵 inactive(생체 확인 창 · 알림 창이 덮음) = 그대로 · 모름(null = 화면 없이 뜬 FGS 프로세스) = 뒤.
  void onLifecycle(AppLifecycleState? s) {
    switch (s) {
      case AppLifecycleState.resumed:
        toForeground();
      case AppLifecycleState.inactive:
        break;
      case null:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        toBackground();
    }
  }

  void _arm(CommandPullPhase phase, Duration every) {
    _timer?.cancel();
    _phase = phase;
    _timer = _periodic(every, (_) => unawaited(_pullQuietly()));
  }

  // 🔴 당김 실패의 기록 · 경보 = 소비 일 · 조립 몫(주기는 멈추지 않는다).
  Future<void> _pullQuietly() async {
    try {
      await _pull();
    } on Object {
      // 다음 틱에 다시.
    }
  }
}
