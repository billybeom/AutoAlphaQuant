// 🆕 R362(설계 13 §8 R362 · 01 §8 미결 248 ⓐ) — 뷰어 명령 당김 주기(가짜 시계).
//
// 🔵 잡는 것: ① 기본 = 앞 화면 2분 · 뒤 T/3(core `kLeaseRenewEvery` 10분 · 리스 TTL 30분 안) ② 앞으로 옴 = 바로 한 번 + 앞 주기 하나
//    (이미 앞 = 당기기만 · 주기 그대로) ③ 뒤로 감(hidden · paused · detached · 모름) = 바로 당기지 않고 뒤 주기 · 이미 뒤 = 그대로
//    ④ inactive(생체 확인 창) = 그대로 ⑤ 주기마다 당김 ⑥ 당김이 던져도 주기는 멈추지 않는다 ⑦ 끄기 = 주기 0.

import 'dart:async';

import 'package:app_operator_android/engine/command_pull.dart';
import 'package:core_engine/core_engine.dart' show kLeaseRenewEvery, kLeaseTtl;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';

class _FakeTimer implements Timer {
  _FakeTimer(this.every, this.onTick);
  final Duration every;
  final void Function(Timer) onTick;
  bool cancelled = false;

  void fire() => onTick(this);

  @override
  void cancel() => cancelled = true;

  @override
  bool get isActive => !cancelled;

  @override
  int get tick => 0;
}

class _Rig {
  int pulls = 0;
  bool boom = false;
  final List<_FakeTimer> timers = <_FakeTimer>[];

  late final CommandPullCadence cadence = CommandPullCadence(
    () async {
      pulls++;
      if (boom) throw StateError('pull');
    },
    periodic: (Duration every, void Function(Timer) tick) {
      final _FakeTimer t = _FakeTimer(every, tick);
      timers.add(t);
      return t;
    },
  );

  _FakeTimer get live => timers.lastWhere((_FakeTimer t) => !t.cancelled);
  int get active => timers.where((_FakeTimer t) => !t.cancelled).length;
}

void main() {
  test('기본 주기 = 앞 2분 · 뒤 T/3(리스 갱신 주기 · TTL 안) · 처음 = 꺼짐', () {
    final CommandPullCadence c = CommandPullCadence(() async {});
    expect(c.foreground, const Duration(minutes: 2));
    expect(c.background, kLeaseRenewEvery);
    expect(kLeaseRenewEvery * 3 <= kLeaseTtl, isTrue);
    expect(c.foreground < c.background, isTrue);
    expect(c.phase, CommandPullPhase.off);
  });

  test('🔴 앞으로 옴 = 바로 한 번 + 앞 주기 하나 · 주기마다 당김 · 다시 앞 = 당기기만(주기 그대로)', () async {
    final _Rig r = _Rig();
    r.cadence.onLifecycle(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(
      (r.pulls, r.timers.length, r.live.every),
      (1, 1, kCommandPullForeground),
    );
    expect(r.cadence.phase, CommandPullPhase.foreground);
    r.live.fire();
    r.live.fire();
    await pumpEventQueue();
    expect(r.pulls, 3);
    r.cadence.onLifecycle(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect((r.pulls, r.timers.length), (4, 1), reason: '겹쳐 켜지 않는다');
  });

  test(
    '🔴 뒤로 감 = 바로 당기지 않음 · 앞 주기 끄고 뒤 주기 하나 · 이미 뒤 = 그대로 · 다시 앞 = 바로 한 번',
    () async {
      for (final AppLifecycleState? back in <AppLifecycleState?>[
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.detached,
        null,
      ]) {
        final _Rig r = _Rig();
        r.cadence.onLifecycle(AppLifecycleState.resumed);
        await pumpEventQueue();
        r.cadence.onLifecycle(back);
        await pumpEventQueue();
        expect(r.pulls, 1, reason: '$back');
        expect(r.timers.first.cancelled, isTrue, reason: '$back');
        expect(
          (r.active, r.live.every),
          (1, kCommandPullBackground),
          reason: '$back',
        );
        expect(r.cadence.phase, CommandPullPhase.background);
        r.cadence.onLifecycle(AppLifecycleState.paused);
        expect(r.timers.length, 2, reason: '이미 뒤 = 그대로');
        r.live.fire();
        await pumpEventQueue();
        expect(r.pulls, 2, reason: '뒤 주기마다 당김(= 리스 갱신)');
        r.cadence.onLifecycle(AppLifecycleState.resumed);
        await pumpEventQueue();
        expect(
          (r.pulls, r.active, r.live.every),
          (3, 1, kCommandPullForeground),
        );
      }
    },
  );

  test('화면 없이 뜬 프로세스(모름) = 뒤 주기부터', () async {
    final _Rig r = _Rig();
    r.cadence.onLifecycle(null);
    await pumpEventQueue();
    expect((r.pulls, r.live.every), (0, kCommandPullBackground));
  });

  test('inactive(생체 확인 창 · 알림 창) = 그대로', () async {
    final _Rig r = _Rig();
    r.cadence.onLifecycle(AppLifecycleState.resumed);
    r.cadence.onLifecycle(AppLifecycleState.inactive);
    await pumpEventQueue();
    expect(
      (r.pulls, r.timers.length, r.cadence.phase),
      (1, 1, CommandPullPhase.foreground),
    );
    final _Rig off = _Rig();
    off.cadence.onLifecycle(AppLifecycleState.inactive);
    expect((off.timers.length, off.cadence.phase), (0, CommandPullPhase.off));
  });

  test('🔴 당김이 던져도 주기는 멈추지 않는다 · 끄기 = 주기 0', () async {
    final _Rig r = _Rig()..boom = true;
    r.cadence.toForeground();
    await pumpEventQueue();
    r.live.fire();
    await pumpEventQueue();
    expect((r.pulls, r.active), (2, 1));
    r.cadence.stop();
    expect((r.active, r.cadence.phase), (0, CommandPullPhase.off));
  });
}
