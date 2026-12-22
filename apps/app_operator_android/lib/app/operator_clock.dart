// 🆕 R371(설계 13 §8 · 01 §8 미결 452) — 운영 폰 화면 시계의 박자.
//
// 🔴 왜 있나: 화면은 저마다 시계 칸을 듣고(`ref.watch`) 그 «지금»으로 신선도(`observedAt + staleAfter`)를 본다. 칸의 시계가 늘 같은
//    객체이고 읽기 흐름(`followView`)은 **바뀐 값만** 내므로, 엔진이 멈추면(관측 = 마지막 활동 · 마지막 대사 그대로) 다시 그릴 사건이
//    없어 «오래된 데이터» 표지가 다음 값 바뀜까지 늦었다. → 박자마다 **새 시계 객체**를 내어 듣는 화면이 다시 판정하게 한다
//    (원장은 다시 읽지 않는다 · `ui_*` 0줄 · 뷰어 R370 과 같은 모양).
// 🔵 박자 = 1분 — 읽기 흐름의 다시 읽는 주기와 같다(새 수치 0). 늦어도 «기한 + 1분» 안에 표지가 선다.
// 🔴 앞 화면일 때만 돈다(뒤 · 잠김 = 타이머 0 — FGS 프로세스는 하루 종일 산다). 앞으로 돌아온 **순간에는 울리지 않는다**: 기기가 자는
//    동안 읽기 주기도 멈춰 있었으므로, 읽기 흐름이 먼저 한 바퀴 돈 뒤(1분 안) 판정해야 멀쩡한 화면에 표지가 잠깐 서지 않는다.

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart' show Clock;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 화면이 신선도를 다시 보는 주기(= 읽기 흐름의 다시 읽는 주기).
const Duration kOperatorClockBeat = Duration(minutes: 1);

/// 박자 수 — 값에는 뜻이 없다(바뀌면 화면 시계가 새 객체가 된다).
final StateProvider<int> operatorClockBeatProvider = StateProvider<int>(
  (Ref ref) => 0,
);

/// 화면 시계 — 시각은 늘 [_inner] 그대로다.
class OperatorScreenClock implements Clock {
  /// 만든다.
  OperatorScreenClock(this._inner);

  final Clock _inner;

  @override
  DateTime nowUtc() => _inner.nowUtc();
}

/// 시계 칸 하나 — 박자마다 [clock] 을 새 객체로 감싸 낸다(칸을 듣는 화면이 다시 그린다).
OperatorScreenClock operatorScreenClockOf(Ref ref, Clock clock) {
  ref.watch(operatorClockBeatProvider);
  return OperatorScreenClock(clock);
}

/// 박자 — 서 있고 앞 화면인 동안만 [operatorClockBeatProvider] 를 올린다.
class OperatorClockBeat extends ConsumerStatefulWidget {
  /// 만든다.
  const OperatorClockBeat({required this.child, super.key});

  /// 본문.
  final Widget child;

  @override
  ConsumerState<OperatorClockBeat> createState() => _OperatorClockBeatState();
}

class _OperatorClockBeatState extends ConsumerState<OperatorClockBeat> {
  Timer? _timer;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: _follow);
    _follow(WidgetsBinding.instance.lifecycleState);
  }

  /// 생명주기 → 켜기 · 끄기(모름 = 앞으로 친다 · inactive = 있던 대로).
  void _follow(AppLifecycleState? s) {
    switch (s) {
      case null:
      case AppLifecycleState.resumed:
        _timer ??= Timer.periodic(kOperatorClockBeat, (_) => _beat());
      case AppLifecycleState.inactive:
        break;
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _timer?.cancel();
        _timer = null;
    }
  }

  void _beat() => ref.read(operatorClockBeatProvider.notifier).state++;

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
