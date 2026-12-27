// 🆕 R441(미결 603) — 확정 앞에 보여 줄 계좌별 예수금(D+2) · 7단계 줄 글자.

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

/// 2027-01-25(월) 10:05 한국.
final DateTime _at = DateTime.utc(2027, 1, 25, 1, 5);

const Set<String> _three = <String>{'pension', 'general', 'isa'};

String _label(String alias) => switch (alias) {
  'general' => '일반 위탁',
  'isa' => 'ISA',
  'pension' => '연금저축',
  _ => alias,
};

LiveAccountProbe _probe(String alias, int? cash) => LiveAccountProbe(
  alias: alias,
  accountMark: 'mark-$alias',
  holdingsCount: 0,
  orderableCashKrw: cash,
  activityToday: 0,
  fetchedAtUtc: _at,
);

LiveCashReading _read(Map<String, int?> cash, {Set<String> aliases = _three}) =>
    LiveCashReading.of(
      probes: <LiveAccountProbe>[
        for (final MapEntry<String, int?> e in cash.entries)
          _probe(e.key, e.value),
      ],
      aliases: aliases,
      readAtUtc: _at,
    );

const SettingsActionCall _commit = SettingsActionCall(
  id: SettingsActionId.handoverCommit,
  args: <String, String>{'handover_session_id': 'hs_1'},
  label: HandoverWizardTexts.commit,
);
const SettingsActionCall _cancel = SettingsActionCall(
  id: SettingsActionId.handoverSessionCancel,
  args: <String, String>{'handover_session_id': 'hs_1'},
  label: HandoverWizardTexts.cancel,
);

HandoverWizardVm _vm({
  List<SettingsActionCall> actions = const <SettingsActionCall>[
    _commit,
    _cancel,
  ],
}) => HandoverWizardVm(
  headline: '확정할 수 있습니다.',
  level: UiLevel.ok,
  pathLabel: '모의투자 → 실전',
  rows: <HandoverWizardStepRow>[
    const HandoverWizardStepRow(
      step: HandoverStep(
        stepId: 'SIM_TO_AUTO_S6',
        order: 6,
        title: '생체 인증',
        whyLine: '왜',
        state: GateState.pass,
        stateLabel: '생체 인증 끝',
      ),
      level: UiLevel.ok,
    ),
    HandoverWizardStepRow(
      step: const HandoverStep(
        stepId: 'SIM_TO_AUTO_S7',
        order: 7,
        title: '24시간 대기',
        whyLine: '왜',
        state: GateState.pass,
        stateLabel: '대기가 끝났습니다.',
      ),
      level: UiLevel.ok,
      actions: actions,
    ),
  ],
  asOf: AsOf(
    observedAt: _at,
    tradeDate: const TradeDate('2027-01-25'),
    source: AsOfSource.localSqlite,
    staleAfter: const Duration(minutes: 5),
    label: '판정',
  ),
);

HandoverWizardVm _with(LiveCashReading? r, {HandoverWizardVm? vm}) =>
    handoverWizardWithLiveCash(vm ?? _vm(), reading: r, labelOf: _label);

void main() {
  group('읽은 값', () {
    test('대응 계좌마다 한 칸 — 별칭 순 · 조회 없음 · 모름 · 음수 = 모름(null) · 대응표 밖 = 버린다', () {
      final LiveCashReading r = _read(<String, int?>{
        'pension': -1,
        'general': 10,
        'other': 5,
      });
      expect(r.krwByAlias.entries.map((e) => (e.key, e.value)), <Object>[
        ('general', 10),
        ('isa', null),
        ('pension', null),
      ]);
      expect(
        _read(<String, int?>{'general': null}).krwByAlias['general'],
        isNull,
      );
      expect(_read(<String, int?>{'isa': 0}).krwByAlias['isa'], 0);
    });

    test('🔴 같은 금액인가 — 하나라도 다르면 · «모름»과 0원 · 본 적 없음 = 다르다', () {
      final LiveCashReading a = _read(<String, int?>{
        'general': 10,
        'isa': 0,
        'pension': 7,
      });
      expect(
        a.sameCashAs(
          _read(<String, int?>{'pension': 7, 'isa': 0, 'general': 10}),
        ),
        isTrue,
      );
      expect(
        a.sameCashAs(
          _read(<String, int?>{'general': 10, 'isa': 0, 'pension': 8}),
        ),
        isFalse,
      );
      expect(
        a.sameCashAs(_read(<String, int?>{'general': 10, 'pension': 7})),
        isFalse,
        reason: '«모름» ≠ 0원',
      );
      expect(
        a.sameCashAs(
          _read(
            <String, int?>{'general': 10, 'isa': 0},
            aliases: <String>{'general', 'isa'},
          ),
        ),
        isFalse,
        reason: '계좌 수가 다르다',
      );
      expect(a.sameCashAs(null), isFalse);
    });

    test('다시 읽을 때 — 다 읽혔으면 5분 · «모름»이 있으면 1분', () {
      final LiveCashReading ok = _read(<String, int?>{
        'general': 1,
        'isa': 0,
        'pension': 1,
      });
      expect(ok.dueAt(_at.add(const Duration(minutes: 4, seconds: 59))), false);
      expect(ok.dueAt(_at.add(const Duration(minutes: 5))), true);
      final LiveCashReading unknown = _read(<String, int?>{'general': 1});
      expect(unknown.dueAt(_at.add(const Duration(seconds: 59))), false);
      expect(unknown.dueAt(_at.add(const Duration(minutes: 1))), true);
    });
  });

  group('7단계 줄', () {
    test('세 계좌 금액 · 합계 · 조회 시각 · 버튼 그대로 · 고지 0', () {
      final HandoverWizardVm vm = _with(
        _read(<String, int?>{
          'general': 8400000,
          'isa': 4000000,
          'pension': 7600000,
        }),
      );
      expect(
        vm.rows.last.step.stateLabel,
        '대기가 끝났습니다.\n\n'
        '계좌별 예수금(D+2)입니다. 이 금액으로 실전을 시작합니다. 입금한 금액과 같은지 확인하세요.\n'
        '일반 위탁: 8,400,000원\n'
        'ISA: 4,000,000원\n'
        '연금저축: 7,600,000원\n'
        '합계 20,000,000원\n'
        '2027-01-25 10:05 조회',
      );
      expect(vm.rows.last.level, UiLevel.ok);
      expect(vm.rows.last.actions, <SettingsActionCall>[_commit, _cancel]);
      expect(vm.noticeText, isNull);
      expect(vm.rows.first, _vm().rows.first, reason: '다른 단계는 그대로');
    });

    test('🔴 0원 계좌 = 줄에 표시 · 경고 색 · 머리 고지에 이름 · 버튼 그대로(막지 않는다)', () {
      final HandoverWizardVm vm = _with(
        _read(<String, int?>{'general': 5, 'isa': 0, 'pension': 7}),
      );
      expect(
        vm.rows.last.step.stateLabel,
        contains('\nISA: 0원 (입금이 확인되지 않습니다)\n'),
      );
      expect(vm.rows.last.level, UiLevel.watch);
      expect(
        vm.noticeText,
        '예수금이 0원인 계좌가 있습니다: ISA. 이대로 확정하면 그 계좌는 0원으로 시작합니다. 확정은 되돌릴 수 없습니다.',
      );
      expect(vm.rows.last.actions, <SettingsActionCall>[_commit, _cancel]);
    });

    test('🔴 조회 실패 = «모름» · 0원 · 합계로 말하지 않는다', () {
      final HandoverWizardVm vm = _with(
        _read(<String, int?>{'general': 5, 'pension': 7}),
      );
      final String text = vm.rows.last.step.stateLabel;
      expect(text, contains('\nISA: 모름 (조회하지 못했습니다)\n'));
      expect(text, isNot(contains('ISA: 0원')));
      expect(text, isNot(contains('합계')));
      expect(vm.rows.last.level, UiLevel.watch);
      expect(
        vm.noticeText,
        '예수금을 조회하지 못한 계좌가 있습니다: ISA. 모든 계좌를 조회해야 확정할 수 있습니다.',
      );
    });

    test('0원과 «모름»이 같이 있으면 둘 다 말한다', () {
      final String notice = _with(
        _read(<String, int?>{'general': 0, 'pension': 7}),
      ).noticeText!;
      expect(notice, contains('0원인 계좌가 있습니다: 일반 위탁.'));
      expect(notice, contains('조회하지 못한 계좌가 있습니다: ISA.'));
    });

    test('모든 계좌가 0원 = 확정되지 않는다고 말한다(관문 `ZERO_CASH` 그대로)', () {
      final HandoverWizardVm vm = _with(
        _read(<String, int?>{'general': 0, 'isa': 0, 'pension': 0}),
      );
      expect(vm.noticeText, '모든 계좌의 예수금이 0원입니다. 이대로는 확정할 수 없습니다.');
      expect(vm.rows.last.level, UiLevel.watch);
    });

    test('🔴 아직 읽기 전 = 읽는 중 · 확정 자리 0 · 취소는 그대로', () {
      final HandoverWizardVm vm = _with(null);
      expect(
        vm.rows.last.step.stateLabel,
        '대기가 끝났습니다.\n\n계좌별 예수금을 조회하고 있습니다. 금액이 표시되면 확정할 수 있습니다.',
      );
      expect(vm.rows.last.actions, <SettingsActionCall>[_cancel]);
      expect(vm.noticeText, isNull);
    });

    test('확정 때 금액이 달라 바꾼 값 = 첫 줄에 «확정하지 않았습니다»', () {
      final HandoverWizardVm vm = _with(
        _read(<String, int?>{'general': 5, 'isa': 1, 'pension': 7})
            .asReplacedAtCommit(),
      );
      expect(
        vm.rows.last.step.stateLabel,
        startsWith(
          '대기가 끝났습니다.\n\n확정하지 않았습니다. 다시 조회한 금액이 화면에 보였던 금액과 달라, 새로 조회한 금액을 표시했습니다.\n',
        ),
      );
      expect(vm.rows.last.actions, <SettingsActionCall>[_commit, _cancel]);
    });

    test('확정 자리가 없는 화면(냉각 중 · 잠김 · 확정 뒤) = 그대로', () {
      final HandoverWizardVm vm = _vm(
        actions: const <SettingsActionCall>[_cancel],
      );
      expect(handoverWizardOffersCommit(vm), isFalse);
      expect(handoverWizardOffersCommit(_vm()), isTrue);
      expect(_with(null, vm: vm), vm);
      expect(_with(_read(<String, int?>{'isa': 0}), vm: vm), vm);
    });
  });
}
