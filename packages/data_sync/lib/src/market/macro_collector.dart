// 매크로·신용 계열 수집 — FRED 4 · OFR 1 → `market_series` + `fetch_log` (+ 실패면 `data_gap`)
// (설계 13 §8 R23 D7·D9·D10 · R26 H3·H5·H6 · E8c · FR-110 · FR-111).
//
// 🔴 시드 없이는 돌지 않는다([StateError]) — 확장 백분위는 1985~ 이력이 있어야 뜻이 있다(R23 D9).
// 🔴 요청 시작 = 그 계열의 마지막 저장일(포함) — 하루 겹쳐 받아 «같은 날 값»을 맞대고(R23 D9 대조 · 다르면 세기만),
//    새 날만 덧붙인다. 그래서 시드 뒤 첫 실행이 곧 2026-08-15~ 백필이고, 실패한 날 뒤 다음 성공이 곧 소급이다(D10).
// 🔴 끝내 실패 = `fetch_log` FAILED + `data_gap(macro, MISSING_ROW, recoverable 1)` — P1 `DATA_SOURCE_DOWN` 알림은
//    잡(E11)이 [SeriesCollectResult.failed] 를 보고 낸다. 미국·매크로 결측은 그날 계획을 멈추지 않는다(재정규화 · D4).
// 🔴 🆕 R497(미결 730) — 실패가 아닌데 새 값이 멈춘 지표는 상한(`RegimeFreshnessCaps` — 날마다 5세션 · 주마다 21일 · 달마다 45일)을 넘은
//    날부터 말없이 국면 점수에서 빠졌다. [MacroCollector.recordDropped] 가 **빠지기 시작한 날 한 번만** 이름을 돌려준다(잡이 P1). 무엇이 언제
//    빠지는지는 core `regimeStaleDays` 에 묻는다 = 점수가 쓰는 바로 그 판정이라 쉬는 날 · 원래 늦게 나오는 지표를 따로 셈하지 않는다.
// 🔵 KIS 가 평소 원천인 4계열(SPY·RSP·VIX·VIX3M)과 ^GSPC·KOSDAQ 일봉은 E8d — 여기서 받지 않는다.
//    🆕 단 VIX·VIX3M 은 KIS 지수 코드를 아직 재지 않아 FRED 가 대신 받는다([standIns] · 설계 13 §8 R30 N5).

import 'package:core_engine/core_engine.dart'
    show DataGapCause, RegimeSources, kstDateText, plusDays, regimeStaleDays;
import 'package:domain_contracts/domain_contracts.dart'
    show Clock, MarketDataSource;
import 'package:sqlite3/sqlite3.dart';

import 'fetch_log.dart';
import 'gap_store.dart';
import 'market_ids.dart';
import 'market_store.dart';
import 'series_clients.dart';

/// 수집 기록의 요청 종류.
const String kSeriesRequestKind = 'SERIES';

/// 계열 하나의 수집 결과.
class SeriesCollectResult {
  const SeriesCollectResult({
    required this.seriesId,
    required this.outcome,
    required this.fetchId,
    this.source,
    this.write,
    this.gapId,
    this.detail,
  });

  final String seriesId;
  final FetchOutcome outcome;
  final String fetchId;

  /// 실제로 받은 길(실패면 null).
  final MarketDataSource? source;

  /// 쓰기 결과(실패면 null).
  final WriteCount? write;

  /// 실패면 기록한 결측 id.
  final String? gapId;

  /// 수집 기록에 남긴 문장.
  final String? detail;

  /// 끝내 받지 못했다(잡이 P1 을 낸다).
  bool get failed => outcome == FetchOutcome.failed;
}

/// FRED·OFR 이 평소 원천인 계열을 받아 원장에 쌓는다.
class MacroCollector {
  MacroCollector(
    this._db, {
    required this._fred,
    required this._ofr,
    required this._clock,
  });

  final Database _db;
  final FredClient _fred;
  final OfrClient _ofr;
  final Clock _clock;

  /// 이 수집기가 맡는 계열(평소 원천 = FRED · OFR).
  static final List<SeriesPlan> plans = <SeriesPlan>[
    for (final SeriesPlan p in kRegimeSeriesPlans)
      if (p.primary == MarketDataSource.fred ||
          p.primary == MarketDataSource.ofr)
        p,
  ];

  /// 🆕 KIS 가 평소 원천인데 KIS 지수 코드를 아직 재지 않은 계열(VIX · VIX3M) — FRED 길만 남긴 원천 순서
  /// (FR-111 폴백 순서의 둘째 길을 당분간 평소 길로 · 설계 13 §8 R30 N5). 행 `source` = 실제 받은 길.
  /// KIS 실호출 확인(network 시험 · 발주자 승인) 뒤 비운다.
  static final List<SeriesPlan> standIns = <SeriesPlan>[
    for (final SeriesPlan p in kRegimeSeriesPlans)
      if (p.seriesId == MarketSeriesIds.vix ||
          p.seriesId == MarketSeriesIds.vix3m)
        SeriesPlan(p.seriesId, <SeriesFeed>[
          for (final SeriesFeed f in p.feeds)
            if (f.source == MarketDataSource.fred) f,
        ]),
  ];

  /// 전부 받는다 — [asOf] = 이번 실행의 기준일(실패 결측의 끝날짜 · 기록의 `as_of`).
  /// 🆕 [withStandIns] = [standIns] 도 받는다(잡 배선 E11 은 참으로 부른다 — 시드에 VIX·VIX3M 이 있어야 한다).
  Future<List<SeriesCollectResult>> collect({
    required String asOf,
    bool withStandIns = false,
  }) async => <SeriesCollectResult>[
    for (final SeriesPlan p in <SeriesPlan>[
      ...plans,
      if (withStandIns) ...standIns,
    ])
      await collectOne(p, asOf: asOf),
  ];

  /// 🆕 R497(미결 730) — 국면 달력의 마지막 날에 점수에서 빠져 있는 지표를 `data_gap(regime)` 에 적고, **처음 빠진 것**의 이름만 돌려준다.
  ///
  /// 🔴 이미 적힌 일이 이어지는 중이면 끝날짜만 늘리고 돌려주지 않는다. «이어진다»는 적힌 끝날이 이번에 빠진 첫날의 바로 앞 세션이거나 그 뒤인
  /// 것 — 날마다 늦게 오는 원천은 지난 날이 채워지며 첫날이 하루씩 밀리므로, 첫날만 맞대면 날마다 울린다.
  /// 🔵 오늘(한국 날) 적은 것은 다시 돌려준다 — 적고 나서 알리기 전에 앱이 죽으면 그날 다시 도는 회차가 말한다(알림은 하루 한 건으로 묶인다).
  List<String> recordDropped() {
    final RegimeSources s = SqliteMarketStore(_db).regimeSources();
    final List<String> cal = s.usDates;
    if (cal.isEmpty) return const <String>[];
    final DateTime now = _clock.nowUtc();
    final SqliteGapStore gaps = SqliteGapStore(_db);
    return inLedgerTransaction(_db, () {
      final List<StoredGap> known = gaps.all(dataset: GapDataset.regime);
      final List<String> dropped = <String>[];
      for (final MapEntry<String, List<String>> e in regimeStaleDays(
        s,
      ).entries) {
        if (e.value.isEmpty || e.value.last != cal.last) continue;
        // 끝에서 이어진 낡은 날의 첫날.
        int back = 1;
        while (back < e.value.length &&
            e.value[e.value.length - 1 - back] == cal[cal.length - 1 - back]) {
          back++;
        }
        final int first = cal.length - back;
        final String joins = cal[first == 0 ? 0 : first - 1];
        final StoredGap? same = known
            .where(
              (StoredGap g) =>
                  g.gapId.startsWith('${GapDataset.regime.wire}:${e.key}:') &&
                  g.toDate.compareTo(joins) >= 0,
            )
            .firstOrNull;
        gaps.record(
          dataset: GapDataset.regime,
          key: e.key,
          fromDate: same?.fromDate ?? cal[first],
          toDate: cal.last,
          cause: DataGapCause.missingRow,
          detectedAt: now.toIso8601String(),
        );
        if (same == null ||
            kstDateText(DateTime.parse(same.detectedAt)) == kstDateText(now)) {
          dropped.add(e.key);
        }
      }
      return dropped;
    });
  }

  /// 계열 하나.
  Future<SeriesCollectResult> collectOne(
    SeriesPlan plan, {
    required String asOf,
  }) async {
    final SqliteMarketStore store = SqliteMarketStore(_db);
    final String? last = store.lastSeriesDate(plan.seriesId);
    if (last == null) {
      throw StateError('${plan.seriesId} — 시드가 없다(시드 먼저 · R23 D9)');
    }
    final SeriesFeed feed = plan.feeds.first;
    final SeriesFetch got;
    try {
      got = feed.source == MarketDataSource.ofr
          ? await _ofr.fsi(start: last)
          : await _fred.observations(feed.code, start: last);
    } on SourceDownError catch (e) {
      return _failed(plan, last: last, asOf: asOf, error: e);
    }
    final String at = _clock.nowUtc().toIso8601String();
    final String id = _fetchId(got.source, plan.seriesId, at);
    return inLedgerTransaction(_db, () {
      final WriteCount w = store.insertSeries(
        plan.seriesId,
        got.obs,
        source: got.source,
        fetchedAt: at,
      );
      final String detail = <String>[
        '${plan.seriesId} ${feed.code} $last부터',
        '새 ${w.inserted} · 겹침 같음 ${w.overlapSame} · 개정 ${w.overlapRevised}(고치지 않음)',
        if (w.rejected.isNotEmpty) '거부 ${w.rejected.length}',
        if (got.fallbackReason != null) '폴백 — ${got.fallbackReason}',
        '시도 ${got.attempts}',
      ].join(' · ');
      final FetchOutcome outcome = w.inserted > 0
          ? FetchOutcome.ok
          : FetchOutcome.empty;
      SqliteFetchLog(_db).record(
        FetchRecord(
          fetchId: id,
          source: got.source,
          requestKind: kSeriesRequestKind,
          asOf: asOf,
          rowCount: w.inserted,
          bodySha256: got.bodySha256,
          fetchedAt: at,
          outcome: outcome,
          detail: detail,
        ),
      );
      return SeriesCollectResult(
        seriesId: plan.seriesId,
        outcome: outcome,
        fetchId: id,
        source: got.source,
        write: w,
        detail: detail,
      );
    });
  }

  SeriesCollectResult _failed(
    SeriesPlan plan, {
    required String last,
    required String asOf,
    required SourceDownError error,
  }) {
    final String at = _clock.nowUtc().toIso8601String();
    final String id = _fetchId(error.source, plan.seriesId, at);
    final String from = plusDays(last, 1);
    final String detail =
        '${plan.seriesId} $last부터 — 받지 못함: ${error.reason} · 시도 ${error.attempts}';
    return inLedgerTransaction(_db, () {
      SqliteFetchLog(_db).record(
        FetchRecord(
          fetchId: id,
          source: error.source,
          requestKind: kSeriesRequestKind,
          asOf: asOf,
          rowCount: 0,
          fetchedAt: at,
          outcome: FetchOutcome.failed,
          detail: detail,
        ),
      );
      final String gap = SqliteGapStore(_db).record(
        dataset: GapDataset.macro,
        key: plan.seriesId,
        fromDate: from,
        toDate: asOf.compareTo(from) < 0 ? from : asOf,
        cause: DataGapCause.missingRow,
        detectedAt: at,
      );
      return SeriesCollectResult(
        seriesId: plan.seriesId,
        outcome: FetchOutcome.failed,
        fetchId: id,
        gapId: gap,
        detail: detail,
      );
    });
  }

  static String _fetchId(MarketDataSource s, String seriesId, String at) =>
      '${s.wire}:$kSeriesRequestKind:$seriesId:$at';
}
