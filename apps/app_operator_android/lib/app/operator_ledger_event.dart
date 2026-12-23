// 🆕 미결 495(R393) — `L-4` 입출금 · 분배금 기록 operator 조립(계약 v1.59 · 앱 계약 01 §19 · §67 · 엔진 = core `ops/ledger_event.dart` ·
// 원장 = data_sync `SqliteLedgerEventStore`).
//
// 🔴 폼 = 부작용 0(계좌 = 전략 ↔ 계좌 짝 · 종목 = 정기 실사와 같은 목록 · 날짜 = 거래일 달력 · 최근 기록 = 원장).
// 🔴 제출 차례 = 화면 상태 · 기기 id → 원문(파싱 실패 = 쓰기 0) → 리스 봉인(쓰기 0) → 저장소 한 트랜잭션(무결성 · 판정 · 기록).
//    접수증 글자 · 사유 코드 = 엔진. 운영 방식(투자 안내 · 자동매매)을 가리지 않는다 — 출금 · 분배금은 어느 방식에서나 생긴다.
// 🔴 깨어남 0 — 현금은 주문 직전 · 마감 평가 때 원장에서 다시 읽는다(화면 상태 · FGS 줄에 바뀌는 것이 없다).

import 'dart:math';

import 'package:core_engine/core_engine.dart'
    show
        LedgerEventCommand,
        LedgerEventTexts,
        LedgerEventWireReady,
        LedgerEventWireRefused,
        LedgerEventWireResult,
        P0sOpsConfig,
        SimOpeningCommand,
        kLedgerEventRecentLimit,
        kP0sMappedStrategies,
        ledgerEventFormVmOf,
        ledgerEventWireOf,
        selfReportAccountsOf,
        selfReportSymbolsOf;
import 'package:data_sync/data_sync.dart'
    show
        OpsConfigRead,
        OpsConfigReady,
        P0sHumanDecision,
        SqliteLeaseGate,
        SqliteLedgerEventStore,
        SqliteSelfReportSource,
        currentP0sOpsConfig,
        watchLedgerQuery;
import 'package:domain_contracts/domain_contracts.dart'
    show
        AdviceRejectCodes,
        CommandContext,
        CommandReceipt,
        CommandState,
        LedgerEventFormVm,
        LedgerEventRepository,
        LedgerEventSubmission,
        SymbolOption;

import 'operator_runtime.dart';
import 'operator_view.dart';
import 'view_stream.dart';

/// `L-4` 입출금 · 분배금 기록 — 폼 흐름 · 제출.
class OperatorLedgerEvent implements LedgerEventRepository {
  /// 만든다 — [tick] = 다시 읽는 주기(날이 바뀌면 고를 수 있는 날짜가 바뀐다).
  OperatorLedgerEvent(this._rt, {this.tick = const Duration(minutes: 1)});

  final OperatorRuntime _rt;

  /// 다시 읽는 주기.
  final Duration tick;

  Map<String, String> _accounts() =>
      _rt.humanDecision?.inputs.accountByStrategy ?? const <String, String>{};

  SqliteLedgerEventStore _store(OperatorView v) => SqliteLedgerEventStore(
    v.db,
    mode: v.flags.runMode,
    clock: _rt.clock,
    kr: _rt.calendars.kr,
  );

  /// 종목 = 정기 실사와 같은 목록(설정 종목 + 원장에 남은 종목 — 계좌를 고르기 전이라 모든 전략).
  List<SymbolOption> _symbols(OperatorView v) {
    final P0sHumanDecision? human = _rt.humanDecision;
    return human == null
        ? const <SymbolOption>[]
        : selfReportSymbolsOf(
            P0sOpsConfig.of(human.inputs),
            held: SqliteSelfReportSource(
              v.db,
              clock: _rt.clock,
            ).heldSleeves(kP0sMappedStrategies),
          );
  }

  /// 폼(지금) — 부작용 0.
  LedgerEventFormVm formOf(OperatorView v) {
    final SqliteLedgerEventStore store = _store(v);
    return ledgerEventFormVmOf(
      accounts: selfReportAccountsOf(_accounts()),
      symbols: _symbols(v),
      openedOn: store.openedOn(),
      kr: _rt.calendars.kr,
      nowUtc: _rt.clock.nowUtc(),
      events: store.recent(limit: kLedgerEventRecentLimit),
    );
  }

  @override
  Stream<LedgerEventFormVm> watchLedgerEventForm() =>
      followView<LedgerEventFormVm>(
        view: _rt.view,
        changes: (OperatorView v) => watchLedgerQuery<LedgerEventFormVm>(
          v.db,
          SqliteLedgerEventStore.watchedTables,
          () => formOf(v),
        ),
        now: formOf,
        tick: tick,
        noView: () => StateError('입출금 기록: 화면 상태 없음(온보딩 전)'),
      );

  /// 제출 — 접수증을 돌려준다.
  CommandReceipt submit(LedgerEventSubmission s, {required Random random}) {
    final OperatorView? v = _rt.view.value;
    if (v == null) throw StateError('입출금 기록: 화면 상태 없음(온보딩 전)');
    final String? deviceId = _rt.deviceId;
    if (deviceId == null) throw StateError('입출금 기록: 기기 id 없음');
    // id · 난수표 = 다른 명령과 같은 발급기.
    final SimOpeningCommand issued = SimOpeningCommand.issue(
      deviceId: deviceId,
      nowUtc: _rt.clock.nowUtc(),
      random: random,
    );
    LedgerEventCommand command([LedgerEventWireReady? w]) => LedgerEventCommand(
      commandId: issued.commandId,
      nonce: issued.nonce,
      issuedByDeviceId: deviceId,
      requestedAt: issued.requestedAt,
      record: w?.wire,
    );
    final SqliteLedgerEventStore store = _store(v);
    final SqliteLeaseGate lease = SqliteLeaseGate(
      v.db,
      mode: v.flags.runMode,
      clock: _rt.clock,
    );
    final String? voids = s.voidsEventId;
    final LedgerEventWireResult w = ledgerEventWireOf(
      s,
      accounts: selfReportAccountsOf(_accounts()),
      context: CommandContext(
        runMode: v.flags.runMode,
        operatingMode: v.flags.operatingMode,
        leaseEpoch: lease.epoch(),
        deviceId: deviceId,
      ),
      voidTarget: voids == null ? null : store.originalOf(voids),
    );
    switch (w) {
      case LedgerEventWireRefused():
        return command().receipt(
          state: CommandState.rejected,
          stateLabel: w.stateLabel,
          rejectCode: w.code,
        );
      case LedgerEventWireReady():
        if (lease.sealed()) {
          return command(w).receipt(
            state: CommandState.rejected,
            stateLabel: LedgerEventTexts.leaseSealed,
            rejectCode: AdviceRejectCodes.leaseExpired,
          );
        }
        final OpsConfigRead cfg = currentP0sOpsConfig(v.db, v.flags.runMode);
        return store.submit(
          command(w),
          configHash: cfg is OpsConfigReady ? cfg.configHash : '',
          accountByStrategy: _accounts(),
        );
    }
  }
}
