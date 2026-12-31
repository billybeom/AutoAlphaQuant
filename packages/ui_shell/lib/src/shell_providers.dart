// lib/src/shell_providers.dart
//
// 주입 프로바이더 6 + 셸 상태 3 + 데이터 1(shellFlagsProvider) +
// ShellPlatform · ShellBodyBuilder · ShellRouteBodies · shellModeLabels · shellTitle.
//
// 🔴 프로바이더 기본값 = throw UnimplementedError(조립 앱이 주입).

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/labels.dart';

// ── Platform ───────────────────────────────────────────────────────────────────

/// 셸이 도는 자리 — 조립 앱 3종이 하나를 준다(셸 lib 은 플랫폼을 판정하지 않는다).
enum ShellPlatform { androidOperator, iosViewer, web }

// ── Body registry ──────────────────────────────────────────────────────────────

/// 라우트 본문 한 개 — 파라미터 이름 → 값(링크의 그 조각 그대로).
typedef ShellBodyBuilder = Widget Function(Map<String, String> params);

/// 패턴(AppRoutes 의 값) → 본문 + 홈 탭 본문. 조립 앱이 준다 — 셸은 본문 패키지를
/// import 하지 않는다.
class ShellRouteBodies {
  const ShellRouteBodies(this.byPattern, {this.home});

  final Map<String, ShellBodyBuilder> byPattern;

  /// 홈 탭(라우트 없음 · H-01) — null = 빈 자리(ShellPlaceholder · Key s01-home-slot).
  final WidgetBuilder? home;
}

// ── Injection providers ────────────────────────────────────────────────────────

final Provider<ShellPlatform> shellPlatformProvider = Provider<ShellPlatform>(
  (Ref ref) =>
      throw UnimplementedError('shellPlatformProvider must be overridden'),
);

final Provider<ShellRouteBodies> shellRouteBodiesProvider =
    Provider<ShellRouteBodies>(
      (Ref ref) => throw UnimplementedError(
        'shellRouteBodiesProvider must be overridden',
      ),
    );

final Provider<ConfigRepository> shellConfigRepositoryProvider =
    Provider<ConfigRepository>(
      (Ref ref) => throw UnimplementedError(
        'shellConfigRepositoryProvider must be overridden',
      ),
    );

final Provider<AlertRepository> shellAlertRepositoryProvider =
    Provider<AlertRepository>(
      (Ref ref) => throw UnimplementedError(
        'shellAlertRepositoryProvider must be overridden',
      ),
    );

final Provider<OpsSummaryRepository> shellOpsSummaryRepositoryProvider =
    Provider<OpsSummaryRepository>(
      (Ref ref) => throw UnimplementedError(
        'shellOpsSummaryRepositoryProvider must be overridden',
      ),
    );

final Provider<Clock> shellClockProvider = Provider<Clock>(
  (Ref ref) =>
      throw UnimplementedError('shellClockProvider must be overridden'),
);

// ── Shell state providers ──────────────────────────────────────────────────────

final Provider<GlobalKey<NavigatorState>> shellNavigatorKeyProvider =
    Provider<GlobalKey<NavigatorState>>(
      (Ref ref) => GlobalKey<NavigatorState>(),
    );

final StateProvider<int> shellTabIndexProvider = StateProvider<int>(
  (Ref ref) => 0,
);

// ── Data provider ──────────────────────────────────────────────────────────────

final StreamProvider<FeatureFlags> shellFlagsProvider =
    StreamProvider<FeatureFlags>(
      (Ref ref) => ref.watch(shellConfigRepositoryProvider).watchFlags(),
    );

// ── Label helpers ──────────────────────────────────────────────────────────────

/// 접두·띠 칩 — 순서 고정(모의 → 안내).
List<String> shellModeLabels(FeatureFlags flags) {
  final String? run = flags.runMode.isSim ? ShellLabels.simPrefix : null;
  final String? op = switch (flags.operatingMode) {
    OperatingMode.autoTrade => null,
    OperatingMode.advisory => ShellLabels.advisoryPrefix,
  };
  return <String>[?run, ?op];
}

/// 앱바 제목 = 접두들 + 제목(없으면 접두만) — 이음 = ShellLabels.prefixSeparator.
String shellTitle(FeatureFlags? flags, String? title) => <String>[
  ...?(flags == null ? null : shellModeLabels(flags)),
  ?title,
].join(ShellLabels.prefixSeparator);

// ── R13b — H-01 injection providers ──────────────────────────────────────────

final Provider<SafetyRepository> shellSafetyRepositoryProvider =
    Provider<SafetyRepository>(
      (Ref ref) => throw UnimplementedError(
        'shellSafetyRepositoryProvider must be overridden',
      ),
    );

final Provider<AdviceRepository> shellAdviceRepositoryProvider =
    Provider<AdviceRepository>(
      (Ref ref) => throw UnimplementedError(
        'shellAdviceRepositoryProvider must be overridden',
      ),
    );

final Provider<HoldingsRepository> shellHoldingsRepositoryProvider =
    Provider<HoldingsRepository>(
      (Ref ref) => throw UnimplementedError(
        'shellHoldingsRepositoryProvider must be overridden',
      ),
    );

final Provider<OpsStatusRepository> shellOpsStatusRepositoryProvider =
    Provider<OpsStatusRepository>(
      (Ref ref) => throw UnimplementedError(
        'shellOpsStatusRepositoryProvider must be overridden',
      ),
    );

final Provider<LedgerTrustRepository> shellLedgerTrustRepositoryProvider =
    Provider<LedgerTrustRepository>(
      (Ref ref) => throw UnimplementedError(
        'shellLedgerTrustRepositoryProvider must be overridden',
      ),
    );

// ── R14a — N-01·N-02 injection providers ──────────────────────────────────

final Provider<CommandApi?> shellAlertCommandApiProvider =
    Provider<CommandApi?>(
      (Ref ref) => throw UnimplementedError(
        'shellAlertCommandApiProvider must be overridden',
      ),
    );

// ── R15a — O-00·O-00b injection providers ──────────────────────────────────

final Provider<OnboardingRepository> shellOnboardingRepositoryProvider =
    Provider<OnboardingRepository>(
      (Ref ref) => throw UnimplementedError(
        'shellOnboardingRepositoryProvider must be overridden',
      ),
    );

final Provider<SettingsActions?> shellOnboardingActionsProvider =
    Provider<SettingsActions?>(
      (Ref ref) => throw UnimplementedError(
        'shellOnboardingActionsProvider must be overridden',
      ),
    );

// ── R15b — O-01~O-03 injection providers ─────────────────────────────────

typedef ShellSlotBuilder = Widget Function(String slotId);

final Provider<ShellSlotBuilder?> shellOnboardingSlotBuilderProvider =
    Provider<ShellSlotBuilder?>(
      (Ref ref) => throw UnimplementedError(
        'shellOnboardingSlotBuilderProvider must be overridden',
      ),
    );

// ── R15d — R-01·V-01 injection providers ─────────────────────────────────

final Provider<PairingRepository> shellPairingRepositoryProvider =
    Provider<PairingRepository>(
      (Ref ref) => throw UnimplementedError(
        'shellPairingRepositoryProvider must be overridden',
      ),
    );

// ── R16a — D-01~D-03 injection providers ──────────────────────────────────

final Provider<IncidentRepository?> shellIncidentRepositoryProvider =
    Provider<IncidentRepository?>((Ref ref) => null);

final Provider<RunbookRepository> shellRunbookRepositoryProvider =
    Provider<RunbookRepository>(
      (Ref ref) => throw UnimplementedError(
        'shellRunbookRepositoryProvider must be overridden',
      ),
    );

final Provider<ShellSlotBuilder?> shellOpsSlotBuilderProvider =
    Provider<ShellSlotBuilder?>((Ref ref) => null);

// ── R465 — H-01 큰 상태 카드에서 낙폭 단계보다 먼저 할 말 ────────────────────

/// 모든 주문이 막힌 까닭의 글자(없으면 null = 낙폭 단계만). 셸은 까닭을 모른다 — 안전 원본은 `ui_safety` 가 그린다(C-7).
typedef ShellStatusLeadBuilder = Widget? Function(SafetyState safety);

/// 기본 null = 이 말을 하지 않는다(뷰어 — 01 §8 693). 🔴 운영 앱은 반드시 잇는다(`operator_home_kill_card_test`).
final Provider<ShellStatusLeadBuilder?> shellStatusLeadBuilderProvider =
    Provider<ShellStatusLeadBuilder?>((Ref ref) => null);

/// 🆕 R484 — 큰 카드를 누르면 갈 곳(까닭과 할 일이 다른 화면에 있을 때만 · null = 차단 현황).
typedef ShellStatusLinkBuilder = String? Function(SafetyState safety);

/// 기본 null = 늘 차단 현황.
final Provider<ShellStatusLinkBuilder?> shellStatusLinkBuilderProvider =
    Provider<ShellStatusLinkBuilder?>((Ref ref) => null);

// ── R16b — B-01·B-02 injection providers ──────────────────────────────────

final Provider<HandbookRepository?> shellHandbookRepositoryProvider =
    Provider<HandbookRepository?>((Ref ref) => null);
