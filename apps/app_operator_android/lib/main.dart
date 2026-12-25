// AutoAlphaQuant — operator 타깃 진입점 (Android)
//
// 🔴 이 앱은 조립만 한다 — 계산 · 판정 · 사유 문구를 넣지 않는다(00_README §5).
// 🔴 이 `main()` 은 화면이 없어도 돈다 — FGS 가 엔진을 소유하고(알람 · 부팅으로 뜬 프로세스) 화면은 그 엔진에 붙는다.
//
//   1) ✅ E11p2 — FGS · 정확 알람 · 부팅 기동(`startOperatorPlatform`)
//   2) ✅ E11p3a~c — 엔진 조립 · 잡 실물 · FGS 상태
//   3) 🆕 E11p3d-1(설계 13 §8 R104) — 셸 뼈대: 엔진과 같은 원장(`OperatorRuntime`) · 실물 있는 칸만 주입 ·
//      실물 있는 화면만 등록(알림 센터 · 상세) · 딥링크(FGS 탭) → 셸 링크 열기. 나머지 화면 = 셸 «자리 부재».
//   4) 🆕 E11k-a(설계 13 §8 R197 T7) — 앞 화면일 때 신뢰 시각을 주기적으로 다시 잰다(`TrustedTimeKeeper` · 생명주기).
//   5) 🆕 R371(설계 13 §8 · 미결 452) — 앞 화면일 때 1분마다 화면 신선도를 다시 본다(`OperatorClockBeat`).
//   6) 🆕 R375(설계 13 §8 · 미결 294 ⓒ) — 첫 열기가 실패해도 깨어남마다 실행 묶음을 다시 연다(`OperatorRuntimeSlot`) — 열리면 화면 ·
//      push · 갱신기를 그 자리에서 붙인다(`OperatorMount`).
//   7) 🆕 R395 — 앞으로 올 때마다 «뒤로를 앱이 받는다»를 창에 다시 알린다(`OperatorBackSignal` · 창만 닫혔다 다시 열린 때).

import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ui_shell/ui_shell.dart';

import 'app/operator_back_signal.dart' show OperatorBackSignal;
import 'app/operator_clock.dart' show OperatorClockBeat;
import 'app/operator_display_mode.dart' show OperatorDisplayMode;
import 'app/operator_mount.dart';
import 'app/operator_root.dart';
import 'app/operator_runtime_slot.dart';
import 'app/operator_stub.dart';
import 'engine/ledger_files.dart' show LedgerOpenRefused;
import 'platform/platform.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 🆕 미결 275(설계 13 §8 R299) — 원장을 열지 못했다는 것(빈 화면 · 셸 뼈대가 까닭을 말한다 · 다음 깨어남이 열면 걷는다).
  final LedgerRefusal refusal = LedgerRefusal(null);
  // 화면 모드는 첫 그림 전에 읽는다 — 켤 때 다른 모드가 비치지 않게(못 읽으면 기기 설정).
  final OperatorDisplayMode displayMode = await OperatorDisplayMode.open();
  final OperatorMount mount = OperatorMount(displayMode: displayMode);
  // 🆕 R375(미결 294 ⓒ) — 묶음의 자리 하나: 여기서 못 열면 깨어남이 같은 자리로 다시 연다 · 열리면 화면에 붙인다(한 번).
  final OperatorRuntimeSlot slot = OperatorRuntimeSlot(openOperatorRuntime)
    ..whenOpen(mount.attach);
  try {
    await slot.ensure();
  } on LedgerOpenRefused catch (refused) {
    refusal.value = refused;
  } on Object {
    // 다른 까닭(폴더를 못 얻음 · Android 가 아님) — 빈 화면 · 깨어날 때 다시 연다.
  }
  runApp(OperatorMountView(mount: mount, refusal: refusal));
  unawaited(displayMode.tellSystem());
  unawaited(
    startOperatorPlatform(slot: slot, refusal: refusal, onLink: mount.onLink),
  );
}

/// 🆕 R375(미결 294 ⓒ) — 붙은 실행 묶음을 따르는 앱 루트: 붙기 전 = 빈 화면(까닭) → 붙으면 셸(새 트리 · 그 묶음의 주입).
class OperatorMountView extends StatelessWidget {
  /// 만든다.
  const OperatorMountView({
    super.key,
    required this.mount,
    required this.refusal,
  });

  /// 붙이는 자리.
  final OperatorMount mount;

  /// 원장을 열지 못했나.
  final ValueListenable<LedgerOpenRefused?> refusal;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<OperatorMounted?>(
        valueListenable: mount.now,
        builder: (BuildContext _, OperatorMounted? mounted, Widget? _) {
          final Widget app = AutoAlphaQuantOperatorApp(
            shell: mounted != null,
            refusal: refusal,
            displayMode: mount.displayMode,
          );
          return mounted == null
              ? app
              : UncontrolledProviderScope(
                  container: mounted.container,
                  child: app,
                );
        },
      );
}

/// operator 앱 루트. 전 기능(엔진·주문·키·안전 화면)을 싣는 유일한 타깃이다.
class AutoAlphaQuantOperatorApp extends StatelessWidget {
  /// 만든다 — [shell] = 실행 묶음이 섰나(아니면 빈 화면 · 시험 · 다른 타깃).
  const AutoAlphaQuantOperatorApp({
    super.key,
    this.shell = false,
    this.refusal,
    this.displayMode,
  });

  /// 셸을 띄우나.
  final bool shell;

  /// 🆕 미결 275(R299) — 원장을 열지 못했나(없음 = 늘 열렸다고 본다).
  final ValueListenable<LedgerOpenRefused?>? refusal;

  /// 화면 모드(없음 = 기기 설정을 따른다).
  final OperatorDisplayMode? displayMode;

  @override
  Widget build(BuildContext context) {
    final OperatorDisplayMode? mode = displayMode;
    if (mode == null) return _app(ThemeMode.system);
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: mode.now,
      builder: (BuildContext _, ThemeMode now, Widget? _) => _app(now),
    );
  }

  Widget _app(ThemeMode mode) {
    return MaterialApp(
      title: 'AutoAlphaQuant',
      // 공용 테마(ui_shell AaqTheme) — 밝음 · 어두움은 설정의 «화면 모드»를 따른다(기본 = 기기 설정). ⚠️ 로케일은 아직.
      theme: AaqTheme.light(),
      darkTheme: AaqTheme.dark(),
      themeMode: mode,
      builder: shell ? _band : null,
      // 🆕 E11p4b(R125) — 첫 실행 판정: 온보딩 전 = 온보딩 내비게이터 · 뒤 = 셸.
      home: shell
          ? OperatorRoot(refusal: refusal)
          : OperatorStubOf(refusal: refusal),
    );
  }
}

// 🆕 R371(미결 452) — 화면 시계의 박자도 여기서 돈다(셸 · 온보딩 어디에 서 있든 하나).
// 🆕 R395 — 뒤로 신호도 여기서 듣는다(셸 · 온보딩 · 비상 내비게이터 모두의 바깥).
Widget _band(BuildContext context, Widget? child) => OperatorBackSignal(
  child: OperatorClockBeat(
    child: ShellBandOverlay(child: child ?? const SizedBox.shrink()),
  ),
);
