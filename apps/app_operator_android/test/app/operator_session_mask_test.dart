// 🆕 R385 — `L-3` 실사 세션이 열린 동안 이 폰의 원장 파생 글자 = «숨김»(01 §21-4 가림 · 02 §3-10 · §8 미결 281 · #364 안전 검토 F1).
//
// 🔴 조립 앱의 실제 배선(`operatorShellOverrides`)으로 읽는다 — 창구가 가림을 알아도 배선이 장부를 안 넘기면 새기 때문이다.
// 🔴 자리 = `M5-13` 차이 행 · `L-1` · `L-2` 수량 정정 · 다른 달 `L-3` 결과(보유 · 일지 = R234 S8 이 이미).
// 🔴 뷰어 push = 가리지 않는다(W7) — 같은 저장소 인스턴스를 쓰므로 여기서 같이 본다.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:app_operator_android/app/operator_read_model_push.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_self_report.dart';
import 'package:app_operator_android/app/operator_shell.dart'
    show
        operatorSelfAuditResolveProvider,
        operatorSelfReportProvider,
        operatorShellOverrides;
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:core_engine/core_engine.dart'
    show P0sHumanInputs, P0sStrategyIds, TrustedClock;
import 'package:data_sync/data_sync.dart' show P0sHumanDecision;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_journal/ui_journal.dart'
    show journalLedgerRepositoryProvider;

import '../engine/support.dart';

const String _hidden = '숨김';
const String _pension = '연금저축';

class _Trusted implements TrustedClock {
  _Trusted(this.at);
  DateTime? at;
  @override
  DateTime? trustedNowUtc() => at;
}

const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: '일반',
  P0sStrategyIds.sleeveB: _pension,
  P0sStrategyIds.sleeveC: '일반',
  P0sStrategyIds.pot: _pension,
};

Future<void> _until(bool Function() ok) async {
  for (int i = 0; i < 200 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(ok(), isTrue);
}

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late _Trusted trusted;
  late LedgerFiles files;
  late ProviderContainer c;
  late OperatorSelfReport sr;

  void at(DateTime t) {
    clock.now = t;
    trusted.at = t;
  }

  Map<String, String> args(String m, [String alias = _pension]) =>
      <String, String>{'yyyy_mm': m, 'account_alias': alias};

  setUp(() {
    clock = FakeClock(kst(2026, 9, 2, 10, 0));
    trusted = _Trusted(kst(2026, 9, 2, 10, 0));
    files = openFiles(tempLedgerDir(), clock);
    final OperatorRuntime rt = OperatorRuntime(
      files: files,
      clock: clock,
      deviceId: 'dev-op-1',
      trusted: trusted,
      humanDecision: P0sHumanDecision(
        inputs: P0sHumanInputs(aSymbol: '069500', accountByStrategy: _accounts),
        accountLabels: const <String, String>{},
        decisionRef: 'test',
      ),
    );
    rt.view.value = OperatorView(
      db: files.sim,
      flags: const FeatureFlags(
        satelliteEnabled: false,
        webViewerEnabled: false,
        calendarEnabled: false,
        runMode: RunMode.simInternal,
        operatingMode: OperatingMode.advisory,
        configHash: 'cfg_test',
      ),
    );
    c = ProviderContainer(overrides: operatorShellOverrides(rt));
    sr = c.read(operatorSelfReportProvider);
    files.sim.execute(
      'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
      "VALUES ('KR', '133690', 'P0S_B', 245, 1000, '2026-08-03', '2026-08-03T00:00:00Z')",
    );
    // 8월 실사 = 차이(원장 245 / 자가 보고 242) → 열린 자가 보고 차이 하나.
    sr.start('a1', args('2026-08'));
    expect(
      sr
          .submit(
            const SelfReportSubmission(
              purpose: SelfReportPurpose.periodicAudit,
              yyyyMm: '2026-08',
              input: SelfReportInput(
                lines: <SelfReportLineInput>[
                  SelfReportLineInput(symbol: '069500', quantityText: '0'),
                  SelfReportLineInput(symbol: '133690', quantityText: '242'),
                  SelfReportLineInput(symbol: '214980', quantityText: '0'),
                  SelfReportLineInput(symbol: '411060', quantityText: '0'),
                  SelfReportLineInput(symbol: '0085P0', quantityText: '0'),
                ],
                cashKrwText: '1,000,000',
                accountAlias: _pension,
              ),
              declaredComplete: true,
            ),
            random: Random(1),
          )
          .state,
      CommandState.executed,
    );
    // 정본 정정 하나(수량 240 → 245).
    files.sim.execute(
      'INSERT INTO ledger_repair (repair_id, diff_id, direction, origin_code, decision_id, evidence_hash, supersedes, applied_at) '
      "VALUES ('rp-1', 'd-1', 'CANON_CORRECT', 'UNRECORDED_FILL', 'dec-1', 'ev', NULL, '2026-08-10T00:00:00Z')",
    );
    files.sim.execute(
      'INSERT INTO ledger_repair_detail (repair_id, recomputed_from, chain_hash, target_json, evidence_json) '
      "VALUES ('rp-1', '2026-08-03', ?, ?, NULL)",
      <Object?>[
        'a' * 64,
        jsonEncode(<String, Object?>{
          'kind': 'QUANTITY',
          'symbol': '133690',
          'before': 240,
          'after': 245,
        }),
      ],
    );
    // 9월 실사를 낼 수 있는 때.
    at(kst(2026, 9, 30, 18, 10));
  });

  tearDown(() {
    c.dispose();
    files.close();
  });

  Future<SelfAuditResolveVm> m513() =>
      c.read(operatorSelfAuditResolveProvider).watchResolve().first;
  Future<ListResult<LedgerDiffRow>> l1() =>
      c.read(journalLedgerRepositoryProvider).watchOpenDiffs().first;
  Future<ListResult<LedgerRepairRow>> l2() =>
      c.read(journalLedgerRepositoryProvider).watchRepairs().first;
  Future<SelfReportSession> august() => sr.watch('2026-08', _pension).first;

  List<LedgerDiffRow> hide(List<LedgerDiffRow> rows) => <LedgerDiffRow>[
    for (final LedgerDiffRow r in rows) r.copyWith(deltaLabel: _hidden),
  ];

  test('🔴 세션이 열리면 네 자리 모두 원장 숫자가 없다 — 수량 글자만 «숨김» · 쌍 · 축 · 상태 · 조치 · 건수는 그대로 · 닫으면 되돌아온다', () async {
    final SelfAuditResolveVm gate = await m513();
    final ListResult<LedgerDiffRow> diffs = await l1();
    final ListResult<LedgerRepairRow> repairs = await l2();
    final SelfReportSession past = await august();
    expect(gate.diffs.single.deltaLabel, '133690 수량 −3주 (원장 245 / 자가 보고 242)');
    expect(diffs.rows.single.deltaLabel, contains('원장 245'));
    expect(repairs.rows.single.targetText, '133690 수량 240 → 245주');
    expect(past.result!.diffs.single.deltaLabel, contains('원장 245'));

    expect(sr.start('b1', args('2026-09')).level, UiLevel.ok);
    expect(await m513(), gate.copyWith(diffs: hide(gate.diffs)));
    expect(await l1(), diffs.copyWith(rows: hide(diffs.rows)));
    expect(
      await l2(),
      repairs.copyWith(
        rows: <LedgerRepairRow>[
          repairs.rows.single.copyWith(targetText: _hidden),
        ],
      ),
    );
    expect(
      (await august()).result,
      past.result!.copyWith(diffs: hide(past.result!.diffs)),
    );

    sr.stop('b2', args('2026-09'));
    expect(await m513(), gate);
    expect(await l1(), diffs);
    expect(await l2(), repairs);
    expect((await august()).result, past.result);
  });

  test(
    '🔴 이미 열려 있던 화면도 세션이 열리고 닫히는 즉시 다시 낸다(원장 변경 · 1분 주기를 기다리지 않는다)',
    () async {
      final List<String> gate = <String>[];
      final List<String> diffs = <String>[];
      final List<String> repairs = <String>[];
      final List<String> past = <String>[];
      final LedgerRepository ledger = c.read(journalLedgerRepositoryProvider);
      final List<StreamSubscription<Object?>> subs =
          <StreamSubscription<Object?>>[
            c
                .read(operatorSelfAuditResolveProvider)
                .watchResolve()
                .listen(
                  (SelfAuditResolveVm v) => gate.add(v.diffs.single.deltaLabel),
                ),
            ledger.watchOpenDiffs().listen(
              (ListResult<LedgerDiffRow> v) =>
                  diffs.add(v.rows.single.deltaLabel),
            ),
            ledger.watchRepairs().listen(
              (ListResult<LedgerRepairRow> v) =>
                  repairs.add(v.rows.single.targetText),
            ),
            sr
                .watch('2026-08', _pension)
                .listen(
                  (SelfReportSession v) =>
                      past.add(v.result!.diffs.single.deltaLabel),
                ),
          ];
      final List<List<String>> all = <List<String>>[gate, diffs, repairs, past];
      await _until(() => all.every((List<String> x) => x.isNotEmpty));
      for (final List<String> x in all) {
        expect(x.last, contains('245'));
      }
      sr.start('d1', args('2026-09'));
      await _until(() => all.every((List<String> x) => x.last == _hidden));
      sr.stop('d2', args('2026-09'));
      await _until(() => all.every((List<String> x) => x.last.contains('245')));
      for (final StreamSubscription<Object?> s in subs) {
        await s.cancel();
      }
    },
  );

  test('다른 계좌의 세션이 열려 있어도 같다(세션 = 폰 전체) · 열지 못한 세션은 가리지 않는다', () async {
    expect(sr.start('e1', args('2026-08', '일반')).level, UiLevel.blocked);
    expect((await m513()).diffs.single.deltaLabel, contains('원장 245'));
    expect((await l1()).rows.single.deltaLabel, contains('원장 245'));
    expect(sr.start('e2', args('2026-09', '일반')).level, UiLevel.ok);
    expect((await m513()).diffs.single.deltaLabel, _hidden);
    expect((await l1()).rows.single.deltaLabel, _hidden);
    expect((await august()).result!.diffs.single.deltaLabel, _hidden);
  });

  test('🔴 뷰어 push 가 읽는 원장 차이 = 세션 중에도 원래 글자(W7 — 폰만 가린다)', () {
    sr.start('f1', args('2026-09'));
    expect(
      operatorReadModelReposOf(c).allDiffs!().rows.single.deltaLabel,
      '133690 수량 −3주 (원장 245 / 자가 보고 242)',
    );
  });
}
