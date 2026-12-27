// 🆕 R441(01 §8 미결 603 · 설계 13 §8 R441) — 확정 앞에 보여 줄 계좌별 예수금(D+2) · 7단계 줄에 얹는 글자.
//
// 🔴 확정은 이 금액을 실전 시작 잔고로 적고 되돌릴 수 없다 → 사람이 계좌마다 본 금액으로만 확정한다
//    (확정 때 다시 읽은 값이 본 값과 다르면 부르는 쪽이 새 값으로 바꿔 보여 준다 — [LiveCashReading.sameCashAs]).
// 🔴 조회 실패 = «모름» — 0원으로 말하지 않고 합계도 내지 않는다.
// 🔴 0원 계좌 = 눈에 띄게 말하기만 한다(막지 않는다 — 막을지는 발주자 몫 · 모두 0원 = 관문 `SIM_TO_AUTO_ZERO_CASH` 그대로).
// 🔵 계약 0줄 — 받은 `HandoverWizardVm` 의 7단계 상태 글자 · 색 · 머리 고지에만 얹는다(확정 자리가 없는 화면 = 그대로).

import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show
        HandoverWizardStepRow,
        HandoverWizardVm,
        SettingsActionCall,
        SettingsActionId,
        UiLevel;

import '../ops/ledger_views.dart' show kstMinuteText;
import '../whatif/what_if_text.dart' show commaWonText;
import 'sim_to_auto.dart' show kHandoverPlanStaleAfter;
import 'sim_to_auto_commit.dart' show LiveAccountProbe;

/// «모름»이 있을 때 다시 읽는 간격(접근토큰 발급 = 1분 1회).
const Duration kLiveCashRetryAfter = Duration(minutes: 1);

/// 확정 때 읽은 금액이 화면에 보인 금액과 달라 확정하지 않았다(결과 문장).
const String kLiveCashChangedHeadline =
    '확정하지 않았습니다. 다시 조회한 계좌별 예수금이 화면에 보였던 금액과 다릅니다. '
    '«24시간 대기» 칸에서 새 금액을 확인한 뒤 다시 확정해 주세요.';

/// 한 번 읽은 계좌별 예수금.
class LiveCashReading {
  const LiveCashReading._(
    this.krwByAlias,
    this.readAtUtc, {
    this.replacedAtCommit = false,
  });

  /// 조회 결과에서 만든다 — [aliases] = 대응 계좌(조회 없음 · 모름 · 음수 = null).
  factory LiveCashReading.of({
    required Iterable<LiveAccountProbe> probes,
    required Set<String> aliases,
    required DateTime readAtUtc,
  }) {
    final Map<String, int?> read = <String, int?>{
      for (final LiveAccountProbe p in probes) p.alias: p.orderableCashKrw,
    };
    return LiveCashReading._(<String, int?>{
      for (final String a in aliases.toList()..sort())
        a: (read[a] ?? -1) < 0 ? null : read[a],
    }, readAtUtc.toUtc());
  }

  /// 계좌 별칭 → 예수금(원 · 모름 = null) · 별칭 순.
  final Map<String, int?> krwByAlias;

  /// 읽은 시각.
  final DateTime readAtUtc;

  /// 확정 때 금액이 달라 바꿔 넣은 값인가.
  final bool replacedAtCommit;

  /// 확정 때 금액이 달라 바꿔 넣은 값으로.
  LiveCashReading asReplacedAtCommit() =>
      LiveCashReading._(krwByAlias, readAtUtc, replacedAtCommit: true);

  /// [shown](화면에 보인 값)과 계좌 · 금액이 모두 같은가 — 본 적 없음 = 다르다.
  bool sameCashAs(LiveCashReading? shown) =>
      shown != null &&
      shown.krwByAlias.length == krwByAlias.length &&
      krwByAlias.entries.every(
        (MapEntry<String, int?> e) =>
            shown.krwByAlias.containsKey(e.key) &&
            shown.krwByAlias[e.key] == e.value,
      );

  /// [nowUtc] 에 다시 읽을 때인가 — 다 읽혔으면 5분 · «모름»이 있으면 1분.
  bool dueAt(DateTime nowUtc) =>
      nowUtc.difference(readAtUtc).abs() >=
      (krwByAlias.containsValue(null)
          ? kLiveCashRetryAfter
          : kHandoverPlanStaleAfter);
}

bool _isCommit(SettingsActionCall a) => a.id == SettingsActionId.handoverCommit;

/// 이 화면에 확정 자리가 있나.
bool handoverWizardOffersCommit(HandoverWizardVm vm) =>
    vm.rows.any((HandoverWizardStepRow r) => r.actions.any(_isCommit));

String _won(int krw) => commaWonText(Decimal.fromInt(krw));

/// 🔴 확정 자리가 있는 화면에 계좌별 예수금을 얹는다 — [reading] 없음(아직 읽기 전) = 읽는 중 · 확정 자리 0 ·
/// [labelOf] = 계좌 별칭 → 표시 이름.
HandoverWizardVm handoverWizardWithLiveCash(
  HandoverWizardVm vm, {
  required LiveCashReading? reading,
  required String Function(String alias) labelOf,
}) {
  if (!handoverWizardOffersCommit(vm)) return vm;
  final Map<String, int?> cash = reading?.krwByAlias ?? const <String, int?>{};
  String names(bool Function(int? krw) test) => <String>[
    for (final MapEntry<String, int?> e in cash.entries)
      if (test(e.value)) labelOf(e.key),
  ].join(', ');
  final String zero = names((int? v) => v == 0);
  final String unknown = names((int? v) => v == null);
  final bool allZero = cash.isNotEmpty && cash.values.every((int? v) => v == 0);
  final List<String> lines = reading == null
      ? const <String>['계좌별 예수금을 조회하고 있습니다. 금액이 표시되면 확정할 수 있습니다.']
      : <String>[
          if (reading.replacedAtCommit)
            '확정하지 않았습니다. 다시 조회한 금액이 화면에 보였던 금액과 달라, 새로 조회한 금액을 표시했습니다.',
          '계좌별 예수금(D+2)입니다. 이 금액으로 실전을 시작합니다. 입금한 금액과 같은지 확인하세요.',
          for (final MapEntry<String, int?> e in cash.entries)
            '${labelOf(e.key)}: ${switch (e.value) {
              null => '모름 (조회하지 못했습니다)',
              0 => '0원 (입금이 확인되지 않습니다)',
              final int v => _won(v),
            }}',
          if (unknown.isEmpty)
            '합계 ${_won(cash.values.fold(0, (int s, int? v) => s + v!))}',
          '${kstMinuteText(reading.readAtUtc)} 조회',
        ];
  final List<String> notices = <String>[
    if (allZero)
      '모든 계좌의 예수금이 0원입니다. 이대로는 확정할 수 없습니다.'
    else if (zero.isNotEmpty)
      '예수금이 0원인 계좌가 있습니다: $zero. 이대로 확정하면 그 계좌는 0원으로 시작합니다. 확정은 되돌릴 수 없습니다.',
    if (unknown.isNotEmpty)
      '예수금을 조회하지 못한 계좌가 있습니다: $unknown. 모든 계좌를 조회해야 확정할 수 있습니다.',
  ];
  return vm.copyWith(
    noticeText: notices.isEmpty ? vm.noticeText : notices.join('\n'),
    rows: <HandoverWizardStepRow>[
      for (final HandoverWizardStepRow r in vm.rows)
        if (!r.actions.any(_isCommit))
          r
        else
          r.copyWith(
            step: r.step.copyWith(
              stateLabel: '${r.step.stateLabel}\n\n${lines.join('\n')}',
            ),
            level: notices.isEmpty ? r.level : UiLevel.watch,
            actions: <SettingsActionCall>[
              for (final SettingsActionCall a in r.actions)
                if (reading != null || !_isCommit(a)) a,
            ],
          ),
    ],
  );
}
