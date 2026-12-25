// packages/ui_analytics/lib/src/screens/contribution_screen.dart

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/labels.dart';
import '../providers/analytics_providers.dart';
import '../widgets/analytics_not_yet_view.dart';
import '../widgets/analytics_text.dart';
import '../widgets/safety_block_banner.dart';
import '../widgets/stale_banner.dart';

/// S7-3b 슬리브 기여 분해 본문 뷰 (Scaffold·AppBar 는 셸 소유)
class ContributionScreen extends ConsumerWidget {
  const ContributionScreen({super.key, required this.range});

  final DateRange range;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(contributionProvider(range));
    final safetyAsync = ref.watch(safetyStateStreamProvider);
    final activeFlags =
        safetyAsync.valueOrNull?.activeFlags ?? const <BlockFlag>[];

    return asyncValue.when(
      loading: _buildSkeletonLoader,
      // 🔴 R425(미결 553) — 아직 값이 없음만 문장으로 · 그 밖의 실패는 전처럼 «다시 시도».
      error: (err, stack) => err is NotYetAvailable
          ? AnalyticsNotYetView(text: err.text)
          : _buildErrorState(context, ref, asyncValue.valueOrNull?.asOf.label),
      data: (vm) => _buildContent(context, ref, vm, activeFlags),
    );
  }

  static Widget _buildSkeletonLoader() {
    return ListView.builder(
      padding: const EdgeInsets.all(16.0),
      itemCount: 4,
      itemBuilder: (context, index) {
        final colorScheme = Theme.of(context).colorScheme;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: Container(
            height: 72,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        );
      },
    );
  }

  Widget _buildErrorState(
    BuildContext context,
    WidgetRef ref,
    String? lastAsOfLabel,
  ) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (lastAsOfLabel != null) ...[
            Text(lastAsOfLabel, style: analyticsQuietStyle(context)),
            const SizedBox(height: 8),
          ],
          Icon(
            Icons.error_outline,
            size: 36,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () {
              ref.invalidate(contributionProvider(range));
            },
            child: const Text(AnalyticsLabels.retryButton),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    WidgetRef ref,
    ContributionVm vm,
    List<BlockFlag> activeFlags,
  ) {
    return Column(
      children: [
        StaleBanner(asOf: vm.asOf),
        SafetyBlockBanner(
          activeFlags: activeFlags,
          onOpenLink: (link) {
            ref.read(analyticsLinkOpenerProvider).open(link);
          },
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              _buildHeader(context, vm),
              const SizedBox(height: 16),
              ..._buildRows(context, vm.rows),
              const SizedBox(height: 16),
              _buildNotes(context, vm),
              const SizedBox(height: 16),
              _buildFooter(context, vm),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context, ContributionVm vm) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          vm.periodLabel,
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          vm.asOf.label,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  List<Widget> _buildRows(BuildContext context, List<ContributionRow> rows) {
    final colorScheme = Theme.of(context).colorScheme;
    return rows.map((row) {
      final isUnavailable = row.unavailableLabel != null;
      return Card(
        margin: const EdgeInsets.symmetric(vertical: 4.0),
        child: Padding(
          padding: const EdgeInsets.all(18.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(row.label, style: analyticsTitleStyle(context)),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    row.contributionText,
                    style: analyticsHeadStyle(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (isUnavailable)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.0),
                  child: Text(
                    row.unavailableLabel!,
                    style: analyticsQuietStyle(context),
                  ),
                )
              else
                ClipRRect(
                  key: ValueKey<String>('bar_${row.sleeve.name}'),
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    height: 12.0,
                    width: double.infinity,
                    color: colorScheme.surfaceContainerHighest,
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: row.normalized.clamp(0.0, 1.0),
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: colorScheme.primary,
                          shape: const StadiumBorder(),
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }).toList();
  }

  Widget _buildNotes(BuildContext context, ContributionVm vm) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(vm.methodNoteText, style: analyticsQuietStyle(context)),
        if (vm.fxNoteText != null && vm.fxNoteText!.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(vm.fxNoteText!, style: analyticsQuietStyle(context)),
        ],
      ],
    );
  }

  Widget _buildFooter(BuildContext context, ContributionVm vm) {
    return Align(
      alignment: Alignment.centerRight,
      child: Text(vm.asOf.label, style: analyticsQuietStyle(context)),
    );
  }
}
