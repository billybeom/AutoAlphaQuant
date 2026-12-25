// 열린 실행 묶음을 화면에 붙이는 자리(설계 13 §8 R375 · 01 §8 미결 294 ⓒ) — `main()` 이 하던 붙이기를 한곳에 모았다.
//
// 🔴 붙이기 = 묶음이 열렸을 때 한 번(부르는 쪽 = `OperatorRuntimeSlot.whenOpen`) — 프로세스가 뜰 때든 뒤에 다시 열렸을 때든 같다:
//    주입 컨테이너 → 깨어남 뒤 push 셋 → 앞 화면 신뢰 시각 갱신기 → [now](앱 루트가 빈 화면을 셸로 갈아 끼운다) → 쥔 딥링크.
// 🔴 붙기 전에 온 딥링크는 잃지 않는다([LinkRelay] 가 맨 마지막 하나를 쥔다) — 다시 시도 = 내비게이터가 서는 두 신호(첫 실행 판정 · 셸
//    플래그)마다: 뒤에 붙으면 첫 프레임에는 아직 내비게이터가 없다(붙인 때 · 화면 상태가 선 때 한 번으로는 잃는다).

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ui_shell/ui_shell.dart'
    show shellFlagsProvider, shellLinkOpenerProvider, shellNavigatorKeyProvider;

import 'operator_display_mode.dart' show OperatorDisplayMode;
import 'operator_ops_push.dart' show runOperatorOpsPush;
import 'operator_read_model_push.dart'
    show operatorReadModelReposOf, runOperatorReadModelPush;
import 'operator_runtime.dart' show LinkRelay, OperatorRuntime;
import 'operator_shell.dart'
    show
        operatorArchiveProvider,
        operatorOnboardingDoneProvider,
        operatorShellOverrides;
import 'trusted_time_keeper.dart' show TrustedTimeKeeper;

/// 화면에 붙은 실행 묶음 — 묶음 · 그 묶음의 주입.
typedef OperatorMounted = ({
  OperatorRuntime runtime,
  ProviderContainer container,
});

/// 실행 묶음을 화면에 붙이는 자리(프로세스에 하나).
class OperatorMount {
  /// 만든다 — [displayMode] = 화면 모드(없음 = 기기 설정을 따른다 · 시험).
  OperatorMount({this.displayMode});

  /// 화면 모드 — 붙기 전 빈 화면도 같은 값을 듣는다.
  final OperatorDisplayMode? displayMode;

  /// 붙은 묶음(아직 = null → 앱 루트 = 빈 화면).
  final ValueNotifier<OperatorMounted?> now = ValueNotifier<OperatorMounted?>(
    null,
  );

  late final LinkRelay _relay = LinkRelay(
    opener: () => now.value!.container.read(shellLinkOpenerProvider),
    ready: () =>
        now.value?.container.read(shellNavigatorKeyProvider).currentState !=
        null,
  );

  /// 받은 딥링크(FGS 탭) — 화면이 섰으면 바로 · 아니면 쥐었다가 연다.
  void onLink(String link) {
    _relay.receive(link);
    _retry();
  }

  void _retry() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _relay.deliver());
    WidgetsBinding.instance.scheduleFrame();
  }

  /// 열린 [runtime] 을 붙인다.
  void attach(OperatorRuntime runtime) {
    final ProviderContainer container = ProviderContainer(
      overrides: operatorShellOverrides(runtime, displayMode: displayMode),
    );
    runtime
      // 🆕 E11l2c-2(설계 13 §8 R264) — 깨어남 뒤 읽기 모델 push(화면과 같은 창구 · 리스 · 포트 없으면 0).
      ..attachReadModelPush(
        () => runOperatorReadModelPush(
          rt: runtime,
          repos: operatorReadModelReposOf(container),
        ),
      )
      // 🆕 미결 244(설계 13 §8 R271 O8) — 같은 칸 다음 차례: 운영 폰 공유 표 push(X2 미러 · X5 원격 스탬프 · 포트 · 리스 없으면 0).
      ..attachOpsPush(() => runOperatorOpsPush(rt: runtime))
      // 🆕 R353(미결 365 · Z2) — 같은 칸 셋째 차례: 일일 아카이브(로컬 하루 한 번 → 비공개 아카이브 저장소 → 경보 · S09 와 한 인스턴스).
      ..attachArchive(() => container.read(operatorArchiveProvider).runDaily());
    final Future<bool> Function()? refreshTrusted = runtime.refreshTrusted;
    if (refreshTrusted != null) {
      final TrustedTimeKeeper keeper = TrustedTimeKeeper(refreshTrusted)
        ..begin(WidgetsBinding.instance.lifecycleState);
      // 🔵 앱이 살아 있는 동안 하나 — 떼어 낼 일이 없다(프로세스와 함께 사라진다).
      AppLifecycleListener(onStateChange: keeper.onLifecycle);
    }
    now.value = (runtime: runtime, container: container);
    container
      ..listen(operatorOnboardingDoneProvider, (_, _) => _retry())
      ..listen(shellFlagsProvider, (_, _) => _retry());
  }
}
