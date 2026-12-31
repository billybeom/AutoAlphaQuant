// 🆕 R493 — 투자 안내 operator 조립: 안내함 · 상세 · 지난 안내 · 기록 폼 읽기와 «기록 · 건너뜀 · 미룸» 명령(앱 안 모의 전용).
//
// 🔴 판정 · 글자 · 차례 = core `advice/` · 원장 = data_sync `SqliteAdviceStore` — 여기는 화면 상태 · 설정 · 리스만 잇는다.
// 🔴 원천 = 앱 안 모의 × 투자 안내일 때만. 그 밖(자동 매매 · 실계좌 안내)은 «원천 없음» 오류를 낸다(홈의 안내 블록 부재 — 지어내지 않는다).
// 🔴 깨어남 0 — 다음 배치는 장부를 다시 읽는다(화면 상태 · 상시 알림 줄에 바뀌는 것이 없다).

import 'dart:math';

import 'package:core_engine/core_engine.dart'
    show
        AdviceCommand,
        AdviceViewFacts,
        P0sOpsConfig,
        StoredAdvice,
        adviceFormSpecOf,
        adviceHistoryOf,
        adviceInboxOf,
        adviceItemOf,
        adviceNeedsConfirm,
        adviceSummaryOf,
        kP0sMappedStrategies,
        selfReportAccountsOf,
        selfReportSymbolsOf;
import 'package:data_sync/data_sync.dart'
    show
        P0sHumanDecision,
        SqliteAdviceStore,
        SqliteJournalSource,
        SqliteLeaseGate,
        SqliteSelfReportSource,
        watchLedgerQuery;
import 'package:domain_contracts/domain_contracts.dart'
    show
        AccountOption,
        AdviceInboxSummary,
        AdviceItem,
        AdviceRepository,
        AdviceSkipSubmission,
        AdviceStatus,
        AppRoutes,
        CommandContext,
        CommandKind,
        CommandReceipt,
        DateRange,
        ListResult,
        ManualFillFormSpec,
        ManualFillSubmission,
        OperatingMode,
        RunMode,
        SymbolOption,
        TradeJournalEntry;

import 'operator_runtime.dart';
import 'operator_view.dart';
import 'view_stream.dart';

/// 투자 안내 읽기 · 기록.
class OperatorAdvice implements AdviceRepository {
  /// 만든다 — [hasBody] = 셸에 그 화면이 있나 · [tick] = 다시 읽는 주기(날이 바뀌면 유효기한이 지난다).
  OperatorAdvice(
    this._rt, {
    required this.hasBody,
    this.tick = const Duration(minutes: 1),
  });

  final OperatorRuntime _rt;

  /// 조립 앱에 이 라우트의 본문이 있나.
  final bool Function(String route) hasBody;

  /// 다시 읽는 주기.
  final Duration tick;

  static bool _served(OperatorView v) =>
      v.flags.runMode == RunMode.simInternal &&
      v.flags.operatingMode == OperatingMode.advisory;

  static Never _closed() =>
      throw UnsupportedError('투자 안내: 원천 없음(앱 안 모의의 투자 안내가 아니다)');

  SqliteAdviceStore _store(OperatorView v) => _served(v)
      ? SqliteAdviceStore(
          v.db,
          mode: v.flags.runMode,
          clock: _rt.clock,
          kr: _rt.calendars.kr,
        )
      : _closed();

  P0sHumanDecision _human() =>
      _rt.humanDecision ?? (throw StateError('투자 안내: 계좌 대응 없음'));

  /// 고를 수 있는 종목(설정 종목 + 장부에 남은 종목 — 잔고 점검 · 입출금 기록과 같은 목록).
  List<SymbolOption> _symbols(OperatorView v) => selfReportSymbolsOf(
    P0sOpsConfig.of(_human().inputs),
    held: SqliteSelfReportSource(
      v.db,
      clock: _rt.clock,
    ).heldSleeves(kP0sMappedStrategies),
  );

  AdviceViewFacts _facts(OperatorView v) {
    final SqliteAdviceStore store = _store(v);
    return AdviceViewFacts(
      rows: store.all(),
      nowUtc: _rt.clock.nowUtc(),
      symbolLabels: <String, String>{
        for (final SymbolOption s in _symbols(v)) s.symbol: s.label,
      },
      hasDecision: hasBody(AppRoutes.journalDecision),
      accountLabels: _human().accountLabels,
      integrityBroken: store.integrityBroken(),
    );
  }

  Stream<T> _follow<T>(T Function(OperatorView v) read) => followView<T>(
    view: _rt.view,
    changes: (OperatorView v) => watchLedgerQuery<T>(
      v.db,
      SqliteAdviceStore.watchedTables,
      () => read(v),
    ),
    now: read,
    tick: tick,
    noView: () => StateError('투자 안내: 화면 상태 없음(온보딩 전)'),
  );

  OperatorView _now() =>
      _rt.view.value ?? (throw StateError('투자 안내: 화면 상태 없음(온보딩 전)'));

  @override
  Stream<ListResult<AdviceItem>> watchInbox({
    AdviceStatus? status,
    int limit = 50,
  }) => _follow(
    (OperatorView v) => adviceInboxOf(_facts(v), status: status, limit: limit),
  );

  @override
  Stream<AdviceInboxSummary> watchSummary() =>
      _follow((OperatorView v) => adviceSummaryOf(_facts(v)));

  @override
  Future<AdviceItem?> findById(String adviceId) async {
    final AdviceViewFacts f = _facts(_now());
    final StoredAdvice? a = f.rows
        .where((StoredAdvice x) => x.adviceId == adviceId)
        .firstOrNull;
    return a == null
        ? null
        : adviceItemOf(a, f, confirm: adviceNeedsConfirm(a, f.today));
  }

  @override
  Stream<ListResult<AdviceItem>> watchHistory({required DateRange range}) =>
      _follow((OperatorView v) => adviceHistoryOf(_facts(v), range: range));

  @override
  Stream<ManualFillFormSpec> watchManualFillFormSpec() =>
      _follow((OperatorView v) {
        final P0sHumanDecision human = _human();
        return adviceFormSpecOf(
          _facts(v),
          kr: _rt.calendars.kr,
          symbols: _symbols(v),
          accounts: <AccountOption>[
            for (final String a in selfReportAccountsOf(
              human.inputs.accountByStrategy,
            ))
              AccountOption(alias: a, label: human.accountLabels[a] ?? a),
          ],
        );
      });

  @override
  Future<List<TradeJournalEntry>> fillsOfAdvice(String adviceId) async {
    final OperatorView v = _now();
    if (!_served(v)) _closed();
    return SqliteJournalSource(
      v.db,
      clock: _rt.clock,
      kr: _rt.calendars.kr,
      runMode: v.flags.runMode,
      accountLabels: _human().accountLabels,
      hasBody: hasBody,
    ).fillsOfAdvice(adviceId);
  }

  // ── 명령 ──────────────────────────────────────────────────────────────────

  AdviceCommand _issue(
    CommandKind kind,
    Map<String, Object?> payload,
    Random random,
  ) => AdviceCommand.issue(
    kind: kind,
    payload: payload,
    deviceId: _rt.deviceId ?? (throw StateError('투자 안내 기록: 기기 id 없음')),
    nowUtc: _rt.clock.nowUtc(),
    random: random,
  );

  (CommandContext, bool) _context(OperatorView v) {
    final SqliteLeaseGate lease = SqliteLeaseGate(
      v.db,
      mode: v.flags.runMode,
      clock: _rt.clock,
    );
    return (
      CommandContext(
        runMode: v.flags.runMode,
        operatingMode: v.flags.operatingMode,
        leaseEpoch: lease.epoch(),
        deviceId: _rt.deviceId!,
      ),
      lease.sealed(),
    );
  }

  /// 안내를 따른 매매를 적는다.
  CommandReceipt record(ManualFillSubmission s, {required Random random}) {
    final OperatorView v = _now();
    final AdviceCommand c = _issue(
      CommandKind.manualFillRecord,
      s.toJson(),
      random,
    );
    final (CommandContext ctx, bool sealed) = _context(v);
    final P0sHumanDecision human = _human();
    return _store(v).record(
      c,
      s,
      context: ctx,
      rates: P0sOpsConfig.of(human.inputs).fillCosts,
      accountByStrategy: human.inputs.accountByStrategy,
      leaseSealed: sealed,
    );
  }

  /// 안내를 건너뛴다.
  CommandReceipt skip(AdviceSkipSubmission s, {required Random random}) {
    final OperatorView v = _now();
    final AdviceCommand c = _issue(CommandKind.adviceSkip, s.toJson(), random);
    final (CommandContext ctx, bool sealed) = _context(v);
    return _store(v)
        .skip(c, s.adviceId, s.input, context: ctx, leaseSealed: sealed);
  }

  /// 확인을 내일로 미룬다.
  CommandReceipt defer(String adviceId, {required Random random}) {
    final OperatorView v = _now();
    final AdviceCommand c = _issue(
      CommandKind.adviceDeferConfirm,
      <String, Object?>{'advice_id': adviceId},
      random,
    );
    final (CommandContext ctx, bool sealed) = _context(v);
    return _store(v).defer(c, adviceId, context: ctx, leaseSealed: sealed);
  }
}
