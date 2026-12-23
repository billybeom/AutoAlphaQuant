import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/labels.dart';
import '../common/journal_common.dart';
import '../timeline.dart';
import 'journal_draft_form.dart';

/// Injection point — `L-4` 입력 폼 읽기 모델.
/// Tests and apps must override this provider.
final journalLedgerEventRepositoryProvider = Provider<LedgerEventRepository>(
  (Ref ref) => throw UnimplementedError('journalLedgerEventRepositoryProvider'),
);

final _ledgerEventFormProvider = StreamProvider<LedgerEventFormVm>(
  (Ref ref) =>
      ref.watch(journalLedgerEventRepositoryProvider).watchLedgerEventForm(),
);

/// `L-4` 입출금 · 분배금 기록 — operator 전용(계약 v1.59 · 01 §67).
///
/// 🔴 화면은 엔진 글자 · 차례를 그대로 그린다(날짜를 만들거나 견주지 않는다). 칸의 유무 = 고른 종류의 라벨 null 여부.
/// 🔴 보류(원장 무결성)는 원장에 아무것도 쓰지 않은 결과라 입력을 잠그지 않는다 — 점검이 끝난 뒤 그대로 다시 낸다.
class LedgerEventForm extends ConsumerStatefulWidget {
  const LedgerEventForm({super.key});

  @override
  ConsumerState<LedgerEventForm> createState() => _LedgerEventFormState();
}

class _LedgerEventFormState extends ConsumerState<LedgerEventForm> {
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _taxCtrl = TextEditingController();
  final TextEditingController _noteCtrl = TextEditingController();

  LedgerEventKind? _kind;
  TradeDate? _date;
  String? _account;
  String? _symbol;

  /// 되묻기 확인(`DUPLICATE_ACK`) — 칸을 고치면 비운다(다른 건에 옮겨 붙지 않게).
  List<String> _retryCodes = const <String>[];

  /// 무효 확인을 묻는 줄.
  String? _voiding;

  CommandReceipt? _receipt;
  bool _receiptOfVoid = false;
  bool _submitting = false;
  bool _failed = false;
  bool _clearing = false;

  @override
  void initState() {
    super.initState();
    _amountCtrl.addListener(_edited);
    _taxCtrl.addListener(_edited);
    _noteCtrl.addListener(_edited);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _taxCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _edited() {
    if (_clearing) return;
    _edit(() {});
  }

  /// 칸을 고쳤다 — 앞 접수 글자와 되묻기 확인은 이 입력의 것이 아니다.
  void _edit(VoidCallback change) => setState(() {
    change();
    _retryCodes = const <String>[];
    _receipt = null;
    _failed = false;
  });

  void _clear() {
    _clearing = true;
    _amountCtrl.text = '';
    _taxCtrl.text = '';
    _noteCtrl.text = '';
    _clearing = false;
    _kind = null;
    _date = null;
    _account = null;
    _symbol = null;
    _retryCodes = const <String>[];
  }

  Future<void> _send(LedgerEventSubmission s, {required bool ofVoid}) async {
    setState(() {
      _submitting = true;
      _failed = false;
      _receipt = null;
      _receiptOfVoid = ofVoid;
    });
    final CommandReceipt r;
    try {
      r = await ref.read(journalCommandApiProvider).recordLedgerEvent(s);
    } catch (e, st) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: e, stack: st, library: 'ui_journal'),
      );
      if (mounted) {
        setState(() {
          _submitting = false;
          _failed = true;
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _receipt = r;
      _voiding = null;
      if (!ofVoid && r.state == CommandState.executed) _clear();
    });
  }

  void _submit(LedgerEventKindOption kind, LedgerEventFormVm vm) => unawaited(
    _send(
      LedgerEventSubmission(
        kind: kind.kind,
        effectiveDate: _known(_date, <TradeDate>[
          for (final TradeDateOption o in vm.dates) o.date,
        ]),
        accountAlias: _known(_account, <String>[
          for (final AccountOption a in vm.accounts) a.alias,
        ]),
        symbol: kind.symbolLabel == null
            ? null
            : _known(_symbol, <String>[
                for (final SymbolOption s in vm.symbols) s.symbol,
              ]),
        amountText: _amountCtrl.text,
        taxText: kind.taxLabel == null ? '' : _taxCtrl.text,
        noteText: _noteCtrl.text,
        retryCodes: _retryCodes,
      ),
      ofVoid: false,
    ),
  );

  void _voidRow(LedgerEventRow row) => unawaited(
    _send(
      LedgerEventSubmission(kind: row.kind, voidsEventId: row.eventId),
      ofVoid: true,
    ),
  );

  /// 고른 값이 지금 선택지에 없으면 고르지 않은 것이다(보이는 것 = 내는 것).
  T? _known<T>(T? v, List<T> values) => values.contains(v) ? v : null;

  bool get _locked => _submitting;

  @override
  Widget build(BuildContext context) {
    final Clock clock = ref.watch(journalClockProvider);
    final SafetyState? safety = ref
        .watch(journalSafetyStateProvider)
        .valueOrNull;
    final AsyncValue<LedgerEventFormVm> form = ref.watch(
      _ledgerEventFormProvider,
    );
    return form.when(
      loading: () => const JournalSkeleton(key: Key('l4-loading')),
      error: (Object e, StackTrace s) => JournalErrorView(
        key: const Key('l4-fail'),
        lastAsOfLabel: form.valueOrNull?.asOf.label,
        onRetry: () => ref.invalidate(_ledgerEventFormProvider),
      ),
      data: (LedgerEventFormVm vm) => _buildBody(context, vm, clock, safety),
    );
  }

  Widget _buildBody(
    BuildContext context,
    LedgerEventFormVm vm,
    Clock clock,
    SafetyState? safety,
  ) {
    final TextTheme tt = Theme.of(context).textTheme;
    final bool stale = vm.asOf.observedAt
        .add(vm.asOf.staleAfter)
        .isBefore(clock.nowUtc());
    final String? blocked = vm.blockedText;
    final String? empty = vm.recentEmptyLabel;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        JournalAsOfHeader(key: const Key('l4-asof'), asOf: vm.asOf),
        if (stale) JournalStaleBanner(asOf: vm.asOf),
        JournalSafetyBanners(safety: safety),
        _pad(
          Text(vm.titleText, key: const Key('l4-title'), style: tt.titleLarge),
        ),
        _pad(Text(vm.noticeText, key: const Key('l4-notice'))),
        if (blocked != null)
          _pad(
            Text(blocked, key: const Key('l4-blocked'), style: tt.titleSmall),
          )
        else
          ..._formRows(context, vm),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 4),
          child: Divider(height: 1),
        ),
        _pad(Text(vm.recentTitle, style: tt.titleMedium)),
        if (_receiptOfVoid) ..._outcome(context),
        if (empty != null) _pad(Text(empty, key: const Key('l4-empty'))),
        for (final (int i, LedgerEventRow r) in vm.recent.indexed)
          _RecentRow(
            key: ValueKey<String>('l4-row-$i'),
            index: i,
            row: r,
            asking: _voiding == r.eventId,
            onAsk: _locked ? null : () => setState(() => _voiding = r.eventId),
            onKeep: _locked ? null : () => setState(() => _voiding = null),
            onVoid: _locked ? null : () => _voidRow(r),
          ),
      ],
    );
  }

  static Widget _pad(Widget child) =>
      Padding(padding: const EdgeInsets.fromLTRB(20, 6, 20, 6), child: child);

  /// 접수 글자(엔진) · 되묻기 버튼 · 접수 실패 1줄.
  List<Widget> _outcome(BuildContext context, {VoidCallback? onRetry}) {
    final CommandReceipt? r = _receipt;
    final String? retryLabel = r?.retryLabel;
    return <Widget>[
      if (r != null)
        _pad(
          Text(
            r.stateLabel,
            key: const Key('l4-receipt'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
      if (retryLabel != null)
        _pad(
          OutlinedButton(
            key: const Key('l4-retry'),
            onPressed: _locked ? null : onRetry,
            child: Text(retryLabel),
          ),
        ),
      if (_failed)
        _pad(
          Text(
            JournalLabels.submitNotAccepted,
            key: const Key('l4-submit-not-accepted'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
    ];
  }

  List<Widget> _formRows(BuildContext context, LedgerEventFormVm vm) {
    LedgerEventKindOption? kind;
    for (final LedgerEventKindOption k in vm.kinds) {
      if (k.kind == _kind) kind = k;
    }
    return <Widget>[
      _pad(
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: <Widget>[
            for (final (int i, LedgerEventKindOption k) in vm.kinds.indexed)
              ChoiceChip(
                key: ValueKey<String>('l4-kind-$i'),
                label: Text(k.label),
                selected: _kind == k.kind,
                onSelected: _locked
                    ? null
                    : (bool _) => _edit(() => _kind = k.kind),
              ),
          ],
        ),
      ),
      if (kind != null) ..._kindRows(context, vm, kind),
      if (!_receiptOfVoid)
        ..._outcome(
          context,
          onRetry: kind == null
              ? null
              : () {
                  final String? code = _receipt?.retryCode;
                  if (code != null) {
                    _retryCodes = <String>[..._retryCodes, code];
                  }
                  _submit(kind!, vm);
                },
        ),
    ];
  }

  List<Widget> _kindRows(
    BuildContext context,
    LedgerEventFormVm vm,
    LedgerEventKindOption kind,
  ) {
    final String? taxLabel = kind.taxLabel;
    final String? symbolLabel = kind.symbolLabel;
    return <Widget>[
      _pad(Text(kind.hintText, key: const Key('l4-kind-hint'))),
      _pick<TradeDate>(
        key: const Key('l4-date'),
        hint: kind.dateLabel,
        value: _date,
        options: <(TradeDate, String)>[
          for (final TradeDateOption o in vm.dates) (o.date, o.label),
        ],
        onPicked: (TradeDate? v) => _date = v,
      ),
      _pad(Text(vm.dateHintText, style: journalQuietStyle(context))),
      _pick<String>(
        key: const Key('l4-account'),
        hint: JournalLabels.manualFillAccount,
        value: _account,
        options: <(String, String)>[
          for (final AccountOption a in vm.accounts) (a.alias, a.label),
        ],
        onPicked: (String? v) => _account = v,
      ),
      if (symbolLabel != null)
        _pick<String>(
          key: const Key('l4-symbol'),
          hint: symbolLabel,
          value: _symbol,
          options: <(String, String)>[
            for (final SymbolOption s in vm.symbols) (s.symbol, s.label),
          ],
          onPicked: (String? v) => _symbol = v,
        ),
      _field(const Key('l4-amount'), _amountCtrl, kind.amountLabel),
      if (taxLabel != null) _field(const Key('l4-tax'), _taxCtrl, taxLabel),
      _field(
        const Key('l4-note'),
        _noteCtrl,
        JournalLabels.draftNote,
        number: false,
      ),
      _pad(
        FilledButton(
          key: const Key('l4-submit'),
          onPressed: _locked ? null : () => _submit(kind, vm),
          child: Text(vm.submitLabel),
        ),
      ),
    ];
  }

  Widget _pick<T>({
    required Key key,
    required String hint,
    required T? value,
    required List<(T, String)> options,
    required void Function(T? v) onPicked,
  }) => _pad(
    JournalSelectBox(
      child: DropdownButton<T>(
        key: key,
        isExpanded: true,
        hint: Text(hint),
        value: _known(value, <T>[for (final (T v, String _) in options) v]),
        items: <DropdownMenuItem<T>>[
          for (final (T v, String label) in options)
            DropdownMenuItem<T>(value: v, child: Text(label)),
        ],
        onChanged: _locked ? null : (T? v) => _edit(() => onPicked(v)),
      ),
    ),
  );

  Widget _field(
    Key key,
    TextEditingController ctrl,
    String label, {
    bool number = true,
  }) => _pad(
    TextField(
      key: key,
      controller: ctrl,
      enabled: !_locked,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(labelText: label),
    ),
  );
}

/// 최근 기록 한 줄 — 무효 = 한 번 더 묻는다.
class _RecentRow extends StatelessWidget {
  const _RecentRow({
    super.key,
    required this.index,
    required this.row,
    required this.asking,
    required this.onAsk,
    required this.onKeep,
    required this.onVoid,
  });

  final int index;
  final LedgerEventRow row;
  final bool asking;
  final VoidCallback? onAsk;
  final VoidCallback? onKeep;
  final VoidCallback? onVoid;

  @override
  Widget build(BuildContext context) {
    final TextTheme tt = Theme.of(context).textTheme;
    final String? status = row.statusLabel;
    final String? voidLabel = row.voidLabel;
    final String? confirm = row.voidConfirmText;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(row.summaryText, style: tt.titleSmall),
            const SizedBox(height: 4),
            Text(row.detailText, style: journalQuietStyle(context)),
            if (status != null) ...<Widget>[
              const SizedBox(height: 4),
              Text(status, key: ValueKey<String>('l4-status-$index')),
            ],
            if (voidLabel != null && confirm != null && !asking)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  key: ValueKey<String>('l4-void-$index'),
                  onPressed: onAsk,
                  child: Text(voidLabel),
                ),
              ),
            if (voidLabel != null && confirm != null && asking) ...<Widget>[
              const SizedBox(height: 8),
              Text(confirm, key: ValueKey<String>('l4-void-confirm-$index')),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: <Widget>[
                  TextButton(
                    key: ValueKey<String>('l4-void-keep-$index'),
                    onPressed: onKeep,
                    child: const Text(JournalLabels.ledgerEventKeep),
                  ),
                  FilledButton(
                    key: ValueKey<String>('l4-void-do-$index'),
                    onPressed: onVoid,
                    child: Text(voidLabel),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
