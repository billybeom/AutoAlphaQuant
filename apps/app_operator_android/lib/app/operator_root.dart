// operator 앱 루트 — 첫 실행 판정(E11p4b · 설계 13 §8 R125 · 06 M4-11 ② · 01 §8 미결 158).
//
// 🔴 온보딩이 끝나기 전(`onboarding_choice.committed_at` 없음) = 온보딩 내비게이터(첫 화면 = `O-00`) · 끝남 = 셸.
//    셸은 화면 상태(플래그)가 서야 내비게이터를 만든다 — 온보딩 중에는 화면 상태가 없으므로 셸 안에서는 온보딩 라우트를 밀 수 없다.
// 🔴 내비게이터 키 = `shellNavigatorKeyProvider`(조립이 지금 선 쪽 — 온보딩 중 = 온보딩 키 · 뒤 = 셸 키 · R125 K6) —
//    셸 링크 열기 · 딥링크 중계가 그대로 지금 내비게이터로 민다 · 두 내비게이터가 키를 나눠 쓰지 않는다(재부착 0).
// 🔴 판정을 아직 모름(첫 값 전) · 오류 = 셸(그 자체가 뼈대 · 다시 시도) — 판정을 지어내지 않는다.
// 🆕 미결 275(설계 13 §8 R299) — 원장을 열지 못했고(`refusal`) 화면 상태가 없으면(셸은 끝없는 뼈대다) 셸 대신 빈 화면 + 까닭 글자(🆕 R314 계약).
//    🔴 온보딩 중 · 화면 상태가 선 셸은 그대로 둔다(X1 복구 화면 등 사람이 하던 일을 치우지 않는다 — FGS 는 이미 BLOCKED).
//    🆕 R412(01 §8 미결 532) — 온보딩 쪽 예외 하나 = 비상 링크를 그릴 거부(비상 문 열림 ∧ 실계좌 ∧ 손상): 기기 이전으로 넘겨받은 폰은 모의
//    커밋이 0 이라 실전 장부를 못 읽으면 «온보딩 안 끝남»으로 읽힌다(R346) — «처음 시작하기»가 아니라 까닭과 비상 길을 보인다.
// 🆕 R367(설계 13 §8 R367 · 01 §8 미결 439) — 같은 폰 비상 복원의 길: 실계좌 장부 손상 ∧ 비상 문 열림이면 빈 화면을 비상 내비게이터
//    ([X1EmergencyHost])의 첫 쪽으로 세우고 링크가 X1 비상 화면을 그 위에 민다(셸은 화면 상태가 없어 설 수 없다).
//    🔴 비상 화면이 서 있는 동안은 원장이 되살아나도 셸로 바꾸지 않는다(하던 일 · 결과 줄을 치우지 않는다) — 사람이 나가면 셸.
//    🔴 내비게이터 키 = 셋째 키(온보딩 · 셸과 나눠 쓰지 않는다 · R125 K6).

import 'dart:async' show unawaited;

import 'package:domain_contracts/domain_contracts.dart' show AppRoutes;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ui_shell/ui_shell.dart'
    show ShellLinkPage, ShellRoot, shellNavigatorKeyProvider;

import '../engine/ledger_files.dart' show LedgerOpenRefused;
import 'operator_migration.dart' show x1EmergencyLinkShown;
import 'operator_runtime.dart' show OperatorRuntime;
import 'operator_shell.dart'
    show
        operatorOnboardingDoneProvider,
        operatorRuntimeProvider,
        operatorX1EmergencyDoorProvider,
        operatorX1EmergencyNavigatorKeyProvider,
        operatorX1EmergencyPageProvider;
import 'operator_stub.dart';

/// operator 앱 루트.
class OperatorRoot extends ConsumerWidget {
  /// 만든다 — 🆕 R299 [refusal] = 원장을 열지 못했나(없음 = 늘 열렸다고 본다 · 시험 · 다른 타깃).
  const OperatorRoot({super.key, this.refusal});

  /// 원장을 열지 못했나.
  final ValueListenable<LedgerOpenRefused?>? refusal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool onboarding =
        ref.watch(operatorOnboardingDoneProvider).valueOrNull == false;
    final ValueListenable<LedgerOpenRefused?>? refusal = this.refusal;
    if (refusal == null) {
      return onboarding ? const OnboardingHost() : const ShellRoot();
    }
    final OperatorRuntime rt = ref.watch(operatorRuntimeProvider);
    final bool door = ref.watch(operatorX1EmergencyDoorProvider);
    final bool page = ref.watch(operatorX1EmergencyPageProvider);
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[refusal, rt.view]),
      builder: (BuildContext _, Widget? shell) {
        final LedgerOpenRefused? refused = refusal.value;
        final bool stub = refused != null && rt.view.value == null;
        if (page || (stub && x1EmergencyLinkShown(refused, door: door))) {
          return X1EmergencyHost(refused: refused);
        }
        if (onboarding) return const OnboardingHost();
        return stub ? OperatorStub(refused: refused) : shell!;
      },
      child: const ShellRoot(),
    );
  }
}

/// 🆕 R367 — 비상 내비게이터 — 첫 쪽 = 빈 화면 + 비상 링크 · 링크 = X1 비상 화면(셸 링크 화면 · 본문 = 조립 레지스트리)을 민다 ·
/// 시스템 뒤로 = 그 화면만 걷는다(앱을 닫지 않는다).
class X1EmergencyHost extends ConsumerWidget {
  /// 만든다.
  const X1EmergencyHost({super.key, required this.refused});

  /// 원장을 열지 못한 까닭(되살린 뒤 = null).
  final LedgerOpenRefused? refused;

  static Future<void> _open(
    GlobalKey<NavigatorState> key,
    StateController<bool> page,
  ) async {
    if (page.state) return;
    page.state = true;
    await key.currentState?.push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext _) =>
            const ShellLinkPage(link: AppRoutes.x1MigrationEmergency),
      ),
    );
    if (page.mounted) page.state = false;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GlobalKey<NavigatorState> key = ref.watch(
      operatorX1EmergencyNavigatorKeyProvider,
    );
    return NavigatorPopHandler<void>(
      onPopWithResult: (void _) => unawaited(key.currentState?.maybePop()),
      child: Navigator(
        key: key,
        pages: <Page<void>>[
          MaterialPage<void>(
            child: OperatorStub(
              refused: refused,
              onEmergency: () => unawaited(
                _open(key, ref.read(operatorX1EmergencyPageProvider.notifier)),
              ),
            ),
          ),
        ],
        onDidRemovePage: (Page<Object?> _) {},
      ),
    );
  }
}

/// 온보딩 내비게이터 — 첫 화면 = `O-00`(셸 링크 화면 · 본문 = 조립 레지스트리) · 🆕 R395 시스템 뒤로 = 앞 화면(첫 화면에서만 앱을 내린다).
class OnboardingHost extends ConsumerWidget {
  /// 만든다.
  const OnboardingHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GlobalKey<NavigatorState> key = ref.watch(shellNavigatorKeyProvider);
    return NavigatorPopHandler<void>(
      onPopWithResult: (void _) => unawaited(key.currentState?.maybePop()),
      child: Navigator(
        key: key,
        onGenerateInitialRoutes: (NavigatorState _, String _) => <Route<void>>[
          MaterialPageRoute<void>(
            builder: (BuildContext _) =>
                const ShellLinkPage(link: AppRoutes.onboardingStart),
          ),
        ],
      ),
    );
  }
}
