// 🆕 E11-viewer-223(설계 13 §8 R250 · 01 §8 미결 223 · 계약 v1.36 §45) — 뷰어 계약 창구 뼈대: 읽기 모델 22표 → 계약 저장소.
// 🆕 R290(설계 13 §8 R290 · R277 VC9 · 01 §8 미결 242 ⓕ · 계약 v1.39 §48 K339~K342) — 행 표 목록 창구(V3).
//
// 🔴 창구가 서는 것 = 계약 상수만으로 «어느 행 · 어떤 차례»가 정해지는 것뿐이다:
//    모드별 1행 표 · 키 한 행 · jsonb 목록 열(받은 순서 — 슬리브 · 리듬 · 🆕 기간 프리셋) · `is_default` 행(미결 223 ⓓ) ·
//    목록 봉투(`rm_list_envelope`) · 🆕 행 표 목록 = 그 창구 차례 열이 **비지 않은** 행을 차례 열 오름차순으로
//    (일지 · 회차 · 알림 수신함 · 원장 차이 · blind 대기 · 시리즈 점) — 차례 열 이름 = 계약 `ReadModelListColumn.window` 에서.
// 🔴 인자 = 그 행 열과 같음 · 거래일 범위(양끝) · 알림 `min`(선언 차례 앞쪽까지)만 — 그 밖 인자(회차 `range` · 시리즈 구간 ·
//    사용자 지정 구간) = [UnsupportedError](엔진 의미 0 — 지어내지 않는다).
// 🔴 서지 않는 것 = 던진다(빈 VM · 기본 글자 · 지어낸 차례 0):
//    ① 보유 행 · 안내 수신함 · 이력 — 차례 열은 있으나 엔진이 push 하지 않는다(13 R275 L9) → [_noEngine]
//    ② 조각 조회 셋(체인) — 엔진 · 운영 원천 0 · 차례 열 0(01 §48 K339) → [_noChain]
//    ③ 한 표가 아닌 조립 VM · 폰 전용 창구 → [_noSource](미결 223 ⓒ).
//    ④ 사용자 지정 구간 · 구간 지정 시리즈 · 회차 → [_noRange] · [_noEventRange].
// 🔴 모드 = [ViewerReadModels.mode](조립 앱이 정한다 — 화면 상태 모드) · 모드 인자가 있는 창구 = [ViewerReadModels._modeOf].
// 🔴 쓰기 0 — 뷰어 명령(INSERT)은 `ViewerCommandApi`(E11m-b) 몫이다.

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart'
    show
        AccountMappingVm,
        AdviceInboxSummary,
        AdviceItem,
        AdviceRepository,
        AdviceStatus,
        AfterTaxLadder,
        AlertCenterVm,
        AlertDetailVm,
        AlertItem,
        AlertLevel,
        AlertRepository,
        AllocationEditorVm,
        AnnualReviewIndexVm,
        AnnualReviewVm,
        BackupVm,
        BlindReviewCard,
        ConfigRepository,
        ConnectionsVm,
        ContributionSetting,
        ContributionVm,
        CredentialListVm,
        DateRange,
        DecisionDetailVm,
        DecisionJournalVm,
        DeviceAccessVm,
        DeviceRiskVm,
        DiagnosticsScreenVm,
        DiagnosticsVm,
        DisclosureGateVm,
        DrawdownContextVm,
        ExecutionGapReport,
        ExecutionGapRepository,
        ExecutionGapResult,
        ExternalHoldingRow,
        FeatureFlags,
        FillOrigin,
        GoalPathVm,
        HoldingDetailVm,
        HoldingRow,
        HoldingsOverviewVm,
        HoldingsRepository,
        JournalDraftFormSpec,
        JournalFilterCatalog,
        JournalRebalanceScope,
        JournalRepository,
        JournalStatus,
        JournalTimelineBadge,
        LedgerDiffRow,
        LedgerRepairRow,
        LedgerRepository,
        LedgerTrustBadge,
        LedgerTrustRepository,
        ListResult,
        ManualFillFormSpec,
        MonthlyContributionVm,
        MonthlyReport,
        NextRebalanceVm,
        OperationsVm,
        OpsDailySummary,
        OpsRhythmRow,
        OpsStatusRepository,
        OpsSummaryRepository,
        PerfGranularity,
        PerfMetric,
        PerformanceRepository,
        PerformanceSeries,
        ReadModelListCodes,
        ReadModelListColumn,
        ReadModelTable,
        ReadModelTables,
        RebalanceEvent,
        RebalanceRepository,
        ReportArchiveVm,
        RunMode,
        SafetyRepository,
        SafetyState,
        SelfReportSession,
        SettingsHomeVm,
        SettingsRepository,
        SleeveAllocationVm,
        SleeveCatalogEntry,
        SleeveId,
        TradeJournalEntry,
        UnknownBoardVm,
        WatchdogBoardVm,
        routeParamKeyOf;

import 'list_envelope.dart'
    show ReadModelListEnvelope, listEnvelopeOfRow, listResultOf;
import 'read_model_rows.dart'
    show
        ReadModelReader,
        ReadModelReaders,
        ReadModelRow,
        opsRhythmOfRow,
        performanceSeriesOfRows,
        rangePresetsOfRow,
        sleeveCatalogOfRow;
import 'read_model_source.dart'
    show
        ReadModelDateSpan,
        ReadModelOrder,
        ReadModelQuery,
        ReadModelRowMissing,
        ReadModelSource,
        ReadModelSourceFailure,
        ReadModelSourceFailureKind;
import 'version_gate.dart' show ReadModelGate, readModelGateOfRow;

/// 🆕 R290 차례 열은 있으나 엔진이 그 표를 보내지 않는다(보유 행 · 안내 수신함 · 이력 — 13 R275 L9).
/// 🔴 이어 두지 않는 까닭 — 봉투도 오지 않아 줄곧 부재([ReadModelRowMissing] «아직 없다»)가 된다 — «아직»이 아니라 «보내지 않는다»다.
const String _noEngine = '뷰어 원천 없음(엔진이 이 목록을 보내지 않는다 — 설계 13 R275 L9)';

/// 🆕 R290 조각 조회 셋 — 엔진 · 운영 원천 0(차례 열도 없다 · 01 §48 K339).
const String _noChain = '뷰어 원천 없음(체인 조각 — 엔진 · 운영 원천 0 · 01 §48 K339)';

/// 읽기 모델 원천 열 0(조립 VM · 폰 전용).
const String _noSource = '뷰어 원천 없음(읽기 모델 열 0 — 01 §8 미결 223 ⓒ)';

/// 사용자 지정 구간 · 구간 지정 시리즈.
const String _noRange =
    '사용자 지정 구간 = 뷰어 불가(행 = 프리셋 · 엔진 기본 구간 — 01 §8 미결 223 ⓓ)';

/// 🆕 R290 회차 구간 인자.
const String _noEventRange = '회차 range 인자 = 엔진 의미 0(01 §48 K339)';

/// 🆕 R290 봉투 없는 목록 창구(`ListResult` 가 아니다 — `ReadModelListCodes` 밖) — 차례 열의 창구 이름.
const String _alertInboxWindow = 'AlertRepository.watchInbox';

/// 🆕 R290 시리즈 점의 창구 이름.
const String _seriesWindow = 'PerformanceRepository.series';

/// 🆕 R290 기간 프리셋의 창구 이름.
const String _rangePresetsWindow = 'ConfigRepository.watchRangePresets';

/// 뷰어 읽기 창구 묶음 — 원천 하나 · 화면 모드 하나.
final class ViewerReadModels {
  /// 묶음을 만든다.
  ViewerReadModels({required this.source, required this.mode});

  /// 읽기 모델 원천.
  final ReadModelSource source;

  /// 화면 상태 모드(창구에 모드 인자가 없을 때).
  final RunMode mode;

  /// 매매일지(M6).
  late final JournalRepository journal = _ViewerJournal(this);

  /// 투자 안내(X7).
  late final AdviceRepository advice = _ViewerAdvice(this);

  /// 보유(H6).
  late final HoldingsRepository holdings = _ViewerHoldings(this);

  /// 성과(M7).
  late final PerformanceRepository performance = _ViewerPerformance(this);

  /// 리밸런싱(M7).
  late final RebalanceRepository rebalance = _ViewerRebalance(this);

  /// 알림(N-01).
  late final AlertRepository alerts = _ViewerAlerts(this);

  /// 안전 상태.
  late final SafetyRepository safety = _ViewerSafety(this);

  /// 설정 보기(플래그 · 슬리브 · 월 납입).
  late final ConfigRepository config = _ViewerConfig(this);

  /// 설정(M9 — 배분 보기만).
  late final SettingsRepository settings = _ViewerSettings(this);

  /// 원장 대조(L-1).
  late final LedgerRepository ledger = _ViewerLedger(this);

  /// 운영 상태(W-01 워치독).
  late final OpsStatusRepository opsStatus = _ViewerOpsStatus(this);

  /// 운영 요약(H-01 · H-02).
  late final OpsSummaryRepository opsSummary = _ViewerOpsSummary(this);

  /// 원장 신뢰 등급.
  late final LedgerTrustRepository ledgerTrust = _ViewerLedgerTrust(this);

  /// 이행 갭(S7-10).
  late final ExecutionGapRepository executionGap = _ViewerExecutionGap(this);

  /// 스키마 버전 게이트(M4-8) — 이 모드의 `rm_config_view` 행. 🔴 행 없음 · 여럿 · 표 부재 · 그 밖 오류 = `incompatible`
  /// («모름» 상태 없음).
  ///
  /// 🆕 R294 — 원천이 **읽지 못한 것**([ReadModelSourceFailure] · 망 · 서버 · 세션 · 폐기 · 나눠 읽기 어긋남)은 게이트 값이
  /// 아니라 스트림 **오류**로 흘린다: 판정할 행을 못 받았을 뿐인데 `incompatible`(본문 중단 · 업데이트 안내 · 화면 이동 불가)이
  /// 되면 지하철에서 앱이 통째로 막힌다(`readModelGateAfter` «전송은 게이트를 바꾸지 않는다»와 같은 규칙).
  /// 🔴 받는 쪽(조립) = 앞 값이 있으면 그 값 그대로 · **첫 값 전 오류 = 본문을 그리지 않는다**(`ok` 로 치지 않는다).
  Stream<ReadModelGate> watchGate() => source
      .watch(_query(ReadModelTables.configView))
      .map(
        (List<ReadModelRow> rows) =>
            readModelGateOfRow(rows.length == 1 ? rows.single : null),
      )
      .transform(
        StreamTransformer<ReadModelGate, ReadModelGate>.fromHandlers(
          handleError:
              (Object e, StackTrace st, EventSink<ReadModelGate> sink) =>
                  e is ReadModelSourceFailure &&
                      e.kind != ReadModelSourceFailureKind.schema
                  ? sink.addError(e, st)
                  : sink.add(ReadModelGate.incompatible),
        ),
      );

  /// 조회 — [rowMode] 행만(null = 이 묶음의 화면 모드).
  ReadModelQuery _query(
    ReadModelTable table, {
    RunMode? rowMode,
    Map<String, Object?> where = const <String, Object?>{},
  }) => ReadModelQuery(
    table,
    equals: <String, Object?>{'mode': (rowMode ?? mode).wire, ...where},
  );

  /// 🆕 R290 창구의 모드 인자 → 읽을 행의 모드.
  ///
  /// 🔴 계약 기본값 = LIVE 라 «넘기지 않음»과 구별되지 않고, J-1 · J-4 화면은 넘기지 않는다(01 §8 미결 89) — 운영 폰은
  ///    그래서 원장 축을 따른다(`OperatorJournalRepository`). 뷰어도 같다: LIVE = 이 묶음의 화면 모드(= 원장 축) ·
  ///    모의 모드를 적어 부르면 그 모드 행. LIVE 를 그대로 걸면 모의 기간의 일지 · 큐가 줄곧 부재(봉투 없음)가 된다.
  RunMode _modeOf(RunMode arg) => arg == RunMode.live ? mode : arg;

  /// 🆕 R290 목록 조회(K339) — 그 창구 차례 열이 비지 않은 행 · 차례 열 오름차순(1부터 · 엔진 차례).
  ReadModelQuery _ranked(
    ReadModelTable table,
    String window, {
    RunMode? rowMode,
    Map<String, Object?> where = const <String, Object?>{},
    Map<String, ReadModelDateSpan> between =
        const <String, ReadModelDateSpan>{},
    Map<String, List<Object>> within = const <String, List<Object>>{},
    int? limit,
  }) {
    final String rank = _listColumnOf(table, window);
    return ReadModelQuery(
      table,
      equals: <String, Object?>{'mode': (rowMode ?? mode).wire, ...where},
      notNull: <String>[rank],
      between: between,
      within: within,
      orderBy: <ReadModelOrder>[ReadModelOrder(rank)],
      limit: limit,
    );
  }

  /// 🆕 R290 행 표 목록 창구 — 행 조회 + 그 `list_code` 봉투(둘 중 하나가 바뀌면 다시 낸다).
  ///
  /// 🔴 🆕 R297(01 §8 미결 285) 봉투 행 없음 = [ReadModelRowMissing] — push 전이거나 그 표의 행이 아직 다 가지 않았다(운영 폰은 행을
  ///    다 보낸 표의 봉투만 보낸다 — 13 R293). 행이 있어도 목록을 내지 않는다 · 게이트 무변경 · 봉투가 오면 다시 낸다. 못 읽는 행은
  ///    그보다 먼저다([FormatException] — 부재가 «못 읽음»을 가리지 않는다).
  /// 🔴 무필터 창구가 0행인데 봉투 빈 문장이 null = 그 봉투를 만든 때 엔진은 «비지 않았다»고 했다(일곱 목록이 모두 «행 0 일 때만
  ///    글자») → 행과 봉투의 때가 다르다(덜 간 push 뒤에 남은 옛 봉투 — 13 R293 · 둘을 따로 읽는 사이 — 01 §8 미결 287) →
  ///    [ReadModelRowMissing](빈 목록으로 그리지 않는다 · 게이트 무변경).
  Stream<ListResult<T>> _watchList<T extends Object>(
    ReadModelReader<T> reader,
    String listCode, {
    RunMode? rowMode,
    Map<String, Object?> where = const <String, Object?>{},
    Map<String, ReadModelDateSpan> between =
        const <String, ReadModelDateSpan>{},
    int? limit,
    bool filtered = false,
    bool scoped = false,
  }) {
    final ReadModelQuery rows = _ranked(
      reader.table,
      listCode,
      rowMode: rowMode,
      where: where,
      between: between,
      limit: limit == null ? null : limit + 1,
    );
    final ReadModelQuery env = _envelopeQuery(listCode, rowMode: rowMode);
    return _latest2<List<ReadModelRow>, List<ReadModelRow>, ListResult<T>>(
      source.watch(rows),
      source.watch(env),
      (List<ReadModelRow> got, List<ReadModelRow> envRows) {
        final ListResult<T> r = listResultOf<T>(
          fetched: _inRankOrder(rows, got, reader.fromRow),
          envelope: _envelopeOf(env, envRows, listCode),
          listCode: listCode,
          limit: limit,
          filtered: filtered,
          scoped: scoped,
        );
        if (!filtered && got.isEmpty && r.emptyLabel == null) {
          throw ReadModelRowMissing(reader.table.name, rows.equals);
        }
        return r;
      },
    );
  }

  ReadModelQuery _envelopeQuery(String listCode, {RunMode? rowMode}) => _query(
    ReadModelTables.listEnvelope,
    rowMode: rowMode,
    where: <String, Object?>{'list_code': listCode},
  );

  Stream<T> _watchOne<T extends Object>(
    ReadModelReader<T> reader, {
    Map<String, Object?> where = const <String, Object?>{},
  }) => _watchRow(reader.table, where: where).map(reader.fromRow);

  Stream<ReadModelRow> _watchRow(
    ReadModelTable table, {
    Map<String, Object?> where = const <String, Object?>{},
  }) {
    final ReadModelQuery q = _query(table, where: where);
    return source.watch(q).map((List<ReadModelRow> rows) => _one(q, rows));
  }

  Future<T> _selectOne<T extends Object>(
    ReadModelReader<T> reader, {
    Map<String, Object?> where = const <String, Object?>{},
  }) async {
    final ReadModelQuery q = _query(reader.table, where: where);
    return reader.fromRow(_one(q, await source.select(q)));
  }
}

ReadModelRow _one(ReadModelQuery q, List<ReadModelRow> rows) {
  if (rows.isEmpty) throw ReadModelRowMissing(q.table.name, q.equals);
  if (rows.length > 1) {
    throw FormatException(
      '${q.table.name}: ${q.equals} 행 ${rows.length}개(키 하나에 한 행)',
    );
  }
  return rows.single;
}

/// 🆕 R290 그 창구가 쓰는 목록 열 이름(계약 상수 — 이 파일이 열 이름을 따로 적지 않는다).
String _listColumnOf(ReadModelTable table, String window) {
  for (final ReadModelListColumn c in table.listColumns) {
    if (c.window == window) return c.name;
  }
  throw StateError('${table.name}: $window 목록 열 없음(계약 새 판)');
}

/// 🆕 R290 봉투 조회 결과 → 봉투. 🆕 R297 행 없음 = 부재 · 둘 = 못 읽음 — 한 행 창구와 같은 문([_one]).
ReadModelListEnvelope _envelopeOf(
  ReadModelQuery q,
  List<ReadModelRow> rows,
  String listCode,
) => listEnvelopeOfRow(_one(q, rows), listCode: listCode);

/// 🆕 R290 목록 행 → DTO — **받은 차례 그대로**(다시 정렬 0).
///
/// 🔴 원천이 조건 · 차례를 지켰는지 본다 — 차례 칸이 1 이상 정수가 아니거나(null = 그 목록 밖 행) 거꾸로면
///    [FormatException]: 목록 밖 행을 섞거나 지어낸 차례로 그리지 않는다. 같은 차례 둘은 받는다(나눠 보내는 push 사이에
///    옛 행이 잠깐 같은 번호를 쥔다 — 못 읽음이 아니다).
List<T> _inRankOrder<T>(
  ReadModelQuery q,
  List<ReadModelRow> rows,
  T Function(ReadModelRow) decode,
) {
  final String rank = q.orderBy.single.column;
  int last = 1;
  final List<T> out = <T>[];
  for (final ReadModelRow r in rows) {
    final Object? n = r[rank];
    if (n is! int || n < last) {
      throw FormatException('${q.table.name}: $rank $n — 목록 밖 행이거나 차례가 어긋남');
    }
    last = n;
    out.add(decode(r));
  }
  return out;
}

Stream<T> _none<T>(String what, String why) =>
    Stream<T>.error(UnsupportedError('$what: $why'));

Future<T> _noneNow<T>(String what, String why) =>
    Future<T>.error(UnsupportedError('$what: $why'));

/// 두 스트림의 최신 값 짝(둘 다 한 번씩 낸 뒤부터 · 한쪽 오류 = 그 오류).
Stream<R> _latest2<A, B, R>(
  Stream<A> a,
  Stream<B> b,
  R Function(A, B) combine,
) {
  late StreamController<R> out;
  StreamSubscription<A>? sa;
  StreamSubscription<B>? sb;
  (A,)? la;
  (B,)? lb;
  int done = 0;
  void finish() {
    if (++done == 2) unawaited(out.close());
  }

  void emit() {
    final (A,)? x = la;
    final (B,)? y = lb;
    if (x == null || y == null) return;
    try {
      out.add(combine(x.$1, y.$1));
    } on Object catch (e, st) {
      out.addError(e, st);
    }
  }

  out = StreamController<R>(
    onListen: () {
      sa = a.listen(
        (A v) {
          la = (v,);
          emit();
        },
        onError: out.addError,
        onDone: finish,
      );
      sb = b.listen(
        (B v) {
          lb = (v,);
          emit();
        },
        onError: out.addError,
        onDone: finish,
      );
    },
    onPause: () {
      sa?.pause();
      sb?.pause();
    },
    onResume: () {
      sa?.resume();
      sb?.resume();
    },
    onCancel: () async {
      await sa?.cancel();
      await sb?.cancel();
    },
  );
  return out.stream;
}

final class _ViewerJournal implements JournalRepository {
  _ViewerJournal(this._m);

  final ViewerReadModels _m;

  @override
  Stream<ListResult<TradeJournalEntry>> watchTimeline({
    required DateRange range,
    SleeveId? sleeve,
    String? symbol,
    JournalStatus? status,
    FillOrigin? origin,
    String? rebalanceEventId,
    RunMode mode = RunMode.live,
    int limit = 100,
  }) {
    try {
      // 🔴 `limit + 1` 로 조회하기 앞에서 막는다(−1 이 «0개 조회»로 둔갑하지 않게).
      if (limit < 0) throw ArgumentError.value(limit, 'limit', '0 이상이어야 한다');
      return _m._watchList(
        ReadModelReaders.journalEntry,
        ReadModelListCodes.journalWatchTimeline,
        rowMode: _m._modeOf(mode),
        where: <String, Object?>{
          'sleeve': ?sleeve?.wire,
          'symbol': ?symbol,
          'status': ?status?.wire,
          'fill_origin': ?origin?.wire,
          if (rebalanceEventId != null)
            'rebalance_event_id': _eventKeyOf(rebalanceEventId),
        },
        between: <String, ReadModelDateSpan>{
          'trade_date': ReadModelDateSpan.of(range),
        },
        limit: limit,
        // 구간은 늘 걸린다 — 전체가 빔 = 봉투 `empty_label` · 그 밖에 빔 = `filtered_empty_label`(엔진과 같은 갈래).
        filtered: true,
        scoped: rebalanceEventId != null,
      );
    } on ArgumentError catch (e, st) {
      return Stream<ListResult<TradeJournalEntry>>.error(e, st);
    }
  }

  @override
  Future<TradeJournalEntry?> findByDecisionId(String decisionId) =>
      _noneNow('findByDecisionId', _noChain);

  @override
  Future<List<TradeJournalEntry>> chainOf(String decisionId) =>
      _noneNow('chainOf', _noChain);

  @override
  Future<List<TradeJournalEntry>> fillChain(String entryId) =>
      _noneNow('fillChain', _noChain);

  @override
  Stream<JournalFilterCatalog> watchFilterCatalog() =>
      _none('watchFilterCatalog', _noSource);

  @override
  Stream<List<JournalTimelineBadge>> watchTimelineBadges({
    RunMode mode = RunMode.live,
  }) => _none('watchTimelineBadges', _noSource);

  @override
  Stream<DecisionDetailVm> watchDecisionDetail(String decisionId) =>
      _none('watchDecisionDetail', _noSource);

  @override
  Future<JournalDraftFormSpec> draftFormSpec(String decisionId) =>
      _noneNow('draftFormSpec', _noSource);

  @override
  Stream<UnknownBoardVm> watchUnknownBoard() =>
      _none('watchUnknownBoard', _noSource);

  @override
  Stream<DecisionJournalVm> watchDecisionJournal(String decisionId) =>
      _none('watchDecisionJournal', _noSource);

  /// 그 회차 행의 `scope_` 칸 — 행 없음 = null(칩 부재) · `scope_` 두 칸 다 null = null(엔진이 칩을 내지 않았다).
  /// 🆕 R290 — 키 = [watchTimeline] 회차 필터와 같은 글자 · 같은 풀이([_eventKeyOf] — 셸이 같은 조각을 두 창구에 넘기고 엔진도 둘 다
  /// 한 번 푼다): 한쪽만 풀면 «칩은 없는데 행은 있는» 계약 위반(null 이면 같은 id 의 타임라인 = 0행)이 된다.
  @override
  Stream<JournalRebalanceScope?> watchRebalanceScope(String rebalanceEventId) {
    final ReadModelQuery q;
    try {
      q = _m._query(
        ReadModelTables.rebalanceEvent,
        where: <String, Object?>{'event_id': _eventKeyOf(rebalanceEventId)},
      );
    } on ArgumentError catch (e, st) {
      return Stream<JournalRebalanceScope?>.error(e, st);
    }
    return _m.source.watch(q).map((List<ReadModelRow> rows) {
      if (rows.isEmpty) return null;
      final ReadModelRow row = _one(q, rows);
      if (row['scope_label'] == null && row['scope_range'] == null) {
        return null;
      }
      return ReadModelReaders.rebalanceScope.fromRow(row);
    });
  }

  /// 대기 = `queue_rank` 가 있는 카드(채점한 카드 = null · 카드 창구는 그 행 그대로) · 개수 상한 없음 → `hasMore` 늘 false.
  @override
  Stream<ListResult<BlindReviewCard>> watchBlindReviewQueue({
    RunMode mode = RunMode.live,
  }) => _m._watchList(
    ReadModelReaders.blindReview,
    ReadModelListCodes.journalWatchBlindReviewQueue,
    rowMode: _m._modeOf(mode),
  );

  @override
  Stream<BlindReviewCard> watchBlindReviewCard(String decisionId) =>
      _m._watchOne(
        ReadModelReaders.blindReview,
        where: <String, Object?>{'decision_id': decisionId},
      );
}

/// 🆕 R290 회차 키(K342 · 계약 `routeParamKeyOf` 한 번 — 일지 회차 필터 · 회차 범위 칩).
///
/// 🔴 퍼센트 꼴은 맞는데 UTF-8 이 아닌 조각(`%FF`)은 계약 함수가 [FormatException] 을 낸다(01 §8 미결 278) — 행을 못 읽은
///    것이 아니므로 [ArgumentError] 로 바꾼다(게이트 incompatible 로 새지 않게).
String _eventKeyOf(String rebalanceEventId) {
  try {
    return routeParamKeyOf(rebalanceEventId);
  } on FormatException {
    throw ArgumentError.value(
      rebalanceEventId,
      'rebalanceEventId',
      '풀 수 없는 라우트 조각',
    );
  }
}

final class _ViewerAdvice implements AdviceRepository {
  _ViewerAdvice(this._m);

  final ViewerReadModels _m;

  @override
  Stream<ListResult<AdviceItem>> watchInbox({
    AdviceStatus? status,
    int limit = 50,
  }) => _none('watchInbox', _noEngine);

  @override
  Stream<AdviceInboxSummary> watchSummary() =>
      _m._watchOne(ReadModelReaders.adviceSummary);

  /// 그 id 의 행(키 = 거래일 · id — 안내 id 는 거래일을 넘어 하나) · 없음 = null.
  @override
  Future<AdviceItem?> findById(String adviceId) async {
    final ReadModelQuery q = _m._query(
      ReadModelTables.advice,
      where: <String, Object?>{'advice_id': adviceId},
    );
    final List<ReadModelRow> rows = await _m.source.select(q);
    if (rows.isEmpty) return null;
    return ReadModelReaders.advice.fromRow(_one(q, rows));
  }

  @override
  Stream<ListResult<AdviceItem>> watchHistory({required DateRange range}) =>
      _none('watchHistory', _noEngine);

  @override
  Stream<ManualFillFormSpec> watchManualFillFormSpec() =>
      _none('watchManualFillFormSpec', _noSource);

  /// 🔴 뷰어 판 = 빈 목록(v1.12 K40 · A6 마스킹의 연장).
  @override
  Future<List<TradeJournalEntry>> fillsOfAdvice(String adviceId) =>
      Future<List<TradeJournalEntry>>.value(const <TradeJournalEntry>[]);
}

final class _ViewerHoldings implements HoldingsRepository {
  _ViewerHoldings(this._m);

  final ViewerReadModels _m;

  @override
  Stream<ListResult<HoldingRow>> watchHoldings({bool includePnl = false}) =>
      _none('watchHoldings', _noEngine);

  @override
  Stream<HoldingsOverviewVm> watchHoldingsOverview({bool includePnl = false}) =>
      _none('watchHoldingsOverview', _noSource);

  @override
  Stream<HoldingDetailVm> watchHoldingDetail(
    String holdingId, {
    bool includePnl = false,
  }) => _none('watchHoldingDetail', _noSource);

  @override
  Stream<SleeveAllocationVm> watchAllocation() =>
      _m._watchOne(ReadModelReaders.sleeveAllocation);
}

final class _ViewerPerformance implements PerformanceRepository {
  _ViewerPerformance(this._m);

  final ViewerReadModels _m;

  /// 행 = 엔진 기본 구간 시리즈 하나 + 그 구간의 점(🆕 R290 `series_rank` 차례 — 구간 밖 옛 점 = null = 빠진다 · K339 ⓔ).
  /// 🔴 [range] 지정 = 불가.
  @override
  Future<PerformanceSeries> series({
    required PerfMetric metric,
    required PerfGranularity granularity,
    required bool cumulative,
    DateRange? range,
  }) async {
    if (range != null) throw UnsupportedError('series(range): $_noRange');
    final Map<String, Object?> key = <String, Object?>{
      'metric': metric.wire,
      'granularity': granularity.wire,
      'cumulative': cumulative,
    };
    final ReadModelQuery head = _m._query(
      ReadModelTables.performanceSeries,
      where: key,
    );
    final ReadModelRow seriesRow = _one(head, await _m.source.select(head));
    final ReadModelQuery points = _m._ranked(
      ReadModelTables.performancePoint,
      _seriesWindow,
      where: key,
    );
    return performanceSeriesOfRows(
      seriesRow,
      _inRankOrder(
        points,
        await _m.source.select(points),
        (ReadModelRow r) => r,
      ),
    );
  }

  @override
  Future<MonthlyReport> monthlyReport(String yyyyMm) => _m._selectOne(
    ReadModelReaders.monthlyReport,
    where: <String, Object?>{'yyyy_mm': yyyyMm},
  );

  @override
  Future<AfterTaxLadder> afterTaxLadder({required String fiscalYear}) =>
      _noneNow('afterTaxLadder', _noSource);

  @override
  Future<ReportArchiveVm> reportArchive() =>
      _m._selectOne(ReadModelReaders.reportArchive);

  @override
  Stream<DisclosureGateVm> watchDisclosureGate() =>
      _m._watchOne(ReadModelReaders.disclosureGate);

  /// null = `is_default` 행 · 프리셋 = 그 `range_preset_code` 행 · 사용자 지정 = 불가(미결 223 ⓓ).
  @override
  Future<DrawdownContextVm> drawdownContext({DateRange? range}) {
    final Map<String, Object?>? where = _presetWhere(
      range,
      nullIsDefault: true,
    );
    if (where == null) return _noneNow('drawdownContext(range)', _noRange);
    return _m._selectOne(ReadModelReaders.drawdownContext, where: where);
  }

  /// 프리셋 = 그 `range_preset_code` 행 · 사용자 지정 = 불가(미결 223 ⓓ).
  @override
  Future<ContributionVm> contribution({required DateRange range}) {
    final Map<String, Object?>? where = _presetWhere(
      range,
      nullIsDefault: false,
    );
    if (where == null) return _noneNow('contribution(range)', _noRange);
    return _m._selectOne(ReadModelReaders.contribution, where: where);
  }

  @override
  Future<AnnualReviewVm> annualReview({String? year}) =>
      _noneNow('annualReview', _noSource);

  @override
  Future<GoalPathVm> goalPath({required String yyyyMm}) =>
      _noneNow('goalPath', _noSource);
}

/// `rm_perf_context` 행 고르기 — null(사용자 지정 · 기본 불가) = 원천 없음.
Map<String, Object?>? _presetWhere(
  DateRange? range, {
  required bool nullIsDefault,
}) {
  if (range == null) {
    return nullIsDefault ? <String, Object?>{'is_default': true} : null;
  }
  final String? preset = range.presetCode;
  if (preset == null) return null;
  return <String, Object?>{'range_preset_code': preset};
}

final class _ViewerRebalance implements RebalanceRepository {
  _ViewerRebalance(this._m);

  final ViewerReadModels _m;

  /// 전체 기간 · 개수 상한 없음 → `hasMore` 늘 false. 🔴 [range] 지정 = 불가(엔진 의미 0 · K339).
  @override
  Stream<ListResult<RebalanceEvent>> watchEvents({DateRange? range}) =>
      range != null
      ? _none('watchEvents(range)', _noEventRange)
      : _m._watchList(
          ReadModelReaders.rebalanceEvent,
          ReadModelListCodes.rebalanceWatchEvents,
        );

  @override
  Stream<RebalanceEvent> watchEvent(String rebalanceEventId) => _m._watchOne(
    ReadModelReaders.rebalanceEvent,
    where: <String, Object?>{'event_id': rebalanceEventId},
  );

  @override
  Stream<NextRebalanceVm> watchNext() => _none('watchNext', _noSource);
}

final class _ViewerAlerts implements AlertRepository {
  _ViewerAlerts(this._m);

  final ViewerReadModels _m;

  /// 🆕 R290 수신함(`inbox_rank` 차례 · 봉투 없는 창구) — [min] = `AlertLevel` 선언 차례 앞쪽까지(엔진 `alertInboxOf` 와 같다).
  @override
  Stream<List<AlertItem>> watchInbox({AlertLevel? min}) {
    final ReadModelQuery q = _m._ranked(
      ReadModelTables.alert,
      _alertInboxWindow,
      within: <String, List<Object>>{
        if (min != null)
          'level': <Object>[
            for (final AlertLevel l in AlertLevel.values.take(min.index + 1))
              l.wire,
          ],
      },
    );
    return _m.source
        .watch(q)
        .map(
          (List<ReadModelRow> rows) =>
              _inRankOrder(q, rows, ReadModelReaders.alert.fromRow),
        );
  }

  @override
  Stream<AlertCenterVm> watchCenter({required bool p0Only}) =>
      _none('watchCenter', _noSource);

  @override
  Stream<AlertDetailVm> watchAlert(String alertId) =>
      _none('watchAlert', _noSource);
}

final class _ViewerSafety implements SafetyRepository {
  _ViewerSafety(this._m);

  final ViewerReadModels _m;

  @override
  Stream<SafetyState> watchState() =>
      _m._watchOne(ReadModelReaders.safetyState);
}

final class _ViewerConfig implements ConfigRepository {
  _ViewerConfig(this._m);

  final ViewerReadModels _m;

  @override
  Stream<FeatureFlags> watchFlags() =>
      _m._watchOne(ReadModelReaders.featureFlags);

  @override
  Stream<List<SleeveCatalogEntry>> watchSleeves() =>
      _m._watchRow(ReadModelTables.configView).map(sleeveCatalogOfRow);

  /// 🆕 R290 — `rm_config_view.range_presets`(엔진 차례 그대로 · K341).
  @override
  Stream<List<DateRange>> watchRangePresets() {
    const ReadModelTable t = ReadModelTables.configView;
    final String col = _listColumnOf(t, _rangePresetsWindow);
    return _m._watchRow(t).map((ReadModelRow row) {
      // null = 엔진이 아직 안 채움(K341 · 그 열만 못 읽은 push) — 부재다(꼴 틀림 · 빈 목록이 아니다).
      if (row.containsKey(col) && row[col] == null) {
        throw ReadModelRowMissing('${t.name}.$col', <String, Object?>{
          'mode': _m.mode.wire,
        });
      }
      return rangePresetsOfRow(row);
    });
  }

  @override
  Stream<ContributionSetting> watchContributionSetting() =>
      _m._watchOne(ReadModelReaders.contributionSetting);
}

final class _ViewerSettings implements SettingsRepository {
  _ViewerSettings(this._m);

  final ViewerReadModels _m;

  @override
  Stream<SettingsHomeVm> watchHome() => _none('watchHome', _noSource);

  @override
  Stream<OperationsVm> watchOperations() => _none('watchOperations', _noSource);

  @override
  Stream<CredentialListVm> watchCredentials() =>
      _none('watchCredentials', _noSource);

  @override
  Stream<AccountMappingVm> watchAccountMapping() =>
      _none('watchAccountMapping', _noSource);

  @override
  Stream<MonthlyContributionVm> watchContribution() =>
      _none('watchContribution', _noSource);

  @override
  Stream<DiagnosticsScreenVm> watchDiagnosticsScreen() =>
      _none('watchDiagnosticsScreen', _noSource);

  @override
  Stream<AllocationEditorVm> watchAllocationEditor() =>
      _m._watchOne(ReadModelReaders.allocationEditor);
}

final class _ViewerLedger implements LedgerRepository {
  _ViewerLedger(this._m);

  final ViewerReadModels _m;

  /// 🆕 R290 최근 차이 전부(`open_diffs_rank` 차례 · 30일 지난 닫힌 차이 = null = 빠진다) — 개수 인자가 없는 창구라 자르지 않는다
  /// (`hasMore` false).
  @override
  Stream<ListResult<LedgerDiffRow>> watchOpenDiffs() => _m._watchList(
    ReadModelReaders.ledgerDiff,
    ReadModelListCodes.ledgerWatchOpenDiffs,
  );

  @override
  Stream<ListResult<ExternalHoldingRow>> watchExternalHoldings() =>
      _none('watchExternalHoldings', _noSource);

  @override
  Stream<ListResult<LedgerRepairRow>> watchRepairs({int limit = 50}) =>
      _none('watchRepairs', _noSource);
}

final class _ViewerOpsStatus implements OpsStatusRepository {
  _ViewerOpsStatus(this._m);

  final ViewerReadModels _m;

  @override
  Stream<WatchdogBoardVm> watchWatchdog() =>
      _m._watchOne(ReadModelReaders.watchdog);

  @override
  Stream<ConnectionsVm> watchConnections() =>
      _none('watchConnections', _noSource);

  @override
  Stream<DeviceAccessVm> watchDeviceAccess() =>
      _none('watchDeviceAccess', _noSource);

  @override
  Stream<BackupVm> watchBackup() => _none('watchBackup', _noSource);

  @override
  Stream<DiagnosticsVm> watchDiagnostics() =>
      _none('watchDiagnostics', _noSource);

  @override
  Stream<AnnualReviewIndexVm> watchAnnualReview() =>
      _none('watchAnnualReview', _noSource);

  @override
  Stream<DeviceRiskVm> watchDeviceRisk() => _none('watchDeviceRisk', _noSource);
}

final class _ViewerOpsSummary implements OpsSummaryRepository {
  _ViewerOpsSummary(this._m);

  final ViewerReadModels _m;

  @override
  Stream<OpsDailySummary> watchToday() =>
      _m._watchOne(ReadModelReaders.opsDailySummary);

  /// 행 = `rm_ops_summary.rhythm`(받은 순서 · 전부) · 봉투 = `rm_list_envelope` 그 목록 창구 행(K310) · 🆕 R297 봉투 행 없음 =
  /// 부재(행 표 목록 창구와 같은 길 — 봉투는 그 표의 행이 다 간 push 에서만 온다 · 13 R293).
  @override
  Stream<ListResult<OpsRhythmRow>> watchRhythm() {
    const String code = ReadModelListCodes.opsSummaryWatchRhythm;
    final ReadModelQuery env = _m._envelopeQuery(code);
    return _latest2<ReadModelRow, List<ReadModelRow>, ListResult<OpsRhythmRow>>(
      _m._watchRow(ReadModelTables.opsSummary),
      _m.source.watch(env),
      (ReadModelRow row, List<ReadModelRow> envRows) => listResultOf(
        fetched: opsRhythmOfRow(row),
        envelope: _envelopeOf(env, envRows, code),
        listCode: code,
      ),
    );
  }
}

final class _ViewerLedgerTrust implements LedgerTrustRepository {
  _ViewerLedgerTrust(this._m);

  final ViewerReadModels _m;

  @override
  Stream<LedgerTrustBadge> watchGrade() =>
      _m._watchOne(ReadModelReaders.ledgerTrust);

  @override
  Stream<SelfReportSession> watchSelfReportSession(
    String yyyyMm,
    String accountAlias,
  ) => _none('watchSelfReportSession', _noSource);
}

final class _ViewerExecutionGap implements ExecutionGapRepository {
  _ViewerExecutionGap(this._m);

  final ViewerReadModels _m;

  /// null = `is_default` 행(엔진 기본 달 · 미결 223 ⓓ) · 달 = 그 `yyyy_mm` 행.
  @override
  Future<ExecutionGapResult> monthly({String? yyyyMm}) => _m._selectOne(
    ReadModelReaders.executionGap,
    where: yyyyMm == null
        ? const <String, Object?>{'is_default': true}
        : <String, Object?>{'yyyy_mm': yyyyMm},
  );

  /// 롤링 = 표 밖(K312 · 06 X7-4 정의 전).
  @override
  Stream<ExecutionGapReport> watchRolling() => _none('watchRolling', _noSource);
}
