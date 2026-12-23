// 🆕 R392(01 §8 미결 282 · §46-11) — 대응에서 빠진 계좌의 열린 자가 보고 차이 — 실 SQLite(sim 원장 · 투자 안내 화면 상태).
//
// 🔴 대응표는 앱 판에 들어 있다 → 계좌가 빠지는 것 = 같은 원장을 다른 대응표의 앱으로 연 것([_App] 둘).
// 🔴 그 차이가 닫히기 전에는 플래그를 풀지 않는다 · 그 계좌의 `L-3` 는 차이가 남은 동안만 연다(막다른 길 0) · 수동으로 닫는 길 0.

import 'dart:math';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_self_audit_resolve.dart';
import 'package:app_operator_android/app/operator_self_report.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:core_engine/core_engine.dart'
    show
        P0sHumanInputs,
        P0sStrategyIds,
        SelfAuditResolveTexts,
        SelfReportTexts,
        TrustedClock;
import 'package:data_sync/data_sync.dart'
    show P0sHumanDecision, SqliteSelfAuditResolveSource;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/support.dart';

class _Trusted implements TrustedClock {
  _Trusted(this.at);
  DateTime? at;
  @override
  DateTime? trustedNowUtc() => at;
}

const Map<String, String> _before = <String, String>{
  P0sStrategyIds.sleeveA: '일반',
  P0sStrategyIds.sleeveB: '연금저축',
  P0sStrategyIds.sleeveC: '일반',
  P0sStrategyIds.pot: '연금저축',
};

/// 연금저축이 빠진 새 대응.
const Map<String, String> _after = <String, String>{
  P0sStrategyIds.sleeveA: '일반',
  P0sStrategyIds.sleeveB: '일반',
  P0sStrategyIds.sleeveC: '일반',
  P0sStrategyIds.pot: '일반',
};

SelfReportSubmission _sub(
  String alias, {
  required String m,
  required String b,
  Map<String, String> more = const <String, String>{},
}) => SelfReportSubmission(
  purpose: SelfReportPurpose.periodicAudit,
  yyyyMm: m,
  input: SelfReportInput(
    lines: <SelfReportLineInput>[
      const SelfReportLineInput(symbol: '069500', quantityText: '0'),
      SelfReportLineInput(symbol: '133690', quantityText: b),
      const SelfReportLineInput(symbol: '214980', quantityText: '0'),
      const SelfReportLineInput(symbol: '411060', quantityText: '0'),
      const SelfReportLineInput(symbol: '0085P0', quantityText: '0'),
      for (final MapEntry<String, String> e in more.entries)
        SelfReportLineInput(symbol: e.key, quantityText: e.value),
    ],
    cashKrwText: '1,000,000',
    accountAlias: alias,
  ),
  declaredComplete: true,
);

typedef _App = ({
  OperatorRuntime rt,
  OperatorSelfReport sr,
  OperatorSelfAuditResolveRepository repo,
});

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late LedgerFiles files;
  late _Trusted trusted;
  final List<_App> apps = <_App>[];

  _App open(Map<String, String> accounts) {
    final OperatorRuntime rt = OperatorRuntime(
      files: files,
      clock: clock,
      deviceId: 'dev-op-1',
      trusted: trusted,
      humanDecision: P0sHumanDecision(
        inputs: P0sHumanInputs(aSymbol: '069500', accountByStrategy: accounts),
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
    final OperatorSelfReport sr = OperatorSelfReport(
      rt,
      hasBody: (String _) => true,
    );
    final _App a = (
      rt: rt,
      sr: sr,
      repo: OperatorSelfAuditResolveRepository(
        rt,
        selfReportSessions: sr.sessions,
      ),
    );
    apps.add(a);
    return a;
  }

  void at(DateTime t) {
    clock.now = t;
    trusted.at = t;
  }

  setUp(() {
    clock = FakeClock(kst(2026, 9, 2, 10, 0));
    files = openFiles(tempLedgerDir(), clock);
    trusted = _Trusted(kst(2026, 9, 2, 10, 0));
    files.sim.execute(
      'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
      "VALUES ('KR', '133690', 'P0S_B', 245, 1000, '2026-08-03', '2026-08-03T00:00:00Z')",
    );
  });
  tearDown(() {
    for (final _App a in apps) {
      a.sr.sessions.dispose();
    }
    apps.clear();
    files.close();
  });

  void flag() => files.sim.execute(
    'INSERT INTO trading_block (flag_id, set_at, reason) VALUES (?, ?, ?)',
    <Object?>[
      FlagIds.adviceLedgerUnverified,
      '2026-08-20T01:00:00.000Z',
      'test',
    ],
  );

  bool flagged() =>
      SqliteSelfAuditResolveSource(files.sim).unverifiedSetAt() != null;

  int openDiffs() =>
      files.sim
              .select("SELECT COUNT(*) FROM ledger_diff WHERE status = 'OPEN'")
              .first
              .columnAt(0)
          as int;

  int seed = 0;
  ActionResult start(_App a, String alias, String m) => a.sr.start(
    'a${++seed}',
    <String, String>{'yyyy_mm': m, 'account_alias': alias},
  );

  CommandReceipt audit(
    _App a,
    String alias, {
    required String m,
    required String b,
    Map<String, String> more = const <String, String>{},
  }) {
    final ActionResult r = start(a, alias, m);
    expect(r.level, UiLevel.ok, reason: r.headline);
    final CommandReceipt done = a.sr.submit(
      _sub(alias, m: m, b: b, more: more),
      random: Random(++seed),
    );
    expect(done.state, CommandState.executed, reason: done.stateLabel);
    return done;
  }

  SelfAuditResolveVm vm(_App a) => a.repo.resolveOf(a.rt.view.value!);

  SelfReportResult resultOf(_App a, String alias, String m) =>
      a.sr.sessionOf(a.rt.view.value!, m, alias).result!;

  List<String> links(_App a) => <String>[
    for (final LinkAction l in vm(a).auditLinks) l.deepLink,
  ];

  test(
    '🔴 차이가 열린 계좌를 대응에서 빼도 나머지 계좌만으로 풀리지 않는다 → 그 계좌의 다음 0오차 실사가 차이를 닫고 플래그를 푼다',
    () {
      flag();
      audit(open(_before), '연금저축', m: '2026-08', b: '242');
      expect(openDiffs(), 1);

      final _App now = open(_after);
      audit(now, '일반', m: '2026-08', b: '245');
      expect(flagged(), isTrue, reason: '연금저축 차이가 아직 열려 있다');
      expect(links(now), <String>['aaq://ledger/self-report/2026-09/연금저축']);
      expect(vm(now).releaseRuleText, contains('연금저축'));

      // 다음 달 — 옮긴 뒤라 연금저축에는 아무것도 없다.
      at(kst(2026, 10, 1, 10, 0));
      audit(now, '연금저축', m: '2026-09', b: '0');
      expect(openDiffs(), 0);
      expect(flagged(), isFalse);
      expect(links(now), isEmpty);
      expect(vm(now).releaseRuleText, SelfAuditResolveTexts.releaseRule);
    },
  );

  test('🔴 빠진 계좌에 주식이 남아 있으면(원장 = 0주) 그 실사도 차이다 — 닫히지 않고 플래그도 그대로', () {
    flag();
    audit(open(_before), '연금저축', m: '2026-08', b: '242');
    final _App now = open(_after);
    audit(now, '일반', m: '2026-08', b: '245');
    at(kst(2026, 10, 1, 10, 0));
    audit(now, '연금저축', m: '2026-09', b: '245');
    expect(openDiffs(), 2);
    expect(flagged(), isTrue);
    expect(
      resultOf(now, '연금저축', '2026-09').diffs.single.deltaLabel,
      contains('장부 0'),
    );
    expect(links(now), <String>['aaq://ledger/self-report/2026-10/연금저축']);
  });

  test(
    '🔴 플래그가 없어도 닫는 길이 있다 — M5-13 링크 · 다른 계좌 실사의 «다음 계좌» · 닫힌 뒤에는 다시 열지 않는다',
    () {
      audit(open(_before), '연금저축', m: '2026-08', b: '242');
      final _App now = open(_after);
      expect(links(now), <String>['aaq://ledger/self-report/2026-09/연금저축']);

      at(kst(2026, 10, 1, 10, 0));
      audit(now, '일반', m: '2026-09', b: '245');
      expect(
        resultOf(now, '일반', '2026-09').nextAccountLink?.deepLink,
        'aaq://ledger/self-report/2026-09/연금저축',
      );
      audit(now, '연금저축', m: '2026-09', b: '0');
      expect(openDiffs(), 0);
      expect(links(now), isEmpty);
      expect(resultOf(now, '연금저축', '2026-09').nextAccountLink, isNull);

      at(kst(2026, 11, 2, 10, 0));
      final ActionResult r = start(now, '연금저축', '2026-10');
      expect(r.level, UiLevel.blocked);
      expect(r.headline, SelfReportTexts.closedUnknownAccount);
    },
  );

  test('🔴 빠진 계좌를 먼저 마쳐도 «다음 계좌» = 남은 대응 계좌', () {
    audit(open(_before), '연금저축', m: '2026-08', b: '242');
    final _App now = open(_after);
    at(kst(2026, 10, 1, 10, 0));
    audit(now, '연금저축', m: '2026-09', b: '0');
    expect(
      resultOf(now, '연금저축', '2026-09').nextAccountLink?.deepLink,
      'aaq://ledger/self-report/2026-09/일반',
    );
  });

  test('🔴 차이가 없는 빠진 계좌 = 지금처럼 열지 않는다 · 링크 0', () {
    audit(open(_before), '연금저축', m: '2026-08', b: '245');
    final _App now = open(_after);
    expect(openDiffs(), 0);
    expect(links(now), isEmpty);
    expect(
      start(now, '연금저축', '2026-08').headline,
      SelfReportTexts.closedUnknownAccount,
    );
  });

  test('🔴 빠진 계좌의 종목 목록 = 원장에 남은 종목 전부(설정 밖 종목이 그 계좌에 남아 있어도 적을 수 있다)', () {
    files.sim.execute(
      'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
      "VALUES ('KR', '229200', 'P0S_A', 10, 1000, '2026-08-03', '2026-08-03T00:00:00Z')",
    );
    audit(open(_before), '연금저축', m: '2026-08', b: '242');
    final _App now = open(_after);
    at(kst(2026, 10, 1, 10, 0));
    audit(
      now,
      '연금저축',
      m: '2026-09',
      b: '0',
      more: const <String, String>{'229200': '10'},
    );
    expect(openDiffs(), 2, reason: '229200 10주가 차이로 남는다');
  });
}
