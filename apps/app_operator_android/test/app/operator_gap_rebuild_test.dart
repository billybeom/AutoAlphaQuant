// 🆕 R407(01 §8 미결 375 ⓐ) — 새 폰 «빈 기간 다시 계산» 조립: 실 SQLite(live) · 실 설정(개시 판) · 가짜 증권사.
//
// 🔵 잡는 것: ① 누르면 설정의 계좌마다 실전 브로커에 갭 창 체결을 묻고 끝을 적는다(화면 = 다음 단계) ② 어긋남 = 복구 행 0 ·
//    위반 글자 · 화면 종목 줄 · 다시 누르면 다시 센다 ③ 조회 실패 = 던진다(끝 0 · 대사 기록 0) ④ 겹쳐 누름 = 한 번
//    ⑤ 조립 없음 = 오류(쓰기 0) · 설정 없음 = 오류.
import 'dart:async';
import 'dart:math' show Random;

import 'package:app_operator_android/app/operator_migration.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/engine/data_job_runners.dart';
import 'package:app_operator_android/engine/gap_rebuild_wiring.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart' show FakeOrderBroker;
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart' show JobCalendars;

import '../engine/support.dart';
import 'kill_cancel_support.dart' show FixedTrusted, killOpsConfig;

const String _dev = 'dev-new';

DailyFillRow _fill(String day, {int qty = 5}) => DailyFillRow(
  orderDate: TradeDate(day),
  odno: '0001',
  isCancelRow: false,
  symbol: '133690',
  side: OrderSide.buy,
  orderQty: qty,
  cumFilledQty: qty,
  cumFilledAmount: Decimal.fromInt(qty * 170000),
  remainingQty: 0,
  orderPrice: Decimal.fromInt(170000),
  orderTime: '093015',
);

void main() {
  tearDownAll(deleteTempDirs);
  late FakeClock clock;
  late LedgerFiles files;
  late Database live;
  late Map<String, FakeOrderBroker> brokers;
  late List<String> asked;
  late String runId;

  setUp(() {
    // 2027-02-10(수) 복원 · 백업 = 02-05(금) → 갭 창 02-05 ~ 02-09.
    clock = FakeClock(kst(2027, 2, 10, 10, 0));
    final dir = tempLedgerDir();
    // 모의 파일 먼저 — 실전 파일만 있는 폴더는 원장 거부(모의를 잃은 것)다.
    files = openFiles(dir, clock);
    writeLiveMode(dir, clock).close();
    live = files.liveIfExists()!;
    writeLiveOpening(live, clock, killOpsConfig);
    live.execute(
      'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at, '
      "entry_decision_id) VALUES ('KR', '133690', 'P0S_B', 10, 170000.0, '2027-02-01', 'x', 'B@2027-02-01')",
    );
    runId =
        SqliteRecoveryJournal(
              live,
              deviceId: _dev,
              trusted: FixedTrusted(clock),
            )
            .start(
              kind: MigrationKind.plan,
              operatingMode: OperatingMode.autoTrade,
              decisionId: 'dec-x1',
              operatorEpoch: 2,
              manifest: BackupManifest(
                sha256: 'a' * 64,
                chainHash: 'b' * 64,
                authoredDate: '2027-02-05',
                schemaVersion: 1,
                hashFormatVersion: 1,
                operatorEpoch: 1,
                writerDeviceId: 'dev-old',
              ),
            )
            .runId!;
    brokers = <String, FakeOrderBroker>{
      'general': FakeOrderBroker(),
      'pension': FakeOrderBroker(),
    };
    asked = <String>[];
  });
  tearDown(() => files.close());

  final JobCalendars calendars = JobCalendars(
    kr: frozenExchangeCalendar(Market.kr),
    us: frozenExchangeCalendar(Market.us),
  );

  OperatorRuntime rt({bool wired = true}) {
    final http.Client net = MockClient(
      (http.Request q) async => throw StateError('망 0'),
    );
    final JobParts parts = JobParts(
      quoteFeed: (RunMode _) async => throw StateError('시세 0'),
      priceFetch: (RunMode _) async => throw StateError('시세 0'),
      fred: FredClient(net),
      ofr: OfrClient(net),
      regimeConfigHash: 'regime',
      liveAccountBroker: (String alias) async {
        asked.add(alias);
        return brokers[alias]!;
      },
    );
    return OperatorRuntime(
      files: files,
      clock: clock,
      trusted: FixedTrusted(clock),
      deviceId: _dev,
      calendars: calendars,
      gapRebuild: wired
          ? (Database db) => operatorGapRebuild(
              db: db,
              deviceId: _dev,
              trusted: FixedTrusted(clock),
              clock: clock,
              calendars: calendars,
              parts: parts,
            )
          : null,
    );
  }

  Future<SafetyActionResult> press(OperatorMigrationActions a) => a.run(
    SafetyActionId.x1RecoveryStep,
    <String, String>{'run_id': runId, 'step': 'GAP_REBUILT'},
  );

  Future<X1RecoveryVm> screen(OperatorRuntime r) =>
      OperatorMigrationRepository(r).watchPlanRecovery().first;

  int count(String table) =>
      live.select('SELECT COUNT(*) AS n FROM $table').single['n'] as int;

  test('🔴 눌러서 끝까지 = 계좌마다 갭 창 체결을 받아 복구 행 · 포지션 · 끝 · 화면 = 다음 단계', () async {
    brokers['pension']!
      ..fills['2027-02-08'] = <DailyFillRow>[]
      ..fills['2027-02-05'] = <DailyFillRow>[_fill('2027-02-05')]
      ..holdings['133690'] = 15;
    final OperatorRuntime r = rt();
    final X1RecoveryVm before = await screen(r);
    expect(before.headline, X1ScreenTexts.gapTurnHeadline);
    expect(before.steps[1].actions.single.args['run_id'], runId);

    final SafetyActionResult res = await press(
      OperatorMigrationActions(r, Random(7)),
    );
    expect((res.level, res.reasonCode), (UiLevel.ok, null));
    expect(asked.toSet(), <String>{'general', 'pension'});
    expect(gapRebuildDoneOf(live, _dev), isTrue);
    expect(
      live
          .select("SELECT quantity FROM positions WHERE symbol = '133690'")
          .single['quantity'],
      15,
    );
    final row = live
        .select('SELECT account, strategy_id, config_hash FROM order_intents')
        .single;
    expect(row['account'], 'pension');
    expect(row['strategy_id'], P0sStrategyIds.sleeveB);
    expect(row['config_hash'], killOpsConfig.configHash);
    expect(brokers['pension']!.submitCount, 0);
    expect((await screen(r)).steps[1].stateLabel, X1ScreenTexts.stateDone);
  });

  test('🔴 증권사 보유와 다름 = 복구 행 0 · 위반 코드 · 화면 종목 줄 · 다시 누르면 다시 센다', () async {
    brokers['pension']!.holdings['133690'] = 12;
    final OperatorRuntime r = rt();
    final OperatorMigrationActions a = OperatorMigrationActions(r, Random(7));
    final SafetyActionResult res = await press(a);
    expect(
      (res.level, res.reasonCode, res.retryable),
      (UiLevel.blocked, X1GapViolationCodes.holdingMismatch, true),
    );
    expect(res.headline, X1ScreenTexts.gapViolationHeadline);
    expect((count('order_intents'), count('executions')), (0, 0));
    expect(gapRebuildDoneOf(live, _dev), isFalse);
    final X1RecoveryVm vm = await screen(r);
    expect(vm.headline, X1ScreenTexts.gapViolationHeadline);
    expect(vm.steps[1].lines, <String>[
      '133690: 다시 계산하면 10주인데 증권사에는 12주가 있습니다',
    ]);
    brokers['pension']!.holdings['133690'] = 10;
    expect((await press(a)).reasonCode, isNull);
    expect(gapRebuildDoneOf(live, _dev), isTrue);
  });

  test('🔴 체결 조회 실패 = 그대로 던진다 · 끝 0 · 대사 기록 0 · 다시 누를 수 있다', () async {
    brokers['pension']!
      ..holdings['133690'] = 10
      ..fillsError = StateError('KIS 끊김');
    final OperatorMigrationActions a = OperatorMigrationActions(
      rt(),
      Random(7),
    );
    await expectLater(press(a), throwsStateError);
    expect(count('reconciliation_log'), 0);
    expect(gapRebuildDoneOf(live, _dev), isFalse);
    brokers['pension']!.fillsError = null;
    expect((await press(a)).reasonCode, isNull);
  });

  test('겹쳐 누름 = 한 번만 돈다(같은 결과)', () async {
    brokers['pension']!.holdings['133690'] = 10;
    int runs = 0;
    final Completer<void> gate = Completer<void>();
    final OperatorRuntime base = rt();
    final OperatorRuntime r = OperatorRuntime(
      files: files,
      clock: clock,
      trusted: FixedTrusted(clock),
      deviceId: _dev,
      calendars: calendars,
      gapRebuild: (Database db) async {
        runs++;
        await gate.future;
        return base.gapRebuild!(db);
      },
    );
    final OperatorMigrationActions a = OperatorMigrationActions(r, Random(7));
    final Future<SafetyActionResult> one = press(a);
    final Future<SafetyActionResult> two = press(a);
    gate.complete();
    expect((await one).reasonCode, isNull);
    expect(await two, await one);
    expect(runs, 1);
  });

  test('조립 없음 · 설정 없음 = 오류(쓰기 0) · 화면 = 막힘 문장 · 동작 0', () async {
    final OperatorRuntime r = rt(wired: false);
    await expectLater(
      press(OperatorMigrationActions(r, Random(7))),
      throwsUnsupportedError,
    );
    final X1RecoveryVm vm = await screen(r);
    expect(vm.steps[1].lines, <String>[X1ScreenTexts.gapBlockedLine]);
    expect(vm.steps[1].actions, isEmpty);
    live.execute('DELETE FROM decision_log');
    await expectLater(
      press(OperatorMigrationActions(rt(), Random(7))),
      throwsStateError,
    );
    expect(gapRebuildDoneOf(live, _dev), isFalse);
    expect(asked, isEmpty);
  });
}
