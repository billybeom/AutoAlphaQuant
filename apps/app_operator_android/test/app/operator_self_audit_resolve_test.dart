// 🆕 R280 — `M5-13` 원장 실사 해소 게이트 operator 조립(01 §8 미결 226 ⓖ · 계약 v1.37 §46 K318 ~ K321) — 실 SQLite(sim 원장 ·
// 투자 안내 화면 상태).
//
// 🔴 VM = 엔진(플래그 · 카운터 2 · 열린 자가 보고 차이 · 실사 링크 · 보관 · 확정) · 흐름 = 원장 변경 · 주기 · 확정 = 막아 둔다(미결 267) ·
//    해제 = 실사 기록 트랜잭션(대응 계좌 전부 · 발동 뒤 기준일 0오차 · 같은 달 다시 실사 없음) · 수동 해제 0 · 레지스트리 = 본문.

import 'dart:async';
import 'dart:math';

import 'package:app_operator_android/app/operator_pledge.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_self_audit_resolve.dart';
import 'package:app_operator_android/app/operator_self_report.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:core_engine/core_engine.dart'
    show
        P0sHumanInputs,
        P0sStrategyIds,
        SelfAuditResolveTexts,
        SelfReportQuantityDiff,
        SelfReportTexts,
        TrustedClock,
        heldReviewIdOf,
        selfReportDiffRowsOf;
import 'package:data_sync/data_sync.dart'
    show P0sHumanDecision, SqliteSelfAuditResolveSource, SqliteSelfReportSource;
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

import '../engine/support.dart';

class _Trusted implements TrustedClock {
  _Trusted(this.at);
  DateTime? at;
  @override
  DateTime? trustedNowUtc() => at;
}

const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: '일반',
  P0sStrategyIds.sleeveB: '연금저축',
  P0sStrategyIds.sleeveC: '일반',
  P0sStrategyIds.pot: '연금저축',
};

OperatorView _viewOf(Database db, OperatingMode mode) => OperatorView(
  db: db,
  flags: FeatureFlags(
    satelliteEnabled: false,
    webViewerEnabled: false,
    calendarEnabled: false,
    runMode: RunMode.simInternal,
    operatingMode: mode,
    configHash: 'cfg_test',
  ),
);

SelfReportSubmission _sub(
  String alias, {
  String b = '245',
  String m = '2026-08',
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
    ],
    cashKrwText: '1,000,000',
    accountAlias: alias,
  ),
  declaredComplete: true,
);

Future<void> until(bool Function() ok) async {
  for (int i = 0; i < 300 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(ok(), isTrue);
}

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late LedgerFiles files;
  late _Trusted trusted;
  late OperatorRuntime rt;
  late OperatorSelfAuditResolveRepository repo;
  late OperatorSelfReport sr;

  setUp(() {
    clock = FakeClock(kst(2026, 9, 2, 10, 0));
    files = openFiles(tempLedgerDir(), clock);
    trusted = _Trusted(kst(2026, 9, 2, 10, 0));
    rt = OperatorRuntime(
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
    rt.view.value = _viewOf(files.sim, OperatingMode.advisory);
    sr = OperatorSelfReport(
      rt,
      hasBody: (String _) => true,
      tick: const Duration(milliseconds: 20),
    );
    repo = OperatorSelfAuditResolveRepository(
      rt,
      selfReportSessions: sr.sessions,
      tick: const Duration(milliseconds: 20),
    );
    files.sim.execute(
      'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
      "VALUES ('KR', '133690', 'P0S_B', 245, 1000, '2026-08-03', '2026-08-03T00:00:00Z')",
    );
  });
  tearDown(() {
    sr.sessions.dispose();
    files.close();
  });

  void flag(String id, String setAt) => files.sim.execute(
    'INSERT INTO trading_block (flag_id, set_at, reason) VALUES (?, ?, ?)',
    <Object?>[id, setAt, 'test'],
  );

  void held(String id, String at) => files.sim.execute(
    'INSERT INTO command_inbox(command_id, kind, ingested_at, state, state_label, reject_reason_code, '
    "decision_id, run_mode, operating_mode, lease_epoch, payload_digest) VALUES (?, 'SELF_REPORT_BALANCE', ?, "
    "'HELD_FOR_INTEGRITY', '보류됨', NULL, NULL, 'SIM_INTERNAL', 'ADVISORY', 0, 'd')",
    <Object?>[id, at],
  );

  String? unverified() =>
      SqliteSelfAuditResolveSource(files.sim)
          .unverifiedSetAt()
          ?.toIso8601String();

  test('🔴 해소할 것 없음 = OK · 카운터 2(투자 안내 · 신뢰 시각) · 빈 문장 둘 · 확정 0', () {
    final SelfAuditResolveVm v = repo.resolveOf(rt.view.value!);
    expect(v.level, UiLevel.ok);
    expect(v.headline, SelfAuditResolveTexts.headlineClear);
    expect(v.flagLine, SelfAuditResolveTexts.flagNone);
    expect(v.counterLines, <String>[
      '기록하지 않은 안내: 0거래일',
      '잔고 점검 간격: 아직 잔고 점검 기록이 없습니다',
    ]);
    expect(v.diffsEmptyLabel, SelfAuditResolveTexts.diffsEmpty);
    expect(v.heldEmptyLabel, SelfAuditResolveTexts.heldEmpty);
    expect(v.confirmHeld, isNull);
    expect(v.auditLinks, isEmpty);
    trusted.at = null;
    expect(repo.resolveOf(rt.view.value!).counterLines, <String>[
      SelfAuditResolveTexts.unprocessedUnknown,
      SelfAuditResolveTexts.auditGapUnknown,
    ]);
    rt.view.value = _viewOf(files.sim, OperatingMode.autoTrade);
    expect(repo.resolveOf(rt.view.value!).counterLines, isEmpty);
  });

  Map<String, String> args(String alias, [String m = '2026-08']) =>
      <String, String>{'yyyy_mm': m, 'account_alias': alias};

  int count(String sql) => files.sim.select(sql).first.columnAt(0) as int;

  test(
    '🔴 실사 차이 → 행(다음 실사로 해소 · 실사 결과 보기 = 그 달 그 계좌 L-3) · 흐름이 다시 낸다',
    () async {
      final List<SelfAuditResolveVm> seen = <SelfAuditResolveVm>[];
      final StreamSubscription<SelfAuditResolveVm> sub = repo
          .watchResolve()
          .listen(seen.add);
      await until(() => seen.isNotEmpty);
      sr.start('a1', args('연금저축'));
      expect(
        sr.submit(_sub('연금저축', b: '242'), random: Random(1)).state,
        CommandState.executed,
      );
      await until(() => seen.last.diffs.isNotEmpty);
      final LedgerDiffRow r = seen.last.diffs.single;
      expect(seen.last.headline, '직접 보고한 잔고 차이 1건 · 다음 점검에서 맞으면 해결됩니다');
      expect(r.routeLabel, '다음 잔고 점검으로 해결');
      expect(
        r.actionLink,
        const LinkAction(
          label: '잔고 점검 결과 보기',
          deepLink: 'aaq://ledger/self-report/2026-08/연금저축',
        ),
      );
      expect(seen.last.counterLines.last, '잔고 점검 간격: 연금저축 계좌 마지막 잔고 점검 뒤 2일');
      await sub.cancel();
    },
  );

  test('🔴 앵커링 — 결과가 원장 수량을 보여 준 뒤 그 숫자를 베껴 같은 달을 다시 제출해도 = 세션 안 열림 · 쓰기 0 · 차이 · 플래그 그대로 → 다음 달 0오차로만 풀린다', () {
    files.sim.execute(
      'INSERT INTO trading_block (flag_id, set_at, reason) VALUES (?, ?, ?)',
      <Object?>[
        FlagIds.adviceLedgerUnverified,
        '2026-08-20T01:00:00.000Z',
        'test',
      ],
    );
    SelfAuditResolveVm v() => repo.resolveOf(rt.view.value!);
    expect(v().level, UiLevel.act);
    expect(v().headline, SelfAuditResolveTexts.headlineFlag);
    expect(v().flagLine, '08-20부터 장부가 확인되지 않은 상태입니다. 매도와 방어 자산 안내는 그대로 보냅니다.');
    expect(v().auditLinks.map((LinkAction l) => l.deepLink), <String>[
      'aaq://ledger/self-report/2026-08/일반',
      'aaq://ledger/self-report/2026-08/연금저축',
    ]);
    sr.start('a1', args('일반'));
    sr.submit(_sub('일반', b: '0'), random: Random(1));
    expect(unverified(), isNotNull, reason: '연금저축 아직');
    sr.start('a2', args('연금저축'));
    sr.submit(_sub('연금저축', b: '242'), random: Random(2));
    expect(unverified(), isNotNull, reason: '0오차 아님');
    final SelfReportResult shown = sr
        .sessionOf(rt.view.value!, '2026-08', '연금저축')
        .result!;
    expect(shown.diffs.single.deltaLabel, contains('장부 245'));
    expect(shown.resolveLink?.deepLink, AppRoutes.m5SelfAuditResolve);

    // 보여 준 원장 수량(245)을 베껴 다시 — 받지 않는다.
    expect(
      sr.start('a3', args('연금저축')).headline,
      SelfReportTexts.alreadyAudited,
    );
    expect(sr.sessions.anyOpen(), isFalse);
    expect(
      sr.submit(_sub('연금저축'), random: Random(3)).rejectReasonCode,
      'SELF_REPORT_OUTSIDE_SESSION',
    );
    expect(count('SELECT COUNT(*) FROM self_report_balance'), 2);
    expect(count("SELECT COUNT(*) FROM ledger_diff WHERE status = 'OPEN'"), 1);
    expect(unverified(), isNotNull);
    // 실사 링크 = 이미 마친 8월이 아니라 다음 달.
    expect(v().auditLinks, const <LinkAction>[
      LinkAction(
        label: '연금저축 계좌 잔고 점검 하기',
        deepLink: 'aaq://ledger/self-report/2026-09/연금저축',
      ),
    ]);

    clock.now = kst(2026, 10, 1, 10, 0);
    trusted.at = kst(2026, 10, 1, 10, 0);
    sr.start('a4', args('연금저축', '2026-09'));
    expect(
      sr.submit(_sub('연금저축', m: '2026-09'), random: Random(4)).state,
      CommandState.executed,
    );
    expect(unverified(), isNull);
    expect(count("SELECT COUNT(*) FROM ledger_diff WHERE status = 'OPEN'"), 0);
    expect(v().flagLine, SelfAuditResolveTexts.flagNone);
    expect(v().level, UiLevel.ok);
  });

  test('🔴 보관 일괄 확정 = 막아 둔다(미결 267) — 확정 버튼 0 · 막힘 문장 · 동작 = 거부 차례 뒤 HELD_REVIEW_NOT_REPLAYABLE · 생체를 묻지 않음 · 어느 갈래도 쓰기 0 · 깨어남 0', () async {
    expect(kHeldConfirmReady, isFalse);
    held('cmd_1', '2026-09-02T01:14:00.000Z');
    flag(FlagIds.ledgerIntegrity, '2026-09-02T00:00:00.000Z');
    SelfAuditResolveVm v = repo.resolveOf(rt.view.value!);
    expect(v.headline, '보관된 요청 1건: 장부 점검 중');
    expect(v.confirmHeld, isNull);
    expect(v.heldBlockedText, SelfAuditResolveTexts.heldBlocked);
    expect(v.heldCommands.single.kindLabel, '정기 잔고 점검 제출');
    expect(v.heldCommands.single.receivedAtText, '2026-09-02 10:14 접수');
    int wakes = 0;
    rt.attachWake(() async => wakes++);
    final OperatorSafetyActions actions = OperatorSafetyActions(
      rt,
      random: Random(7),
    );
    final String id = heldReviewIdOf(
      SqliteSelfAuditResolveSource(files.sim).heldCommands(),
    )!;
    Future<String?> code(Map<String, String> a) async => (await actions.run(
      SafetyActionId.heldCommandsConfirm,
      args: a,
    )).reasonCode;
    final Map<String, String> good = <String, String>{'review_id': id};
    final String rows = files.sim
        .select('SELECT * FROM command_inbox')
        .toString();
    expect(await code(good), HeldReviewResultCodes.integrityActive);
    files.sim.execute(
      "UPDATE trading_block SET cleared_at = '2026-09-02T01:20:00.000Z' WHERE flag_id = ?",
      <Object?>[FlagIds.ledgerIntegrity],
    );
    v = repo.resolveOf(rt.view.value!);
    expect(v.confirmHeld, isNull);
    expect(v.heldBlockedText, SelfAuditResolveTexts.heldNotReady);
    expect(v.headline, '보관된 요청 1건: 아직 확정할 수 없습니다');
    expect(
      await code(const <String, String>{'review_id': '전부 확정'}),
      HeldReviewResultCodes.argsInvalid,
    );
    expect(
      await code(const <String, String>{'review_id': 'hr_000000000000'}),
      HeldReviewResultCodes.stale,
    );
    final SafetyActionResult r = await actions.run(
      SafetyActionId.heldCommandsConfirm,
      args: good,
    );
    expect(
      (r.id, r.level, r.reasonCode, r.retryable, r.headline),
      (
        SafetyActionId.heldCommandsConfirm,
        UiLevel.blocked,
        'HELD_REVIEW_NOT_REPLAYABLE',
        false,
        SelfAuditResolveTexts.notReplayable,
      ),
    );
    expect(await actions.watch(r.actionRunId).single, r);
    await Future<void>.delayed(Duration.zero);
    expect(wakes, 0);
    expect(
      files.sim.select('SELECT * FROM command_inbox').toString(),
      rows,
      reason: '보관 행 그대로',
    );
    expect(repo.resolveOf(rt.view.value!).heldCommands, hasLength(1));
  });

  test('🔴 R291 F5 — 0오차 뒤의 실사가 차이를 남기면 플래그 그대로 · 실사 링크 = 그 계좌의 다음 달 · 그 달 0오차에서 내린다', () {
    flag(FlagIds.adviceLedgerUnverified, '2026-08-20T01:00:00.000Z');
    SelfAuditResolveVm v() => repo.resolveOf(rt.view.value!);
    int seed = 10;
    void audit(String alias, String m, String b) {
      sr.start('r$seed', args(alias, m));
      expect(
        sr
            .submit(
              _sub(alias, b: b, m: m),
              random: Random(seed++),
            )
            .state,
        CommandState.executed,
      );
    }

    audit('일반', '2026-08', '0');
    audit('연금저축', '2026-08', '242');
    clock.now = kst(2026, 10, 1, 10, 0);
    trusted.at = kst(2026, 10, 1, 10, 0);
    audit('일반', '2026-09', '5');
    audit('연금저축', '2026-09', '245');
    expect(unverified(), isNotNull, reason: '일반 9월 실사 = 차이');
    expect(v().headline, SelfAuditResolveTexts.headlineFlag);
    expect(v().diffs.single.deltaLabel, '133690 수량 +5주 (장부 0 / 자가 보고 5)');
    expect(v().auditLinks, const <LinkAction>[
      LinkAction(
        label: '일반 계좌 잔고 점검 하기',
        deepLink: 'aaq://ledger/self-report/2026-10/일반',
      ),
    ]);
    clock.now = kst(2026, 11, 2, 10, 0);
    trusted.at = kst(2026, 11, 2, 10, 0);
    audit('일반', '2026-10', '0');
    expect(unverified(), isNull);
    expect(count("SELECT COUNT(*) FROM ledger_diff WHERE status = 'OPEN'"), 0);
    expect(v().level, UiLevel.ok);
  });

  test('🔴 R291 — 마지막 실사가 0오차여도 늦게 낸 옛 달의 열린 차이가 남은 계좌 = 실사 링크가 선다(다음 달)', () {
    flag(FlagIds.adviceLedgerUnverified, '2026-08-20T01:00:00.000Z');
    SelfAuditResolveVm v() => repo.resolveOf(rt.view.value!);
    sr.start('s1', args('일반', '2026-08'));
    sr.submit(_sub('일반', b: '0'), random: Random(21));
    List<String> links() =>
        v().auditLinks.map((LinkAction l) => l.deepLink).toList();
    expect(links(), <String>['aaq://ledger/self-report/2026-08/연금저축']);
    // 🔴 R317 — 지난 달은 화면으로 낼 수 없다(미결 280) → 이 규칙 앞의 원장을 흉내 낸다(기록 함수를 바로 부름).
    expect(sr.start('s2', args('일반', '2026-07')).level, UiLevel.blocked);
    const TradeDate jul = TradeDate('2026-07-31');
    SqliteSelfReportSource(files.sim, clock: clock).record(
      wire: SelfReportBalance(
        asOfTradeDate: jul,
        purpose: SelfReportPurpose.periodicAudit,
        sessionStartedAt: kst(2026, 9, 2, 10, 0),
        lines: const <SelfReportLine>[
          SelfReportLine(symbol: '133690', symbolLabel: '133690', quantity: 5),
        ],
        cashKrw: Decimal.fromInt(1000000),
        accountAlias: '일반',
        declaredComplete: true,
        context: const CommandContext(
          runMode: RunMode.simInternal,
          operatingMode: OperatingMode.advisory,
          leaseEpoch: 0,
          deviceId: 'dev-op-1',
        ),
      ),
      commandId: 'cmd-old-month',
      deviceId: 'dev-op-1',
      reportedAtUtc: kst(2026, 9, 2, 10, 0),
      diffs: selfReportDiffRowsOf(
        asOf: jul,
        alias: '일반',
        diffs: const <SelfReportQuantityDiff>[
          SelfReportQuantityDiff(symbol: '133690', ledger: 0, reported: 5),
        ],
      ),
      cashCheck: SelfReportCashCheck.noTolerance,
      cashToleranceKrw: null,
      stateLabel: SelfReportTexts.executed,
      runMode: RunMode.simInternal,
      operatingMode: OperatingMode.advisory,
      leaseEpoch: 0,
      accounts: const <String>['일반', '연금저축'],
    );
    expect(v().diffs, hasLength(1));
    expect(links(), <String>[
      'aaq://ledger/self-report/2026-09/일반',
      'aaq://ledger/self-report/2026-08/연금저축',
    ]);
    sr.start('s3', args('연금저축', '2026-08'));
    sr.submit(_sub('연금저축', b: '245'), random: Random(23));
    expect(unverified(), isNotNull, reason: '일반 7월 차이가 열려 있다');
    expect(links(), <String>['aaq://ledger/self-report/2026-09/일반']);
  });

  test('🔴 R302 F13 — 발동 앞에 낸 같은 날 기준일 실사는 세지 않는다 · 실사 링크 = 그 계좌의 다음 달 · 그 달 0오차에서 내린다', () {
    SelfAuditResolveVm v() => repo.resolveOf(rt.view.value!);
    List<String> links() =>
        v().auditLinks.map((LinkAction l) => l.deepLink).toList();
    int seed = 40;
    void audit(String alias, String m, String b, DateTime at) {
      clock.now = at;
      trusted.at = at;
      sr.start('f$seed', args(alias, m));
      expect(
        sr
            .submit(
              _sub(alias, b: b, m: m),
              random: Random(seed++),
            )
            .state,
        CommandState.executed,
      );
    }

    // 08-31(월) 18:10 일반 0오차(L-3 는 기준일 18시부터 열린다) → 18:30 엔진 일정(`daily_data`)이 플래그를 세운다.
    audit('일반', '2026-08', '0', kst(2026, 8, 31, 18, 10));
    flag(FlagIds.adviceLedgerUnverified, '2026-08-31T09:30:00.000Z');
    expect(v().headline, SelfAuditResolveTexts.headlineFlag);
    expect(links(), <String>[
      'aaq://ledger/self-report/2026-09/일반',
      'aaq://ledger/self-report/2026-08/연금저축',
    ]);
    audit('연금저축', '2026-08', '245', kst(2026, 8, 31, 21, 0));
    expect(unverified(), isNotNull, reason: '일반 8월 실사 = 발동 앞에 냄');
    expect(links(), <String>['aaq://ledger/self-report/2026-09/일반']);
    audit('일반', '2026-09', '0', kst(2026, 10, 1, 10, 0));
    expect(unverified(), isNull);
    expect(v().flagLine, SelfAuditResolveTexts.flagNone);
    expect(links(), isEmpty);
    expect(v().level, UiLevel.ok);
  });

  test('🔴 R317 — 해제에 필요한 달이 이미 닫혔으면 실사 링크 = 지금 낼 수 있는 달(막다른 길 0 · 280) · 그 0오차로 내린다', () {
    flag(FlagIds.adviceLedgerUnverified, '2026-08-20T01:00:00.000Z');
    SelfAuditResolveVm v() => repo.resolveOf(rt.view.value!);
    List<String> links() =>
        v().auditLinks.map((LinkAction l) => l.deepLink).toList();
    void at(DateTime t) {
      clock.now = t;
      trusted.at = t;
    }

    List<String> both(String m) => <String>[
      'aaq://ledger/self-report/$m/일반',
      'aaq://ledger/self-report/$m/연금저축',
    ];
    at(kst(2026, 9, 30, 17, 59));
    expect(links(), both('2026-08'));
    at(kst(2026, 9, 30, 18, 0));
    expect(links(), both('2026-09'));
    trusted.at = null;
    expect(links(), both('2026-08'), reason: '신뢰 시각 모름 = 해제에 필요한 첫 달 그대로');
    at(kst(2026, 12, 1, 10, 0));
    expect(links(), both('2026-11'));
    // 링크가 가리키는 달 = 실제로 열리는 달.
    for (final (int, String, String) c in <(int, String, String)>[
      (1, '일반', '0'),
      (2, '연금저축', '245'),
    ]) {
      expect(
        sr.start('g${c.$1}', args(c.$2, '2026-11')).level,
        UiLevel.ok,
        reason: c.$2,
      );
      expect(
        sr
            .submit(
              _sub(c.$2, b: c.$3, m: '2026-11'),
              random: Random(60 + c.$1),
            )
            .state,
        CommandState.executed,
      );
    }
    expect(unverified(), isNull);
    expect(links(), isEmpty);
  });

  test('🔴 레지스트리 = M5-13 본문(뒤집은 단언 R234 · R237 Q1) · 화면 상태 없음 = 오류', () async {
    expect(
      kOperatorRouteBodies.byPattern.containsKey(AppRoutes.m5SelfAuditResolve),
      isTrue,
    );
    rt.view.value = null;
    await expectLater(repo.watchResolve().first, throwsStateError);
    await expectLater(
      OperatorSafetyActions(rt, random: Random(1)).run(
        SafetyActionId.heldCommandsConfirm,
        args: const <String, String>{'review_id': 'hr_000000000000'},
      ),
      throwsStateError,
    );
  });
}
