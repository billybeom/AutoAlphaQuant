// 🆕 미결 495(R393) — `L-4` 입출금 · 분배금 기록 operator 조립(계약 v1.59 · 앱 계약 01 §67) — 실 SQLite(모의 · 실전 원장).
//
// 🔴 폼 = 부작용 0 · 원장이 바뀌면 다시 선다 · 제출 = 원문 → 리스 봉인 → 원장 한 트랜잭션 · 접수증 = 엔진 글자(명령 API 가 다시 낸다) ·
//    운영 방식을 가리지 않는다 · 닫힌 원장은 `operator_command_gate_test.dart` 가 본다.

import 'dart:async';
import 'dart:io' show Directory;
import 'dart:math';

import 'package:app_operator_android/app/operator_command_api.dart';
import 'package:app_operator_android/app/operator_ledger_event.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:core_engine/core_engine.dart'
    show LedgerEventTexts, P0sHumanInputs, P0sStrategyIds;
import 'package:data_sync/data_sync.dart' show P0sHumanDecision;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:ui_journal/journal_draft.dart'
    show journalCommandApiProvider, journalLedgerEventRepositoryProvider;

import '../engine/support.dart';

const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: '일반',
  P0sStrategyIds.sleeveB: '연금저축',
  P0sStrategyIds.sleeveC: '일반',
  P0sStrategyIds.pot: '일반',
};

final P0sHumanDecision _human = P0sHumanDecision(
  inputs: P0sHumanInputs(aSymbol: '379810', accountByStrategy: _accounts),
  accountLabels: const <String, String>{},
  decisionRef: 'test',
);

OperatorView _viewOf(
  Database db, {
  RunMode mode = RunMode.simInternal,
  OperatingMode operating = OperatingMode.autoTrade,
}) => OperatorView(
  db: db,
  flags: FeatureFlags(
    satelliteEnabled: false,
    webViewerEnabled: false,
    calendarEnabled: false,
    runMode: mode,
    operatingMode: operating,
    configHash: 'cfg_test',
  ),
);

/// 개시 — 일반 계좌 1,000만원 · 2026-12-01.
void _openLedger(Database db, {String reason = 'SIM_OPENING_BALANCE'}) =>
    db.execute(
      'INSERT INTO cash_flow (flow_id, trade_date, amount, currency, kind, note, recorded_at, account_alias) '
      "VALUES ('open', '2026-12-01', 10000000, 'KRW', 'DEPOSIT', ?, '2026-12-01T01:00:00.000Z', '일반')",
      <Object?>[reason],
    );

const LedgerEventSubmission _withdrawal = LedgerEventSubmission(
  kind: LedgerEventKind.withdrawal,
  effectiveDate: TradeDate('2026-12-22'),
  accountAlias: '일반',
  amountText: '500,000',
);

Future<void> _until(bool Function() ok) async {
  for (int i = 0; i < 300 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(ok(), isTrue);
}

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late LedgerFiles files;
  late OperatorRuntime rt;
  late OperatorLedgerEvent le;

  OperatorRuntime runtime({P0sHumanDecision? human, String? deviceId}) =>
      OperatorRuntime(
        files: files,
        clock: clock,
        deviceId: deviceId,
        humanDecision: human,
      );

  setUp(() {
    clock = FakeClock(kst(2026, 12, 23, 12, 0));
    files = openFiles(tempLedgerDir(), clock);
    rt = runtime(human: _human, deviceId: 'dev-1');
    rt.view.value = _viewOf(files.sim);
    le = OperatorLedgerEvent(rt, tick: const Duration(hours: 1));
  });
  tearDown(() => files.close());

  int n(Database db, String from) =>
      db.select('SELECT COUNT(*) AS n FROM $from').first['n'] as int;

  int changes(Database db) =>
      db.select('SELECT total_changes() AS n').first['n'] as int;

  group('폼', () {
    test('🔴 개시 전 = 까닭 문장 · 날짜 0 → 개시하면 다시 선다(개시 날까지) · 읽기 = 쓰기 0', () async {
      final int before = changes(files.sim);
      final List<LedgerEventFormVm> seen = <LedgerEventFormVm>[];
      final StreamSubscription<LedgerEventFormVm> sub = le
          .watchLedgerEventForm()
          .listen(seen.add);
      await _until(() => seen.isNotEmpty);
      expect(seen.last.blockedText, LedgerEventTexts.blockedNotOpened);
      expect(seen.last.dates, isEmpty);
      expect(changes(files.sim), before);
      _openLedger(files.sim);
      await _until(() => seen.last.blockedText == null);
      final LedgerEventFormVm vm = seen.last;
      expect(vm.dates.first.date, const TradeDate('2026-12-23'));
      expect(vm.dates.last.date, const TradeDate('2026-12-01'));
      expect(
        <String>[for (final AccountOption a in vm.accounts) a.alias],
        <String>['일반', '연금저축'],
      );
      expect(
        <String>[for (final SymbolOption s in vm.symbols) s.symbol],
        <String>['379810', '133690', '214980', '411060', '0085P0'],
      );
      expect(vm.asOf.observedAt, clock.nowUtc());
      expect(vm.recentEmptyLabel, LedgerEventTexts.recentEmpty);
      await sub.cancel();
    });

    test('🔴 적으면 최근 기록이 선다 · 무효로 하면 그 줄이 무효가 된다(주기 아님 = 원장 바뀜)', () async {
      _openLedger(files.sim);
      final List<LedgerEventFormVm> seen = <LedgerEventFormVm>[];
      final StreamSubscription<LedgerEventFormVm> sub = le
          .watchLedgerEventForm()
          .listen(seen.add);
      await _until(() => seen.isNotEmpty);
      expect(
        le.submit(_withdrawal, random: Random(1)).state,
        CommandState.executed,
      );
      await _until(() => seen.last.recent.isNotEmpty);
      final LedgerEventRow row = seen.last.recent.single;
      expect(row.summaryText, '출금 500,000원');
      expect(row.voidLabel, LedgerEventTexts.voidAction);
      clock.now = kst(2026, 12, 23, 12, 5);
      final CommandReceipt v = le.submit(
        LedgerEventSubmission(kind: row.kind, voidsEventId: row.eventId),
        random: Random(2),
      );
      expect(v.stateLabel, LedgerEventTexts.voidRecorded);
      await _until(() => seen.last.recent.single.statusLabel != null);
      expect(seen.last.recent.single.voidLabel, isNull);
      await sub.cancel();
    });

    test('🔴 전략과 계좌의 짝이 없으면 막는다 · 화면 상태 없음(온보딩 전) = 오류', () async {
      _openLedger(files.sim);
      final OperatorRuntime bare = runtime(deviceId: 'dev-1');
      bare.view.value = _viewOf(files.sim);
      final OperatorLedgerEvent none = OperatorLedgerEvent(bare);
      final LedgerEventFormVm vm = none.formOf(bare.view.value!);
      expect(vm.blockedText, LedgerEventTexts.blockedNoAccounts);
      expect(vm.symbols, isEmpty);
      final CommandReceipt r = none.submit(_withdrawal, random: Random(1));
      expect(r.rejectReasonCode, AdviceRejectCodes.inputInvalid);
      expect(n(files.sim, 'ledger_event'), 0);
      bare.view.value = null;
      await expectLater(
        OperatorLedgerEvent(bare).watchLedgerEventForm(),
        emitsError(isA<StateError>()),
      );
      expect(
        () => none.submit(_withdrawal, random: Random(1)),
        throwsStateError,
      );
    });
  });

  group('제출', () {
    test('🔴 자동매매 화면에서도 적는다 · 현금 한 줄 · 접수증 = 엔진 글자 · 이 기기', () {
      _openLedger(files.sim);
      final CommandReceipt r = le.submit(_withdrawal, random: Random(1));
      expect(
        (r.kind, r.state, r.stateLabel, r.issuedByDeviceId, r.requestedAt),
        (
          CommandKind.ledgerEventRecord,
          CommandState.executed,
          LedgerEventTexts.recorded,
          'dev-1',
          clock.nowUtc(),
        ),
      );
      expect(
        files.sim
            .select(
              'SELECT trade_date, amount, kind, note, account_alias FROM cash_flow '
              "WHERE flow_id <> 'open'",
            )
            .single
            .values,
        <Object?>['2026-12-22', -500000.0, 'WITHDRAWAL', null, '일반'],
      );
      expect(n(files.sim, "command_inbox WHERE state = 'EXECUTED'"), 1);
      rt.view.value = _viewOf(files.sim, operating: OperatingMode.advisory);
      expect(
        le
            .submit(
              _withdrawal.copyWith(amountText: '300,000'),
              random: Random(2),
            )
            .state,
        CommandState.executed,
      );
      expect(n(files.sim, 'ledger_event'), 2);
    });

    test('🔴 원문이 틀리면 원장 · 명령함에 아무것도 남지 않는다', () {
      _openLedger(files.sim);
      final int before = changes(files.sim);
      for (final (LedgerEventSubmission s, String tail)
          in <(LedgerEventSubmission, String)>[
            (
              _withdrawal.copyWith(amountText: ''),
              LedgerEventTexts.amountBlank,
            ),
            (
              _withdrawal.copyWith(effectiveDate: null),
              LedgerEventTexts.dateBlank,
            ),
            (
              _withdrawal.copyWith(accountAlias: '없는 계좌'),
              LedgerEventTexts.accountUnknown,
            ),
          ]) {
        final CommandReceipt r = le.submit(s, random: Random(1));
        expect(r.state, CommandState.rejected, reason: tail);
        expect(r.rejectReasonCode, AdviceRejectCodes.inputInvalid);
        expect(r.stateLabel, '${LedgerEventTexts.refusedHead}$tail');
      }
      expect(changes(files.sim), before);
    });

    test('🔴 실전 · 운영 권한이 봉인된 폰 = 거부 LEASE_EXPIRED · 쓰기 0 → 풀리면 적는다', () {
      final Database live = writeLiveMode(Directory(files.directory), clock);
      addTearDown(live.close);
      _openLedger(live, reason: 'OPENING_BALANCE');
      rt.view.value = _viewOf(live, mode: RunMode.live);
      live.execute(
        'INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) '
        "VALUES ('SUPABASE', NULL, 'SEALED', 3, '2026-12-20T00:00:00.000Z')",
      );
      final int before = changes(live);
      final CommandReceipt r = le.submit(_withdrawal, random: Random(1));
      expect(
        (r.state, r.rejectReasonCode, r.stateLabel),
        (
          CommandState.rejected,
          AdviceRejectCodes.leaseExpired,
          LedgerEventTexts.leaseSealed,
        ),
      );
      expect(changes(live), before);
      live.execute(
        "UPDATE sync_state SET status = 'OK' WHERE target = 'SUPABASE'",
      );
      expect(
        le.submit(_withdrawal, random: Random(2)).state,
        CommandState.executed,
      );
      expect(
        live.select('SELECT lease_epoch FROM command_inbox').single.values,
        <Object?>[3],
        reason: '발행 맥락 = 지금 리스 세대',
      );
      expect(n(files.sim, 'ledger_event'), 0, reason: '화면 상태의 원장에만 쓴다');
    });

    test('🔴 투자 안내(실전) — 그 계좌가 든 종목의 분배금 = 실사를 가리키지 않는다 · 다른 계좌면 가리킨다', () {
      final Database live = writeLiveMode(Directory(files.directory), clock);
      addTearDown(live.close);
      _openLedger(live, reason: 'OPENING_BALANCE');
      live.execute(
        'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
        "VALUES ('KR', '379810', ?, 3, 1000, '2026-12-03', 'x')",
        <Object?>[P0sStrategyIds.sleeveA],
      );
      rt.view.value = _viewOf(
        live,
        mode: RunMode.live,
        operating: OperatingMode.advisory,
      );
      String dist(String account, int seed) => le
          .submit(
            LedgerEventSubmission(
              kind: LedgerEventKind.distribution,
              effectiveDate: const TradeDate('2026-12-22'),
              accountAlias: account,
              symbol: '379810',
              amountText: '1,00$seed',
            ),
            random: Random(seed),
          )
          .stateLabel;
      expect(dist('일반', 1), LedgerEventTexts.recorded);
      expect(dist('연금저축', 2), contains(LedgerEventTexts.driftTail));
    });

    test('🔴 기기 id 없음 = 오류(지어낸 발행자로 적지 않는다)', () {
      _openLedger(files.sim);
      final OperatorRuntime noId = runtime(human: _human);
      noId.view.value = _viewOf(files.sim);
      expect(
        () => OperatorLedgerEvent(noId).submit(_withdrawal, random: Random(1)),
        throwsStateError,
      );
      expect(n(files.sim, 'ledger_event'), 0);
    });
  });

  group('명령 API · 조립', () {
    test('🔴 접수증을 다시 낸다(watchCommand) · 깨어남 0 · 조립이 없으면 구현 없음', () async {
      _openLedger(files.sim);
      int wakes = 0;
      rt.attachWake(() async => wakes++);
      final OperatorCommandApi api = OperatorCommandApi(
        rt,
        random: Random(5),
        ledgerEvent: le,
      );
      final CommandReceipt r = await api.recordLedgerEvent(_withdrawal);
      expect(r.state, CommandState.executed);
      expect(await api.watchCommand(r.commandId).first, r);
      final CommandReceipt bad = await api.recordLedgerEvent(
        _withdrawal.copyWith(amountText: 'x'),
      );
      expect(bad.commandId, isNot(r.commandId));
      expect(await api.watchCommand(bad.commandId).first, bad);
      await Future<void>.delayed(Duration.zero);
      expect(wakes, 0);
      await expectLater(
        OperatorCommandApi(rt).recordLedgerEvent(_withdrawal),
        throwsA(isA<UnsupportedError>()),
      );
    });

    test('🔴 등록부에 본문 · 화면의 저장소와 명령 API = 같은 조립 한 인스턴스', () async {
      expect(
        kOperatorRouteBodies.byPattern.containsKey(AppRoutes.ledgerEvent),
        isTrue,
      );
      _openLedger(files.sim);
      final ProviderContainer c = ProviderContainer(
        overrides: operatorShellOverrides(rt),
      );
      addTearDown(c.dispose);
      expect(
        identical(
          c.read(journalLedgerEventRepositoryProvider),
          c.read(operatorLedgerEventProvider),
        ),
        isTrue,
      );
      final CommandReceipt r = await c
          .read(journalCommandApiProvider)
          .recordLedgerEvent(_withdrawal);
      expect(r.state, CommandState.executed);
    });
  });
}
