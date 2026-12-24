// 🆕 R395 — «다음 뒤로를 앱이 받는다»를 새 창(Activity)에 다시 알린다.
//
// 🔴 왜 있나: 안드로이드는 뒤로를 누르기 **전에** 앱이 받을지를 창마다 묻고(targetSdk 36), Flutter 는 화면이 쌓이고 걷힐 때만 답한다.
//    이 앱은 창이 닫혀도 엔진이 산다(FGS · `MainActivity.shouldDestroyEngineWithHost` = false) → 최근 앱에서 밀어 닫고 다시 열면
//    보던 화면은 그대로인데 새 창은 답을 들은 적이 없어, 뒤로 한 번에 앱이 내려갔다(에뮬레이터 실측 2026-12-23).
// 🔵 앞으로 올 때마다 마지막 답을 그대로 다시 보낸다 — 같은 값이면 창 쪽이 아무것도 하지 않는다.
// 🔵 시계 · 배터리 글자색도 같다: 창 없이 먼저 깨어나면(설치 · 재부팅 · 알람) 첫 색은 받을 창이 없어 사라지는데 Flutter 는 보냈다고
//    적어 둔다 → 그 기록을 지워 다음 그림에서 화면이 정한 색(`ShellBandOverlay` · AppBar)을 다시 보내게 한다.

import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show SystemChrome, SystemNavigator;
import 'package:flutter/widgets.dart';

/// 마지막 답을 쥐고 있다가 앞으로 올 때 다시 보낸다(`MaterialApp.builder` 안 — 모든 내비게이터의 바깥).
class OperatorBackSignal extends StatefulWidget {
  /// 만든다.
  const OperatorBackSignal({required this.child, super.key});

  /// 본문.
  final Widget child;

  @override
  State<OperatorBackSignal> createState() => _OperatorBackSignalState();
}

class _OperatorBackSignalState extends State<OperatorBackSignal> {
  /// 앱이 다음 뒤로를 받나(아직 답한 적 없음 = null).
  bool? _takes;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _tell);
  }

  void _tell() {
    if (_takes case final bool takes) {
      unawaited(SystemNavigator.setFrameworkHandlesBack(takes));
    }
    // «창이 떨어졌다» 처리 = 보낸 색의 기록만 지운다(다른 일 0).
    SystemChrome.handleAppLifecycleStateChanged(AppLifecycleState.detached);
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<NavigationNotification>(
        onNotification: (NavigationNotification n) {
          _takes = n.canHandlePop;
          return false; // 첫 답은 Flutter 가 보낸다.
        },
        child: widget.child,
      );
}
