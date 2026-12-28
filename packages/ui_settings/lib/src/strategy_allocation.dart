// Strategy allocation screen - M9 S04 (first board, view only).
// Renders the current allocation card, read-only sections, and change path
// exactly as received from the engine, in the received order.
// Nothing is written, opened or computed here.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'common/settings_common.dart';
import 'settings_providers.dart';

final _vmProvider = StreamProvider<AllocationEditorVm>(
  (ref) => ref.watch(settingsRepositoryProvider).watchAllocationEditor(),
);

class StrategyAllocation extends ConsumerWidget {
  const StrategyAllocation({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<AllocationEditorVm> data = ref.watch(_vmProvider);
    if (data.hasError) {
      return SettingsErrorView(
        key: const Key('m9s04-fail'),
        onRetry: () {
          ref.invalidate(_vmProvider);
        },
        lastAsOfLabel: data.valueOrNull?.asOf.label,
      );
    }
    if (!data.hasValue) {
      return const SettingsSkeleton(key: Key('m9s04-loading'));
    }
    final AllocationEditorVm vm = data.requireValue;
    final Clock clock = ref.watch(settingsClockProvider);
    final bool stale = vm.asOf.observedAt
        .add(vm.asOf.staleAfter)
        .isBefore(clock.nowUtc());
    return ListView(
      padding: EdgeInsets.zero,
      children: <Widget>[
        if (stale)
          SettingsStaleBanner(key: const Key('m9s04-stale'), asOf: vm.asOf),
        SettingsPanel(
          key: const Key('m9s04-current'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(vm.current.label, style: settingsHeadStyle(context)),
              Text(vm.current.weightsText),
              Text(vm.current.backtestText, style: settingsQuietStyle(context)),
              // 지난 성적과 앞으로의 기대가 한 덩어리로 읽히지 않게 띄운다(R455).
              const SizedBox(height: 8),
              Text(
                vm.current.honestNoteText,
                style: settingsQuietStyle(context),
              ),
            ],
          ),
        ),
        Column(
          key: const Key('m9s04-sections'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (final (int i, AllocationReadOnlySection section)
                in vm.sections.indexed)
              SettingsPanel(
                key: ValueKey<String>('m9s04-section-$i'),
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                      child: Text(
                        section.title,
                        style: settingsHeadStyle(context),
                      ),
                    ),
                    for (final (int j, AllocationReadOnlyRow row)
                        in section.rows.indexed)
                      Padding(
                        key: ValueKey<String>('m9s04-row-$i-$j'),
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(row.label, style: settingsQuietStyle(context)),
                            Text(
                              row.valueText,
                              style: settingsTitleStyle(context),
                            ),
                            if (row.noteText case final String note)
                              Text(note, style: settingsQuietStyle(context)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
        Padding(
          key: const Key('m9s04-path'),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final String line in vm.changePathLines) Text(line),
            ],
          ),
        ),
        SettingsAsOfLine(key: const Key('m9s04-asof'), asOf: vm.asOf),
      ],
    );
  }
}
