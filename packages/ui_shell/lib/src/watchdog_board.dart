// lib/src/watchdog_board.dart
//
// WatchdogBoard — W-01 워치독 상태(04 §7 · K3 · K4 · K15~K17 · 계약 v1.15).
//
// 🔴 래퍼 없음(화면 규칙 · 부모 높이 안 ListView).
// 🔴 구독 하나(watchWatchdog).
// 🆕 R496(미결 746) — 맨 아래 «healthchecks 키 바꾸기» = 처음 설정의 그 단계 화면(o_10) · 그 화면을 쥔 앱(운영 폰)에서만 보인다.
//    «연결»의 생존 신호 줄은 그대로 이 보드를 연다(체크 목록으로 가는 하나뿐인 메뉴 길 · 계약 `ConnectionRow.route`).

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/labels.dart';
import 'common/shell_common.dart';
import 'routing/shell_router.dart';
import 'shell_providers.dart';

// ── Watchdog provider ──────────────────────────────────────────────────────────

final StreamProvider<WatchdogBoardVm> _watchdogProvider =
    StreamProvider<WatchdogBoardVm>(
      (Ref ref) => ref.watch(shellOpsStatusRepositoryProvider).watchWatchdog(),
    );

/// 🆕 R496 — 키를 새로 넣는 화면의 길(처음 설정의 healthchecks 단계).
final String _rekeyLink = AppRoutes.onboardingStep.replaceFirst(
  ':stepId',
  'o_10',
);

/// 🆕 R496 — 이 앱이 그 화면을 쥐고 있나(조회 전용 앱 = 없음).
bool _canRekey(WidgetRef ref) =>
    ref
        .watch(shellRouteBodiesProvider)
        .byPattern
        .containsKey(AppRoutes.onboardingStep) &&
    shellGuardFor(
          AppRoutes.onboardingStep,
          ref.watch(shellPlatformProvider),
          null,
        ) ==
        ShellGuard.open;

// ── WatchdogBoard ──────────────────────────────────────────────────────────────

/// W-01 워치독 상태.
class WatchdogBoard extends ConsumerWidget {
  const WatchdogBoard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<WatchdogBoardVm> watchdog = ref.watch(_watchdogProvider);

    if (watchdog.hasError) {
      return ShellErrorView(
        key: const Key('w01-fail'),
        onRetry: () => ref.invalidate(_watchdogProvider),
        lastAsOfLabel: watchdog.valueOrNull?.asOf.label,
      );
    }

    final WatchdogBoardVm? vm = watchdog.valueOrNull;
    if (vm == null) {
      return const ShellSkeleton(key: Key('w01-loading'));
    }

    final Clock clock = ref.watch(shellClockProvider);
    final bool stale = vm.asOf.observedAt
        .add(vm.asOf.staleAfter)
        .isBefore(clock.nowUtc());

    final String? received = vm.lastReceivedText;
    final String? empty = vm.emptyLabel;
    final String? holiday = vm.holidayNotice;
    final String? limit = vm.limitNotice;

    return ListView(
      padding: EdgeInsets.zero,
      children: <Widget>[
        ShellAsOfHeader(key: const Key('w01-asof'), asOf: vm.asOf),
        if (stale) ShellStaleBanner(asOf: vm.asOf),
        if (received != null)
          Padding(
            key: const Key('w01-received'),
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(received),
          ),
        if (vm.rows.isNotEmpty)
          ShellRowGroup(
            rows: <Widget>[
              for (final (int i, WatchdogCheck c) in vm.rows.indexed)
                _CheckRow(i, c),
            ],
          ),
        if (empty != null)
          ShellEmpty(
            icon: Icons.sensors_rounded,
            text: Text(empty, key: const Key('w01-empty')),
          ),
        if (holiday != null)
          Padding(
            key: const Key('w01-holiday'),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(holiday, style: shellQuietStyle(context)),
          ),
        if (limit != null)
          Padding(
            key: const Key('w01-limit'),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Text(limit, style: shellQuietStyle(context)),
          ),
        if (_canRekey(ref))
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                key: const Key('w01-rekey'),
                onPressed: () {
                  ref.read(shellLinkOpenerProvider).open(_rekeyLink);
                },
                child: const Text(ShellLabels.watchdogRekey),
              ),
            ),
          ),
      ],
    );
  }
}

// ── _CheckRow ──────────────────────────────────────────────────────────────────

class _CheckRow extends ConsumerWidget {
  const _CheckRow(this.index, this.check);

  final int index;
  final WatchdogCheck check;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? route = check.route;
    final String? grace = check.graceText;
    final (IconData, Color) look = _checkLook(
      Theme.of(context).colorScheme,
      check.level,
    );
    return InkWell(
      key: ValueKey<String>('w01-row-$index'),
      onTap: route == null
          ? null
          : () {
              ref.read(shellLinkOpenerProvider).open(route);
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ShellIconTile(
              icon: look.$1,
              foreground: look.$2,
              background: look.$2.withValues(alpha: 0.1),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                check.label,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(check.stateLabel),
                  Text(check.lastPingText, style: shellQuietStyle(context)),
                  if (grace != null)
                    Text(grace, style: shellQuietStyle(context)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── _checkLook ─────────────────────────────────────────────────────────────────

(IconData, Color) _checkLook(ColorScheme cs, UiLevel l) => switch (l) {
  UiLevel.ok => (Icons.check_circle_outline, cs.primary),
  UiLevel.info => (Icons.info_outline, cs.onSurfaceVariant),
  UiLevel.watch => (Icons.visibility_outlined, cs.tertiary),
  UiLevel.act => (Icons.error_outline, cs.secondary),
  UiLevel.blocked => (Icons.block, cs.error),
};
