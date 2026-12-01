// 🆕 E11-viewer-223(01 §8 미결 223 · 계약 v1.36 §45) — 뷰어 계약 창구 뼈대(메모리 원천).
//
// 🔴 서는 창구 = 모드별 1행 · 키 한 행 · jsonb 목록 열 · 시리즈 점 · `is_default` 행 · 봉투.
// 🔴 서지 않는 창구 = UnsupportedError(엔진이 보내지 않는 목록 · 체인 조각 · 원천 열 0 · 사용자 지정 구간).
// 🆕 R290 — 행 표 목록 창구(V3) = `viewer_lists_test.dart`.

import 'dart:async';

import 'dart:convert';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:read_model_client/read_model_client.dart';
import 'package:test/test.dart';

import 'support/contract_samples.dart';
import 'support/memory_source.dart';

/// 봉투 `as_of`(와이어 — 엔진 `AsOf.toJson()` 꼴).
final Map<String, Object?> _asOf = jsonDecode(
  jsonEncode(
    AsOf(
      observedAt: DateTime.utc(2026, 11, 24),
      tradeDate: const TradeDate('2026-11-21'),
      source: AsOfSource.localSqlite,
      staleAfter: const Duration(hours: 26),
      label: '기준 2026-11-21',
    ).toJson(),
  ),
) as Map<String, Object?>;

Matcher get _unsupported => throwsA(isA<UnsupportedError>());

ReadModelRow _row(
  ReadModelTable t, {
  RunMode mode = RunMode.live,
  Map<String, Object?> over = const <String, Object?>{},
}) => <String, Object?>{...rowOf(t), 'mode': mode.wire, ...over};

const DateRange _custom = DateRange(
  from: TradeDate('2026-01-02'),
  to: TradeDate('2026-03-31'),
  label: '사용자 지정',
);

void main() {
  late MemorySource src;
  late ViewerReadModels m;

  setUp(() {
    src = MemorySource();
    m = ViewerReadModels(source: src, mode: RunMode.live);
  });

  tearDown(() => unawaited(src.close()));

  group('모드별 1행 창구 — 그 모드 행 하나 → 계약 DTO', () {
    test('창구 11 = 읽개 fromRow(그 모드 행) · 다른 모드 행 무시', () async {
      final List<
        (
          ReadModelTable,
          Future<Object> Function(),
          Object Function(ReadModelRow),
        )
      >
      cases =
          <
            (
              ReadModelTable,
              Future<Object> Function(),
              Object Function(ReadModelRow),
            )
          >[
            (
              ReadModelTables.safetyState,
              () => m.safety.watchState().first,
              ReadModelReaders.safetyState.fromRow,
            ),
            (
              ReadModelTables.configView,
              () => m.config.watchFlags().first,
              ReadModelReaders.featureFlags.fromRow,
            ),
            (
              ReadModelTables.configView,
              () => m.config.watchContributionSetting().first,
              ReadModelReaders.contributionSetting.fromRow,
            ),
            (
              ReadModelTables.configView,
              () => m.settings.watchAllocationEditor().first,
              ReadModelReaders.allocationEditor.fromRow,
            ),
            (
              ReadModelTables.adviceSummary,
              () => m.advice.watchSummary().first,
              ReadModelReaders.adviceSummary.fromRow,
            ),
            (
              ReadModelTables.sleeveAllocation,
              () => m.holdings.watchAllocation().first,
              ReadModelReaders.sleeveAllocation.fromRow,
            ),
            (
              ReadModelTables.disclosureView,
              () => m.performance.watchDisclosureGate().first,
              ReadModelReaders.disclosureGate.fromRow,
            ),
            (
              ReadModelTables.watchdog,
              () => m.opsStatus.watchWatchdog().first,
              ReadModelReaders.watchdog.fromRow,
            ),
            (
              ReadModelTables.opsSummary,
              () => m.opsSummary.watchToday().first,
              ReadModelReaders.opsDailySummary.fromRow,
            ),
            (
              ReadModelTables.ledgerTrust,
              () => m.ledgerTrust.watchGrade().first,
              ReadModelReaders.ledgerTrust.fromRow,
            ),
            (
              ReadModelTables.reportArchive,
              () => m.performance.reportArchive(),
              ReadModelReaders.reportArchive.fromRow,
            ),
          ];
      for (final (
            ReadModelTable t,
            Future<Object> Function() read,
            Object Function(ReadModelRow) fromRow,
          )
          in cases) {
        final ReadModelRow live = _row(t);
        src.put(t.name, <ReadModelRow>[
          _row(
            t,
            mode: RunMode.simInternal,
            over: <String, Object?>{'as_of': null},
          ),
          live,
        ]);
        expect(await read(), fromRow(live), reason: t.name);
        expect(src.queries.last.equals['mode'], RunMode.live.wire);
      }
    });

    test('묶음 화면 모드 = 그 모드 행(SIM 묶음은 SIM 행 · LIVE 행 무시)', () async {
      final ReadModelRow sim = _row(
        ReadModelTables.safetyState,
        mode: RunMode.simInternal,
        over: <String, Object?>{'breaker_label': '모의'},
      );
      src.put(ReadModelTables.safetyState.name, <ReadModelRow>[
        _row(ReadModelTables.safetyState),
        sim,
      ]);
      final ViewerReadModels simModels = ViewerReadModels(
        source: src,
        mode: RunMode.simInternal,
      );
      final SafetyState s = await simModels.safety.watchState().first;
      expect(s, ReadModelReaders.safetyState.fromRow(sim));
      expect(s.breakerLabel, '모의');
      expect(src.queries.last.equals['mode'], RunMode.simInternal.wire);
    });

    test('watchSleeves = sleeve_catalog 받은 순서', () async {
      final ReadModelRow row = _row(ReadModelTables.configView);
      src.put(ReadModelTables.configView.name, <ReadModelRow>[row]);
      expect(await m.config.watchSleeves().first, sleeveCatalogOfRow(row));
    });

    test(
      '행 없음 = ReadModelRowMissing · 행 둘 = FormatException(고르지 않는다)',
      () async {
        await expectLater(
          m.safety.watchState().first,
          throwsA(isA<ReadModelRowMissing>()),
        );
        src.put(ReadModelTables.safetyState.name, <ReadModelRow>[
          _row(ReadModelTables.safetyState),
          _row(ReadModelTables.safetyState),
        ]);
        await expectLater(
          m.safety.watchState().first,
          throwsA(isA<FormatException>()),
        );
      },
    );

    test('행이 바뀌면 다시 낸다 · 못 읽는 행 = 스트림 FormatException', () async {
      final List<Object> got = <Object>[];
      final StreamSubscription<SafetyState> sub = m.safety.watchState().listen(
        got.add,
        onError: got.add,
      );
      await pumpEventQueue();
      src.put(ReadModelTables.safetyState.name, <ReadModelRow>[
        _row(ReadModelTables.safetyState),
      ]);
      await pumpEventQueue();
      src.put(ReadModelTables.safetyState.name, <ReadModelRow>[
        _row(
          ReadModelTables.safetyState,
          over: <String, Object?>{'breaker_level': 'NOPE'},
        ),
      ]);
      await pumpEventQueue();
      await sub.cancel();
      expect(got.first, isA<ReadModelRowMissing>());
      expect(got[1], isA<SafetyState>());
      expect(got.last, isA<FormatException>());
    });
  });

  group('키 한 행 창구', () {
    test(
      'watchEvent · watchBlindReviewCard · monthlyReport · findById',
      () async {
        final ReadModelRow ev = _row(ReadModelTables.rebalanceEvent);
        src.put(ReadModelTables.rebalanceEvent.name, <ReadModelRow>[
          ev,
          _row(
            ReadModelTables.rebalanceEvent,
            over: <String, Object?>{'event_id': 'other'},
          ),
        ]);
        expect(
          await m.rebalance.watchEvent(ev['event_id']! as String).first,
          ReadModelReaders.rebalanceEvent.fromRow(ev),
        );
        final ReadModelRow br = _row(ReadModelTables.blindReview);
        src.put(ReadModelTables.blindReview.name, <ReadModelRow>[br]);
        expect(
          await m.journal
              .watchBlindReviewCard(br['decision_id']! as String)
              .first,
          ReadModelReaders.blindReview.fromRow(br),
        );
        final ReadModelRow mr = _row(ReadModelTables.monthlyReport);
        src.put(ReadModelTables.monthlyReport.name, <ReadModelRow>[mr]);
        expect(
          await m.performance.monthlyReport(mr['yyyy_mm']! as String),
          ReadModelReaders.monthlyReport.fromRow(mr),
        );
        await expectLater(
          m.performance.monthlyReport('1999-01'),
          throwsA(isA<ReadModelRowMissing>()),
        );
        final ReadModelRow ad = _row(ReadModelTables.advice);
        src.put(ReadModelTables.advice.name, <ReadModelRow>[ad]);
        expect(
          await m.advice.findById(ad['advice_id']! as String),
          ReadModelReaders.advice.fromRow(ad),
        );
        expect(await m.advice.findById('없는-id'), isNull);
      },
    );

    test('watchRebalanceScope — 행 없음 = null · scope 두 칸 null = null · 있으면 scope(id = event_id)', () async {
      final ReadModelRow ev = _row(ReadModelTables.rebalanceEvent);
      final String id = ev['event_id']! as String;
      expect(await m.journal.watchRebalanceScope(id).first, isNull);
      src.put(ReadModelTables.rebalanceEvent.name, <ReadModelRow>[
        <String, Object?>{...ev, 'scope_label': null, 'scope_range': null},
      ]);
      expect(await m.journal.watchRebalanceScope(id).first, isNull);
      src.put(ReadModelTables.rebalanceEvent.name, <ReadModelRow>[ev]);
      final JournalRebalanceScope? s = await m.journal
          .watchRebalanceScope(id)
          .first;
      expect(s, ReadModelReaders.rebalanceScope.fromRow(ev));
      expect(s!.rebalanceEventId, id);
      src.put(ReadModelTables.rebalanceEvent.name, <ReadModelRow>[
        <String, Object?>{...ev, 'scope_range': null},
      ]);
      await expectLater(
        m.journal.watchRebalanceScope(id).first,
        throwsA(isA<FormatException>()),
      );
    });

    test('fillsOfAdvice = 빈 목록(K40 뷰어 판)', () async {
      expect(await m.advice.fillsOfAdvice('a'), isEmpty);
    });
  });

  group('구간 · 기본 행(미결 223 ⓓ)', () {
    void putContext() {
      src.put(ReadModelTables.perfContext.name, <ReadModelRow>[
        _row(
          ReadModelTables.perfContext,
          over: <String, Object?>{
            'range_preset_code': 'LAST_3M',
            'is_default': true,
            'drawdown_period_label': '기본',
          },
        ),
        _row(
          ReadModelTables.perfContext,
          over: <String, Object?>{
            'range_preset_code': 'YTD',
            'is_default': false,
            'drawdown_period_label': '올해',
          },
        ),
      ]);
    }

    test(
      'drawdownContext(null) = is_default 행 · 프리셋 = 그 행 · 사용자 지정 = 불가',
      () async {
        putContext();
        expect((await m.performance.drawdownContext()).periodLabel, '기본');
        expect(
          (await m.performance.drawdownContext(
            range: _custom.copyWith(presetCode: 'YTD'),
          )).periodLabel,
          '올해',
        );
        await expectLater(
          m.performance.drawdownContext(range: _custom),
          _unsupported,
        );
      },
    );

    test('contribution(프리셋) = 그 행 · 사용자 지정 = 불가', () async {
      putContext();
      final ContributionVm vm = await m.performance.contribution(
        range: _custom.copyWith(presetCode: 'YTD'),
      );
      expect(vm, isA<ContributionVm>());
      expect(src.queries.last.equals['range_preset_code'], 'YTD');
      await expectLater(
        m.performance.contribution(range: _custom),
        _unsupported,
      );
    });

    test('executionGap.monthly(null) = is_default 행 · 달 = 그 행', () async {
      src.put(ReadModelTables.executionGap.name, <ReadModelRow>[
        _row(ReadModelTables.executionGap),
        _row(
          ReadModelTables.executionGap,
          over: <String, Object?>{'yyyy_mm': '2026-09', 'is_default': false},
        ),
      ]);
      await m.executionGap.monthly();
      expect(src.queries.last.equals['is_default'], isTrue);
      await m.executionGap.monthly(yyyyMm: '2026-09');
      expect(src.queries.last.equals['yyyy_mm'], '2026-09');
      expect(src.queries.last.equals.containsKey('is_default'), isFalse);
    });

    test('series = 기본 구간 시리즈 + 그 점(series_rank 차례) · 구간 지정 = 불가', () async {
      final ReadModelRow head = _row(ReadModelTables.performanceSeries);
      final ReadModelRow p = _row(ReadModelTables.performancePoint);
      src.put(ReadModelTables.performanceSeries.name, <ReadModelRow>[head]);
      src.put(ReadModelTables.performancePoint.name, <ReadModelRow>[
        <String, Object?>{...p, 'date': '2026-11-03', 'series_rank': 2},
        <String, Object?>{...p, 'date': '2026-11-01', 'series_rank': 1},
        <String, Object?>{
          ...p,
          'date': '2026-11-02',
          'series_rank': 1,
          'metric': 'MWR',
        },
      ]);
      final PerformanceSeries s = await m.performance.series(
        metric: PerfMetric.twr,
        granularity: PerfGranularity.daily,
        cumulative: true,
      );
      expect(s.points.map((PerfPoint x) => x.date.yyyyMmDd).toList(), <String>[
        '2026-11-01',
        '2026-11-03',
      ]);
      await expectLater(
        m.performance.series(
          metric: PerfMetric.twr,
          granularity: PerfGranularity.daily,
          cumulative: true,
          range: _custom,
        ),
        _unsupported,
      );
    });
  });

  group('목록 봉투 창구 — watchRhythm', () {
    ReadModelRow env({String? label}) => <String, Object?>{
      'row_version': 1,
      'lease_epoch': 1,
      'pushed_at': '2026-11-24T00:00:00Z',
      'mode': RunMode.live.wire,
      'list_code': ReadModelListCodes.opsStatusWatchRhythm,
      'as_of': _asOf,
      'empty_kind': EmptyKind.noData.wire,
      'empty_label': label,
      'filtered_empty_label': null,
      'scope_empty_label': null,
    };

    test('행 = rhythm(받은 순서 · 전부) · 봉투 = 그 창구 행 · hasMore false', () async {
      final ReadModelRow ops = _row(ReadModelTables.opsSummary);
      src.put(ReadModelTables.opsSummary.name, <ReadModelRow>[ops]);
      src.put(ReadModelTables.listEnvelope.name, <ReadModelRow>[
        <String, Object?>{
          ...env(label: '다른 창구'),
          'list_code': ReadModelListCodes.journalWatchTimeline,
        },
        env(),
      ]);
      final ListResult<OpsRhythmRow> r = await m.opsSummary.watchRhythm().first;
      expect(r.rows, opsRhythmOfRow(ops));
      expect(r.hasMore, isFalse);
      expect(r.emptyLabel, isNull);
      expect(r.asOf.tradeDate.yyyyMmDd, '2026-11-21');
    });

    // 🆕 R297(01 §8 미결 285) — 목록 열이 없는 봉투 창구도 행 표 목록 창구와 같은 길이다.
    test('봉투 행 없음 = 부재(게이트 무변경) · 봉투가 오면 다시 낸다 · 사라지면 다시 부재', () async {
      src.put(ReadModelTables.opsSummary.name, <ReadModelRow>[
        _row(ReadModelTables.opsSummary),
      ]);
      // 다른 모드 · 다른 창구의 봉투로 메우지 않는다.
      final List<ReadModelRow> others = <ReadModelRow>[
        <String, Object?>{...env(), 'mode': RunMode.simBroker.wire},
        <String, Object?>{
          ...env(),
          'list_code': ReadModelListCodes.journalWatchTimeline,
        },
      ];
      void putEnv(List<ReadModelRow> rows) =>
          src.put(ReadModelTables.listEnvelope.name, rows);
      putEnv(others);
      final List<Object> got = <Object>[];
      final StreamSubscription<ListResult<OpsRhythmRow>> sub = m.opsSummary
          .watchRhythm()
          .listen(got.add, onError: got.add);
      await pumpEventQueue();
      final Object before = got.last;
      putEnv(<ReadModelRow>[...others, env()]);
      await pumpEventQueue();
      final Object came = got.last;
      putEnv(others);
      await pumpEventQueue();
      final Object gone = got.last;
      await sub.cancel();
      expect(came, isA<ListResult<OpsRhythmRow>>());
      for (final Object e in <Object>[before, gone]) {
        expect(
          e,
          isA<ReadModelRowMissing>()
              .having(
                (ReadModelRowMissing x) => x.table,
                'table',
                ReadModelTables.listEnvelope.name,
              )
              .having(
                (ReadModelRowMissing x) => x.key,
                'key',
                <String, Object?>{
                  'mode': RunMode.live.wire,
                  'list_code': ReadModelListCodes.opsSummaryWatchRhythm,
                },
              ),
        );
        for (final ReadModelGate g in ReadModelGate.values) {
          expect(readModelGateAfter(g, e), g);
        }
      }
    });

    test('행도 봉투도 없음(첫 push 전) = 부재 하나(행 표)', () async {
      final List<Object> got = <Object>[];
      final StreamSubscription<ListResult<OpsRhythmRow>> sub = m.opsSummary
          .watchRhythm()
          .listen(got.add, onError: got.add);
      await pumpEventQueue();
      await sub.cancel();
      expect(
        got.single,
        isA<ReadModelRowMissing>().having(
          (ReadModelRowMissing x) => x.table,
          'table',
          ReadModelTables.opsSummary.name,
        ),
      );
    });

    test(
      '🔴 봉투 행이 있는데 꼴 틀림 · 둘 · 다른 list_code · 못 읽는 리듬 = FormatException 그대로',
      () async {
        src.put(ReadModelTables.opsSummary.name, <ReadModelRow>[
          _row(ReadModelTables.opsSummary),
        ]);
        for (final (String what, List<ReadModelRow> rows)
            in <(String, List<ReadModelRow>)>[
              ('열 없음', <ReadModelRow>[env()..remove('empty_label')]),
              ('칸 0', <ReadModelRow>[<String, Object?>{}]),
              ('갈래 모름', <ReadModelRow>[env()..['empty_kind'] = 'X']),
              ('as_of 글자', <ReadModelRow>[env()..['as_of'] = 'x']),
              ('list_code 다름', <ReadModelRow>[env()..['list_code'] = 'Nope']),
              ('둘', <ReadModelRow>[env(), env()]),
            ]) {
          src.tamper = (ReadModelQuery q, List<ReadModelRow> out) =>
              q.table.name == ReadModelTables.listEnvelope.name ? rows : out;
          await expectLater(
            m.opsSummary.watchRhythm().first,
            throwsA(isA<FormatException>()),
            reason: what,
          );
        }
        src.tamper = null;
        // 못 읽는 리듬 + 봉투 없음 — 부재가 «못 읽음»을 가리지 않는다.
        src.put(ReadModelTables.opsSummary.name, <ReadModelRow>[
          _row(
            ReadModelTables.opsSummary,
            over: <String, Object?>{'rhythm': null},
          ),
        ]);
        await expectLater(
          m.opsSummary.watchRhythm().first,
          throwsA(isA<FormatException>()),
        );
      },
    );
  });

  group('서지 않는 창구 = UnsupportedError(빈 값 · 지어낸 차례 0)', () {
    test('엔진이 보내지 않는 목록 · 체인 조각 · 원천 열 0', () async {
      const DateRange r = _custom;
      final List<(String, Future<Object?> Function())>
      cases = <(String, Future<Object?> Function())>[
        ('findByDecisionId', () => m.journal.findByDecisionId('d')),
        ('chainOf', () => m.journal.chainOf('d')),
        ('fillChain', () => m.journal.fillChain('e')),
        ('watchFilterCatalog', () => m.journal.watchFilterCatalog().first),
        ('watchTimelineBadges', () => m.journal.watchTimelineBadges().first),
        ('watchDecisionDetail', () => m.journal.watchDecisionDetail('d').first),
        ('draftFormSpec', () => m.journal.draftFormSpec('d')),
        ('watchUnknownBoard', () => m.journal.watchUnknownBoard().first),
        (
          'watchDecisionJournal',
          () => m.journal.watchDecisionJournal('d').first,
        ),
        ('watchInbox', () => m.advice.watchInbox().first),
        ('watchHistory', () => m.advice.watchHistory(range: r).first),
        (
          'watchManualFillFormSpec',
          () => m.advice.watchManualFillFormSpec().first,
        ),
        ('watchHoldings', () => m.holdings.watchHoldings().first),
        (
          'watchHoldingsOverview',
          () => m.holdings.watchHoldingsOverview().first,
        ),
        ('watchHoldingDetail', () => m.holdings.watchHoldingDetail('h').first),
        (
          'afterTaxLadder',
          () => m.performance.afterTaxLadder(fiscalYear: '2026'),
        ),
        ('annualReview', () => m.performance.annualReview()),
        ('goalPath', () => m.performance.goalPath(yyyyMm: '2026-10')),
        ('watchEvents', () => m.rebalance.watchEvents(range: r).first),
        ('watchNext', () => m.rebalance.watchNext().first),
        ('watchCenter', () => m.alerts.watchCenter(p0Only: false).first),
        ('watchAlert', () => m.alerts.watchAlert('a').first),
        ('watchHome', () => m.settings.watchHome().first),
        ('watchOperations', () => m.settings.watchOperations().first),
        ('watchCredentials', () => m.settings.watchCredentials().first),
        ('watchAccountMapping', () => m.settings.watchAccountMapping().first),
        ('watchContribution', () => m.settings.watchContribution().first),
        (
          'watchDiagnosticsScreen',
          () => m.settings.watchDiagnosticsScreen().first,
        ),
        ('watchExternalHoldings', () => m.ledger.watchExternalHoldings().first),
        ('watchRepairs', () => m.ledger.watchRepairs().first),
        ('watchConnections', () => m.opsStatus.watchConnections().first),
        ('watchDeviceAccess', () => m.opsStatus.watchDeviceAccess().first),
        ('watchBackup', () => m.opsStatus.watchBackup().first),
        ('watchDiagnostics', () => m.opsStatus.watchDiagnostics().first),
        ('watchAnnualReview', () => m.opsStatus.watchAnnualReview().first),
        ('watchDeviceRisk', () => m.opsStatus.watchDeviceRisk().first),
        (
          'watchSelfReportSession',
          () => m.ledgerTrust.watchSelfReportSession('2026-10', 'A').first,
        ),
        ('watchRolling', () => m.executionGap.watchRolling().first),
      ];
      for (final (String what, Future<Object?> Function() call) in cases) {
        await expectLater(call(), _unsupported, reason: what);
      }
      expect(cases, hasLength(38));
      expect(src.queries, isEmpty, reason: '서지 않는 창구는 원천을 부르지 않는다');
    });
  });

  group('버전 게이트(M4-8 · 미결 223 ⓔ)', () {
    ReadModelRow stamp({int? schema, String? contract}) => _row(
      ReadModelTables.configView,
      over: <String, Object?>{
        'schema_version': schema ?? schemaVersion,
        'contract_version': contract ?? contractVersion,
      },
    );

    test(
      '그 모드 행의 스탬프 — 같음 ok · minor 큼 degraded · schema 다름 incompatible',
      () async {
        src.put(ReadModelTables.configView.name, <ReadModelRow>[stamp()]);
        expect(await m.watchGate().first, ReadModelGate.ok);
        final ContractVersion me = ContractVersion.tryParse(contractVersion)!;
        src.put(ReadModelTables.configView.name, <ReadModelRow>[
          stamp(contract: '${me.major}.${me.minor + 1}.0'),
        ]);
        expect(await m.watchGate().first, ReadModelGate.degraded);
        src.put(ReadModelTables.configView.name, <ReadModelRow>[
          stamp(schema: schemaVersion + 1),
        ]);
        expect(await m.watchGate().first, ReadModelGate.incompatible);
      },
    );

    test('행 둘 · 칸이 모자람 · 판정 중 예외 · 원천의 다른 오류 = incompatible', () async {
      for (final List<ReadModelRow> rows in <List<ReadModelRow>>[
        <ReadModelRow>[stamp(), stamp()],
        <ReadModelRow>[stamp()..remove('schema_version')],
        <ReadModelRow>[stamp()..['hash_format_version'] = null],
        <ReadModelRow>[stamp(contract: '1.x')],
        // 판 칸의 수가 정수를 넘는다 — 판정 중에 던져도 날것으로 새지 않는다(앞 값 유지가 ok 로 남는다).
        <ReadModelRow>[stamp(contract: '1.99999999999999999999.0')],
        <ReadModelRow>[
          <String, Object?>{'mode': RunMode.live.wire},
        ],
      ]) {
        src.put(ReadModelTables.configView.name, rows);
        expect(
          await m.watchGate().first,
          ReadModelGate.incompatible,
          reason: '$rows',
        );
      }
      src.failure = const FormatException('모르는 오류');
      expect(await m.watchGate().first, ReadModelGate.incompatible);
    });

    // 🆕 R310(01 §8 미결 286) — 업데이트로 풀리지 않는다: 아직 올리지 않았거나(첫 push 전) 화면 모드가 운영 폰과 다르다.
    group('그 모드 행 없음 = 부재(게이트 값이 아니다)', () {
      final Matcher missing = isA<ReadModelRowMissing>()
          .having(
            (ReadModelRowMissing e) => e.table,
            'table',
            ReadModelTables.configView.name,
          )
          .having((ReadModelRowMissing e) => e.key, 'key', <String, Object?>{
            'mode': RunMode.live.wire,
          });

      test('표가 비었다 · 다른 모드 행뿐 = 오류 하나 · 값 0(첫 값 전 = 본문을 그릴 근거 0)', () async {
        for (final List<ReadModelRow> rows in <List<ReadModelRow>>[
          <ReadModelRow>[],
          <ReadModelRow>[
            <String, Object?>{...stamp(), 'mode': RunMode.simBroker.wire},
            <String, Object?>{
              ...stamp(schema: schemaVersion + 1),
              'mode': RunMode.simInternal.wire,
            },
          ],
        ]) {
          src.put(ReadModelTables.configView.name, rows);
          final List<Object> got = <Object>[];
          final StreamSubscription<ReadModelGate> sub = m.watchGate().listen(
            got.add,
            onError: got.add,
          );
          await pumpEventQueue();
          await sub.cancel();
          expect(got.single, missing);
          for (final ReadModelGate g in ReadModelGate.values) {
            expect(readModelGateAfter(g, got.single), g);
          }
        }
      });

      test('스트림은 닫히지 않는다 — 행이 오면 그 판정 · 사라지면 다시 부재(앞 값을 바꾸는 값 0)', () async {
        final List<Object> got = <Object>[];
        final StreamSubscription<ReadModelGate> sub = m.watchGate().listen(
          got.add,
          onError: got.add,
          onDone: () => got.add('닫힘'),
        );
        await pumpEventQueue();
        for (final List<ReadModelRow> rows in <List<ReadModelRow>>[
          <ReadModelRow>[stamp()],
          <ReadModelRow>[],
          <ReadModelRow>[stamp(schema: schemaVersion + 1)],
          <ReadModelRow>[],
          <ReadModelRow>[stamp()],
        ]) {
          src.put(ReadModelTables.configView.name, rows);
          await pumpEventQueue();
        }
        await sub.cancel();
        expect(got, <Object>[
          missing,
          ReadModelGate.ok,
          missing,
          ReadModelGate.incompatible,
          missing,
          ReadModelGate.ok,
        ]);
      });

      test('찾은 자리 = 이 묶음의 화면 모드', () async {
        src.put(ReadModelTables.configView.name, <ReadModelRow>[stamp()]);
        for (final RunMode mode in RunMode.values) {
          final Stream<ReadModelGate> gate = ViewerReadModels(
            source: src,
            mode: mode,
          ).watchGate();
          if (mode == RunMode.live) {
            expect(await gate.first, ReadModelGate.ok);
          } else {
            await expectLater(
              gate.first,
              throwsA(
                isA<ReadModelRowMissing>().having(
                  (ReadModelRowMissing e) => e.key,
                  'key',
                  <String, Object?>{'mode': mode.wire},
                ),
              ),
            );
          }
        }
      });
    });

    test(
      'readModelGateAfter — 못 읽음(FormatException) = incompatible · 그 밖 = 그대로',
      () {
        for (final ReadModelGate g in ReadModelGate.values) {
          expect(
            readModelGateAfter(g, const FormatException('x')),
            ReadModelGate.incompatible,
          );
          expect(
            readModelGateAfter(
              g,
              const ReadModelRowMissing('rm_x', <String, Object?>{}),
            ),
            g,
          );
          expect(readModelGateAfter(g, StateError('net')), g);
        }
      },
    );
  });

  group('조회 — 표 상수 안의 열만', () {
    test(
      '모르는 열 = ArgumentError · 규칙 5조 칸 · 표 열 = 받음 · limit 음수 = ArgumentError',
      () {
        expect(
          () => ReadModelQuery(
            ReadModelTables.safetyState,
            equals: const <String, Object?>{'nope': 1},
          ),
          throwsA(isA<ArgumentError>()),
        );
        expect(
          () => ReadModelQuery(
            ReadModelTables.safetyState,
            orderBy: const <ReadModelOrder>[ReadModelOrder('event_id')],
          ),
          throwsA(isA<ArgumentError>()),
        );
        expect(
          () => ReadModelQuery(ReadModelTables.safetyState, limit: -1),
          throwsA(isA<ArgumentError>()),
        );
        expect(
          ReadModelQuery(
            ReadModelTables.safetyState,
            equals: const <String, Object?>{'mode': 'LIVE', 'row_version': 1},
            orderBy: const <ReadModelOrder>[ReadModelOrder('breaker_level')],
            limit: 0,
          ).limit,
          0,
        );
      },
    );
  });
}
