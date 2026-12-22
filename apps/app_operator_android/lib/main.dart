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

import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ui_shell/ui_shell.dart';

import 'app/operator_clock.dart' show OperatorClockBeat;
import 'app/operator_ops_push.dart';
import 'app/operator_read_model_push.dart';
import 'app/operator_root.dart';
import 'app/operator_runtime.dart';
import 'app/operator_shell.dart';
import 'app/operator_stub.dart';
import 'app/trusted_time_keeper.dart';
import 'engine/ledger_files.dart' show LedgerOpenRefused;
import 'platform/platform.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 🆕 미결 275(설계 13 §8 R299) — 원장을 열지 못했다는 것(빈 화면 · 셸 뼈대가 까닭을 말한다 · 다음 깨어남이 열면 걷는다).
  final LedgerRefusal refusal = LedgerRefusal(null);
  final OperatorRuntime? runtime = await openOperatorRuntime(
    onRefused: (LedgerOpenRefused refused) => refusal.value = refused,
  );
  final ProviderContainer container = ProviderContainer(
    overrides: runtime == null
        ? const <Override>[]
        : operatorShellOverrides(runtime),
  );
  // 🆕 E11l2c-2(설계 13 §8 R264) — 깨어남 뒤 읽기 모델 push(화면과 같은 창구 · 리스 · 포트 없으면 0).
  runtime?.attachReadModelPush(
    () => runOperatorReadModelPush(
      rt: runtime,
      repos: operatorReadModelReposOf(container),
    ),
  );
  // 🆕 미결 244(설계 13 §8 R271 O8) — 같은 칸 다음 차례: 운영 폰 공유 표 push(X2 미러 · X5 원격 스탬프 · 포트 · 리스 없으면 0).
  runtime?.attachOpsPush(() => runOperatorOpsPush(rt: runtime));
  // 🆕 R353(미결 365 · Z2) — 같은 칸 셋째 차례: 일일 아카이브(로컬 하루 한 번 → 비공개 아카이브 저장소 → 경보 · S09 와 한 인스턴스).
  runtime?.attachArchive(
    () => container.read(operatorArchiveProvider).runDaily(),
  );
  final LinkRelay relay = LinkRelay(
    opener: () => container.read(shellLinkOpenerProvider),
    ready: () => container.read(shellNavigatorKeyProvider).currentState != null,
  );
  void retry() {
    WidgetsBinding.instance.addPostFrameCallback((_) => relay.deliver());
    WidgetsBinding.instance.scheduleFrame();
  }

  runtime?.view.addListener(retry);
  final Future<bool> Function()? refreshTrusted = runtime?.refreshTrusted;
  if (refreshTrusted != null) {
    final TrustedTimeKeeper keeper = TrustedTimeKeeper(refreshTrusted)..start();
    // 🔵 앱이 살아 있는 동안 하나 — 떼어 낼 일이 없다(프로세스와 함께 사라진다).
    AppLifecycleListener(onStateChange: keeper.onLifecycle);
  }
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: AutoAlphaQuantOperatorApp(
        shell: runtime != null,
        refusal: refusal,
      ),
    ),
  );
  unawaited(
    startOperatorPlatform(
      runtime: runtime,
      refusal: refusal,
      onLink: (String link) {
        relay.receive(link);
        retry();
      },
    ),
  );
}

/// operator 앱 루트. 전 기능(엔진·주문·키·안전 화면)을 싣는 유일한 타깃이다.
class AutoAlphaQuantOperatorApp extends StatelessWidget {
  /// 만든다 — [shell] = 실행 묶음이 섰나(아니면 빈 화면 · 시험 · 다른 타깃).
  const AutoAlphaQuantOperatorApp({
    super.key,
    this.shell = false,
    this.refusal,
  });

  /// 셸을 띄우나.
  final bool shell;

  /// 🆕 미결 275(R299) — 원장을 열지 못했나(없음 = 늘 열렸다고 본다).
  final ValueListenable<LedgerOpenRefused?>? refusal;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AutoAlphaQuant',
      // 공용 테마(ui_shell AaqTheme · 차분한 계기판) — 폰 설정에 따라 밝음 · 어두움. ⚠️ 로케일은 아직.
      theme: AaqTheme.light(),
      darkTheme: AaqTheme.dark(),
      builder: shell ? _band : null,
      // 🆕 E11p4b(R125) — 첫 실행 판정: 온보딩 전 = 온보딩 내비게이터 · 뒤 = 셸.
      home: shell
          ? OperatorRoot(refusal: refusal)
          : OperatorStubOf(refusal: refusal),
    );
  }
}

// 🆕 R371(미결 452) — 화면 시계의 박자도 여기서 돈다(셸 · 온보딩 어디에 서 있든 하나).
Widget _band(BuildContext context, Widget? child) => OperatorClockBeat(
  child: ShellBandOverlay(child: child ?? const SizedBox.shrink()),
);
