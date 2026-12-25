// lib/src/settings_home.dart
//
// SettingsHome — M9 S01 설정 홈(계약 v1.18).
//
// 🔴 본문이다 — 부모 높이 안 ListView(padding: EdgeInsets.zero).
// 🔴 묶음·카드 차례·수 = 받은 그대로(정렬·세기·묶기 0).
// 🔴 쓰기 0 — 탭 = 받은 링크를 여는 것뿐.
// 🔵 화면 모드 카드만 예외 — 이 기기의 화면 색이고 엔진 · 원장 설정이 아니다(창구가 없으면 없다 · 첫 «일반» 묶음 아래).

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'common/display_mode_card.dart';
import 'common/settings_common.dart';
import 'settings_providers.dart';

// ── Data provider ──────────────────────────────────────────────────────────────

final StreamProvider<SettingsHomeVm> _settingsHomeProvider =
    StreamProvider<SettingsHomeVm>(
      (Ref ref) => ref.watch(settingsRepositoryProvider).watchHome(),
    );

// ── SettingsHome ───────────────────────────────────────────────────────────────

/// M9 S01 설정 홈.
class SettingsHome extends ConsumerWidget {
  const SettingsHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<SettingsHomeVm> home = ref.watch(_settingsHomeProvider);

    if (home.hasError) {
      return SettingsErrorView(
        key: const Key('m9s01-fail'),
        onRetry: () {
          ref.invalidate(_settingsHomeProvider);
        },
        lastAsOfLabel: home.valueOrNull?.asOf.label,
      );
    }

    final SettingsHomeVm? vm = home.valueOrNull;
    if (vm == null) {
      return const SettingsSkeleton(key: Key('m9s01-loading'));
    }

    final Clock clock = ref.watch(settingsClockProvider);
    final bool stale = vm.asOf.observedAt
        .add(vm.asOf.staleAfter)
        .isBefore(clock.nowUtc());
    final ColorScheme cs = Theme.of(context).colorScheme;
    final SettingsDisplayMode? display = ref.watch(settingsDisplayModeProvider);
    final int general = vm.groups.indexWhere(
      (SettingsGroup g) => g.tier == SettingTier.general,
    );

    return ListView(
      padding: EdgeInsets.zero,
      children: <Widget>[
        if (stale)
          SettingsStaleBanner(key: const Key('m9s01-stale'), asOf: vm.asOf),
        SettingsPanel(
          key: const Key('m9s01-chip'),
          child: Row(
            children: <Widget>[
              SettingsLevelTile(
                iconKey: const Key('m9s01-chip-level'),
                level: vm.statusChip.level,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      vm.statusChip.label,
                      style: settingsHeadStyle(context),
                    ),
                    if (vm.statusChip.promotionLabel != null)
                      Text(
                        vm.statusChip.promotionLabel!,
                        style: settingsQuietStyle(context),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (vm.annualReviewLink != null)
          SettingsPanel(
            padding: EdgeInsets.zero,
            child: InkWell(
              key: const Key('m9s01-review'),
              onTap: () {
                ref
                    .read(settingsLinkOpenerProvider)
                    .open(vm.annualReviewLink!.deepLink);
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 14, 16),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        vm.annualReviewLink!.label,
                        style: settingsTitleStyle(context),
                      ),
                    ),
                    Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ),
        if (display != null && general < 0)
          DisplayModeCard(key: const Key('m9s01-display'), port: display),
        for (final (int g, SettingsGroup group)
            in vm.groups.indexed) ...<Widget>[
          Padding(
            key: ValueKey<String>('m9s01-group-$g'),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
            child: Row(
              children: <Widget>[
                Flexible(
                  child: Text(
                    group.label,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
                if (_tierLock(group.tier) != null) const SizedBox(width: 6),
                if (_tierLock(group.tier) != null)
                  Icon(
                    _tierLock(group.tier)!,
                    size: 18,
                    color: cs.onSurfaceVariant,
                    key: ValueKey<String>('m9s01-lock-$g'),
                  ),
              ],
            ),
          ),
          SettingsPanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: <Widget>[
                for (final (int c, SettingsCard card)
                    in group.cards.indexed) ...<Widget>[
                  if (c > 0)
                    const Divider(height: 1, indent: 76, endIndent: 20),
                  _CardRow(
                    key: ValueKey<String>('m9s01-card-$g-$c'),
                    card: card,
                    groupIndex: g,
                    cardIndex: c,
                    cs: cs,
                    onTap: card.route == null
                        ? null
                        : () {
                            ref
                                .read(settingsLinkOpenerProvider)
                                .open(card.route!);
                          },
                  ),
                ],
              ],
            ),
          ),
          if (display != null && g == general)
            DisplayModeCard(key: const Key('m9s01-display'), port: display),
        ],
        SettingsAsOfLine(key: const Key('m9s01-asof'), asOf: vm.asOf),
      ],
    );
  }
}

// ── _tierLock ──────────────────────────────────────────────────────────────────

IconData? _tierLock(SettingTier tier) => switch (tier) {
  SettingTier.general => null,
  SettingTier.operational => Icons.lock_outline,
  SettingTier.rule => Icons.lock_outline,
};

// ── _CardRow ───────────────────────────────────────────────────────────────────

class _CardRow extends StatelessWidget {
  const _CardRow({
    super.key,
    required this.card,
    required this.groupIndex,
    required this.cardIndex,
    required this.cs,
    required this.onTap,
  });

  final SettingsCard card;
  final int groupIndex;
  final int cardIndex;
  final ColorScheme cs;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final String? attention = card.attentionText;
    final String? route = card.route;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
        child: Row(
          children: <Widget>[
            SettingsLevelTile(
              iconKey: ValueKey<String>('m9s01-level-$groupIndex-$cardIndex'),
              level: card.level,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(card.title, style: settingsTitleStyle(context)),
                  if (card.statusLabel != null)
                    Text(card.statusLabel!, style: settingsQuietStyle(context)),
                ],
              ),
            ),
            if (attention != null)
              Padding(
                key: ValueKey<String>('m9s01-attention-$groupIndex-$cardIndex'),
                padding: const EdgeInsets.only(left: 8, right: 4),
                child: Badge(label: Text(attention)),
              ),
            if (route != null)
              Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
