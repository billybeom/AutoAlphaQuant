// 🆕 R290(설계 13 §8 R290 · R277 VC9 · 01 §8 미결 242 ⓕ · 계약 v1.39 §48 K339~K342) — 행 표 목록 창구 V3(메모리 원천).
//
// 🔴 소속 = 그 창구 차례 열이 비지 않은 행 · 차례 = 그 열 오름차순(뷰어 재정렬 0) · 인자 = 열 같음 · 거래일 양끝 · 알림 min.
// 🔴 빈 문장 = 엔진 글자 차례(회차 → 전체 빔 → 필터) · 🆕 R297 봉투 행 없음 = 부재 · 무필터 0행 + 빈 문장 없음 = 부재.
// 🔴 원천이 조건 · 차례를 어기면 던진다(목록 밖 행을 섞지 않는다).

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
      observedAt: DateTime.utc(2026, 11, 30),
      tradeDate: const TradeDate('2026-11-27'),
      source: AsOfSource.localSqlite,
      staleAfter: const Duration(hours: 26),
      label: '기준 2026-11-27',
    ).toJson(),
  ),
) as Map<String, Object?>;

ReadModelRow _row(
  ReadModelTable t, {
  RunMode mode = RunMode.live,
  Map<String, Object?> over = const <String, Object?>{},
}) => <String, Object?>{...rowOf(t), 'mode': mode.wire, ...over};

ReadModelRow _env(
  String code, {
  RunMode mode = RunMode.live,
  EmptyKind kind = EmptyKind.noData,
  String? label,
  String? filtered,
  String? scope,
}) => <String, Object?>{
  'row_version': 1,
  'lease_epoch': 1,
  'pushed_at': '2026-11-30T00:00:00Z',
  'mode': mode.wire,
  'list_code': code,
  'as_of': _asOf,
  'empty_kind': kind.wire,
  'empty_label': label,
  'filtered_empty_label': filtered,
  'scope_empty_label': scope,
};

const DateRange _all = DateRange(
  from: TradeDate('2000-01-01'),
  to: TradeDate('2099-12-31'),
  label: '전체',
);

DateRange _days(String from, String to) =>
    DateRange(from: TradeDate(from), to: TradeDate(to));

Matcher _throws<T>() => throwsA(isA<T>());

/// 🆕 R297 봉투 행 부재 — 그 모드 · 그 창구의 봉투 행을 찾았는데 없다.
Matcher _noEnvelope(String code, {RunMode mode = RunMode.live}) =>
    isA<ReadModelRowMissing>()
        .having(
          (ReadModelRowMissing e) => e.table,
          'table',
          ReadModelTables.listEnvelope.name,
        )
        .having((ReadModelRowMissing e) => e.key, 'key', <String, Object?>{
          'mode': mode.wire,
          'list_code': code,
        });

/// 스트림이 처음 낸 것(값 또는 오류 — 값이면 그 값이 그대로 단언에 걸린다).
Future<Object> _firstOf(Stream<Object> s) async {
  try {
    return await s.first;
  } on Object catch (e) {
    return e;
  }
}

/// 게이트 무변경(어느 상태에서든).
void _expectGateKept(Object error, String reason) {
  expect(
    <ReadModelGate>[
      for (final ReadModelGate g in ReadModelGate.values)
        readModelGateAfter(g, error),
    ],
    ReadModelGate.values,
    reason: reason,
  );
}

/// 무필터 창구 하나 — 표 · 차례 열 · 봉투 · 키 열 · 부르기 · 읽개.
final class _Window {
  const _Window(
    this.table,
    this.rank,
    this.code,
    this.keyColumn,
    this.read,
    this.decode,
  );

  final ReadModelTable table;
  final String rank;
  final String code;
  final String keyColumn;
  final Stream<ListResult<Object>> Function(ViewerReadModels) read;
  final Object Function(ReadModelRow) decode;
}

/// 🆕 R297 봉투가 있는 행 표 목록 창구 하나 — 이름 · 봉투 · 표 · 그 창구에 드는 행의 칸 · 부르기.
final class _Listing {
  const _Listing(this.what, this.code, this.table, this.over, this.read);

  final String what;
  final String code;
  final ReadModelTable table;
  final Map<String, Object?> over;
  final Stream<ListResult<Object>> Function(ViewerReadModels) read;
}

final List<_Window> _windows = <_Window>[
  _Window(
    ReadModelTables.rebalanceEvent,
    'events_rank',
    ReadModelListCodes.rebalanceWatchEvents,
    'event_id',
    (ViewerReadModels m) => m.rebalance.watchEvents(),
    ReadModelReaders.rebalanceEvent.fromRow,
  ),
  _Window(
    ReadModelTables.ledgerDiff,
    'open_diffs_rank',
    ReadModelListCodes.ledgerWatchOpenDiffs,
    'diff_id',
    (ViewerReadModels m) => m.ledger.watchOpenDiffs(),
    ReadModelReaders.ledgerDiff.fromRow,
  ),
  _Window(
    ReadModelTables.blindReview,
    'queue_rank',
    ReadModelListCodes.journalWatchBlindReviewQueue,
    'decision_id',
    (ViewerReadModels m) => m.journal.watchBlindReviewQueue(),
    ReadModelReaders.blindReview.fromRow,
  ),
];

void main() {
  late MemorySource src;
  late ViewerReadModels m;

  setUp(() {
    src = MemorySource();
    m = ViewerReadModels(source: src, mode: RunMode.live);
  });

  tearDown(() => unawaited(src.close()));

  ReadModelQuery lastOf(ReadModelTable t) =>
      src.queries.lastWhere((ReadModelQuery q) => q.table.name == t.name);

  void putEnv(List<ReadModelRow> rows) =>
      src.put(ReadModelTables.listEnvelope.name, rows);

  group('무필터 목록 창구 3 — 회차 · 원장 차이 · blind 대기', () {
    test('소속 = 차례 열이 비지 않은 그 모드 행 · 차례 = 그 열 오름차순 · 봉투 그대로', () async {
      for (final _Window w in _windows) {
        ReadModelRow r(
          String key,
          Object? rank, {
          RunMode mode = RunMode.live,
        }) => _row(
          w.table,
          mode: mode,
          over: <String, Object?>{w.keyColumn: key, w.rank: rank},
        );
        // 키 글자 차례 · 받은 차례 · 차례 열이 서로 다르다 — 남는 것은 차례 열뿐.
        src.put(w.table.name, <ReadModelRow>[
          r('a', 3),
          r('b', 1),
          r('밖', null),
          r('다른 모드', 1, mode: RunMode.simBroker),
          r('c', 2),
          r('d', 10),
        ]);
        putEnv(<ReadModelRow>[
          _env(w.code, mode: RunMode.simBroker, label: '다른 모드 봉투'),
          _env(ReadModelListCodes.journalWatchTimeline, label: '다른 창구'),
          _env(w.code),
        ]);
        final ListResult<Object> got = await w.read(m).first;
        expect(got.rows, <Object>[
          for (final String k in <String>['b', 'c', 'a', 'd'])
            w.decode(r(k, 1)),
        ], reason: w.code);
        expect(got.hasMore, isFalse);
        expect(got.emptyLabel, isNull);
        expect(got.emptyKind, EmptyKind.noData);
        expect(got.asOf.tradeDate.yyyyMmDd, '2026-11-27');
        final ReadModelQuery q = lastOf(w.table);
        expect(q.equals, <String, Object?>{'mode': RunMode.live.wire});
        expect(q.notNull, <String>[w.rank]);
        expect(q.between, isEmpty);
        expect(q.within, isEmpty);
        expect(q.orderBy.single.column, w.rank);
        expect(q.orderBy.single.descending, isFalse);
        expect(q.limit, isNull, reason: '개수 인자가 없는 창구 = 자르지 않는다');
      }
    });

    test('비었다 = 봉투 빈 문장(엔진 글자 · 갈래 그대로)', () async {
      for (final _Window w in _windows) {
        putEnv(<ReadModelRow>[
          _env(
            w.code,
            kind: EmptyKind.notApplicable,
            label: '엔진 빈 문장',
            filtered: '필터 글자',
            scope: '회차 글자',
          ),
        ]);
        final ListResult<Object> got = await w.read(m).first;
        expect(got.rows, isEmpty, reason: w.code);
        expect(got.emptyKind, EmptyKind.notApplicable);
        expect(got.emptyLabel, '엔진 빈 문장');
        expect(got.hasMore, isFalse);
      }
    });

    test('못 읽는 행 하나 = FormatException', () async {
      for (final _Window w in _windows) {
        putEnv(<ReadModelRow>[_env(w.code)]);
        src.put(w.table.name, <ReadModelRow>[
          _row(w.table, over: <String, Object?>{w.rank: 1}),
        ]);
        expect((await w.read(m).first).rows, hasLength(1), reason: w.code);
        src.put(w.table.name, <ReadModelRow>[
          _row(w.table, over: <String, Object?>{w.rank: 1}),
          _row(w.table, over: <String, Object?>{w.rank: 2, w.keyColumn: null}),
        ]);
        await expectLater(
          w.read(m).first,
          _throws<FormatException>(),
          reason: w.code,
        );
      }
    });

    test(
      '0행 + 봉투 빈 문장 null = 덜 왔다 → ReadModelRowMissing · 행이 오면 다시 낸다',
      () async {
        for (final _Window w in _windows) {
          putEnv(<ReadModelRow>[
            _env(w.code, filtered: '필터 글자', scope: '회차 글자'),
          ]);
          final List<Object> got = <Object>[];
          final StreamSubscription<ListResult<Object>> sub = w
              .read(m)
              .listen(got.add, onError: got.add);
          await pumpEventQueue();
          expect(got.last, isA<ReadModelRowMissing>(), reason: w.code);
          expect((got.last as ReadModelRowMissing).table, w.table.name);
          src.put(w.table.name, <ReadModelRow>[
            _row(w.table, over: <String, Object?>{w.rank: 1}),
          ]);
          await pumpEventQueue();
          expect(
            (got.last as ListResult<Object>).rows,
            hasLength(1),
            reason: w.code,
          );
          await sub.cancel();
        }
      },
    );

    test('행 · 봉투 어느 쪽이 바뀌어도 다시 낸다 · 목록에서 빠진 행(차례 null) = 빠진다', () async {
      for (final _Window w in _windows) {
        ReadModelRow r(String key, Object? rank) => _row(
          w.table,
          over: <String, Object?>{w.keyColumn: key, w.rank: rank},
        );
        src.put(w.table.name, <ReadModelRow>[r('a', 1), r('b', 2)]);
        putEnv(<ReadModelRow>[_env(w.code)]);
        final List<ListResult<Object>> got = <ListResult<Object>>[];
        final StreamSubscription<ListResult<Object>> sub = w
            .read(m)
            .listen(got.add);
        await pumpEventQueue();
        expect(got.last.rows, hasLength(2));
        src.put(w.table.name, <ReadModelRow>[r('a', null), r('b', 1)]);
        await pumpEventQueue();
        expect(got.last.rows, <Object>[w.decode(r('b', 1))]);
        putEnv(<ReadModelRow>[_env(w.code, kind: EmptyKind.notLoaded)]);
        await pumpEventQueue();
        expect(got.last.emptyKind, EmptyKind.notLoaded);
        await sub.cancel();
      }
    });

    test('구독 취소 = 다음 변경을 기다리지 않는다(R250 V6 교훈)', () async {
      for (final _Window w in _windows) {
        putEnv(<ReadModelRow>[_env(w.code, label: '빔')]);
        final StreamSubscription<ListResult<Object>> sub = w
            .read(m)
            .listen((_) {});
        await pumpEventQueue();
        await sub.cancel().timeout(const Duration(seconds: 2));
      }
    });
  });

  // 🆕 R297(01 §8 미결 285 · 13 §8 R293 ⑥) — 행을 다 보내지 못한 표의 봉투는 보내지 않는다(R293) → 첫 push 부터 그 표만 막히면
  // 봉투 행이 서버에 아예 없다. 업데이트로 풀리지 않는다 = 부재.
  group('봉투 행 없음 = 부재 — 행 표 목록 창구 전부', () {
    const String journalCode = ReadModelListCodes.journalWatchTimeline;
    // 창구(일지 = 인자 꼴마다 하나).
    final List<_Listing> lists = <_Listing>[
      for (final _Window w in _windows)
        _Listing(w.code, w.code, w.table, <String, Object?>{w.rank: 1}, w.read),
      for (final (
            String what,
            Stream<ListResult<Object>> Function(ViewerReadModels) read,
          )
          in <(String, Stream<ListResult<Object>> Function(ViewerReadModels))>[
            (
              '일지(구간만)',
              (ViewerReadModels x) => x.journal.watchTimeline(range: _all),
            ),
            (
              '일지(슬리브)',
              (ViewerReadModels x) =>
                  x.journal.watchTimeline(range: _all, sleeve: SleeveId.a),
            ),
            (
              '일지(회차)',
              (ViewerReadModels x) =>
                  x.journal.watchTimeline(range: _all, rebalanceEventId: 'ev'),
            ),
          ])
        _Listing(what, journalCode, ReadModelTables.journal, <String, Object?>{
          'timeline_rank': 1,
          'trade_date': '2026-11-10',
          'sleeve': SleeveId.a.wire,
          'rebalance_event_id': 'ev',
        }, read),
    ];

    test('행이 있어도 · 없어도 부재 · 게이트 무변경 — 다른 모드 · 다른 창구의 봉투로 메우지 않는다', () async {
      for (final _Listing l in lists) {
        for (final List<ReadModelRow> others in <List<ReadModelRow>>[
          <ReadModelRow>[],
          <ReadModelRow>[
            _env(l.code, mode: RunMode.simBroker, label: '다른 모드'),
            _env(l.code, mode: RunMode.simInternal, label: '다른 모드'),
            for (final String c in ReadModelListCodes.all)
              if (c != l.code) _env(c, label: '다른 창구'),
          ],
        ]) {
          putEnv(others);
          for (final List<ReadModelRow> rows in <List<ReadModelRow>>[
            <ReadModelRow>[],
            <ReadModelRow>[_row(l.table, over: l.over)],
          ]) {
            src.put(l.table.name, rows);
            final String reason = '${l.what} 행 ${rows.length}';
            final Object e = await _firstOf(l.read(m));
            expect(e, _noEnvelope(l.code), reason: reason);
            _expectGateKept(e, reason);
          }
        }
        src.put(l.table.name, <ReadModelRow>[]);
      }
      expect(lists, hasLength(6));
    });

    test('찾은 자리 = 읽은 모드(모의 인자 · 모의 화면)', () async {
      const String queue = ReadModelListCodes.journalWatchBlindReviewQueue;
      const String diffs = ReadModelListCodes.ledgerWatchOpenDiffs;
      const RunMode sim = RunMode.simBroker;
      putEnv(<ReadModelRow>[
        for (final String c in <String>[journalCode, queue, diffs])
          _env(c, label: 'LIVE 봉투'),
      ]);
      final ViewerReadModels x = ViewerReadModels(source: src, mode: sim);
      for (final (String code, Stream<Object> s) in <(String, Stream<Object>)>[
        (journalCode, m.journal.watchTimeline(range: _all, mode: sim)),
        (queue, m.journal.watchBlindReviewQueue(mode: sim)),
        (journalCode, x.journal.watchTimeline(range: _all)),
        (queue, x.journal.watchBlindReviewQueue()),
        (diffs, x.ledger.watchOpenDiffs()),
      ]) {
        expect(await _firstOf(s), _noEnvelope(code, mode: sim), reason: code);
      }
    });

    test('봉투가 오면 다시 낸다 · 사라지면 다시 부재(빈 목록을 지어내지 않는다)', () async {
      for (final _Listing l in lists) {
        putEnv(<ReadModelRow>[]);
        src.put(l.table.name, <ReadModelRow>[_row(l.table, over: l.over)]);
        final List<Object> got = <Object>[];
        final StreamSubscription<ListResult<Object>> sub = l
            .read(m)
            .listen(got.add, onError: got.add);
        await pumpEventQueue();
        expect(got.last, _noEnvelope(l.code), reason: l.what);
        putEnv(<ReadModelRow>[_env(l.code)]);
        await pumpEventQueue();
        expect(
          (got.last as ListResult<Object>).rows,
          hasLength(1),
          reason: l.what,
        );
        putEnv(<ReadModelRow>[]);
        await pumpEventQueue();
        expect(got.last, _noEnvelope(l.code), reason: l.what);
        src.put(l.table.name, <ReadModelRow>[]);
        await pumpEventQueue();
        expect(got.last, _noEnvelope(l.code), reason: l.what);
        putEnv(<ReadModelRow>[_env(l.code, label: '엔진 빈 문장', scope: '회차 글자')]);
        await pumpEventQueue();
        final ListResult<Object> empty = got.last as ListResult<Object>;
        expect(empty.rows, isEmpty, reason: l.what);
        expect(
          empty.emptyLabel,
          l.what == '일지(회차)' ? '회차 글자' : '엔진 빈 문장',
          reason: l.what,
        );
        await sub.cancel();
      }
    });

    test('🔴 봉투 행이 있는데 열 없음 · 꼴 틀림 · 다른 list_code · 둘 = FormatException(incompatible) 그대로', () async {
      for (final _Listing l in lists) {
        ReadModelRow bad(String col, Object? value) =>
            _env(l.code)..[col] = value;
        for (final (String what, List<ReadModelRow> env)
            in <(String, List<ReadModelRow>)>[
              for (final String col in <String>[
                'list_code',
                'as_of',
                'empty_kind',
                'empty_label',
                'filtered_empty_label',
                'scope_empty_label',
              ])
                ('열 없음 $col', <ReadModelRow>[_env(l.code)..remove(col)]),
              ('칸 0', <ReadModelRow>[<String, Object?>{}]),
              ('list_code null', <ReadModelRow>[bad('list_code', null)]),
              ('list_code 다름', <ReadModelRow>[bad('list_code', 'Nope.x')]),
              ('as_of null', <ReadModelRow>[bad('as_of', null)]),
              (
                'as_of 칸 모자람',
                <ReadModelRow>[
                  bad('as_of', <String, Object?>{'label': 'x'}),
                ],
              ),
              ('empty_kind 모름', <ReadModelRow>[bad('empty_kind', 'X')]),
              ('empty_kind null', <ReadModelRow>[bad('empty_kind', null)]),
              ('empty_label 수', <ReadModelRow>[bad('empty_label', 3)]),
              ('둘', <ReadModelRow>[_env(l.code), _env(l.code)]),
            ]) {
          src.tamper = (ReadModelQuery q, List<ReadModelRow> out) =>
              q.table.name == ReadModelTables.listEnvelope.name ? env : out;
          for (final List<ReadModelRow> rows in <List<ReadModelRow>>[
            <ReadModelRow>[],
            <ReadModelRow>[_row(l.table, over: l.over)],
          ]) {
            src.put(l.table.name, rows);
            final String reason = '${l.what} $what 행 ${rows.length}';
            final Object e = await _firstOf(l.read(m));
            expect(e, isA<FormatException>(), reason: reason);
            expect(
              readModelGateAfter(ReadModelGate.ok, e),
              ReadModelGate.incompatible,
              reason: reason,
            );
          }
        }
        src.tamper = null;
        src.put(l.table.name, <ReadModelRow>[]);
      }
    });

    test('못 읽는 행 + 봉투 없음 = FormatException — 부재가 «못 읽음»을 가리지 않는다', () async {
      for (final _Listing l in lists) {
        src.put(l.table.name, <ReadModelRow>[_row(l.table, over: l.over)]);
        src.tamper = (ReadModelQuery q, List<ReadModelRow> out) =>
            q.table.name == l.table.name
            ? <ReadModelRow>[
                for (final ReadModelRow r in out)
                  <String, Object?>{...r, q.orderBy.single.column: 0},
              ]
            : out;
        expect(
          await _firstOf(l.read(m)),
          isA<FormatException>(),
          reason: l.what,
        );
        src.tamper = null;
        src.put(l.table.name, <ReadModelRow>[]);
      }
    });
  });

  group('원천이 조건 · 차례를 어기면 던진다', () {
    test(
      '차례 null(목록 밖) · 열 없음 · 0 · 글자 · 거꾸로 = FormatException · 같은 차례 둘 = 받는다',
      () async {
        for (final _Window w in _windows) {
          ReadModelRow r(Object? rank) =>
              _row(w.table, over: <String, Object?>{w.rank: rank});
          putEnv(<ReadModelRow>[_env(w.code)]);
          src.put(w.table.name, <ReadModelRow>[r(1)]);
          for (final (String what, List<ReadModelRow> rows)
              in <(String, List<ReadModelRow>)>[
                ('목록 밖', <ReadModelRow>[r(1), r(null)]),
                ('열 없음', <ReadModelRow>[r(1)..remove(w.rank)]),
                ('0', <ReadModelRow>[r(0)]),
                ('글자', <ReadModelRow>[r('1')]),
                ('거꾸로', <ReadModelRow>[r(2), r(1)]),
              ]) {
            src.tamper = (ReadModelQuery q, List<ReadModelRow> out) =>
                q.table.name == w.table.name ? rows : out;
            await expectLater(
              w.read(m).first,
              _throws<FormatException>(),
              reason: '${w.code} $what',
            );
          }
          src.tamper = (ReadModelQuery q, List<ReadModelRow> out) =>
              q.table.name == w.table.name ? <ReadModelRow>[r(1), r(1)] : out;
          expect((await w.read(m).first).rows, hasLength(2));
          src.tamper = null;
        }
      },
    );

    test('알림 · 시리즈 점 · 일지도 같은 문(목록 밖 행 = FormatException)', () async {
      ReadModelRow outOf(ReadModelTable t) => _row(t);
      src.tamper = (ReadModelQuery q, List<ReadModelRow> out) =>
          q.notNull.isEmpty ? out : <ReadModelRow>[outOf(q.table)];
      await expectLater(
        m.alerts.watchInbox().first,
        _throws<FormatException>(),
      );
      src.put(ReadModelTables.performanceSeries.name, <ReadModelRow>[
        _row(ReadModelTables.performanceSeries),
      ]);
      await expectLater(
        m.performance.series(
          metric: PerfMetric.twr,
          granularity: PerfGranularity.daily,
          cumulative: true,
        ),
        _throws<FormatException>(),
      );
      putEnv(<ReadModelRow>[_env(ReadModelListCodes.journalWatchTimeline)]);
      await expectLater(
        m.journal.watchTimeline(range: _all).first,
        _throws<FormatException>(),
      );
    });
  });

  group('일지 watchTimeline', () {
    const String code = ReadModelListCodes.journalWatchTimeline;
    final ReadModelTable t = ReadModelTables.journal;

    ReadModelRow entry(
      String id,
      Object? rank, {
      String date = '2026-11-10',
      String sleeve = 'A',
      String symbol = '069500',
      String status = 'FILLED',
      String? origin,
      String? event,
      RunMode mode = RunMode.live,
    }) => _row(
      t,
      mode: mode,
      over: <String, Object?>{
        'entry_id': id,
        'timeline_rank': rank,
        'trade_date': date,
        'sleeve': sleeve,
        'symbol': symbol,
        'status': status,
        'fill_origin': ?origin,
        'rebalance_event_id': event,
      },
    );

    List<String> ids(ListResult<TradeJournalEntry> r) => <String>[
      for (final TradeJournalEntry e in r.rows) e.entryId,
    ];

    test('차례 = timeline_rank · 목록 밖 · 다른 모드 = 빠진다 · 값 = 읽개 그대로', () async {
      src.put(t.name, <ReadModelRow>[
        entry('a', 2, date: '2026-11-20'),
        entry('b', 1, date: '2026-01-02'),
        entry('밖', null),
        entry('sim', 1, mode: RunMode.simInternal),
        entry('c', 3),
      ]);
      putEnv(<ReadModelRow>[_env(code)]);
      final ListResult<TradeJournalEntry> r = await m.journal
          .watchTimeline(range: _all)
          .first;
      expect(ids(r), <String>['b', 'a', 'c']);
      expect(r.rows.last, ReadModelReaders.journalEntry.fromRow(entry('c', 3)));
      final ReadModelQuery q = lastOf(t);
      expect(q.equals, <String, Object?>{'mode': RunMode.live.wire});
      expect(q.notNull, <String>['timeline_rank']);
      expect(q.orderBy.single.column, 'timeline_rank');
      expect(q.between.keys, <String>['trade_date']);
      expect(q.limit, 101, reason: '기본 limit 100 + 1');
    });

    test('구간 = trade_date 양끝 포함 · 거꾸로 된 구간 = 0행', () async {
      src.put(t.name, <ReadModelRow>[
        entry('앞날', 1, date: '2026-10-31'),
        entry('첫날', 2, date: '2026-11-01'),
        entry('끝날', 3, date: '2026-11-30'),
        entry('뒷날', 4, date: '2026-12-01'),
      ]);
      putEnv(<ReadModelRow>[_env(code, filtered: '조건 글자')]);
      expect(
        ids(
          await m.journal
              .watchTimeline(range: _days('2026-11-01', '2026-11-30'))
              .first,
        ),
        <String>['첫날', '끝날'],
      );
      expect(
        ids(
          await m.journal
              .watchTimeline(range: _days('2026-11-01', '2026-11-01'))
              .first,
        ),
        <String>['첫날'],
      );
      final ListResult<TradeJournalEntry> back = await m.journal
          .watchTimeline(range: _days('2026-11-30', '2026-11-01'))
          .first;
      expect(back.rows, isEmpty);
      expect(back.emptyLabel, '조건 글자');
    });

    test('인자 = 행 열 같음 — 하나씩 · 함께(모든 조합 = 기준 거르기와 같다)', () async {
      final List<ReadModelRow> rows = <ReadModelRow>[];
      int rank = 0;
      for (final SleeveId s in SleeveId.values) {
        for (final String sym in <String>['069500', '114260']) {
          for (final JournalStatus st in JournalStatus.values) {
            for (final FillOrigin? o in <FillOrigin?>[
              null,
              ...FillOrigin.values,
            ]) {
              rank++;
              rows.add(<String, Object?>{
                ...entry(
                  'e$rank',
                  rank,
                  sleeve: s.wire,
                  symbol: sym,
                  status: st.wire,
                  event: rank.isEven ? 'ev/1' : 'ev2',
                ),
                'fill_origin': (o ?? FillOrigin.broker).wire,
              });
            }
          }
        }
      }
      src.put(t.name, rows);
      putEnv(<ReadModelRow>[_env(code, filtered: '조건', scope: '회차')]);
      int n = 0;
      for (final SleeveId? s in <SleeveId?>[null, ...SleeveId.values]) {
        for (final String? sym in <String?>[null, '114260', '없는 종목']) {
          for (final JournalStatus? st in <JournalStatus?>[
            null,
            ...JournalStatus.values,
          ]) {
            for (final FillOrigin? o in <FillOrigin?>[
              null,
              ...FillOrigin.values,
            ]) {
              for (final String? ev in <String?>[null, 'ev%2F1', 'ev2']) {
                n++;
                final List<String> want = <String>[
                  for (final ReadModelRow r in rows)
                    if ((s == null || r['sleeve'] == s.wire) &&
                        (sym == null || r['symbol'] == sym) &&
                        (st == null || r['status'] == st.wire) &&
                        (o == null || r['fill_origin'] == o.wire) &&
                        (ev == null ||
                            r['rebalance_event_id'] ==
                                (ev == 'ev%2F1' ? 'ev/1' : ev)))
                      r['entry_id']! as String,
                ];
                final ListResult<TradeJournalEntry> got = await m.journal
                    .watchTimeline(
                      range: _all,
                      sleeve: s,
                      symbol: sym,
                      status: st,
                      origin: o,
                      rebalanceEventId: ev,
                      limit: 100000,
                    )
                    .first;
                if (got.rows.length != want.length) {
                  fail(
                    '$s $sym $st $o $ev: ${got.rows.length} ≠ ${want.length}',
                  );
                }
                expect(ids(got), want);
                expect(
                  got.emptyLabel,
                  want.isNotEmpty
                      ? isNull
                      : ev != null
                      ? '회차'
                      : '조건',
                );
              }
            }
          }
        }
      }
      expect(n, greaterThan(300));
    });

    test('회차 = 계약 routeParamKeyOf 한 번(두 번 풀지 않는다 · 못 푸는 % = 그대로)', () async {
      src.put(t.name, <ReadModelRow>[
        entry('한 번', 1, event: 'a%2Fb'),
        entry('두 번', 2, event: 'a/b'),
        entry('그대로', 3, event: '50%'),
      ]);
      putEnv(<ReadModelRow>[_env(code)]);
      Future<List<String>> of(String id) async => ids(
        await m.journal.watchTimeline(range: _all, rebalanceEventId: id).first,
      );
      expect(await of('a%252Fb'), <String>['한 번']);
      expect(await of('a%2Fb'), <String>['두 번']);
      expect(await of('a/b'), <String>['두 번']);
      expect(await of('50%'), <String>['그대로']);
    });

    test(
      '회차 범위 칩 = 타임라인과 같은 키(한 번 풂) — 칩이 없으면 행도 없다 · %FF = 스트림 ArgumentError',
      () async {
        src.put(t.name, <ReadModelRow>[entry('행', 1, event: 'a/b')]);
        src.put(ReadModelTables.rebalanceEvent.name, <ReadModelRow>[
          _row(
            ReadModelTables.rebalanceEvent,
            over: <String, Object?>{'event_id': 'a/b'},
          ),
        ]);
        putEnv(<ReadModelRow>[_env(code, scope: '회차')]);
        for (final (String id, bool known) in <(String, bool)>[
          ('a%2Fb', true),
          ('a/b', true),
          ('a%252Fb', false),
          ('없는 회차', false),
        ]) {
          final JournalRebalanceScope? scope = await m.journal
              .watchRebalanceScope(id)
              .first;
          final ListResult<TradeJournalEntry> r = await m.journal
              .watchTimeline(range: _all, rebalanceEventId: id)
              .first;
          expect(scope?.rebalanceEventId, known ? 'a/b' : null, reason: id);
          expect(r.rows.isNotEmpty, known, reason: id);
        }
        final Stream<Object?> bad = m.journal.watchRebalanceScope('%FF');
        await expectLater(bad.first, _throws<ArgumentError>());
      },
    );

    test(
      'limit+1 → hasMore · 행 = 앞 limit 개 · limit 0 = 행 0 + hasMore(빈 문장 0)',
      () async {
        src.put(t.name, <ReadModelRow>[
          for (int i = 1; i <= 5; i++) entry('e$i', i),
        ]);
        putEnv(<ReadModelRow>[_env(code, filtered: '조건')]);
        for (final (int limit, List<String> want, bool more)
            in <(int, List<String>, bool)>[
              (2, <String>['e1', 'e2'], true),
              (4, <String>['e1', 'e2', 'e3', 'e4'], true),
              (5, <String>['e1', 'e2', 'e3', 'e4', 'e5'], false),
              (6, <String>['e1', 'e2', 'e3', 'e4', 'e5'], false),
              (0, <String>[], true),
            ]) {
          final ListResult<TradeJournalEntry> r = await m.journal
              .watchTimeline(range: _all, limit: limit)
              .first;
          expect(ids(r), want, reason: '$limit');
          expect(r.hasMore, more, reason: '$limit');
          expect(r.emptyLabel, isNull, reason: '$limit');
          expect(lastOf(t).limit, limit + 1);
        }
      },
    );

    test('빈 문장 차례 = 회차 → 전체 빔 → 필터(엔진 글자 · 봉투 열)', () async {
      Future<String?> of({String? event}) async =>
          (await m.journal
                  .watchTimeline(range: _all, rebalanceEventId: event)
                  .first)
              .emptyLabel;
      putEnv(<ReadModelRow>[
        _env(code, label: '전체 빔', filtered: '조건', scope: '회차'),
      ]);
      expect(await of(), '전체 빔');
      expect(await of(event: 'x'), '회차', reason: '목록 전체가 비어도 이 글자가 먼저');
      putEnv(<ReadModelRow>[_env(code, filtered: '조건', scope: '회차')]);
      expect(await of(), '조건');
      expect(await of(event: 'x'), '회차');
      putEnv(<ReadModelRow>[_env(code, filtered: '조건')]);
      expect(await of(event: 'x'), '조건', reason: '회차 글자 없음 → 다음 갈래');
      putEnv(<ReadModelRow>[_env(code)]);
      expect(await of(), isNull, reason: '글자 없는 목록 = null(짓지 않는다)');
    });

    test(
      '틀린 인자 = 스트림 ArgumentError(원천 호출 0 · 게이트 무변경) — limit 음수 · 날짜 꼴 · %FF',
      () async {
        for (final (String what, Stream<Object> Function() call)
            in <(String, Stream<Object> Function())>[
              ('limit', () => m.journal.watchTimeline(range: _all, limit: -1)),
              (
                'from 꼴',
                () => m.journal.watchTimeline(
                  range: _days('2026-1-1', '2026-12-31'),
                ),
              ),
              (
                'to 꼴',
                () => m.journal.watchTimeline(
                  range: _days('2026-01-01', '2026-12-31T00:00'),
                ),
              ),
              (
                '%FF',
                () => m.journal.watchTimeline(
                  range: _all,
                  rebalanceEventId: '%FF',
                ),
              ),
            ]) {
          final Stream<Object> s = call();
          await expectLater(s.first, _throws<ArgumentError>(), reason: what);
        }
        expect(src.queries, isEmpty);
      },
    );
  });

  group('모드 인자 — 기본값(LIVE) = 이 묶음의 화면 모드(원장 축) · 모의를 적으면 그 모드', () {
    ReadModelRow blind(String id, RunMode mode) => _row(
      ReadModelTables.blindReview,
      mode: mode,
      over: <String, Object?>{'decision_id': id, 'queue_rank': 1},
    );
    ReadModelRow journal(String id, RunMode mode) => _row(
      ReadModelTables.journal,
      mode: mode,
      over: <String, Object?>{
        'entry_id': id,
        'timeline_rank': 1,
        'trade_date': '2026-11-10',
      },
    );

    setUp(() {
      src.put(ReadModelTables.blindReview.name, <ReadModelRow>[
        for (final RunMode x in RunMode.values) blind('d-${x.wire}', x),
      ]);
      src.put(ReadModelTables.journal.name, <ReadModelRow>[
        for (final RunMode x in RunMode.values) journal('e-${x.wire}', x),
      ]);
      putEnv(<ReadModelRow>[
        for (final RunMode x in RunMode.values) ...<ReadModelRow>[
          _env(
            ReadModelListCodes.journalWatchTimeline,
            mode: x,
            kind: x == RunMode.live
                ? EmptyKind.noData
                : EmptyKind.notApplicable,
          ),
          _env(
            ReadModelListCodes.journalWatchBlindReviewQueue,
            mode: x,
            kind: x == RunMode.live
                ? EmptyKind.noData
                : EmptyKind.notApplicable,
          ),
        ],
      ]);
    });

    test('묶음 모드마다 × 인자마다 — 행 · 봉투가 같은 모드', () async {
      for (final RunMode screen in RunMode.values) {
        final ViewerReadModels x = ViewerReadModels(source: src, mode: screen);
        for (final RunMode? arg in <RunMode?>[null, ...RunMode.values]) {
          final RunMode want = arg == null || arg == RunMode.live
              ? screen
              : arg;
          final ListResult<TradeJournalEntry> j =
              await (arg == null
                      ? x.journal.watchTimeline(range: _all)
                      : x.journal.watchTimeline(range: _all, mode: arg))
                  .first;
          final ListResult<BlindReviewCard> b =
              await (arg == null
                      ? x.journal.watchBlindReviewQueue()
                      : x.journal.watchBlindReviewQueue(mode: arg))
                  .first;
          final EmptyKind kind = want == RunMode.live
              ? EmptyKind.noData
              : EmptyKind.notApplicable;
          expect(j.rows.single.entryId, 'e-${want.wire}');
          expect(j.emptyKind, kind);
          expect(b.rows.single.decisionId, 'd-${want.wire}');
          expect(b.emptyKind, kind);
        }
      }
    });

    test(
      '모의 기간 · 화면이 인자를 넘기지 않음 — LIVE 봉투가 없어도 큐 = 해당 없음 빈 문장(봉투 부재 아님)',
      () async {
        src.put(ReadModelTables.blindReview.name, <ReadModelRow>[]);
        putEnv(<ReadModelRow>[
          _env(
            ReadModelListCodes.journalWatchBlindReviewQueue,
            mode: RunMode.simInternal,
            kind: EmptyKind.notApplicable,
            label: '리뷰할 결정이 없습니다',
          ),
        ]);
        final ListResult<BlindReviewCard> b = await ViewerReadModels(
          source: src,
          mode: RunMode.simInternal,
        ).journal.watchBlindReviewQueue().first;
        expect(b.rows, isEmpty);
        expect(b.emptyKind, EmptyKind.notApplicable);
        expect(b.emptyLabel, '리뷰할 결정이 없습니다');
      },
    );
  });

  group('알림 watchInbox(봉투 없는 창구)', () {
    final ReadModelTable t = ReadModelTables.alert;

    ReadModelRow alert(String id, Object? rank, AlertLevel level) => _row(
      t,
      over: <String, Object?>{
        'alert_id': id,
        'inbox_rank': rank,
        'level': level.wire,
      },
    );

    List<String> ids(List<AlertItem> r) => <String>[
      for (final AlertItem a in r) a.alertId,
    ];

    test('차례 = inbox_rank(등급 · id 로 다시 묶지 않는다) · 목록 밖 = 빠진다', () async {
      src.put(t.name, <ReadModelRow>[
        alert('a', 4, AlertLevel.p0),
        alert('b', 1, AlertLevel.p2),
        alert('지난 것', null, AlertLevel.p1),
        alert('c', 3, AlertLevel.p1),
        alert('d', 2, AlertLevel.p0),
        <String, Object?>{
          ...alert('sim', 1, AlertLevel.p0),
          'mode': RunMode.simInternal.wire,
        },
      ]);
      expect(ids(await m.alerts.watchInbox().first), <String>[
        'b',
        'd',
        'c',
        'a',
      ]);
      final ReadModelQuery q = lastOf(t);
      expect(q.equals, <String, Object?>{'mode': RunMode.live.wire});
      expect(q.notNull, <String>['inbox_rank']);
      expect(q.within, isEmpty, reason: 'min 없음 = 등급 조건 0');
      expect(q.limit, isNull);
    });

    test('min = 선언 차례 앞쪽까지(그 등급 포함)', () async {
      src.put(t.name, <ReadModelRow>[
        alert('0', 1, AlertLevel.p0),
        alert('1', 2, AlertLevel.p1),
        alert('2', 3, AlertLevel.p2),
        alert('00', 4, AlertLevel.p0),
      ]);
      expect(ids(await m.alerts.watchInbox(min: AlertLevel.p0).first), <String>[
        '0',
        '00',
      ]);
      expect(ids(await m.alerts.watchInbox(min: AlertLevel.p1).first), <String>[
        '0',
        '1',
        '00',
      ]);
      expect(ids(await m.alerts.watchInbox(min: AlertLevel.p2).first), <String>[
        '0',
        '1',
        '2',
        '00',
      ]);
      expect(lastOf(t).within, <String, List<Object>>{
        'level': <Object>['P0', 'P1', 'P2'],
      });
    });

    test('봉투를 부르지 않는다 · 0행 = 빈 목록 · 바뀌면 다시 낸다 · 취소 = 바로', () async {
      final List<List<AlertItem>> got = <List<AlertItem>>[];
      final StreamSubscription<List<AlertItem>> sub = m.alerts
          .watchInbox()
          .listen(got.add);
      await pumpEventQueue();
      expect(got.single, isEmpty);
      src.put(t.name, <ReadModelRow>[alert('a', 1, AlertLevel.p0)]);
      await pumpEventQueue();
      expect(ids(got.last), <String>['a']);
      await sub.cancel().timeout(const Duration(seconds: 2));
      expect(
        src.queries.map((ReadModelQuery q) => q.table.name).toSet(),
        <String>{t.name},
      );
    });
  });

  group('기간 프리셋 watchRangePresets', () {
    final List<DateRange> presets = <DateRange>[
      const DateRange(
        from: TradeDate('2026-11-01'),
        to: TradeDate('2026-11-30'),
        presetCode: 'THIS_MONTH',
        label: '이번 달',
      ),
      const DateRange(
        from: TradeDate('2026-10-30'),
        to: TradeDate('2026-11-30'),
        presetCode: 'LAST_30D',
        label: '최근 30일',
        isDefault: true,
      ),
      const DateRange(
        from: TradeDate('2026-01-02'),
        to: TradeDate('2026-11-30'),
        presetCode: 'YTD',
        label: '올해',
      ),
    ];
    final List<Object?> wire = jsonDecode(
      jsonEncode(<Object?>[for (final DateRange p in presets) p.toJson()]),
    ) as List<Object?>;

    void put(Object? v, {bool remove = false}) {
      final ReadModelRow r = _row(
        ReadModelTables.configView,
        over: <String, Object?>{'range_presets': v},
      );
      if (remove) r.remove('range_presets');
      src.put(ReadModelTables.configView.name, <ReadModelRow>[
        _row(
          ReadModelTables.configView,
          mode: RunMode.simInternal,
          over: <String, Object?>{'range_presets': <Object?>[]},
        ),
        r,
      ]);
    }

    test('엔진 차례 그대로(날짜 · 기본 표식으로 다시 늘어놓지 않는다)', () async {
      put(wire);
      expect(await m.config.watchRangePresets().first, presets);
      put(wire.reversed.toList());
      expect(
        await m.config.watchRangePresets().first,
        presets.reversed.toList(),
      );
      put(<Object?>[]);
      expect(await m.config.watchRangePresets().first, isEmpty);
    });

    test('null(아직 안 채움) = ReadModelRowMissing(게이트 무변경) · 열 없음 · 꼴 틀림 = FormatException', () async {
      put(null);
      Object? err;
      try {
        await m.config.watchRangePresets().first;
      } on Object catch (e) {
        err = e;
      }
      expect(err, isA<ReadModelRowMissing>());
      expect('$err', contains('rm_config_view.range_presets'));
      expect('$err', contains('LIVE'));
      for (final (String what, Object? v) in <(String, Object?)>[
        ('목록 아님', 'x'),
        ('원소 아님', <Object?>['x']),
        (
          'from 없음',
          <Object?>[
            <String, Object?>{...wire.first! as Map<String, Object?>}
              ..remove('from'),
          ],
        ),
        (
          'is_default null 메움',
          <Object?>[
            <String, Object?>{
              ...wire.first! as Map<String, Object?>,
              'is_default': null,
            },
          ],
        ),
      ]) {
        put(v);
        await expectLater(
          m.config.watchRangePresets().first,
          _throws<FormatException>(),
          reason: what,
        );
      }
      put(null, remove: true);
      await expectLater(
        m.config.watchRangePresets().first,
        _throws<FormatException>(),
      );
      src.put(ReadModelTables.configView.name, <ReadModelRow>[]);
      await expectLater(
        m.config.watchRangePresets().first,
        _throws<ReadModelRowMissing>(),
      );
    });

    test('rangePresetsOfRow(null) = FormatException(빈 목록으로 바꾸지 않는다)', () {
      expect(
        () => rangePresetsOfRow(_row(ReadModelTables.configView)),
        _throws<FormatException>(),
      );
    });
  });

  group('시리즈 점 = series_rank 차례', () {
    ReadModelRow point(String date, Object? rank, {bool cumulative = true}) =>
        _row(
          ReadModelTables.performancePoint,
          over: <String, Object?>{
            'date': date,
            'series_rank': rank,
            'cumulative': cumulative,
          },
        );

    Future<PerformanceSeries> read() => m.performance.series(
      metric: PerfMetric.twr,
      granularity: PerfGranularity.daily,
      cumulative: true,
    );

    test(
      '구간 밖 옛 점(null) = 빠진다 · 차례 = 차례 열(날짜로 다시 정렬하지 않는다) · 다른 시리즈 = 빠진다',
      () async {
        src.put(ReadModelTables.performanceSeries.name, <ReadModelRow>[
          _row(ReadModelTables.performanceSeries),
        ]);
        src.put(ReadModelTables.performancePoint.name, <ReadModelRow>[
          point('2026-10-30', null),
          point('2026-11-05', 3),
          point('2026-11-03', 1),
          point('2026-11-02', 2),
          point('2026-11-04', 1, cumulative: false),
          <String, Object?>{...point('2026-11-06', 1), 'metric': 'MWR'},
          <String, Object?>{
            ...point('2026-11-07', 1),
            'mode': RunMode.simInternal.wire,
          },
        ]);
        expect(
          <String>[
            for (final PerfPoint p in (await read()).points) p.date.yyyyMmDd,
          ],
          <String>['2026-11-03', '2026-11-02', '2026-11-05'],
        );
        final ReadModelQuery q = lastOf(ReadModelTables.performancePoint);
        expect(q.equals, <String, Object?>{
          'mode': RunMode.live.wire,
          'metric': 'TWR',
          'granularity': PerfGranularity.daily.wire,
          'cumulative': true,
        });
        expect(q.notNull, <String>['series_rank']);
        expect(q.orderBy.single.column, 'series_rank');
      },
    );

    test('시리즈 행 없음 = ReadModelRowMissing(점만으로 짓지 않는다)', () async {
      src.put(ReadModelTables.performancePoint.name, <ReadModelRow>[
        point('2026-11-03', 1),
      ]);
      await expectLater(read(), _throws<ReadModelRowMissing>());
    });
  });

  group('VC9 가 두라고 한 인자 · 원천 없는 창구 = UnsupportedError(원천 호출 0)', () {
    test(
      '회차 range · 시리즈 구간 · 안내(status) · 이력 구간 · 보유 · 체인 — 차례 열 행이 있어도',
      () async {
        // 차례가 채워진 행 · 봉투가 있어도 이 창구들은 서지 않는다(엔진 의미 · 원천 0 — 지어내지 않는다).
        src.put(ReadModelTables.holding.name, <ReadModelRow>[
          _row(
            ReadModelTables.holding,
            over: <String, Object?>{'holdings_rank': 1},
          ),
        ]);
        src.put(ReadModelTables.advice.name, <ReadModelRow>[
          _row(
            ReadModelTables.advice,
            over: <String, Object?>{'inbox_rank': 1, 'history_rank': 1},
          ),
        ]);
        putEnv(<ReadModelRow>[
          for (final String c in ReadModelListCodes.all) _env(c, label: '빔'),
        ]);
        for (final (String what, Future<Object?> Function() call)
            in <(String, Future<Object?> Function())>[
              ('회차 range', () => m.rebalance.watchEvents(range: _all).first),
              (
                '회차 range(프리셋)',
                () => m.rebalance
                    .watchEvents(range: _all.copyWith(presetCode: 'YTD'))
                    .first,
              ),
              (
                '시리즈 구간',
                () => m.performance.series(
                  metric: PerfMetric.twr,
                  granularity: PerfGranularity.daily,
                  cumulative: true,
                  range: _all,
                ),
              ),
              ('안내', () => m.advice.watchInbox().first),
              (
                '안내 status',
                () => m.advice
                    .watchInbox(status: AdviceStatus.values.first)
                    .first,
              ),
              ('이력', () => m.advice.watchHistory(range: _all).first),
              ('보유', () => m.holdings.watchHoldings().first),
              (
                '보유 pnl',
                () => m.holdings.watchHoldings(includePnl: true).first,
              ),
              ('체인', () => m.journal.chainOf('d')),
            ]) {
          await expectLater(call(), _throws<UnsupportedError>(), reason: what);
        }
        expect(src.queries, isEmpty);
      },
    );
  });

  group('계약 대조(v1.39 §48)', () {
    test('차례 열 9 중 서는 것 6 = 엔진이 채우는 것(R275) · 나머지 3 = 엔진 원천 0', () {
      final Map<String, String> ranks = <String, String>{
        for (final ReadModelTable t in ReadModelTables.all)
          for (final ReadModelListColumn c in t.listColumns)
            if (c.name.endsWith('_rank')) '${t.name}.${c.name}': c.window,
      };
      expect(ranks, <String, String>{
        'rm_journal.timeline_rank': 'JournalRepository.watchTimeline',
        'rm_holding.holdings_rank': 'HoldingsRepository.watchHoldings',
        'rm_performance_point.series_rank': 'PerformanceRepository.series',
        'rm_rebalance_event.events_rank': 'RebalanceRepository.watchEvents',
        'rm_alert.inbox_rank': 'AlertRepository.watchInbox',
        'rm_advice.inbox_rank': 'AdviceRepository.watchInbox',
        'rm_advice.history_rank': 'AdviceRepository.watchHistory',
        'rm_ledger_diff.open_diffs_rank': 'LedgerRepository.watchOpenDiffs',
        'rm_blind_review.queue_rank': 'JournalRepository.watchBlindReviewQueue',
      });
    });

    test('일지 인자 열 = 일지 행 열(글자 · 거래일 = 글자 열)', () {
      final Map<String, ReadModelColumnType> cols =
          <String, ReadModelColumnType>{
            for (final ReadModelColumn c in ReadModelTables.journal.columns)
              c.name: c.type,
          };
      for (final String c in <String>[
        'sleeve',
        'symbol',
        'status',
        'fill_origin',
        'rebalance_event_id',
        'trade_date',
      ]) {
        expect(cols[c], ReadModelColumnType.text, reason: c);
      }
    });

    test('열거 와이어 = 행에 실리는 글자(DTO toJson) — 같음 조건이 빗나가지 않는다', () {
      final TradeJournalEntry base = ReadModelReaders.journalEntry.fromRow(
        _row(ReadModelTables.journal),
      );
      for (final SleeveId v in SleeveId.values) {
        expect(base.copyWith(sleeve: v).toJson()['sleeve'], v.wire);
      }
      for (final JournalStatus v in JournalStatus.values) {
        expect(base.copyWith(status: v).toJson()['status'], v.wire);
      }
      for (final FillOrigin v in FillOrigin.values) {
        expect(base.copyWith(fillOrigin: v).toJson()['fill_origin'], v.wire);
      }
      final AlertItem a = ReadModelReaders.alert.fromRow(
        _row(ReadModelTables.alert),
      );
      for (final AlertLevel v in AlertLevel.values) {
        expect(a.copyWith(level: v).toJson()['level'], v.wire);
      }
    });
  });

  group('조회 조건 꼴 — ReadModelQuery', () {
    const ReadModelDateSpan span = ReadModelDateSpan(
      from: TradeDate('2026-11-01'),
      to: TradeDate('2026-11-30'),
    );

    test('표 밖 열 = ArgumentError(비지 않음 · 범위 · 목록 안)', () {
      for (final ReadModelQuery Function() make in <ReadModelQuery Function()>[
        () => ReadModelQuery(
          ReadModelTables.journal,
          notNull: const <String>['events_rank'],
        ),
        () => ReadModelQuery(
          ReadModelTables.journal,
          between: const <String, ReadModelDateSpan>{'nope': span},
        ),
        () => ReadModelQuery(
          ReadModelTables.journal,
          within: const <String, List<Object>>{
            'level': <Object>['P0'],
          },
        ),
      ]) {
        expect(make, _throws<ArgumentError>());
      }
    });

    test('범위 = 글자 열만 · yyyy-MM-dd 만 · 목록 안 = 값 하나 이상', () {
      for (final String col in <String>[
        'timeline_rank',
        'reasons',
        'row_version',
      ]) {
        expect(
          () => ReadModelQuery(
            ReadModelTables.journal,
            between: <String, ReadModelDateSpan>{col: span},
          ),
          _throws<ArgumentError>(),
          reason: col,
        );
      }
      for (final (String a, String b) in <(String, String)>[
        ('2026-1-01', '2026-11-30'),
        ('2026-11-01', '20261130'),
        ('2026-11-01', '2026-11-30 '),
        ('x2026-11-01', '2026-11-30'),
        ('', '2026-11-30'),
      ]) {
        expect(
          () => ReadModelQuery(
            ReadModelTables.journal,
            between: <String, ReadModelDateSpan>{
              'trade_date': ReadModelDateSpan(
                from: TradeDate(a),
                to: TradeDate(b),
              ),
            },
          ),
          _throws<ArgumentError>(),
          reason: '$a ~ $b',
        );
      }
      expect(
        () => ReadModelQuery(
          ReadModelTables.alert,
          within: const <String, List<Object>>{'level': <Object>[]},
        ),
        _throws<ArgumentError>(),
      );
    });

    test('받는 꼴 — 조건 넷 함께 · 규칙 5조 칸 · 구간 인자 → 양끝', () {
      final ReadModelQuery q = ReadModelQuery(
        ReadModelTables.alert,
        equals: const <String, Object?>{'mode': 'LIVE'},
        notNull: const <String>['inbox_rank', 'pushed_at'],
        between: const <String, ReadModelDateSpan>{'raised_at': span},
        within: const <String, List<Object>>{
          'level': <Object>['P0', 'P1'],
        },
      );
      expect(q.notNull, <String>['inbox_rank', 'pushed_at']);
      expect(q.within['level'], <Object>['P0', 'P1']);
      final ReadModelDateSpan s = ReadModelDateSpan.of(_all);
      expect(s.from.yyyyMmDd, '2000-01-01');
      expect(s.to.yyyyMmDd, '2099-12-31');
    });
  });

  group('메모리 원천 — 조건 흉내(서버 뜻 그대로)', () {
    test('null 칸 = 범위 · 목록 안에 맞지 않음 · 비지 않음 · 양끝 포함', () async {
      ReadModelRow r(String id, Object? date, Object? level) => _row(
        ReadModelTables.alert,
        over: <String, Object?>{
          'alert_id': id,
          'raised_at': date,
          'level': level,
        },
      );
      src.put(ReadModelTables.alert.name, <ReadModelRow>[
        r('끝', '2026-11-30', 'P0'),
        r('null 날', null, 'P0'),
        r('null 등급', '2026-11-10', null),
        r('밖', '2026-12-01', 'P0'),
        r('앞', '2026-11-01', 'P1'),
      ]);
      final List<ReadModelRow> got = await src.select(
        ReadModelQuery(
          ReadModelTables.alert,
          between: const <String, ReadModelDateSpan>{
            'raised_at': ReadModelDateSpan(
              from: TradeDate('2026-11-01'),
              to: TradeDate('2026-11-30'),
            ),
          },
          within: const <String, List<Object>>{
            'level': <Object>['P0', 'P1'],
          },
        ),
      );
      expect(
        <Object?>[for (final ReadModelRow x in got) x['alert_id']],
        <Object?>['끝', '앞'],
      );
    });
  });
}
