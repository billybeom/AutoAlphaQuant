import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/labels.dart';
import '../providers/analytics_providers.dart';
import '../widgets/analytics_error_view.dart';
import '../widgets/analytics_rows_card.dart';
import '../widgets/analytics_skeleton.dart';
import '../widgets/analytics_text.dart';
import '../widgets/safety_block_banner.dart';
import '../widgets/stale_banner.dart';

/// S7-6c 다음 리밸런싱 및 지금 기준 초안 화면.
class RebalancePreviewScreen extends ConsumerStatefulWidget {
  const RebalancePreviewScreen({super.key});

  @override
  ConsumerState<RebalancePreviewScreen> createState() =>
      _RebalancePreviewScreenState();
}

class _RebalancePreviewScreenState
    extends ConsumerState<RebalancePreviewScreen> {
  Future<RebalancePreviewResult>? _pending;
  RebalancePreviewResult? _result;
  bool _failed = false;

  void _requestPreview(WhatIfApi api) {
    final Future<RebalancePreviewResult> future = api.previewRebalance();
    setState(() {
      _pending = future;
      _result = null;
      _failed = false;
    });
    unawaited(
      future.then(
        (RebalancePreviewResult result) {
          if (!mounted || !identical(future, _pending)) return;
          setState(() {
            _pending = null;
            _result = result;
          });
        },
        onError: (Object error, StackTrace stack) {
          if (!mounted || !identical(future, _pending)) return;
          setState(() {
            _pending = null;
            _result = null;
            _failed = true;
          });
        },
      ),
    );
  }

  Color _toneColor(ChipTone tone, ColorScheme colorScheme) {
    switch (tone) {
      case ChipTone.caution:
        return colorScheme.errorContainer;
      case ChipTone.blocked:
        return colorScheme.error;
      case ChipTone.neutral:
        return colorScheme.surfaceContainerHighest;
      case ChipTone.prevented:
        return colorScheme.surfaceContainerHighest;
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<NextRebalanceVm> asyncValue = ref.watch(
      nextRebalanceProvider,
    );
    final List<BlockFlag> activeFlags =
        ref.watch(safetyStateStreamProvider).valueOrNull?.activeFlags ??
        const <BlockFlag>[];
    final WhatIfApi? api = ref.watch(analyticsWhatIfApiProvider);

    return asyncValue.when(
      loading: () => ListView(
        padding: const EdgeInsets.all(16),
        children: const <Widget>[AnalyticsSkeleton()],
      ),
      error: (Object error, StackTrace stack) => ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          AnalyticsErrorView(
            onRetry: () => ref.invalidate(nextRebalanceProvider),
            lastAsOfLabel: asyncValue.valueOrNull?.asOf.label,
          ),
        ],
      ),
      data: (NextRebalanceVm vm) =>
          _buildBody(context, ref, vm, activeFlags, api),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    NextRebalanceVm vm,
    List<BlockFlag> activeFlags,
    WhatIfApi? api,
  ) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final RebalancePreview? preview = _result?.preview;

    return Column(
      key: const Key('s76c-root'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        StaleBanner(asOf: vm.asOf),
        SafetyBlockBanner(
          activeFlags: activeFlags,
          onOpenLink: (String link) {
            ref.read(analyticsLinkOpenerProvider).open(link);
          },
        ),
        if (preview != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Text(
              preview.previewNotice,
              key: const Key('s76c-notice'),
              style: analyticsQuietStyle(context),
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              if (vm.emptyLabel != null)
                Text(vm.emptyLabel!, key: const Key('s76c-empty'))
              else
                Card(
                  key: const Key('s76c-countdown'),
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(vm.dDayText!, style: analyticsHeadStyle(context)),
                        Text(vm.expectedDateText!),
                        if (vm.kindLabel != null)
                          Text(
                            vm.kindLabel!,
                            style: analyticsQuietStyle(context),
                          ),
                        if (vm.noticeText != null)
                          Text(
                            vm.noticeText!,
                            style: analyticsQuietStyle(context),
                          ),
                      ],
                    ),
                  ),
                ),
              Text(
                vm.asOf.label,
                key: const Key('s76c-asof'),
                style: analyticsQuietStyle(context),
              ),
              if (vm.emptyLabel == null && api != null) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: FilledButton(
                    key: const Key('s76c-preview-button'),
                    onPressed: () => _requestPreview(api),
                    child: const Text(AnalyticsLabels.rebalanceDraftButton),
                  ),
                ),
                if (_pending != null)
                  const AnalyticsSkeleton()
                else if (_failed)
                  AnalyticsErrorView(onRetry: () => _requestPreview(api))
                else if (preview != null)
                  Column(
                    key: const Key('s76c-draft'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(preview.plannedDateText),
                      const SizedBox(height: 8),
                      Text(
                        preview.orderDraftsTitle,
                        style: analyticsHeadStyle(context),
                      ),
                      const SizedBox(height: 8),
                      if (preview.ordersEmptyText != null)
                        Text(
                          preview.ordersEmptyText!,
                          key: const Key('s76c-draft-empty'),
                        )
                      else
                        AnalyticsRowsCard(
                          rows: <Widget>[
                            for (final OrderDraft d in preview.orderDrafts)
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    d.symbolLabel,
                                    style: analyticsTitleStyle(context),
                                  ),
                                  Text(
                                    d.accountLabel ?? d.accountAlias,
                                    style: analyticsQuietStyle(context),
                                  ),
                                  Wrap(
                                    spacing: 8,
                                    children: <Widget>[
                                      Text(
                                        d.sideLabel,
                                        style: analyticsTitleStyle(context),
                                      ),
                                      Text(
                                        d.quantityText,
                                        style: analyticsTitleStyle(context),
                                      ),
                                      if (d.limitPriceText != null)
                                        Text(
                                          d.limitPriceText!,
                                          style: analyticsTitleStyle(context),
                                        ),
                                    ],
                                  ),
                                  if (d.pendingNoteText != null)
                                    Text(
                                      d.pendingNoteText!,
                                      style: analyticsQuietStyle(context),
                                    ),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: <Widget>[
                                      for (final ReasonChip chip in d.reasons)
                                        Chip(
                                          label: Text(chip.label),
                                          backgroundColor: _toneColor(
                                            chip.tone,
                                            colorScheme,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                          ],
                        ),
                      const SizedBox(height: 8),
                      Card(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                AnalyticsLabels.rebalanceDraftCostsHeader,
                                style: analyticsTitleStyle(context),
                              ),
                              Text(
                                preview.costs.totalText,
                                style: analyticsTitleStyle(context),
                              ),
                              Text(
                                preview.costs.sourceLabel,
                                style: analyticsQuietStyle(context),
                              ),
                              Text(
                                preview.costs.basisNote,
                                style: analyticsQuietStyle(context),
                              ),
                            ],
                          ),
                        ),
                      ),
                      for (final String line in preview.warningLines)
                        Text(line),
                      Text(
                        preview.asOf.label,
                        key: const Key('s76c-draft-asof'),
                        style: analyticsQuietStyle(context),
                      ),
                    ],
                  )
                else if (_result?.blockedText != null)
                  Card(
                    key: const Key('s76c-blocked'),
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            _result!.blockedText!,
                            style: analyticsTitleStyle(context),
                          ),
                          if (_result!.blockedAction != null)
                            OutlinedButton(
                              key: const Key('s76c-blocked-action'),
                              onPressed: () {
                                ref
                                    .read(analyticsLinkOpenerProvider)
                                    .open(_result!.blockedAction!.deepLink);
                              },
                              child: Text(_result!.blockedAction!.label),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
