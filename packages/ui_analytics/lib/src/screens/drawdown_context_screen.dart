// packages/ui_analytics/lib/src/screens/drawdown_context_screen.dart

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/labels.dart';
import '../providers/analytics_providers.dart';
import '../widgets/analytics_not_yet_view.dart';
import '../widgets/analytics_text.dart';
import '../widgets/safety_block_banner.dart';
import '../widgets/stale_banner.dart';

/// S7-3 드로다운·TUW 컨텍스트 본문 뷰 (Scaffold·AppBar 는 셸 소유)
class DrawdownContextScreen extends ConsumerWidget {
  const DrawdownContextScreen({super.key, this.range});

  final DateRange? range;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(drawdownContextProvider(range));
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
              ref.invalidate(drawdownContextProvider(range));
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
    DrawdownContextVm vm,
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
              _buildMetricCards(context, vm),
              const SizedBox(height: 16),
              _buildGaugeCard(context, vm),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context, DrawdownContextVm vm) {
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

  Widget _buildMetricCards(BuildContext context, DrawdownContextVm vm) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildMetricRow(context, vm.currentDdText),
        const SizedBox(height: 8),
        _buildMetricRow(context, vm.maxDdText),
        const SizedBox(height: 8),
        _buildMetricRow(context, vm.tuwText),
      ],
    );
  }

  Widget _buildMetricRow(BuildContext context, String text) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
        child: Text(text, style: analyticsTitleStyle(context)),
      ),
    );
  }

  Widget _buildGaugeCard(BuildContext context, DrawdownContextVm vm) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (vm.referenceBandText != null &&
                vm.referenceBandText!.isNotEmpty) ...[
              Text(vm.referenceBandText!, style: analyticsTitleStyle(context)),
              const SizedBox(height: 10),
            ],
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: Container(
                height: 12.0,
                width: double.infinity,
                color: colorScheme.surfaceContainerHighest,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: vm.ddNormalized.clamp(0.0, 1.0),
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
            if (vm.referenceBandCaveatText != null &&
                vm.referenceBandCaveatText!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                vm.referenceBandCaveatText!,
                style: analyticsQuietStyle(context),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
