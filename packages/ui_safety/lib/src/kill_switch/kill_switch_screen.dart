// M5-1 킬스위치 한 화면 + 발동 버튼(라우트 `AppRoutes.m5KillSwitch` · 06 M5-1 · 01 §34 K146~K151 · 설계 13 §8 R178).
//
// 🔴 읽기 = `KillSwitchGateRepository.watchKillSwitch()` · 받은 글자 · 차례 그대로(카운트다운 · 남은 시간 계산 0).
// 🔴 발동 = 버튼 한 번 → `CommandApi.activateKillSwitch()`(인자 0) — 확인 대화 · 지연 · 두 번 누르기 0(06 M5-1).
//    결과 = 접수증 `stateLabel` 원문만. 명령 API 주입이 null 이면(기기 id 없음) 버튼 · 제출 부재(셸 규약).
// 🔴 해제 칸 · 버튼 0 — 해제 = 재개 게이트(`gateLink`) 7문항뿐.
// 🔴 기록 폼(켜짐 ∧ 기록 전) — 칸 대응 = 카드 정적(1 행동 · 2 규칙/감정 + 감정 · 강도 · 수면 · 3 시나리오 / 해당 없음 · 4 재개 조건 ·
//    5 범위 · 확인 3 · 1줄) · 예시 · 프리필 0 · 화면 검증 0(파싱 · 판정 = 명령 구현 · 엔진) · 결과 = 접수증 `stateLabel` 원문.
// 🔴 기록이 적히면 엔진이 폼을 비운다 → 접수증을 머리 아래에 남기고 빠진 순간 한 번 맨 위로 옮긴다(M5-9 선례 · 설계 13 §8 R284 · 미결 264) ·
//    폼이 남아 있으면 폼 안에만 = 한 줄 · 이 화면은 게이트 화면 아래 살아 있다(셸 링크 = 늘 push) → 해제되면(꺼짐) 지난 발동의 접수증을
//    걷고 · 폼이 다시 서면(새 발동) 빈 폼(옛 접수증 · 옛 칸 · 옛 확인 3 을 물려주지 않는다 · 잠김이 풀린 것 = 같은 발동이라 그대로).
// 🔴 발동은 차단이 먼저 원장에 서고 실계좌 취소(망)를 기다린다 → 읽기 모델이 접수증보다 먼저 와 버튼이 빠져도 접수증을 넘긴다 · 누르는
//    순간 앞선 발동 결과를 걷는다(옛 «제출하지 못했습니다»가 «켜짐» 옆에 남지 않게) · 설계 13 §8 R319 · 미결 265 ⓒ.

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/labels.dart';
import '../common/stale_notice.dart';
import '../common/state_panels.dart';

/// 킬스위치 화면 읽기 창구 — 조립 앱이 공급한다(🔴 throw 기본값 · 규칙 10).
final Provider<KillSwitchGateRepository>
safetyKillSwitchGateRepositoryProvider = Provider<KillSwitchGateRepository>(
  (Ref ref) => throw UnimplementedError(
    'safetyKillSwitchGateRepositoryProvider must be overridden',
  ),
);

/// 발동 · 기록 명령 창구 — 조립 앱이 공급한다(null = 버튼 · 제출 부재 · throw 기본값).
final Provider<CommandApi?> safetyKillCommandApiProvider =
    Provider<CommandApi?>(
      (Ref ref) => throw UnimplementedError(
        'safetyKillCommandApiProvider must be overridden',
      ),
    );

/// 링크 열기 — 조립 앱이 공급한다(게이트 링크 · throw 기본값).
final Provider<AppLinkOpener> safetyLinkOpenerProvider =
    Provider<AppLinkOpener>(
      (Ref ref) => throw UnimplementedError(
        'safetyLinkOpenerProvider must be overridden',
      ),
    );

final AutoDisposeStreamProvider<KillSwitchScreenVm> _screenProvider =
    StreamProvider.autoDispose<KillSwitchScreenVm>(
      (Ref ref) =>
          ref.watch(safetyKillSwitchGateRepositoryProvider).watchKillSwitch(),
    );

/// 발동 버튼(화면 · 셸 슬롯 공용) — [label] = 엔진 글자 · 누르면 바로 발동(확인 대화 0) · 접수증은 [onReceipt].
class KillSwitchActivateButton extends ConsumerStatefulWidget {
  /// 만든다.
  const KillSwitchActivateButton({
    super.key,
    required this.label,
    this.onStart,
    this.onReceipt,
    this.buttonKey = const Key('m51-activate'),
    this.compact = false,
  });

  /// 버튼 글자(엔진 `activateLabel`).
  final String label;

  /// 누른 순간(접수증 앞 — 받는 쪽이 앞선 결과를 걷는다).
  final VoidCallback? onStart;

  /// 접수증(또는 접수 실패 = null) — 🔴 이 버튼이 먼저 빠져도 부른다 · 살아 있는지는 받는 쪽이 본다.
  final void Function(CommandReceipt? receipt)? onReceipt;

  /// 버튼 Key — 화면 = `m51-activate` · 셸 슬롯 = `ks-slot-activate`(링크 화면 앱바에 둘이 같이 선다).
  final Key buttonKey;

  /// 🆕 R182 — 셸 자리(앱바 · 사이드바) = 한 줄 말줄임 + 전체 글자 툴팁(글자 = 엔진 그대로 · 자르지 않는다).
  final bool compact;

  @override
  ConsumerState<KillSwitchActivateButton> createState() =>
      _KillSwitchActivateButtonState();
}

class _KillSwitchActivateButtonState
    extends ConsumerState<KillSwitchActivateButton> {
  Future<void> _activate(CommandApi api) async {
    final void Function(CommandReceipt? receipt)? onReceipt = widget.onReceipt;
    widget.onStart?.call();
    CommandReceipt? r;
    try {
      r = await api.activateKillSwitch();
    } on Object {
      r = null;
    }
    onReceipt?.call(r);
  }

  @override
  Widget build(BuildContext context) {
    final CommandApi? api = ref.watch(safetyKillCommandApiProvider);
    if (api == null) return const SizedBox.shrink();
    final bool tight =
        widget.compact && MediaQuery.textScalerOf(context).scale(1) > 1;
    final Widget button = FilledButton(
      key: widget.buttonKey,
      style: FilledButton.styleFrom(
        // 🆕 R490 — 글자를 키우면 좌우 여백을 줄여 «켜기»까지 다 보이게(보통 글자 = 테마 여백 그대로).
        padding: tight ? const EdgeInsets.symmetric(horizontal: 12) : null,
        backgroundColor: Theme.of(context).colorScheme.error,
        foregroundColor: Theme.of(context).colorScheme.onError,
      ),
      onPressed: () => unawaited(_activate(api)),
      child: widget.compact
          ? Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis)
          : Text(widget.label),
    );
    if (!widget.compact) return button;
    return Tooltip(message: widget.label, child: button);
  }
}

/// 셸 자리 최대 너비(폰 앱바 끝 · 웹 사이드바) — 제목을 밀어내지 않게.
const double _kSlotMaxWidth = 176;

/// 🆕 R490 — 자리 글자를 키우는 끝. 앱바 높이는 그대로라 더 키우면 «킬스위치 켜기»가 «킬스위…»로 잘려 켜는 단추인지 알 수 없다
/// (묻지 않고 켜지는 단추다). 앱바 제목도 머티리얼이 1.34배에서 멈춘다.
const double _kSlotMaxTextScale = 1.3;

/// 자리 끝 여백 — 앱바 끝(화면 가장자리)에 붙지 않게(에뮬레이터 실측 · R182).
const EdgeInsetsDirectional _kSlotPadding = EdgeInsetsDirectional.only(end: 8);

/// 🆕 R182 — 셸 킬스위치 자리(`OpsSlotIds.killSwitch` · 조립 앱 슬롯 빌더가 그린다 · 01 §34 K152).
/// 꺼짐 = 발동 버튼(화면과 같은 위젯 · 확인 대화 0 · 접수증 = 스낵바) · 켜짐 = 상태 칩 → M5-1 화면 ·
/// 읽는 중 = 그리지 않음 · 🔴 잠김(운영 등급 생체)이어도 발동 버튼은 남는다 · 🆕 R465 한 번도 읽지 못했어도(읽기 실패) 정해진
/// 글자의 발동 버튼은 남는다(비상 버튼은 읽기에 매달리지 않는다 · 이미 켜져 있을 때 눌러도 켜진 시각은 그대로다 · 실패 문장 =
/// M5-1 화면 몫).
class KillSwitchSlot extends ConsumerWidget {
  /// 만든다.
  const KillSwitchSlot({super.key});

  /// 발동 버튼 자리 — [label] = 엔진 글자(읽지 못했으면 정해진 글자).
  Widget _activate(BuildContext context, String label) => Padding(
    padding: _kSlotPadding,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _kSlotMaxWidth),
      child: KillSwitchActivateButton(
        label: label,
        buttonKey: const Key('ks-slot-activate'),
        compact: true,
        // 성공 = 원장이 바뀌어 칩으로 바뀐다(버튼이 먼저 내려가도 접수증은 온다 — R319) · 거부 · 접수 실패 = 버튼이 남는다 ·
        // 어느 쪽이든 접수증 글자를 스낵바로(자리가 화면에서 사라졌으면 그리지 않는다).
        onReceipt: (CommandReceipt? r) {
          if (!context.mounted) return;
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              key: const Key('ks-slot-receipt'),
              content: Text(r?.stateLabel ?? SafetyLabels.submitNotAccepted),
            ),
          );
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<KillSwitchScreenVm> data = ref.watch(_screenProvider);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _kSlotMaxTextScale,
      child: Builder(builder: (BuildContext c) => _slot(c, ref, data)),
    );
  }

  Widget _slot(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<KillSwitchScreenVm> data,
  ) {
    final KillSwitchScreenVm? vm = data.valueOrNull;
    if (vm == null) {
      return data.hasError
          ? _activate(context, SafetyLabels.killSwitchActivateUnread)
          : const SizedBox.shrink(key: Key('ks-slot-none'));
    }
    final String? activate = vm.activateLabel;
    if (activate != null) return _activate(context, activate);
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Padding(
      padding: _kSlotPadding,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _kSlotMaxWidth),
        child: Tooltip(
          message: vm.stateLabel,
          child: ActionChip(
            key: const Key('ks-slot-active'),
            side: BorderSide(color: cs.error),
            labelStyle: TextStyle(color: cs.error),
            label: Text(
              vm.stateLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onPressed: () =>
                ref.read(safetyLinkOpenerProvider).open(AppRoutes.m5KillSwitch),
          ),
        ),
      ),
    );
  }
}

/// M5-1 킬스위치 화면 본문.
class KillSwitchScreen extends ConsumerStatefulWidget {
  /// 만든다.
  const KillSwitchScreen({super.key});

  @override
  ConsumerState<KillSwitchScreen> createState() => _KillSwitchScreenState();
}

class _KillSwitchScreenState extends ConsumerState<KillSwitchScreen> {
  final TextEditingController _ruleAction = TextEditingController();
  final TextEditingController _emotion = TextEditingController();
  final TextEditingController _intensity = TextEditingController();
  final TextEditingController _sleep = TextEditingController();
  final TextEditingController _scenario = TextEditingController();
  final TextEditingController _resume = TextEditingController();
  final TextEditingController _note = TextEditingController();
  KillActivationReason? _reason;
  KillActivationScope? _scope;
  bool _scenarioNone = false;
  bool _queried = false;
  bool _cancelled = false;
  bool _zero = false;
  CommandReceipt? _activation;
  bool _activationFailed = false;

  /// 이 화면이 본 해제 수 — 누를 때와 다르면 지난 발동의 늦은 접수증이다(«꺼짐» · 새 발동 옆에 그리지 않는다).
  int _releases = 0;
  CommandReceipt? _record;
  bool _recordFailed = false;
  bool _submitting = false;

  /// 이 발동의 기록을 낸 적 있나(폼이 빠져도 그 접수증을 머리 아래에 남긴다).
  bool _sent = false;
  final ScrollController _scroll = ScrollController();

  List<TextEditingController> get _fields => <TextEditingController>[
    _ruleAction,
    _emotion,
    _intensity,
    _sleep,
    _scenario,
    _resume,
    _note,
  ];

  @override
  void dispose() {
    for (final TextEditingController c in _fields) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  /// 낸 기록의 폼이 빠졌나(제출 전 · 읽기 전 = 아니다).
  bool _gone(KillSwitchScreenVm? vm) => _sent && vm != null && vm.form == null;

  /// 다음 그림 뒤 맨 위(머리 · 접수증)로 — 빠진 순간 한 번뿐(읽기 모델은 주기마다 다시 온다 — 보던 자리를 옮기지 않는다).
  void _top() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
  });

  /// 누른 순간 — 앞선 발동 결과를 걷는다.
  void _onActivateStart() => setState(() {
    _activation = null;
    _activationFailed = false;
  });

  /// 발동 접수증(또는 제출 실패 = null) — 버튼이 빠진 뒤에도 온다 · [releases] = 누를 때의 해제 수.
  void _onActivateReceipt(CommandReceipt? r, int releases) {
    if (!mounted || releases != _releases) return;
    setState(() {
      _activation = r;
      _activationFailed = r == null;
    });
  }

  /// 지난 기록의 접수증을 걷는다.
  void _forgetRecord() {
    _sent = false;
    _record = null;
    _recordFailed = false;
  }

  /// 읽기 모델이 바뀔 때(같은 값을 `build` 가 본다 — 따로 다시 그리지 않는다).
  void _onScreen(KillSwitchScreenVm? before, KillSwitchScreenVm? after) {
    if (before == null || after == null) return;
    // 해제됐다(꺼짐 = 발동 버튼이 선다) — 지난 발동의 접수증 둘.
    if (before.activateLabel == null && after.activateLabel != null) {
      _releases++;
      _activation = null;
      _activationFailed = false;
      if (!_submitting) _forgetRecord();
    }
    // 폼이 다시 섰다 = 새 발동(잠김이 풀린 것은 같은 발동).
    if (before.form == null &&
        before.lockedLabel == null &&
        after.form != null) {
      _forgetRecord();
      for (final TextEditingController c in _fields) {
        c.clear();
      }
      _reason = null;
      _scope = null;
      _scenarioNone = _queried = _cancelled = _zero = false;
    }
    if (!_gone(before) && _gone(after)) _top();
  }

  Future<void> _submit(CommandApi api) async {
    setState(() {
      _submitting = true;
      _sent = true;
      _recordFailed = false;
    });
    CommandReceipt? r;
    try {
      r = await api.confirmKillChecklist(
        KillChecklistSubmission(
          ruleAction: _ruleAction.text,
          reasonKind: _reason,
          emotion: _emotion.text,
          intensity: _intensity.text,
          sleepHours: _sleep.text,
          scenarioId: _scenario.text,
          scenarioNone: _scenarioNone,
          resumeCondition: _resume.text,
          scope: _scope,
          openOrdersQueried: _queried,
          openOrdersCancelled: _cancelled,
          remainingCountZero: _zero,
          note: _note.text,
        ),
      );
    } on Object {
      r = null;
    }
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _record = r;
      _recordFailed = r == null;
    });
  }

  Widget _field(String key, String label, TextEditingController c) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: TextField(
      key: Key(key),
      controller: c,
      decoration: InputDecoration(labelText: label),
    ),
  );

  List<Widget> _inputsFor(KillActivationItemRow row) {
    final int n = row.itemNo;
    if (n == 1) {
      return <Widget>[_field('m51-rule-action', row.label, _ruleAction)];
    }
    if (n == 2) {
      return <Widget>[
        _field('m51-emotion', SafetyLabels.killEmotion, _emotion),
        _field('m51-intensity', SafetyLabels.killIntensity, _intensity),
        _field('m51-sleep', SafetyLabels.killSleepHours, _sleep),
      ];
    }
    if (n == 3) {
      return <Widget>[
        _field('m51-scenario', row.label, _scenario),
        CheckboxListTile(
          key: const Key('m51-scenario-none'),
          title: const Text(SafetyLabels.killScenarioNone),
          value: _scenarioNone,
          onChanged: (bool? v) => setState(() => _scenarioNone = v ?? false),
        ),
      ];
    }
    if (n == 4) {
      return <Widget>[_field('m51-resume-condition', row.label, _resume)];
    }
    return const <Widget>[];
  }

  Widget _item(KillActivationItemRow row) {
    final List<Widget> body = <Widget>[
      Text(
        '${row.itemNo}. ${row.label}',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      if (row.hintText != null)
        Text(row.hintText!, style: Theme.of(context).textTheme.bodySmall),
      if (row.fixedText != null) Text(row.fixedText!),
      if (row.choices.isNotEmpty)
        Wrap(
          spacing: 8,
          children: <Widget>[
            for (final KillActivationChoice c in row.choices)
              ChoiceChip(
                key: Key('m51-choice-${row.itemNo}-${c.label}'),
                label: Text(c.label),
                selected: c.reasonKind != null
                    ? _reason == c.reasonKind
                    : _scope == c.scope,
                onSelected: (_) => setState(() {
                  if (c.reasonKind != null) _reason = c.reasonKind;
                  if (c.scope != null) _scope = c.scope;
                }),
              ),
          ],
        ),
      // 칸 대응 = 카드 정적(01 §34 — 1 행동 · 2 감정 · 강도 · 수면 · 3 시나리오 · 4 재개 조건) · 5 = 선택 · 6 · 7 = 고정 글자.
      ..._inputsFor(row),
    ];
    return Padding(
      key: Key('m51-item-${row.itemNo}'),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: body,
      ),
    );
  }

  /// 기록 결과(접수증 글자 원문 · 제출 자체 실패 = 정적 문장).
  List<Widget> _recordLines() => <Widget>[
    if (_record != null)
      Text(_record!.stateLabel, key: const Key('m51-record-receipt')),
    if (_recordFailed)
      const Text(SafetyLabels.submitNotAccepted, key: Key('m51-record-failed')),
  ];

  /// 발동 결과(접수증 글자 원문 · 제출 자체 실패 = 정적 문장).
  List<Widget> _activationLines() => <Widget>[
    if (_activation != null)
      Text(_activation!.stateLabel, key: const Key('m51-activate-receipt')),
    if (_activationFailed)
      const Text(
        SafetyLabels.submitNotAccepted,
        key: Key('m51-activate-failed'),
      ),
  ];

  Widget _form(KillActivationFormVm f, CommandApi? api) {
    final bool done =
        _record != null &&
        (_record!.state == CommandState.executed ||
            _record!.state == CommandState.requested ||
            _record!.state == CommandState.received);
    return Card(
      key: const Key('m51-form'),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (f.noticeText != null)
              Text(f.noticeText!, key: const Key('m51-form-notice')),
            for (final KillActivationItemRow r in f.items) _item(r),
            CheckboxListTile(
              key: const Key('m51-ack-queried'),
              title: Text(f.ackQueriedLabel),
              value: _queried,
              onChanged: (bool? v) => setState(() => _queried = v ?? false),
            ),
            CheckboxListTile(
              key: const Key('m51-ack-cancelled'),
              title: Text(f.ackCancelledLabel),
              value: _cancelled,
              onChanged: (bool? v) => setState(() => _cancelled = v ?? false),
            ),
            CheckboxListTile(
              key: const Key('m51-ack-zero'),
              title: Text(f.ackRemainingZeroLabel),
              value: _zero,
              onChanged: (bool? v) => setState(() => _zero = v ?? false),
            ),
            _field('m51-note', f.noteLabel, _note),
            if (api != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FilledButton(
                  key: const Key('m51-record-submit'),
                  onPressed: _submitting || done
                      ? null
                      : () => unawaited(_submit(api)),
                  child: const Text(SafetyLabels.killRecordSubmit),
                ),
              ),
            ..._recordLines(),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      _screenProvider,
      (
        AsyncValue<KillSwitchScreenVm>? before,
        AsyncValue<KillSwitchScreenVm> after,
      ) => _onScreen(before?.valueOrNull, after.valueOrNull),
    );
    final AsyncValue<KillSwitchScreenVm> data = ref.watch(_screenProvider);
    final CommandApi? api = ref.watch(safetyKillCommandApiProvider);
    final KillSwitchScreenVm? vm = data.valueOrNull;
    final int releases = _releases;
    if (vm == null) {
      if (!data.hasError) {
        return const Center(
          child: CircularProgressIndicator(key: Key('m51-loading')),
        );
      }
      // 🔴 R465 — 상태를 못 읽어도 발동은 할 수 있다(인자 0). 켜졌는지는 말하지 않고 접수증 글자만 옮긴다.
      return SafetyReadFailed(
        SafetyLabels.killSwitchReadFailed,
        textKey: const Key('m51-read-failed'),
        actions: <Widget>[
          KillSwitchActivateButton(
            label: SafetyLabels.killSwitchActivateUnread,
            onStart: _onActivateStart,
            onReceipt: (CommandReceipt? r) => _onActivateReceipt(r, releases),
          ),
          ..._activationLines(),
        ],
      );
    }
    final ColorScheme cs = Theme.of(context).colorScheme;
    return ListView(
      key: const Key('m51-root'),
      controller: _scroll,
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        SafetyStaleNotice(stale: data.hasError),
        Text(
          vm.stateLabel,
          key: const Key('m51-state'),
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(color: vm.level == UiLevel.ok ? null : cs.error),
        ),
        if (vm.activatedText != null)
          Text(vm.activatedText!, key: const Key('m51-activated')),
        // 제출 중에는 그리지 않는다 — 읽기 모델이 접수증보다 먼저 오면 앞선 거부 문장이 남아 있다.
        if (!_submitting && _gone(vm)) ..._recordLines(),
        if (vm.activateLabel != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: KillSwitchActivateButton(
              label: vm.activateLabel!,
              onStart: _onActivateStart,
              onReceipt: (CommandReceipt? r) => _onActivateReceipt(r, releases),
            ),
          ),
        ..._activationLines(),
        for (final String line in vm.pathLines)
          Text(line, key: Key('m51-path-${vm.pathLines.indexOf(line)}')),
        if (vm.cancelHeadline != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(vm.cancelHeadline!, key: const Key('m51-cancel')),
          ),
        for (final KillCancelRow r in vm.cancelRows)
          ListTile(
            key: Key('m51-cancel-${r.outcomeCode}-${r.symbolText}'),
            dense: true,
            title: Text(r.symbolText),
            subtitle: Text(r.outcomeLabel),
          ),
        if (vm.checklistStateLabel != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              vm.checklistStateLabel!,
              key: const Key('m51-checklist'),
            ),
          ),
        if (vm.form != null) _form(vm.form!, api),
        if (vm.etaText != null) Text(vm.etaText!, key: const Key('m51-eta')),
        if (vm.gateLink != null)
          TextButton(
            key: const Key('m51-gate'),
            onPressed: () =>
                ref.read(safetyLinkOpenerProvider).open(vm.gateLink!.deepLink),
            child: Text(vm.gateLink!.label),
          ),
        if (vm.lockedLabel != null)
          Text(vm.lockedLabel!, key: const Key('m51-locked')),
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(
            vm.asOf.label,
            key: const Key('m51-asof'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}
