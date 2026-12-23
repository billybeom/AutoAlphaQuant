// lib/src/onboarding/onboarding_step_list.dart
//
// OnboardingStepList — O-01 단계 목록 (04 §9-2 · 그림 18 · 계약 v1.16).
//
// 받은 차례 그대로 그린다. 진행률 · 등급 · 경고 · 만료 · 실패 문장 · 게이트는 전부
// 엔진 글자와 null 여부이고, 이동은 엔진이 준 링크 둘(행 탭 · 다음)뿐이다.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart' hide StepState;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/labels.dart';
import '../common/shell_common.dart';
import '../routing/shell_router.dart';
import '../shell_providers.dart';

final StreamProvider<OnboardingStepsVm> _stepsProvider =
    StreamProvider<OnboardingStepsVm>(
      (Ref ref) => ref.watch(shellOnboardingRepositoryProvider).watchStepList(),
    );

/// O-01 단계 목록.
class OnboardingStepList extends ConsumerWidget {
  const OnboardingStepList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<OnboardingStepsVm> steps = ref.watch(_stepsProvider);

    if (steps.hasError) {
      return ShellErrorView(
        key: const Key('o01-fail'),
        onRetry: () => ref.invalidate(_stepsProvider),
      );
    }

    final OnboardingStepsVm? vm = steps.valueOrNull;
    if (vm == null) {
      return const ShellSkeleton(key: Key('o01-loading'));
    }

    final String? empty = vm.emptyLabel;
    final String? finish = vm.finishDeepLink;
    final ThemeData th = Theme.of(context);

    return ListView(
      padding: EdgeInsets.zero,
      children: <Widget>[
        Padding(
          key: const Key('o01-progress'),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
          child: Text(vm.progressText, style: th.textTheme.headlineSmall),
        ),
        for (final (int i, OnboardingStep s) in vm.rows.indexed)
          _StepRow(index: i, step: s, last: i == vm.rows.length - 1),
        if (empty != null)
          Padding(
            key: const Key('o01-empty'),
            padding: const EdgeInsets.all(20),
            child: Text(empty),
          ),
        if (finish != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: FilledButton(
              key: const Key('o01-finish'),
              onPressed: () {
                ref.read(shellLinkOpenerProvider).open(finish);
              },
              child: const Text(ShellLabels.onboardingNext),
            ),
          ),
      ],
    );
  }
}

class _StepRow extends ConsumerWidget {
  const _StepRow({required this.index, required this.step, required this.last});

  final int index;
  final OnboardingStep step;

  /// 마지막 단계 — 아래로 잇는 선이 없다.
  final bool last;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData th = Theme.of(context);
    final ColorScheme cs = th.colorScheme;
    final TextTheme tt = th.textTheme;
    final (IconData, Color) look = _stepLook(cs, step.state);
    final TextStyle? why = tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant);
    final TextStyle? line = tt.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    final String? link = step.detailDeepLink;
    final String? warn = step.warningLabel;
    final String? vlabel = step.verificationLabel;
    final String? until = step.verifiedUntilText;
    final String? fail = step.failureText;
    final String? code = step.failureReasonCode;
    final GateBadge? gate = step.gate;

    return InkWell(
      key: ValueKey<String>('o01-row-$index'),
      onTap: link == null
          ? null
          : () {
              ref.read(shellLinkOpenerProvider).open(link);
            },
      // 단계 = 순서 있는 과정 — 상태 아이콘을 세로 선으로 잇는다(진행 경로).
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                width: 24,
                child: Column(
                  children: <Widget>[
                    const SizedBox(height: 14),
                    Icon(look.$1, color: look.$2, size: 24),
                    Expanded(
                      child: last
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: VerticalDivider(
                                width: 2,
                                thickness: 2,
                                color: cs.outlineVariant,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 14, 0, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(step.title, style: tt.titleMedium),
                      const SizedBox(height: 2),
                      Text(step.whyLine, style: why),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          _Tag(text: step.estimatedText, strong: false),
                          _Tag(
                            text: step.requirementLabel,
                            // 아직 끝나지 않은 «필수»만 청록 — 권장 · 선택 · 끝난 단계는 무채색.
                            strong:
                                step.requirement == StepRequirement.required_ &&
                                step.state != StepState.verified,
                          ),
                        ],
                      ),
                      if (warn != null) _Line(text: warn, style: line),
                      if (vlabel != null)
                        _Line(
                          text: vlabel,
                          style: line?.copyWith(color: cs.primary),
                        ),
                      if (until != null) _Line(text: until, style: line),
                      if (fail != null)
                        _Line(
                          text: fail,
                          style: tt.bodySmall?.copyWith(color: cs.error),
                        ),
                      if (code != null) _Line(text: code, style: line),
                      if (gate != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: _GateMark(index: index, gate: gate),
                        ),
                    ],
                  ),
                ),
              ),
              if (link != null)
                Padding(
                  padding: const EdgeInsets.only(top: 14, left: 4),
                  child: Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GateMark extends StatelessWidget {
  const _GateMark({required this.index, required this.gate});

  final int index;
  final GateBadge gate;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final (IconData, Color) g = _gateLook(cs, gate.state);
    return Row(
      key: ValueKey<String>('o01-gate-$index'),
      children: <Widget>[
        Icon(g.$1, color: g.$2, size: 16),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            gate.label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: g.$2),
          ),
        ),
      ],
    );
  }
}

/// 단계 꼬리표(«약 8분» · «필수») — 작은 알약. [strong] = 아직 남은 필수 단계.
class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.strong});

  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final ThemeData th = Theme.of(context);
    final ColorScheme cs = th.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: strong ? cs.primaryContainer : cs.surfaceContainer,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          text,
          style: th.textTheme.labelMedium?.copyWith(
            color: strong ? cs.onPrimaryContainer : cs.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// 단계 아래 상태 한 줄.
class _Line extends StatelessWidget {
  const _Line({required this.text, required this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text(text, style: style),
  );
}

(IconData, Color) _stepLook(ColorScheme cs, StepState s) => switch (s) {
  StepState.notStarted => (Icons.radio_button_unchecked, cs.onSurfaceVariant),
  StepState.inProgress => (Icons.timelapse, cs.tertiary),
  StepState.verified => (Icons.check_circle_outline, cs.primary),
  StepState.failed => (Icons.error_outline, cs.error),
  StepState.expired => (Icons.update, cs.secondary),
};

(IconData, Color) _gateLook(ColorScheme cs, GateState g) => switch (g) {
  GateState.pass => (Icons.lock_open, cs.primary),
  GateState.block => (Icons.lock_outline, cs.error),
  GateState.notApplicable => (Icons.remove_circle_outline, cs.onSurfaceVariant),
  GateState.unknown => (Icons.help_outline, cs.error),
};
