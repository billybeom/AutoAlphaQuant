// 서지 못한 호스트를 앱이 앞으로 올 때 다시 세운다(설계 13 §8 R382 · 01 §8 미결 486).
//
// 🔴 호스트 시작(채널 → 알람 → 서비스 → 받기)이 던진 프로세스에는 깨어남도 명령 당김도 오지 않는다 → 스스로 다시 서는 길은 앱 생명주기
//    하나다. 사람이 앱을 앞으로 가져올 때마다 한 번 — 횟수 · 간격은 만들지 않는다.
// 🔴 서면 신호를 그만 듣는다 · 은퇴를 안 기기(알람 · FGS 를 내렸다)는 세우지 않는다. 은퇴를 아직 모르는 새 프로세스는 세운다 — 서야
//    첫 깨어남이 은퇴를 알고 다시 내린다(평소 시작과 같다).

import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;

import 'engine_host.dart' show OperatorEngineHost;

/// 앱이 앞으로 올 때마다 [onFront] 를 부른다 — 돌려주는 것 = 그만 듣기.
typedef ForegroundSignal = void Function() Function(void Function() onFront);

/// 실 기기의 신호 = 앱 생명주기 `resumed`.
void Function() operatorForegroundSignal(void Function() onFront) =>
    AppLifecycleListener(onResume: onFront).dispose;

/// 서지 못한 [host] 를 [foreground] 가 알릴 때마다 한 번 더 세운다(겹치면 하나) — 서면 [onStood] 한 번 · 또 실패 = [onFailed].
void restartOnForeground({
  required ForegroundSignal foreground,
  required OperatorEngineHost host,
  required Future<void> Function() onStood,
  required Future<void> Function() onFailed,
}) {
  late final void Function() stop;
  bool busy = false;
  Future<void> again() async {
    if (busy) return;
    busy = true;
    try {
      if (host.retired) return stop();
      try {
        await host.start();
      } on Object {
        // 까닭은 상시 알림이 말한다 · 다음에 앞으로 올 때 다시 해 본다.
        try {
          await onFailed();
        } on Object {
          // 알리기뿐이다.
        }
        return;
      }
      stop();
      await onStood();
    } finally {
      busy = false;
    }
  }

  stop = foreground(() => unawaited(again()));
}
