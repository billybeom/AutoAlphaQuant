// 🆕 R407(01 §8 미결 375 ⓐ) — 새 폰 «빈 기간 다시 계산» 조립: 실 SQLite(live) · 실 설정(개시 판) · 가짜 증권사.
//
// 🔵 잡는 것: ① 누르면 설정의 계좌마다 실전 브로커에 갭 창 체결을 묻고 끝을 적는다(화면 = 다음 단계) ② 어긋남 = 복구 행 0 ·
//    위반 글자 · 화면 종목 줄 · 다시 누르면 다시 센다 ③ 조회 실패 = 던진다(끝 0 · 대사 기록 0) ④ 겹쳐 누름 = 한 번
//    ⑤ 조립 없음 = 오류(쓰기 0) · 설정 없음 = 오류.
// 🆕 R412(미결 531) — ⑥ 이 폰 금고에 없는 실전 키 = 화면이 어느 키인지 말하고 키 화면 링크를 준다 · 키를 넣자마자(1분 주기 전에) 이어진다 ·
//    금고를 못 읽음 = 막지 않는다(없다고 지어내지 않는다) · 다시 계산을 끝낸 뒤 = 보지 않는다 ⑦ 셸 = 키 저장이 그 신호를 울린다.
import 'dart:async';
import 'dart:math' show Random;

import 'package:app_operator_android/app/operator_migration.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_settings_actions.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/engine/data_job_runners.dart';
import 'package:app_operator_android/engine/gap_rebuild_wiring.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:broker_gateway/broker_gateway.dart'
    show
        KisCredentialSlots,
        KisCredentials,
        KisEnvironment,
        KisKeySet,
        storeKisCredentials;
import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart'
    show FakeOrderBroker, MemorySecretVault;
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart' show JobCalendars;

import '../engine/support.dart';
import 'kill_cancel_support.dart' show FixedTrusted, killOpsConfig;

const String _dev = 'dev-new';

/// 읽을 때마다 던지는 금고(잠긴 폰).
class _LockedVault extends MemorySecretVault {
  int reads = 0;
  @override
  Future<String?> read(SecretId id) async {
    reads++;
    throw const SecretVaultError('잠김');
  }
}

Future<void> _putKey(SecretVault vault, KisKeySet set, String product) =>
    storeKisCredentials(
      vault,
      set,
      KisCredentials(
        environment: KisEnvironment.live,
        appKey: 'PS${'A' * 34}',
        appSecret: 'S' * 180,
        accountNo: '1' * 8,
        productCode: product,
      ),
    );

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

  OperatorRuntime rt({bool wired = true, SecretVault? vault}) {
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
      vault: vault,
      kisHttp: vault == null ? null : net,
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

  group('🔴 531 — 이 폰에 없는 증권사 키', () {
    test(
      '어느 키인지 말한다 · 단계 버튼 0 · 키 화면 링크 · 넣자마자 남은 것만 · 다 넣으면 버튼이 돌아온다',
      () async {
        final MemorySecretVault vault = MemorySecretVault();
        final OperatorRuntime r = rt(vault: vault);
        final StreamIterator<X1RecoveryVm> it = StreamIterator<X1RecoveryVm>(
          OperatorMigrationRepository(r).watchPlanRecovery(),
        );
        addTearDown(it.cancel);
        Future<X1RecoveryVm> until(bool Function(X1RecoveryVm v) ok) async {
          while (await it.moveNext().timeout(const Duration(seconds: 5))) {
            if (ok(it.current)) return it.current;
          }
          throw TestFailure('화면이 끝났다');
        }

        // 설정의 계좌 = 위탁 · 연금저축(ISA 는 이 설정이 쓰지 않는다).
        final X1RecoveryVm none = await until(
          (X1RecoveryVm v) => v.headline == X1ScreenTexts.gapKeysHeadline,
        );
        expect(
          none.steps[1].lines.first,
          X1ScreenTexts.gapKeysLine(const <String>{'KIS_LIVE', 'KIS_PENSION'}),
        );
        expect(none.steps[1].actions, isEmpty);
        expect(none.keysLink?.deepLink, AppRoutes.settingsCredentials);

        await _putKey(vault, KisKeySet.live, '01');
        r.kisKeysStored.value++;
        final X1RecoveryVm one = await until(
          (X1RecoveryVm v) =>
              v.steps[1].lines.first != none.steps[1].lines.first,
        );
        expect(
          one.steps[1].lines.first,
          X1ScreenTexts.gapKeysLine(const <String>{'KIS_PENSION'}),
        );

        await _putKey(vault, KisKeySet.pension, '22');
        r.kisKeysStored.value++;
        final X1RecoveryVm all = await until(
          (X1RecoveryVm v) => v.steps[1].actions.isNotEmpty,
        );
        expect(all.headline, X1ScreenTexts.gapTurnHeadline);
        expect(all.keysLink, isNotNull);
      },
    );

    test('칸 하나가 비면 그 키는 없는 것이다', () async {
      final MemorySecretVault vault = MemorySecretVault();
      await _putKey(vault, KisKeySet.live, '01');
      await _putKey(vault, KisKeySet.pension, '22');
      await vault.delete(KisCredentialSlots.of(KisKeySet.pension).appSecret);
      final OperatorRuntime r = rt(vault: vault);
      final X1RecoveryVm vm = await OperatorMigrationRepository(r)
          .watchPlanRecovery()
          .firstWhere(
            (X1RecoveryVm v) => v.headline == X1ScreenTexts.gapKeysHeadline,
          )
          .timeout(const Duration(seconds: 5));
      expect(
        vm.steps[1].lines.first,
        X1ScreenTexts.gapKeysLine(const <String>{'KIS_PENSION'}),
      );
    });

    test('🔴 금고를 못 읽음 = 막지 않는다(버튼 · 링크 그대로)', () async {
      final _LockedVault vault = _LockedVault();
      final OperatorRuntime r = rt(vault: vault);
      final List<X1RecoveryVm> seen = <X1RecoveryVm>[];
      final StreamSubscription<X1RecoveryVm> sub = OperatorMigrationRepository(
        r,
      ).watchPlanRecovery().listen(seen.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(vault.reads, greaterThan(0));
      expect(seen, hasLength(1));
      expect(seen.single.steps[1].actions, hasLength(1));
      expect(seen.single.keysLink, isNotNull);
    });

    test('다시 계산을 끝낸 뒤 = 금고를 보지 않는다(앞에서 센 것도 비운다)', () async {
      brokers['pension']!.holdings['133690'] = 10;
      await press(OperatorMigrationActions(rt(), Random(7)));
      final _LockedVault vault = _LockedVault();
      final OperatorRuntime r = rt(vault: vault);
      r.x1KeysMissing.value = const <String>{'KIS_ISA'};
      final StreamSubscription<X1RecoveryVm> sub = OperatorMigrationRepository(
        r,
      ).watchPlanRecovery().listen((_) {});
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(vault.reads, 0);
      expect(r.x1KeysMissing.value, isEmpty);
    });

    test('🔴 셸 배선 — 키 저장이 복구 화면을 깨우는 신호를 울린다', () {
      final OperatorRuntime r = rt(vault: MemorySecretVault());
      final ProviderContainer c = ProviderContainer(
        overrides: operatorShellOverrides(r),
      );
      addTearDown(c.dispose);
      final OperatorSettingsActions a =
          c.read(operatorSettingsActionsProvider)! as OperatorSettingsActions;
      a.keysStored!();
      expect(r.kisKeysStored.value, 1);
    });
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
