// 🆕 R294(설계 13 §8 R294 · R277 VC10) — 뷰어 읽기 원천 실물 시험: 가짜 PostgREST(`MockClient`) · 가짜 세션 · 메모리 원천 대조.
// 🔴 실 프로젝트 호출 0 — 실측(PostgREST 실물)은 첫 실기기 확인 몫이다.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:read_model_client/read_model_client.dart';
import 'package:test/test.dart';

import 'support/contract_samples.dart';
import 'support/fake_postgrest.dart';
import 'support/memory_source.dart';

const ReadModelTable _journal = ReadModelTables.journal;
const ReadModelTable _diff = ReadModelTables.ledgerDiff;

/// 뜻이 바뀌기 쉬운 글자들.
const List<String> _nasty = <String>[
  '',
  ' ',
  'a',
  'a,b',
  'a.b',
  '(a)',
  'a)b',
  ')',
  '"',
  '"a"',
  '"a',
  'a"b',
  r'\',
  r'a\',
  r'\"',
  r'a\\b',
  '%',
  '%25',
  '%2C',
  '%FF',
  '+',
  'a+b',
  'a b',
  '&and=(x)',
  '=',
  '#',
  '?',
  '*',
  '{a}',
  '{}',
  'null',
  'true',
  'not.is.null',
  'eq.a',
  '한글 글자',
  '매도 · 「청산」',
  '줄\n바꿈',
  '😀',
  '/..',
  ':',
];

ReadModelRow _j(
  String id, {
  String mode = 'LIVE',
  String date = '2026-11-20',
  String? sleeve,
  String? symbol,
  String? event,
  int? quantity,
  int? rank,
}) => <String, Object?>{
  'row_version': 1,
  'mode': mode,
  'entry_id': id,
  'trade_date': date,
  'sleeve': sleeve,
  'symbol': symbol,
  'rebalance_event_id': event,
  'quantity': quantity,
  'timeline_rank': rank,
};

/// 차이 행 [n] 개(차례 1..n).
List<ReadModelRow> _diffs(int n, {int version = 1, int from = 1}) =>
    <ReadModelRow>[
      for (int i = from; i < from + n; i++)
        <String, Object?>{
          'row_version': version,
          'mode': 'LIVE',
          'diff_id': 'd-${i.toString().padLeft(4, '0')}',
          'pair': '짝 $i',
          'open_diffs_rank': i,
        },
    ];

ReadModelQuery _diffQuery({int? limit}) => ReadModelQuery(
  _diff,
  equals: const <String, Object?>{'mode': 'LIVE'},
  notNull: const <String>['open_diffs_rank'],
  orderBy: const <ReadModelOrder>[ReadModelOrder('open_diffs_rank')],
  limit: limit,
);

List<Object?> _ids(List<ReadModelRow> rows, [String col = 'diff_id']) =>
    <Object?>[for (final ReadModelRow r in rows) r[col]];

Matcher _fails(ReadModelSourceFailureKind kind, [int? status]) => throwsA(
  isA<ReadModelSourceFailure>()
      .having((ReadModelSourceFailure f) => f.kind, 'kind', kind)
      .having((ReadModelSourceFailure f) => f.statusCode, 'status', status),
);

void main() {
  late FakePostgrest server;
  late FakeSession session;
  late ViewerReadSource source;

  ViewerReadSource make({Duration poll = const Duration(milliseconds: 1)}) =>
      ViewerReadSource(ViewerRest(server.client, session), pollInterval: poll);

  setUp(() {
    server = FakePostgrest();
    session = FakeSession();
    source = make();
  });

  /// 조건이 설 때까지(주기 1ms 시험 — 헛돌면 시험이 시간 초과로 빨개진다).
  Future<void> until(bool Function() ok) async {
    while (!ok()) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  Map<String, String> lastQuery() => server.requests.last.url.queryParameters;

  group('조회 옮기기', () {
    setUp(() => server.put(_journal.name, <ReadModelRow>[_j('e')]));

    Future<String?> andOf(ReadModelQuery q) async {
      await source.select(q);
      return server.of(_journal.name).last.url.queryParameters['and'];
    }

    test('같음 — 글자 = 큰따옴표 · 수 · 참거짓 = 그대로 · null = is.null', () async {
      expect(
        await andOf(
          ReadModelQuery(
            _journal,
            equals: const <String, Object?>{
              'mode': 'LIVE',
              'timeline_rank': 7,
              'symbol': null,
            },
          ),
        ),
        '(mode.eq."LIVE",timeline_rank.eq.7,symbol.is.null)',
      );
    });

    test(
      '비지 않음 · 거래일 양끝(같은 열 두 번) · 목록 안 — 한 칸에 모두(하나가 다른 하나를 덮지 않는다)',
      () async {
        expect(
          await andOf(
            ReadModelQuery(
              _journal,
              equals: const <String, Object?>{'trade_date': '2026-11-20'},
              notNull: const <String>['timeline_rank', 'trade_date'],
              between: const <String, ReadModelDateSpan>{
                'trade_date': ReadModelDateSpan(
                  from: TradeDate('2026-11-01'),
                  to: TradeDate('2026-11-30'),
                ),
              },
              within: const <String, List<Object>>{
                'trade_date': <Object>['2026-11-20', 'a,b'],
                'timeline_rank': <Object>[1, 2],
              },
            ),
          ),
          '(trade_date.eq."2026-11-20",timeline_rank.not.is.null,trade_date.not.is.null,'
          'trade_date.gte."2026-11-01",trade_date.lte."2026-11-30",'
          'trade_date.in.("2026-11-20","a,b"),timeline_rank.in.(1,2))',
        );
      },
    );

    test('참거짓 칸 · 시리즈 점 — 열 이름 · 값 그대로', () async {
      const ReadModelTable t = ReadModelTables.performancePoint;
      final MemorySource mem = MemorySource();
      final List<ReadModelRow> rows = <ReadModelRow>[
        for (int i = 0; i < 6; i++)
          <String, Object?>{
            'mode': 'LIVE',
            'metric': 'TWR',
            'granularity': 'DAILY',
            'cumulative': i.isEven,
            'date': '2026-11-0${i + 1}',
            'series_rank': i + 1,
          },
      ];
      server.put(t.name, rows);
      mem.put(t.name, rows);
      for (final bool b in <bool>[true, false]) {
        final ReadModelQuery q = ReadModelQuery(
          t,
          equals: <String, Object?>{'cumulative': b},
          within: const <String, List<Object>>{
            'cumulative': <Object>[true, false],
          },
          orderBy: const <ReadModelOrder>[ReadModelOrder('series_rank')],
        );
        final List<ReadModelRow> got = await source.select(q);
        expect(got, await mem.select(q));
        expect(got, hasLength(3));
        expect(
          lastQuery()['and'],
          '(cumulative.eq.$b,cumulative.in.(true,false))',
        );
        expect(
          lastQuery()['order'],
          'series_rank.asc,mode.asc,metric.asc,granularity.asc,cumulative.asc,date.asc',
        );
      }
      await mem.close();
    });

    test('따옴표 · 역슬래시만 막는다(글자 그대로)', () async {
      expect(
        await andOf(
          ReadModelQuery(
            _journal,
            equals: const <String, Object?>{'symbol': r'a"b\c,(d).%'},
          ),
        ),
        r'(symbol.eq."a\"b\\c,(d).%")',
      );
    });

    test(
      '조건 0 = and 칸 없음 · select=* · 차례 = 조회 차례 + 키 열(이미 적은 키는 한 번)',
      () async {
        await source.select(ReadModelQuery(_journal));
        expect(lastQuery(), <String, String>{
          'select': '*',
          'order': 'mode.asc,trade_date.asc,entry_id.asc',
        });
        await source.select(
          ReadModelQuery(
            _journal,
            orderBy: const <ReadModelOrder>[
              ReadModelOrder('trade_date', descending: true),
              ReadModelOrder('symbol'),
            ],
          ),
        );
        expect(
          lastQuery()['order'],
          'trade_date.desc,symbol.asc,mode.asc,entry_id.asc',
        );
      },
    );

    test('개수 — null = limit 칸 없음 · 있으면 그 값 · 첫 쪽에 offset 칸 없음', () async {
      await source.select(ReadModelQuery(_journal));
      expect(lastQuery().keys, isNot(contains('limit')));
      expect(lastQuery().keys, isNot(contains('offset')));
      await source.select(ReadModelQuery(_journal, limit: 101));
      expect(lastQuery()['limit'], '101');
      expect(lastQuery().keys, isNot(contains('offset')));
    });

    test('개수 0 = 0행(서버에 묻지 않는다)', () async {
      expect(await source.select(ReadModelQuery(_journal, limit: 0)), isEmpty);
      expect(server.requests, isEmpty);
    });

    test('머리 — 공개 키 · 토큰 · count=exact · 경로 = 그 표', () async {
      await source.select(ReadModelQuery(_journal));
      final http.Request r = server.requests.single;
      expect(r.method, 'GET');
      expect(r.url.path, '/rest/v1/rm_journal');
      expect(r.headers['apikey'], 'sb_publishable_SECRET');
      expect(r.headers['authorization'], 'Bearer tok-SECRET-1');
      expect(r.headers['prefer'], 'count=exact');
    });

    test('토큰을 새로 받아 다시 부를 때도 같은 질의 · 같은 머리', () async {
      server.hook = (http.Request r, int i) =>
          i == 0 ? FakePostgrest.error(401, 'PGRST301') : null;
      final List<ReadModelRow> rows = await source.select(
        ReadModelQuery(_journal, limit: 3),
      );
      expect(rows, hasLength(1));
      expect(session.refreshes, 1);
      expect(server.requests, hasLength(2));
      expect(server.requests[1].url, server.requests[0].url);
      expect(server.requests[1].headers['prefer'], 'count=exact');
      expect(
        server.requests[1].headers['authorization'],
        'Bearer tok-SECRET-2',
      );
    });

    test('목록 안이 값 하나면 같음 — PostgREST 는 빈 글자 하나짜리 in 을 «빈 목록»으로 읽는다', () async {
      for (final String s in <String>['', 'a,b', 'x']) {
        expect(
          await andOf(
            ReadModelQuery(
              _journal,
              within: <String, List<Object>>{
                'symbol': <Object>[s],
              },
            ),
          ),
          '(symbol.eq."$s")',
        );
      }
      server.put(_journal.name, <ReadModelRow>[_j('e', symbol: '')]);
      for (final List<Object> l in <List<Object>>[
        <Object>[''],
        <Object>['', ''],
        <Object>['', 'a'],
      ]) {
        expect(
          await source.select(
            ReadModelQuery(
              _journal,
              within: <String, List<Object>>{'symbol': l},
            ),
          ),
          hasLength(1),
          reason: '$l',
        );
      }
    });

    test('조건 값이 글자 · 유한한 수 · 참거짓 · null 이 아니면 ArgumentError — 값은 글자에 없다', () {
      for (final Object v in <Object>[
        '비밀값\u0000뒤',
        '\u0000',
        <String>['비밀값'],
        <String, Object?>{'비밀값': 1},
        double.nan,
        double.infinity,
        DateTime.utc(2026),
      ]) {
        for (final ReadModelQuery q in <ReadModelQuery>[
          ReadModelQuery(_journal, equals: <String, Object?>{'symbol': v}),
          ReadModelQuery(
            _journal,
            within: <String, List<Object>>{
              'symbol': <Object>[v],
            },
          ),
        ]) {
          expect(
            source.select(q),
            throwsA(
              isA<ArgumentError>().having(
                (ArgumentError e) => '$e',
                'toString',
                allOf(contains('rm_journal.symbol'), isNot(contains('비밀값'))),
              ),
            ),
          );
        }
      }
      expect(server.requests, isEmpty);
    });

    test('표 22 — 예약어와 부딪치는 조건 열도 같은 한 칸(and) · 차례 = 그 표 키', () async {
      for (final ReadModelTable t in ReadModelTables.all) {
        server.put(t.name, <ReadModelRow>[
          <String, Object?>{
            for (final String k in t.keyColumns) k: k == 'mode' ? 'LIVE' : k,
          },
        ]);
        final List<ReadModelRow> rows = await source.select(
          ReadModelQuery(t, equals: const <String, Object?>{'mode': 'LIVE'}),
        );
        expect(rows, hasLength(1), reason: t.name);
        expect(lastQuery().keys.toSet(), <String>{'select', 'and', 'order'});
        expect(
          lastQuery()['order'],
          t.keyColumns.map((String k) => '$k.asc').join(','),
        );
      }
    });
  });

  group('메모리 원천 대조 — 같은 조회 = 같은 행', () {
    test('뜻이 바뀌기 쉬운 글자 — 같음 · 목록 안', () async {
      final MemorySource mem = MemorySource();
      final List<ReadModelRow> rows = <ReadModelRow>[
        for (int i = 0; i < _nasty.length; i++)
          _j('e$i', symbol: _nasty[i], rank: i + 1),
        _j('none', rank: _nasty.length + 1),
      ];
      server.put(_journal.name, rows);
      mem.put(_journal.name, rows);
      for (int i = 0; i < _nasty.length; i++) {
        for (final ReadModelQuery q in <ReadModelQuery>[
          ReadModelQuery(
            _journal,
            equals: <String, Object?>{'symbol': _nasty[i]},
          ),
          ReadModelQuery(
            _journal,
            within: <String, List<Object>>{
              'symbol': <Object>[
                _nasty[i],
                _nasty[(i * 7 + 3) % _nasty.length],
              ],
            },
            orderBy: const <ReadModelOrder>[ReadModelOrder('timeline_rank')],
          ),
        ]) {
          final List<ReadModelRow> want = await mem.select(q);
          expect(want, isNotEmpty);
          expect(await source.select(q), want, reason: jsonEncode(_nasty[i]));
        }
      }
      await mem.close();
    });

    test('무작위 조회 600 — 조건 넷 · 차례 · 개수 · 서버 상한(요청보다 작은 것 포함)', () async {
      final Random rnd = Random(294);
      T pick<T>(List<T> l) => l[rnd.nextInt(l.length)];
      String date() =>
          '2026-11-${(1 + rnd.nextInt(28)).toString().padLeft(2, '0')}';
      final MemorySource mem = MemorySource();
      int nonEmpty = 0;
      int paged = 0;
      for (int round = 0; round < 60; round++) {
        final List<int> ranks = List<int>.generate(40, (int i) => i + 1)
          ..shuffle(rnd);
        final List<ReadModelRow> rows = <ReadModelRow>[
          for (int i = 0; i < 40; i++)
            _j(
              'e${i.toString().padLeft(2, '0')}',
              mode: pick(<String>['LIVE', 'LIVE', 'SIM_BROKER']),
              date: date(),
              sleeve: pick(<String?>[null, 'A', 'B']),
              symbol: rnd.nextInt(4) == 0 ? null : pick(_nasty),
              event: rnd.nextInt(3) == 0 ? null : pick(_nasty),
              quantity: pick(<int?>[null, 1, 2]),
              rank: rnd.nextInt(4) == 0 ? null : ranks[i],
            ),
        ];
        server.put(_journal.name, rows);
        mem.put(_journal.name, rows);
        for (int k = 0; k < 10; k++) {
          final List<String> days = <String>[date(), date()];
          if (rnd.nextInt(5) > 0) days.sort();
          final bool ranked = rnd.nextBool();
          final ReadModelQuery q = ReadModelQuery(
            _journal,
            equals: <String, Object?>{
              'mode': 'LIVE',
              if (rnd.nextInt(3) == 0)
                'sleeve': pick(<String?>['A', 'B', null]),
              if (rnd.nextInt(4) == 0) 'symbol': pick(_nasty),
              if (rnd.nextInt(5) == 0) 'rebalance_event_id': null,
              if (rnd.nextInt(4) == 0) 'quantity': 1 + rnd.nextInt(2),
            },
            notNull: <String>[
              if (ranked) 'timeline_rank',
              if (rnd.nextInt(4) == 0) 'symbol',
            ],
            between: <String, ReadModelDateSpan>{
              if (rnd.nextBool())
                'trade_date': ReadModelDateSpan(
                  from: TradeDate(days[0]),
                  to: TradeDate(days[1]),
                ),
            },
            within: <String, List<Object>>{
              if (rnd.nextInt(4) == 0)
                'rebalance_event_id': <Object>[
                  for (int n = 0; n < 12; n++) pick(_nasty),
                ],
            },
            orderBy: <ReadModelOrder>[
              if (ranked)
                ReadModelOrder('timeline_rank', descending: rnd.nextBool()),
            ],
            limit: ranked && rnd.nextBool() ? rnd.nextInt(30) : null,
          );
          server.maxRows = pick(<int?>[null, 1, 3, 7, 100]);
          final int before = server.requests.length;
          final List<ReadModelRow> got = await source.select(q);
          final List<ReadModelRow> want = await mem.select(q);
          if (server.requests.length - before > 2) paged++;
          if (want.isNotEmpty) nonEmpty++;
          if (ranked) {
            expect(got, want, reason: 'round $round · $k');
          } else {
            expect(got, unorderedEquals(want), reason: 'round $round · $k');
            expect(
              _ids(got, 'entry_id'),
              (<ReadModelRow>[...want]..sort(
                    (ReadModelRow a, ReadModelRow b) =>
                        '${a['trade_date']}${a['entry_id']}'.compareTo(
                          '${b['trade_date']}${b['entry_id']}',
                        ),
                  ))
                  .map((ReadModelRow r) => r['entry_id']),
              reason: '차례를 적지 않은 조회 = 키 차례',
            );
          }
        }
      }
      // 헛시험이 아닌지(빈 답 · 한 쪽짜리만 견주지 않았는지).
      expect(nonEmpty, greaterThan(150));
      expect(paged, greaterThan(100));
      await mem.close();
    });

    test('뷰어 창구 — 같은 행 · 봉투면 창구가 내는 값도 같다(한글 엔진 글자 포함)', () async {
      final MemorySource mem = MemorySource();
      final List<ReadModelRow> rows = <ReadModelRow>[
        for (int i = 0; i < 7; i++)
          <String, Object?>{
            ...rowOf(_diff),
            'diff_id': 'd-$i',
            'open_diffs_rank': i + 1,
          },
      ];
      final ReadModelRow env = _envelope(
        ReadModelListCodes.ledgerWatchOpenDiffs,
      );
      server.maxRows = 3;
      server.put(_diff.name, rows);
      server.put('rm_list_envelope', <ReadModelRow>[env]);
      mem.put(_diff.name, rows);
      mem.put('rm_list_envelope', <ReadModelRow>[env]);
      final ListResult<LedgerDiffRow> got = await ViewerReadModels(
        source: source,
        mode: RunMode.live,
      ).ledger.watchOpenDiffs().first;
      final ListResult<LedgerDiffRow> want = await ViewerReadModels(
        source: mem,
        mode: RunMode.live,
      ).ledger.watchOpenDiffs().first;
      expect(got.rows, want.rows);
      expect(got.rows, hasLength(7));
      expect(got.asOf, want.asOf);
      expect(got.asOf.label, '기준 2026-11-27 · 「한글」');
      await mem.close();
    });
  });

  group('나눠 읽기 — limit null = 전부', () {
    test('한 쪽에 다 들어오면 요청 하나(서버 상한 = 개수일 때도)', () async {
      for (final int? cap in <int?>[null, 5, 6]) {
        server.requests.clear();
        server.maxRows = cap;
        server.put(_diff.name, _diffs(5));
        expect(await source.select(_diffQuery()), _diffs(5));
        expect(server.requests, hasLength(1), reason: 'cap $cap');
      }
    });

    test('서버 상한(1000 꼴)에 잘리지 않는다 — 개수 경계 전부 · 요청 = 쪽 k + 다시 읽기 k−1', () async {
      server.maxRows = 4;
      for (int n = 1; n <= 17; n++) {
        server.requests.clear();
        server.put(_diff.name, _diffs(n));
        expect(await source.select(_diffQuery()), _diffs(n), reason: 'n=$n');
        final int k = (n + 3) ~/ 4;
        expect(server.requests, hasLength(2 * k - 1), reason: 'n=$n');
      }
    });

    test('쪽 — 이어 읽는 자리 = 받은 개수 · 다시 읽기 = 앞쪽만 그 개수대로', () async {
      server.maxRows = 4;
      server.put(_diff.name, _diffs(10));
      await source.select(_diffQuery());
      expect(
        <(String?, String?)>[
          for (final http.Request r in server.requests)
            (r.url.queryParameters['offset'], r.url.queryParameters['limit']),
        ],
        <(String?, String?)>[
          (null, null),
          ('4', null),
          ('8', null),
          (null, '4'),
          ('4', '4'),
        ],
      );
    });

    test('개수가 있는 조회 — 서버 상한이 더 작아도 그 개수까지 · 더 크면 요청 하나', () async {
      server.put(_diff.name, _diffs(20));
      for (final (int limit, int? cap) in <(int, int?)>[
        (10, 4),
        (10, 5),
        (10, 9),
        (8, 4),
        (25, 4),
        (20, 7),
        (1, 1),
      ]) {
        server.maxRows = cap;
        final List<ReadModelRow> got = await source.select(
          _diffQuery(limit: limit),
        );
        expect(got, _diffs(min(limit, 20)), reason: '$limit/$cap');
      }
      server.maxRows = 100;
      server.requests.clear();
      expect(await source.select(_diffQuery(limit: 6)), _diffs(6));
      expect(server.requests, hasLength(1));
    });

    test('개수 조회의 둘째 쪽 = 남은 만큼만 청한다', () async {
      server.maxRows = 4;
      server.put(_diff.name, _diffs(20));
      await source.select(_diffQuery(limit: 10));
      expect(
        <String?>[
          for (final http.Request r in server.requests)
            r.url.queryParameters['limit'],
        ],
        <String?>['10', '6', '2', '4', '4'],
      );
    });

    test('같은 차례 값(동률)이 쪽 경계에 걸려도 빠지거나 겹치지 않는다', () async {
      for (int seed = 0; seed < 30; seed++) {
        server = FakePostgrest(maxRows: 3, seed: seed);
        source = make();
        final List<ReadModelRow> rows = _diffs(10);
        for (final ReadModelRow r in rows) {
          r['open_diffs_rank'] = 1; // 모두 같은 차례(나눠 보내는 push 사이의 한때).
        }
        server.put(_diff.name, rows);
        expect(await source.select(_diffQuery()), rows, reason: 'seed $seed');
      }
    });

    /// 요청 [at] 의 응답을 낸 뒤 [change](한 번).
    void changeAfter(int at, void Function() change) {
      server.after = (int i) {
        if (i == at) change();
      };
    }

    final Map<String, (int, List<ReadModelRow> Function())> shifts =
        <String, (int, List<ReadModelRow> Function())>{
          '앞에 한 행이 끼어 뒤로 밀림(겹침)': (
            0,
            () => <ReadModelRow>[
              ..._diffs(1, from: 99, version: 2).map(
                (ReadModelRow r) => <String, Object?>{
                  ...r,
                  'open_diffs_rank': 1,
                },
              ),
              for (final ReadModelRow r in _diffs(10, version: 2))
                <String, Object?>{
                  ...r,
                  'open_diffs_rank': (r['open_diffs_rank']! as int) + 1,
                },
            ],
          ),
          '앞에서 한 행이 빠져 앞으로 당겨짐(빠짐)': (
            0,
            () => <ReadModelRow>[
              for (final ReadModelRow r in _diffs(10, version: 2))
                <String, Object?>{
                  ...r,
                  'open_diffs_rank': r['diff_id'] == 'd-0001'
                      ? null
                      : (r['open_diffs_rank']! as int) - 1,
                },
            ],
          ),
          '개수는 그대로 · 앞 · 뒤 두 행이 자리를 바꿈': (
            0,
            () => <ReadModelRow>[
              for (final ReadModelRow r in _diffs(10, version: 2))
                <String, Object?>{
                  ...r,
                  'open_diffs_rank': switch (r['diff_id']) {
                    'd-0002' => 9,
                    'd-0009' => 2,
                    _ => r['open_diffs_rank'],
                  },
                },
            ],
          ),
          '앞 쪽 행의 값만 바뀜(차례 · 개수 그대로)': (
            1,
            () => <ReadModelRow>[
              for (final ReadModelRow r in _diffs(10))
                r['diff_id'] == 'd-0003'
                    ? <String, Object?>{...r, 'row_version': 2, 'pair': '새 짝'}
                    : r,
            ],
          ),
          '가운데 쪽 행의 값만 바뀜': (
            2,
            () => <ReadModelRow>[
              for (final ReadModelRow r in _diffs(10))
                r['diff_id'] == 'd-0006'
                    ? <String, Object?>{...r, 'row_version': 2}
                    : r,
            ],
          ),
          '끝에 행이 더해짐(앞쪽 그대로 · 전체 개수만 다름)': (2, () => _diffs(11)),
          '둘째 쪽 앞에서 줄어 그 자리가 없음(416)': (0, () => _diffs(2)),
          '둘째 쪽 앞에서 꼭 첫 쪽만큼만 남음(빈 쪽 206)': (0, () => _diffs(4)),
          '다 빠짐': (0, () => <ReadModelRow>[]),
        };
    shifts.forEach((String name, (int, List<ReadModelRow> Function()) s) {
      test('나눠 읽는 사이 — $name → 섞인 목록을 내지 않고 처음부터 다시 읽는다', () async {
        final List<ReadModelRow> next = s.$2();
        server.maxRows = 4;
        server.put(_diff.name, _diffs(10));
        changeAfter(s.$1, () => server.put(_diff.name, next));
        final List<ReadModelRow> got = await source.select(_diffQuery());
        final List<ReadModelRow> want =
            <ReadModelRow>[
              for (final ReadModelRow r in next)
                if (r['open_diffs_rank'] != null) r,
            ]..sort(
              (ReadModelRow a, ReadModelRow b) => (a['open_diffs_rank']! as int)
                  .compareTo(b['open_diffs_rank']! as int),
            );
        expect(got, want);
      });
    });

    test('마지막 쪽을 읽은 뒤의 변화라도 앞쪽이 바뀌었으면 다시 읽는다 · 끝쪽만 바뀐 것은 그 시점 그대로', () async {
      server.maxRows = 4;
      server.put(_diff.name, _diffs(10));
      // 요청 2(셋째 쪽 = 마지막) 뒤 d-0001 이 바뀐다 → 다시 읽기에서 드러난다.
      changeAfter(2, () {
        server.rowsOf(_diff.name)[0]['row_version'] = 2;
      });
      final List<ReadModelRow> got = await source.select(_diffQuery());
      expect(got.first['row_version'], 2);
      // 마지막 쪽의 행만 바뀐 것 = 마지막 쪽을 읽은 시점의 한 장면이다(다시 읽지 않는다).
      server.requests.clear();
      server.put(_diff.name, _diffs(10));
      changeAfter(2, () {
        server.rowsOf(_diff.name)[9]['row_version'] = 2;
      });
      final List<ReadModelRow> at = await source.select(_diffQuery());
      expect(at, _diffs(10));
      expect(server.requests, hasLength(5));
    });

    test('한 번 더 읽어도 바뀌면 unsteady — 끝없이 되풀이하지 않는다', () async {
      server.maxRows = 4;
      int v = 1;
      server.put(_diff.name, _diffs(10));
      server.after = (_) => server.put(_diff.name, _diffs(10, version: ++v));
      await expectLater(
        source.select(_diffQuery()),
        _fails(ReadModelSourceFailureKind.unsteady),
      );
      // 한 바퀴 = 쪽 3 + 다시 읽기 첫 쪽에서 다름 1.
      expect(server.requests, hasLength(8));
    });

    test('«더 있다»면서 빈 쪽만 주는 서버 — 멈추지 않고 돌지 않는다', () async {
      server.hook = (http.Request r, int i) =>
          FakePostgrest.json(<Object?>[], contentRange: '*/9', status: 206);
      await expectLater(
        source.select(_diffQuery()),
        _fails(ReadModelSourceFailureKind.unsteady),
      );
      expect(server.requests, hasLength(2));
    });

    test('나눠 읽는 중의 실패 = 그 실패(받은 쪽만으로 내지 않는다)', () async {
      server.maxRows = 4;
      server.put(_diff.name, _diffs(10));
      for (int at = 0; at < 5; at++) {
        server.requests.clear();
        server.hook = (http.Request r, int i) =>
            i == at ? FakePostgrest.error(503, 'PGRST000') : null;
        await expectLater(
          source.select(_diffQuery()),
          _fails(ReadModelSourceFailureKind.server, 503),
          reason: '요청 $at',
        );
      }
    });

    test(
      '🔴 나눠 읽는 사이 남의 행이 앞으로 끼었다 나감(앞쪽 · 전체 개수는 그대로) — 키가 겹쳐 드러난다',
      () async {
        server.maxRows = 2;
        server.put(_diff.name, _diffs(5));
        void move(int rank, int version) {
          final ReadModelRow r = server
              .rowsOf(_diff.name)
              .singleWhere((ReadModelRow r) => r['diff_id'] == 'd-0005');
          r['open_diffs_rank'] = rank;
          r['row_version'] = version;
        }

        server.after = (int i) {
          if (i == 1) move(0, 2); // 셋째 쪽(마지막)만 이 장면을 본다.
          if (i == 2) move(5, 3); // 다시 읽기 전에 되돌아온다.
        };
        final List<ReadModelRow> got = await source.select(_diffQuery());
        expect(_ids(got), _ids(_diffs(5)));
        expect(server.requests, hasLength(10), reason: '첫 장면은 버리고 한 번 더');
      },
    );

    test('전체 개수가 달라진 쪽에서 그만둔다 — 늘기만 하는 목록에 끝없이 묻지 않는다', () async {
      int n = 10;
      server.hook = (http.Request r, int i) {
        final int at = int.parse(r.url.queryParameters['offset'] ?? '0');
        return FakePostgrest.json(
          _diffs(1, from: at + 1),
          contentRange: '$at-$at/${n++}',
          status: 206,
        );
      };
      await expectLater(
        source.select(_diffQuery()),
        _fails(ReadModelSourceFailureKind.unsteady),
      );
      expect(server.requests, hasLength(4));
    });

    test('전체 개수가 줄어든 쪽에서도 바로 그만둔다(남은 쪽 · 다시 읽기 0)', () async {
      server.maxRows = 4;
      server.put(_diff.name, _diffs(10));
      changeAfter(0, () => server.put(_diff.name, _diffs(9, version: 2)));
      expect(await source.select(_diffQuery()), _diffs(9, version: 2));
      expect(server.requests, hasLength(2 + 5));
    });

    test('받은 목록은 바꿀 수 없다', () async {
      server.put(_diff.name, _diffs(2));
      final List<ReadModelRow> rows = await source.select(_diffQuery());
      expect(rows.removeLast, throwsUnsupportedError);
    });
  });

  group('실패 갈래', () {
    final ReadModelQuery q = _diffQuery();

    test('페어링 전 · 세션 없음 · 망 · 시간 초과', () async {
      session.ep = null;
      await expectLater(
        source.select(q),
        _fails(ReadModelSourceFailureKind.notPaired),
      );
      session = FakeSession()..tokens = <String?>[null];
      source = make();
      await expectLater(
        source.select(q),
        _fails(ReadModelSourceFailureKind.notSignedIn),
      );
      session = FakeSession();
      source = make();
      server.hook = (_, _) => throw http.ClientException('망', Uri.parse('x:y'));
      await expectLater(
        source.select(q),
        _fails(ReadModelSourceFailureKind.network),
      );
      source = ViewerReadSource(
        ViewerRest(
          MockClient((_) => Completer<http.Response>().future),
          session,
          timeout: const Duration(milliseconds: 1),
        ),
      );
      await expectLater(
        source.select(q),
        _fails(ReadModelSourceFailureKind.network),
      );
    });

    test('🔴 세션 부름이 끝나지 않으면 — 멎지 않고 상한 뒤 실패(주소 · 토큰 · 새 토큰 · 기기 id)', () async {
      ViewerReadSource hanging(String what) {
        session = FakeSession()..hang.add(what);
        return ViewerReadSource(
          ViewerRest(
            server.client,
            session,
            timeout: const Duration(milliseconds: 20),
          ),
          pollInterval: const Duration(milliseconds: 1),
        );
      }

      server.put(_diff.name, _diffs(1));
      await expectLater(
        hanging('endpoint').select(q),
        _fails(ReadModelSourceFailureKind.network),
      );
      await expectLater(
        hanging('token').select(q),
        _fails(ReadModelSourceFailureKind.network),
      );
      server.hook = (_, _) => FakePostgrest.error(401, 'PGRST301');
      await expectLater(
        hanging('refresh').select(q),
        _fails(ReadModelSourceFailureKind.network),
      );
      server.hook = null;
      server.put(_diff.name, _diffs(0));
      await expectLater(
        hanging('device').select(q),
        _fails(ReadModelSourceFailureKind.network),
      );
      // 주기 읽기 — 오류를 내고 · 풀리면 다시 읽는다.
      server.put(_diff.name, _diffs(1));
      final List<Object> events = <Object>[];
      final StreamSubscription<List<ReadModelRow>> sub = hanging('token')
          .watch(q)
          .listen(events.add, onError: events.add);
      await until(() => events.length >= 2);
      expect(events, everyElement(isA<ReadModelSourceFailure>()));
      session.hang.clear();
      await until(() => events.last is List<ReadModelRow>);
      await sub.cancel();
      expect(events.last, _diffs(1));
    });

    test(
      '🔴 403 이 이어지면 토큰을 한 번만 새로 받는다(표마다 · 다시 읽히면 처음부터) · 401 은 늘',
      () async {
        server.put(_diff.name, _diffs(1));
        server.put(_journal.name, <ReadModelRow>[_j('e')]);
        Future<int> refreshesIn(int times, ReadModelQuery query) async {
          final int before = session.refreshes;
          for (int i = 0; i < times; i++) {
            try {
              await source.select(query);
            } on ReadModelSourceFailure catch (e) {
              expect(e.kind, ReadModelSourceFailureKind.unauthorized);
            }
          }
          return session.refreshes - before;
        }

        bool denied = true;
        server.hook = (http.Request r, int _) =>
            denied && r.url.path.endsWith('/${_diff.name}')
            ? FakePostgrest.error(403, '42501')
            : null;
        expect(await refreshesIn(5, q), 1, reason: '표 권한이 없으면 새 토큰도 소용없다');
        // 다른 표의 성공이 이 표의 기억을 지우지 않는다.
        expect(await refreshesIn(1, ReadModelQuery(_journal)), 0);
        expect(await refreshesIn(3, q), 0);
        // 다시 읽히면 처음부터.
        denied = false;
        expect(await refreshesIn(1, q), 0);
        denied = true;
        expect(await refreshesIn(3, q), 1);
        // 401(토큰 만료)은 늘 새로 받는다 — 이 표가 403 으로 기억돼 있어도.
        server.hook = (_, _) => FakePostgrest.error(401, 'PGRST301');
        expect(await refreshesIn(3, q), 3);
        // 기억은 표마다 · 403 만 — 다른 표의 첫 403 은(그 표가 401 을 겪었어도) 한 번 새로 받는다.
        expect(await refreshesIn(2, ReadModelQuery(_journal)), 2);
        server.hook = (_, _) => FakePostgrest.error(403, '42501');
        expect(await refreshesIn(3, ReadModelQuery(_journal)), 1);
        expect(await refreshesIn(3, q), 0);
      },
    );

    test('403 뒤 새 토큰으로 읽히면 그대로 낸다(기본 = 403 에도 한 번 새로)', () async {
      server.put(_diff.name, _diffs(1));
      server.hook = (_, int i) =>
          i == 0 ? FakePostgrest.error(403, '42501') : null;
      expect(await source.select(q), _diffs(1));
      expect(session.refreshes, 1);
      // 그 뒤의 403 도 다시 한 번 새로 받는다(읽혔으니 기억하지 않는다).
      server.hook = (_, int i) =>
          i == 2 ? FakePostgrest.error(403, '42501') : null;
      expect(await source.select(q), _diffs(1));
      expect(session.refreshes, 2);
    });

    test('HTTP 상태 · 서버 오류 코드', () async {
      server.put(_diff.name, _diffs(1));
      for (final (int status, String code, ReadModelSourceFailureKind kind)
          in <(int, String, ReadModelSourceFailureKind)>[
            (401, 'PGRST301', ReadModelSourceFailureKind.unauthorized),
            (403, '42501', ReadModelSourceFailureKind.unauthorized),
            (500, 'XX000', ReadModelSourceFailureKind.server),
            (503, 'PGRST002', ReadModelSourceFailureKind.server),
            (540, '', ReadModelSourceFailureKind.server),
            (404, 'PGRST205', ReadModelSourceFailureKind.schema),
            (404, '42P01', ReadModelSourceFailureKind.schema),
            (400, '42703', ReadModelSourceFailureKind.schema),
            (404, '42883', ReadModelSourceFailureKind.schema),
            (404, 'PGRST125', ReadModelSourceFailureKind.schema),
            (400, 'PGRST100', ReadModelSourceFailureKind.schema),
            (400, '22P02', ReadModelSourceFailureKind.schema),
            (406, 'PGRST106', ReadModelSourceFailureKind.schema),
            // 물음의 꼴이 아니라 자리 · 빈도 · 충돌 = schema 아님.
            (416, 'PGRST103', ReadModelSourceFailureKind.badResponse),
            (429, 'PGRST100', ReadModelSourceFailureKind.badResponse),
            (408, '42703', ReadModelSourceFailureKind.badResponse),
            (409, '23505', ReadModelSourceFailureKind.badResponse),
            // 서버(PostgREST) 코드 꼴이 아니다 = 관문 · 남의 응답.
            (404, '', ReadModelSourceFailureKind.badResponse),
            (404, 'not_found', ReadModelSourceFailureKind.badResponse),
            (404, 'x42703', ReadModelSourceFailureKind.badResponse),
            (404, '42703x', ReadModelSourceFailureKind.badResponse),
            (400, 'PGRST1', ReadModelSourceFailureKind.badResponse),
            // 5xx 가 먼저다 — 코드가 무엇이든 서버 탓.
            (500, '42P01', ReadModelSourceFailureKind.server),
          ]) {
        server.hook = (_, _) => FakePostgrest.error(status, code);
        await expectLater(
          source.select(q),
          _fails(kind, status),
          reason: '$status $code',
        );
      }
    });

    test('404 본문이 PostgREST 오류 꼴이 아님(와이파이 로그인 쪽) = schema 아님', () async {
      for (final String body in <String>[
        '<html>로그인</html>',
        '[]',
        '"42P01"',
        '{"code":42}',
        '{"message":"42P01"}',
        '{"code":null}',
        '{"code":404,"message":"no Route matched"}',
        '',
      ]) {
        server.hook = (_, _) => http.Response.bytes(utf8.encode(body), 404);
        await expectLater(
          source.select(q),
          _fails(ReadModelSourceFailureKind.badResponse, 404),
          reason: body,
        );
      }
    });

    test('🔴 200 인데 JSON 행이 아님(로그인 쪽 HTML · 객체 · 깨진 글자) = FormatException 이 아니라 원천 실패', () async {
      for (final List<int> body in <List<int>>[
        utf8.encode('<html>와이파이 로그인</html>'),
        utf8.encode('{}'),
        utf8.encode('[1]'),
        utf8.encode('[{"a":1},null]'),
        utf8.encode(''),
        <int>[0xff, 0xfe, 0x5b, 0x5d],
      ]) {
        server.hook = (_, _) => http.Response.bytes(
          body,
          200,
          headers: <String, String>{'content-range': '*/0'},
        );
        await expectLater(
          source.select(q),
          _fails(ReadModelSourceFailureKind.badResponse, 200),
        );
      }
    });

    test('전체 개수 머리가 없거나 행과 어긋나면 실패(잘린 목록을 전부로 치지 않는다)', () async {
      for (final String? range in <String?>[
        null,
        '',
        '*',
        '0-1',
        '0-1/*',
        '*/*',
        '0-1/',
        '0-0/2', // 행 2 ≠ 자리 1
        '0-2/3', // 행 2 ≠ 자리 3
        '1-2/3', // 청한 자리 0 이 아님
        '*/2', // 행이 있는데 빈 자리
        '0-1/1', // 전체보다 많다
        'items 0-1/2',
        '0-1/2 ',
        '-0-1/2',
        '1-0/0',
        '0-1/99999999999999999999999',
      ]) {
        server.hook = (_, _) =>
            FakePostgrest.json(_diffs(2), contentRange: range);
        await expectLater(
          source.select(q),
          _fails(ReadModelSourceFailureKind.badResponse, 200),
          reason: '$range',
        );
      }
      server.hook = (_, _) =>
          FakePostgrest.json(_diffs(2), contentRange: '0-1/2');
      expect(await source.select(q), _diffs(2));
    });

    test('청한 것보다 많이 온 응답 · 둘째 쪽이 다른 자리 = 실패', () async {
      server.hook = (_, _) =>
          FakePostgrest.json(_diffs(3), contentRange: '0-2/9', status: 206);
      await expectLater(
        source.select(_diffQuery(limit: 2)),
        _fails(ReadModelSourceFailureKind.badResponse, 206),
      );
      server.hook = (_, int i) =>
          FakePostgrest.json(_diffs(2), contentRange: '0-1/4', status: 206);
      await expectLater(
        source.select(q),
        _fails(ReadModelSourceFailureKind.badResponse, 206),
      );
    });

    test('200 · 206 밖의 성공 상태 = 실패', () async {
      for (final int s in <int>[201, 204, 304]) {
        server.hook = (_, _) =>
            FakePostgrest.json(_diffs(1), contentRange: '0-0/1', status: s);
        await expectLater(
          source.select(q),
          _fails(ReadModelSourceFailureKind.badResponse, s),
        );
      }
    });

    test(
      '🔴 어떤 실패의 글자에도 토큰 · 키 · 주소 · 기기 id · 행 값이 없고 FormatException 이 아니다',
      () async {
        Future<Object> failure() async {
          try {
            await source.select(
              ReadModelQuery(
                _journal,
                equals: const <String, Object?>{'symbol': '행값SECRET'},
              ),
            );
          } on Object catch (e) {
            return e;
          }
          return fail('실패해야 한다');
        }

        final List<Object> errors = <Object>[];
        for (final http.Response Function(http.Request) f
            in <http.Response Function(http.Request)>[
              (http.Request r) => throw http.ClientException('끊김', r.url),
              (http.Request r) => throw FormatException('꼴', '${r.url}'),
              (http.Request r) => throw ArgumentError('${r.url}'),
              (http.Request r) => throw StateError('${r.headers}'),
              (http.Request r) => FakePostgrest.error(401, '${r.url}'),
              (http.Request r) => FakePostgrest.error(500, '${r.url}'),
              (http.Request r) => FakePostgrest.json('${r.url}'),
              (http.Request r) => FakePostgrest.json(<Object?>[
                <String, Object?>{'symbol': '행값SECRET'},
              ], contentRange: '0-5/6'),
            ]) {
          server.hook = (http.Request r, int _) => f(r);
          errors.add(await failure());
        }
        server.hook = null;
        server.put(_journal.name, <ReadModelRow>[]);
        server.deviceRows = <Map<String, Object?>>[];
        errors.add(await failure());
        expect(errors, hasLength(9));
        for (final Object e in errors) {
          expect(e, isA<ReadModelSourceFailure>());
          expect(e, isNot(isA<FormatException>()));
          for (final String s in <String>[...fakeSecrets, '행값SECRET']) {
            expect('$e'.toLowerCase(), isNot(contains(s.toLowerCase())));
          }
        }
      },
    );

    test('계약 코드 = 폐기만(상태 코드로 짓지 않는다) · 글자 = 까닭 · 상태뿐', () {
      for (final ReadModelSourceFailureKind k
          in ReadModelSourceFailureKind.values) {
        expect(
          ReadModelSourceFailure(k).reasonCode,
          k == ReadModelSourceFailureKind.revoked
              ? 'PAIRING_TOKEN_REVOKED'
              : null,
        );
        expect(
          '${ReadModelSourceFailure(k)}',
          'ReadModelSourceFailure(${k.name})',
        );
      }
      expect(
        '${const ReadModelSourceFailure(ReadModelSourceFailureKind.server, statusCode: 503)}',
        'ReadModelSourceFailure(server · 503)',
      );
    });
  });

  group('0행 — 폐기와 부재를 가른다', () {
    final ReadModelQuery q = _diffQuery();

    setUp(() => server.put(_diff.name, _diffs(0)));

    test('행이 있으면 기기를 묻지 않는다 · 0행이면 자기 행 하나만 묻는다', () async {
      server.put(_diff.name, _diffs(1));
      await source.select(q);
      expect(server.of('app_device'), isEmpty);
      server.put(_diff.name, _diffs(0));
      expect(await source.select(q), isEmpty);
      final http.Request r = server.of('app_device').single;
      expect(r.url.queryParameters, <String, String>{
        'device_id': 'eq.viewer-device-SECRET',
        'select': 'owner_uid,role,status',
      });
      expect(r.headers.keys, isNot(contains('prefer')));
    });

    test(
      '🔴 폐기된 뷰어 = RLS 로 모든 rm_* 0행 → revoked(빈 목록 · 부재로 보이지 않는다)',
      () async {
        server.put(_diff.name, _diffs(3));
        server.deviceRows.single['status'] = 'REVOKED';
        await expectLater(
          source.select(q),
          _fails(ReadModelSourceFailureKind.revoked),
        );
      },
    );

    final Map<String, List<Map<String, Object?>>> devices =
        <String, List<Map<String, Object?>>>{
          'ACTIVE 뷰어': <Map<String, Object?>>[_device()],
          '행 0': <Map<String, Object?>>[],
          '행 둘': <Map<String, Object?>>[_device(), _device()],
          'PENDING': <Map<String, Object?>>[_device(status: 'PENDING')],
          'REVOKED': <Map<String, Object?>>[_device(status: 'REVOKED')],
          'RETIRED': <Map<String, Object?>>[_device(status: 'RETIRED')],
          '운영 폰': <Map<String, Object?>>[_device(role: 'operator')],
          '소유자 빈 글자': <Map<String, Object?>>[_device(owner: '')],
          '소유자 글자 아님': <Map<String, Object?>>[_device(owner: 1)],
          '칸 없음': <Map<String, Object?>>[<String, Object?>{}],
        };
    devices.forEach((String name, List<Map<String, Object?>> rows) {
      test('기기 행 «$name» — 명령 창구(R277 VC6)와 같은 판정', () async {
        server.deviceRows = rows;
        Object? read;
        try {
          expect(await source.select(q), isEmpty);
        } on ReadModelSourceFailure catch (e) {
          read = e.kind;
        }
        // 명령 창구 — 같은 세션 · 같은 기기 행(맥락 · 리스는 선다).
        final ViewerCommandApi api = ViewerCommandApi(
          ViewerRest(
            MockClient((http.Request r) async {
              if (r.url.path.endsWith('/app_device')) {
                return FakePostgrest.json(rows);
              }
              if (r.url.path.endsWith('/rm_config_view')) {
                return FakePostgrest.json(<Object?>[
                  <String, Object?>{
                    'run_mode': 'LIVE',
                    'operating_mode': 'ADVISORY',
                  },
                ]);
              }
              if (r.url.path.endsWith('/operator_lease')) {
                return FakePostgrest.json(<Object?>[]);
              }
              return FakePostgrest.error(400, 'x');
            }),
            session,
          ),
          mode: RunMode.live,
        );
        Object? command;
        try {
          await api.activateKillSwitch();
        } on ViewerCommandFailure catch (e) {
          command = e.kind;
        }
        expect(
          read == ReadModelSourceFailureKind.revoked,
          command == ViewerCommandFailureKind.revoked,
        );
        expect(
          read,
          name == 'ACTIVE 뷰어' ? isNull : ReadModelSourceFailureKind.revoked,
        );
      });
    });

    test('기기를 못 읽으면 0행도 내지 않는다 — 그 실패 그대로(폐기로 짓지 않는다 · K365)', () async {
      for (final (http.Response Function() f, Matcher m)
          in <(http.Response Function(), Matcher)>[
            (
              () => throw http.ClientException('끊김'),
              _fails(ReadModelSourceFailureKind.network),
            ),
            (
              () => FakePostgrest.error(500, 'x'),
              _fails(ReadModelSourceFailureKind.server, 500),
            ),
            (
              () => FakePostgrest.error(403, '42501'),
              _fails(ReadModelSourceFailureKind.unauthorized, 403),
            ),
            (
              () => FakePostgrest.json(<String, Object?>{}),
              _fails(ReadModelSourceFailureKind.badResponse, 200),
            ),
          ]) {
        server.hook = (http.Request r, int _) =>
            r.url.path.endsWith('/app_device') ? f() : null;
        await expectLater(source.select(q), m);
      }
    });

    test('기기 id 를 모르면(없음 · 빈 글자 = notPaired · 🆕 R298 보관 실패 = network) — 0행을 «없음»으로 내지 않는다', () async {
      for (final (void Function(), ReadModelSourceFailureKind) c
          in <(void Function(), ReadModelSourceFailureKind)>[
            (() => session.device = null, ReadModelSourceFailureKind.notPaired),
            (() => session.device = '', ReadModelSourceFailureKind.notPaired),
            (
              () => session.deviceThrows = true,
              ReadModelSourceFailureKind.network,
            ),
          ]) {
        c.$1();
        await expectLater(source.select(q), _fails(c.$2));
      }
    });

    test('나눠 읽는 도중 폐기 — 받은 쪽만으로 내지 않고 revoked', () async {
      server.maxRows = 4;
      server.put(_diff.name, _diffs(10));
      server.after = (int i) {
        if (i == 1) server.deviceRows.single['status'] = 'REVOKED';
      };
      await expectLater(
        source.select(q),
        _fails(ReadModelSourceFailureKind.revoked),
      );
    });

    test('정적 — 읽는 열 = 배치 D app_device 열 · RLS 조건 = ACTIVE 기기 행', () {
      final String batchD = File('../domain_contracts/ddl/batch_d_supabase.sql')
          .readAsStringSync();
      final String body = RegExp(
        r'create table if not exists app_device \((.*?)\n\);',
        dotAll: true,
      ).firstMatch(batchD)!.group(1)!;
      for (final String c in <String>[
        'device_id',
        'owner_uid',
        'role',
        'status',
      ]) {
        expect(body, matches(RegExp('\\n  $c\\s')), reason: c);
      }
      expect(ReadModelRls.selectUsing, contains("d.status = 'ACTIVE'"));
      // 폐기 뒤에도 자기 행은 보인다(상태 조건 0) — 그래서 0행의 까닭을 가를 수 있다.
      final String own = RegExp(
        r'create policy device_select_own on app_device for select to authenticated\s+using \((.*?)\);',
        dotAll: true,
      ).firstMatch(batchD)!.group(1)!;
      expect(own, isNot(contains('status')));
    });
  });

  group('watch', () {
    final ReadModelQuery q = _diffQuery();

    test('기본 주기 = 명령 창구와 같은 값(R277 VC7 · 새 수치 0)', () {
      final ViewerRest rest = ViewerRest(server.client, session);
      expect(
        ViewerReadSource(rest).pollInterval,
        ViewerCommandApi(rest, mode: RunMode.live).pollInterval,
      );
      expect(ViewerReadSource(rest).pollInterval, const Duration(seconds: 15));
    });

    test('듣기 전 = 요청 0 · 듣자마자 한 번(주기를 기다리지 않는다)', () async {
      server.put(_diff.name, _diffs(2));
      source = make(poll: const Duration(hours: 1));
      final Stream<List<ReadModelRow>> s = source.watch(q);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(server.requests, isEmpty);
      expect(await s.first, _diffs(2));
      expect(server.requests, hasLength(1));
    });

    test('다시 읽기 = 앞 읽기가 끝난 **뒤** 주기만큼(겹침 0)', () async {
      final PollClock clock = PollClock();
      await clock.run(() async {
        source = make(poll: clock.interval);
        server.put(_diff.name, _diffs(1));
        Completer<void> gate = Completer<void>();
        server.hook = (http.Request r, int i) async {
          await gate.future;
          return null;
        };
        final StreamSubscription<List<ReadModelRow>> sub = source
            .watch(q)
            .listen((_) {});
        for (int i = 1; i <= 4; i++) {
          await until(() => server.requests.length == i);
          expect(clock.active, isEmpty, reason: '읽는 중 = 다음 예약 0');
          final Completer<void> mine = gate;
          gate = Completer<void>();
          mine.complete();
          await until(() => clock.active.isNotEmpty);
          expect(clock.active, hasLength(1));
          expect(server.requests, hasLength(i));
          clock.active.single.fire();
        }
        await sub.cancel();
        gate.complete();
      });
      expect(server.maxInFlight, 1);
    });

    test('값이 바뀔 때만 낸다 — 같은 값 되풀이 0 · 행 · jsonb 안쪽 · 차례 · 개수 변화는 낸다', () async {
      ReadModelRow row(int i, Object? jsonb) => <String, Object?>{
        'row_version': 1,
        'mode': 'LIVE',
        'diff_id': 'd-$i',
        'open_diffs_rank': i,
        'pair': jsonb,
      };
      final List<List<ReadModelRow>> states = <List<ReadModelRow>>[
        <ReadModelRow>[
          row(1, <String, Object?>{
            'a': <Object?>[1, 'ㄱ'],
            'b': null,
          }),
        ],
        // jsonb 안쪽 값
        <ReadModelRow>[
          row(1, <String, Object?>{
            'a': <Object?>[1, 'ㄴ'],
            'b': null,
          }),
        ],
        // null 칸 → 다른 이름의 null 칸(개수는 같다)
        <ReadModelRow>[
          row(1, <String, Object?>{
            'a': <Object?>[1, 'ㄴ'],
            'c': null,
          }),
        ],
        // 목록 차례
        <ReadModelRow>[
          row(1, <String, Object?>{
            'a': <Object?>['ㄴ', 1],
            'c': null,
          }),
        ],
        // 목록 개수(앞은 같다)
        <ReadModelRow>[
          row(1, <String, Object?>{
            'a': <Object?>['ㄴ', 1, 2],
            'c': null,
          }),
        ],
        // 칸이 하나 빠짐
        <ReadModelRow>[
          row(1, <String, Object?>{
            'a': <Object?>['ㄴ', 1, 2],
          }),
        ],
        // 칸이 하나 늘어남(나머지는 같다)
        <ReadModelRow>[
          row(1, <String, Object?>{
            'a': <Object?>['ㄴ', 1, 2],
            'd': 1,
          }),
        ],
        // 행이 하나 늘어남
        <ReadModelRow>[
          row(1, <String, Object?>{
            'a': <Object?>['ㄴ', 1, 2],
          }),
          row(2, null),
        ],
        <ReadModelRow>[],
      ];
      final List<List<ReadModelRow>> got = <List<ReadModelRow>>[];
      server.put(_diff.name, states.first);
      final StreamSubscription<List<ReadModelRow>> sub = source
          .watch(q)
          .listen(got.add);
      for (int i = 0; i < states.length; i++) {
        server.put(_diff.name, states[i]);
        await until(() => got.length > i);
        final int seen = server.of(_diff.name).length;
        await until(() => server.of(_diff.name).length >= seen + 4);
        expect(got, hasLength(i + 1), reason: '상태 $i 되풀이');
        expect(got.last, states[i]);
      }
      await sub.cancel();
    });

    test('키 차례만 다른 같은 행 = 바뀐 것이 아니다', () async {
      int n = 0;
      server.hook = (_, _) => FakePostgrest.json(<Object?>[
        n++ == 0
            ? <String, Object?>{'a': 1, 'b': 2}
            : <String, Object?>{'b': 2, 'a': 1},
      ], contentRange: '0-0/1');
      final List<List<ReadModelRow>> got = <List<ReadModelRow>>[];
      final StreamSubscription<List<ReadModelRow>> sub = source
          .watch(q)
          .listen(got.add);
      await until(() => n >= 5);
      await sub.cancel();
      expect(got, hasLength(1));
    });

    test('읽기 실패 = 오류 하나 · 닫지 않고 다음 주기에 다시 · 🔴 되살아나면 같은 값도 다시 낸다', () async {
      server.put(_diff.name, _diffs(2));
      final List<Object> events = <Object>[];
      bool down = false;
      server.hook = (_, _) => down ? throw http.ClientException('끊김') : null;
      final StreamSubscription<List<ReadModelRow>> sub = source
          .watch(q)
          .listen(
            events.add,
            onError: events.add,
            onDone: () => events.add('닫힘'),
          );
      await until(() => events.isNotEmpty);
      down = true;
      await until(() => events.length >= 3);
      down = false;
      await until(() => events.last is List<ReadModelRow>);
      final int n = events.length;
      final int seen = server.requests.length;
      await until(() => server.requests.length >= seen + 4);
      await sub.cancel();
      expect(events.first, _diffs(2));
      expect(
        events.sublist(1, n - 1),
        everyElement(
          isA<ReadModelSourceFailure>().having(
            (ReadModelSourceFailure f) => f.kind,
            'kind',
            ReadModelSourceFailureKind.network,
          ),
        ),
      );
      expect(n, greaterThanOrEqualTo(4));
      expect(events[n - 1], _diffs(2), reason: '같은 값이라도 오류 뒤에는 낸다');
      expect(events, hasLength(n), reason: '그 뒤 같은 값은 되풀이 0 · 닫힘 0');
    });

    test('실패 하나 = 오류 하나(요청 수와 같다)', () async {
      int errors = 0;
      server.hook = (_, _) => throw http.ClientException('끊김');
      final StreamSubscription<List<ReadModelRow>> sub = source
          .watch(q)
          .listen((_) {}, onError: (Object _) => errors++);
      await until(() => errors >= 5);
      await sub.cancel();
      expect(server.requests.length - errors, inInclusiveRange(0, 1));
    });

    test('취소는 곧바로 끝난다 — 응답을 기다리는 중이어도 · 늦은 값 · 오류 0 · 새 요청 0', () async {
      for (final bool late in <bool>[true, false]) {
        server = FakePostgrest(maxRows: 2);
        server.put(_diff.name, _diffs(9));
        source = make();
        final Completer<void> gate = Completer<void>();
        server.hook = (http.Request r, int i) async {
          await gate.future;
          if (late) throw http.ClientException('늦은 오류');
          return null;
        };
        final List<Object> events = <Object>[];
        final StreamSubscription<List<ReadModelRow>> sub = source
            .watch(q)
            .listen(events.add, onError: events.add);
        await until(() => server.requests.length == 1);
        bool done = false;
        unawaited(sub.cancel().then((_) => done = true));
        await Future<void>.delayed(Duration.zero);
        expect(done, isTrue);
        gate.complete();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(events, isEmpty);
        expect(server.requests, hasLength(1), reason: '남은 쪽 · 다음 주기 0');
      }
    });

    test('쉬는 사이(주기 대기) 취소 = 예약을 걷는다', () async {
      final PollClock clock = PollClock();
      await clock.run(() async {
        source = make(poll: clock.interval);
        server.put(_diff.name, _diffs(1));
        final StreamSubscription<List<ReadModelRow>> sub = source
            .watch(q)
            .listen((_) {});
        await until(() => clock.active.isNotEmpty);
        await sub.cancel();
        expect(clock.active, isEmpty);
      });
      expect(server.requests, hasLength(1));
    });

    test('첫 값만 받고 끝(first) = 그 뒤 요청 0', () async {
      server.put(_diff.name, _diffs(1));
      expect(await source.watch(q).first, _diffs(1));
      final int n = server.requests.length;
      await Future<void>.delayed(const Duration(milliseconds: 15));
      expect(server.requests, hasLength(n));
    });

    test('멈춤 = 새로 읽지 않는다 · 다시 들으면 밀린 읽기 한 번(주기를 다시 기다리지 않는다)', () async {
      final PollClock clock = PollClock();
      await clock.run(() async {
        source = make(poll: clock.interval);
        server.put(_diff.name, _diffs(1));
        final List<List<ReadModelRow>> got = <List<ReadModelRow>>[];
        final StreamSubscription<List<ReadModelRow>> sub = source
            .watch(q)
            .listen(got.add);
        await until(() => clock.active.isNotEmpty);
        for (int i = 1; i <= 3; i++) {
          sub.pause();
          server.put(_diff.name, _diffs(i + 1));
          clock.active.single.fire();
          await Future<void>.delayed(const Duration(milliseconds: 5));
          expect(server.requests, hasLength(i), reason: '멈춘 동안 요청 0');
          expect(clock.active, isEmpty, reason: '멈춘 동안 새 예약 0');
          sub.resume();
          await until(() => clock.active.isNotEmpty);
          expect(server.requests, hasLength(i + 1));
          expect(got.last, _diffs(i + 1));
        }
        // 주기 전에 멈췄다 푼 것 = 읽기 0 · 예약은 그대로 하나.
        sub.pause();
        sub.resume();
        await Future<void>.delayed(const Duration(milliseconds: 5));
        expect(server.requests, hasLength(4));
        expect(clock.active, hasLength(1));
        await sub.cancel();
      });
    });

    test('멈춤 · 다시 듣기를 거듭해도 주기보다 자주 읽지 않는다(멈췄다 바로 푼 것 = 읽기 0)', () async {
      server.put(_diff.name, _diffs(1));
      source = make(poll: const Duration(hours: 1));
      final StreamSubscription<List<ReadModelRow>> sub = source
          .watch(q)
          .listen((_) {});
      await until(() => server.requests.length == 1);
      for (int i = 0; i < 20; i++) {
        sub.pause();
        await Future<void>.delayed(Duration.zero);
        sub.resume();
        await Future<void>.delayed(Duration.zero);
      }
      await sub.cancel();
      expect(server.requests, hasLength(1));
    });

    test('멈춘 사이 끝난 읽기 — 값은 다시 들을 때 한 번 · 겹친 읽기 0', () async {
      server.put(_diff.name, _diffs(1));
      final Completer<void> gate = Completer<void>();
      server.hook = (http.Request r, int i) async {
        if (i == 0) await gate.future;
        return null;
      };
      final List<List<ReadModelRow>> got = <List<ReadModelRow>>[];
      final StreamSubscription<List<ReadModelRow>> sub = source
          .watch(q)
          .listen(got.add);
      await until(() => server.requests.length == 1);
      sub.pause();
      sub.resume();
      sub.pause();
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 15));
      expect(got, isEmpty);
      sub.resume();
      await until(() => got.isNotEmpty);
      final int seen = server.requests.length;
      await until(() => server.requests.length >= seen + 3);
      await sub.cancel();
      expect(got, <List<ReadModelRow>>[_diffs(1)]);
      expect(server.maxInFlight, 1);
    });

    test('🔴 나눠 읽던 중에 멈추면 남은 쪽을 청하지 않는다 · 다시 들으면 처음부터', () async {
      final PollClock clock = PollClock();
      await clock.run(() async {
        source = make(poll: clock.interval);
        server.maxRows = 2;
        server.put(_diff.name, _diffs(9));
        Completer<void>? gate = Completer<void>();
        server.hook = (_, _) async {
          await gate?.future;
          return null;
        };
        final List<Object> got = <Object>[];
        final StreamSubscription<List<ReadModelRow>> sub = source
            .watch(q)
            .listen(got.add, onError: got.add);
        await until(() => server.requests.length == 1);
        sub.pause();
        gate.complete();
        gate = null;
        await Future<void>.delayed(const Duration(milliseconds: 5));
        expect(server.requests, hasLength(1), reason: '멈춘 동안 남은 쪽 0');
        expect(clock.active, isEmpty, reason: '멈춘 동안 새 예약 0');
        sub.resume();
        await until(() => clock.active.isNotEmpty);
        expect(got, <Object>[_diffs(9)]);
        expect(server.requests, hasLength(1 + 9), reason: '처음부터 5쪽 + 다시 4쪽');
        expect(clock.active, hasLength(1));
        await sub.cancel();
      });
      expect(server.maxInFlight, 1);
    });

    test('멈췄다 응답이 오기 전에 풀면 — 읽던 것을 그대로 잇는다(다시 시작 0)', () async {
      final PollClock clock = PollClock();
      await clock.run(() async {
        source = make(poll: clock.interval);
        server.maxRows = 2;
        server.put(_diff.name, _diffs(3));
        final Completer<void> gate = Completer<void>();
        server.hook = (_, int i) async {
          if (i == 0) await gate.future;
          return null;
        };
        final StreamSubscription<List<ReadModelRow>> sub = source
            .watch(q)
            .listen((_) {});
        await until(() => server.requests.length == 1);
        sub.pause();
        sub.resume();
        gate.complete();
        await until(() => clock.active.isNotEmpty);
        expect(server.requests, hasLength(3));
        expect(clock.active, hasLength(1));
        await sub.cancel();
      });
      expect(server.maxInFlight, 1);
    });

    test('구독마다 따로 — 한 구독의 취소가 다른 구독을 멈추지 않는다', () async {
      server.put(_diff.name, _diffs(1));
      final List<List<ReadModelRow>> b = <List<ReadModelRow>>[];
      final StreamSubscription<List<ReadModelRow>> sa = source
          .watch(q)
          .listen((_) {});
      final StreamSubscription<List<ReadModelRow>> sb = source
          .watch(q)
          .listen(b.add);
      await until(() => b.length == 1);
      await sa.cancel();
      server.put(_diff.name, _diffs(2));
      await until(() => b.length == 2);
      await sb.cancel();
      expect(b.last, _diffs(2));
    });

    test('나눠 읽기 어긋남(unsteady)도 오류 하나 · 다음 주기에 낫는다', () async {
      server.maxRows = 4;
      int v = 1;
      bool moving = true;
      server.put(_diff.name, _diffs(10));
      server.after = (_) {
        if (moving) server.put(_diff.name, _diffs(10, version: ++v));
      };
      final List<Object> events = <Object>[];
      final StreamSubscription<List<ReadModelRow>> sub = source
          .watch(q)
          .listen(events.add, onError: events.add);
      await until(() => events.isNotEmpty);
      moving = false;
      await until(() => events.last is List<ReadModelRow>);
      await sub.cancel();
      expect(
        (events.first as ReadModelSourceFailure).kind,
        ReadModelSourceFailureKind.unsteady,
      );
      expect(_ids(events.last as List<ReadModelRow>), _ids(_diffs(10)));
    });

    test('틀린 조건 값 = 스트림 오류(동기 예외 0) · 요청 0', () async {
      final Stream<List<ReadModelRow>> s = source.watch(
        ReadModelQuery(
          _diff,
          equals: const <String, Object?>{'diff_id': <int>[]},
        ),
      );
      await expectLater(s.first, throwsArgumentError);
      expect(server.requests, isEmpty);
    });

    test('창구 둘을 묶은 목록(_latest2)도 취소가 곧바로 끝난다(응답 대기 중)', () async {
      final Completer<void> gate = Completer<void>();
      server.put(_diff.name, _diffs(1));
      server.put('rm_list_envelope', <ReadModelRow>[]);
      server.hook = (_, _) async {
        await gate.future;
        return null;
      };
      final StreamSubscription<Object> sub = ViewerReadModels(
        source: source,
        mode: RunMode.live,
      ).ledger.watchOpenDiffs().listen((_) {});
      await until(() => server.requests.length == 2);
      bool done = false;
      unawaited(sub.cancel().then((_) => done = true));
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(done, isTrue);
      gate.complete();
    });
  });

  group('게이트 · 창구 — 읽지 못한 것은 «업데이트하세요»가 아니다', () {
    late ViewerReadModels m;
    final ReadModelRow config = rowOf(ReadModelTables.configView);

    setUp(() {
      server.put('rm_config_view', <ReadModelRow>[config]);
      m = ViewerReadModels(source: source, mode: RunMode.live);
    });

    test('🔴 망 끊김 = 게이트 값이 아니라 오류 · 되살아나면 ok 를 다시 낸다', () async {
      final List<Object> events = <Object>[];
      bool down = false;
      server.hook = (_, _) => down ? throw http.ClientException('끊김') : null;
      final StreamSubscription<ReadModelGate> sub = m.watchGate().listen(
        events.add,
        onError: events.add,
      );
      await until(() => events.isNotEmpty);
      down = true;
      await until(() => events.length >= 3);
      down = false;
      await until(() => events.last is ReadModelGate);
      await sub.cancel();
      expect(events.first, ReadModelGate.ok);
      expect(events.last, ReadModelGate.ok);
      expect(
        events,
        isNot(contains(ReadModelGate.incompatible)),
        reason: '지하철에서 앱이 통째로 막히지 않는다',
      );
    });

    test('원천 실패 아홉 — schema 만 incompatible · 나머지는 그 오류 그대로', () async {
      for (final ReadModelSourceFailureKind k
          in ReadModelSourceFailureKind.values) {
        final MemorySource mem = MemorySource()
          ..failure = ReadModelSourceFailure(k);
        final Stream<ReadModelGate> gate = ViewerReadModels(
          source: mem,
          mode: RunMode.live,
        ).watchGate();
        if (k == ReadModelSourceFailureKind.schema) {
          expect(await gate.first, ReadModelGate.incompatible);
        } else {
          await expectLater(gate.first, _fails(k), reason: k.name);
        }
        expect(
          readModelGateAfter(ReadModelGate.ok, ReadModelSourceFailure(k)),
          ReadModelGate.ok,
          reason: '창구 오류는 게이트를 바꾸지 않는다',
        );
        await mem.close();
      }
    });

    test('원천 실패가 아닌 오류 = incompatible 그대로(닫힌 쪽)', () async {
      for (final Exception e in <Exception>[
        const FormatException('rls'),
        Exception('모름'),
        const ReadModelRowMissing('rm_config_view', <String, Object?>{}),
      ]) {
        final MemorySource mem = MemorySource()..failure = e;
        expect(
          await ViewerReadModels(
            source: mem,
            mode: RunMode.live,
          ).watchGate().first,
          ReadModelGate.incompatible,
        );
        await mem.close();
      }
    });

    test(
      '표 부재(부트스트랩 전) = incompatible · 서버 5xx · 401 · 로그인 쪽 HTML = 오류',
      () async {
        server.hook = (_, _) => FakePostgrest.error(404, 'PGRST205');
        expect(await m.watchGate().first, ReadModelGate.incompatible);
        for (final (http.Response r, ReadModelSourceFailureKind k)
            in <(http.Response, ReadModelSourceFailureKind)>[
              (
                FakePostgrest.error(503, 'PGRST000'),
                ReadModelSourceFailureKind.server,
              ),
              (
                FakePostgrest.error(401, 'PGRST301'),
                ReadModelSourceFailureKind.unauthorized,
              ),
              (
                http.Response('<html></html>', 200),
                ReadModelSourceFailureKind.badResponse,
              ),
              (
                http.Response('<html></html>', 404),
                ReadModelSourceFailureKind.badResponse,
              ),
            ]) {
          server.hook = (_, _) => r;
          await expectLater(m.watchGate().first, _fails(k, r.statusCode));
        }
      },
    );

    test(
      '🔴 폐기된 뷰어 — 게이트 · 한 행 창구 · 목록 창구 모두 revoked(업데이트 안내 · 부재 0)',
      () async {
        server.put(_diff.name, _diffs(1));
        server.put('rm_list_envelope', <ReadModelRow>[
          _envelope(ReadModelListCodes.ledgerWatchOpenDiffs),
        ]);
        server.put('rm_alert', <ReadModelRow>[]);
        server.deviceRows.single['status'] = 'REVOKED';
        final Matcher revoked = _fails(ReadModelSourceFailureKind.revoked);
        await expectLater(m.watchGate().first, revoked);
        await expectLater(m.config.watchFlags().first, revoked);
        await expectLater(m.ledger.watchOpenDiffs().first, revoked);
        await expectLater(m.alerts.watchInbox().first, revoked);
      },
    );

    test(
      'ACTIVE 뷰어의 0행 — 게이트 = incompatible(그대로) · 한 행 창구 = 부재 · 알림 = 빈 목록',
      () async {
        server.put('rm_config_view', <ReadModelRow>[]);
        server.put('rm_alert', <ReadModelRow>[]);
        expect(await m.watchGate().first, ReadModelGate.incompatible);
        await expectLater(
          m.config.watchFlags().first,
          throwsA(isA<ReadModelRowMissing>()),
        );
        expect(await m.alerts.watchInbox().first, isEmpty);
      },
    );

    test('🆕 R297 ACTIVE 뷰어의 봉투 0행 = 부재(FormatException 아님 · 게이트 ok 그대로) · 봉투가 오면 다음 주기에 낸다', () async {
      server.put(_diff.name, <ReadModelRow>[
        <String, Object?>{...rowOf(_diff), 'open_diffs_rank': 1},
      ]);
      server.put('rm_list_envelope', <ReadModelRow>[]);
      server.put('rm_ops_summary', <ReadModelRow>[
        rowOf(ReadModelTables.opsSummary),
      ]);
      await expectLater(
        m.opsSummary.watchRhythm().first,
        throwsA(isA<ReadModelRowMissing>()),
      );
      final List<Object> got = <Object>[];
      final StreamSubscription<ListResult<LedgerDiffRow>> sub = m.ledger
          .watchOpenDiffs()
          .listen(got.add, onError: got.add);
      await until(() => got.isNotEmpty);
      server.put('rm_list_envelope', <ReadModelRow>[
        _envelope(ReadModelListCodes.ledgerWatchOpenDiffs),
      ]);
      await until(() => got.last is ListResult<LedgerDiffRow>);
      await sub.cancel();
      expect(
        got.first,
        isA<ReadModelRowMissing>().having(
          (ReadModelRowMissing e) => e.table,
          'table',
          'rm_list_envelope',
        ),
      );
      expect(readModelGateAfter(ReadModelGate.ok, got.first), ReadModelGate.ok);
      expect((got.last as ListResult<LedgerDiffRow>).rows, hasLength(1));
      expect(got.whereType<FormatException>(), isEmpty);
    });

    test('판이 다르면 실물 원천에서도 게이트가 그대로 선다', () async {
      server.put('rm_config_view', <ReadModelRow>[
        <String, Object?>{...config, 'schema_version': schemaVersion + 1},
      ]);
      expect(await m.watchGate().first, ReadModelGate.incompatible);
      final ContractVersion me = ContractVersion.tryParse(contractVersion)!;
      server.put('rm_config_view', <ReadModelRow>[
        <String, Object?>{
          ...config,
          'contract_version': '${me.major}.${me.minor + 1}.0',
        },
      ]);
      expect(await m.watchGate().first, ReadModelGate.degraded);
    });
  });

  group('가짜 PostgREST 자체 점검(원문 문법)', () {
    List<String> values(String text) => parseAnd(text).single.values;

    test('따옴표 값 · 역슬래시 · 따옴표 뒤 글자 · 날것', () {
      expect(values(r'(a.eq."x\"y\\z")'), <String>[r'x"y\z']);
      expect(values(r'(a.eq."a,b)c")'), <String>['a,b)c']);
      expect(values('(a.in.("1,2",b,"c)"))'), <String>['1,2', 'b', 'c)']);
      expect(values('(a.eq."x"y)'), <String>['"x"y']);
      expect(values('(a.eq.{1,2})'), <String>['{1,2}']);
      expect(values('(a.eq.x"y)'), <String>['x"y']);
    });

    test('틀린 글자 = 거절', () {
      for (final String s in <String>[
        '',
        '()',
        'a.eq.1',
        '(a.eq.1',
        '(a.eq.1))',
        '(a.eq.1,)',
        '(a.zz.1)',
        '(a.in.1)',
        '(a.is.1)',
        '(a.eq.x),b.eq.1',
      ]) {
        expect(() => parseAnd(s), throwsFormatException, reason: s);
      }
    });
  });
}

/// [ViewerReadSource.watch] 의 주기 예약만 손으로 울린다(실시간 · 기계 속도와 무관) — 그 밖 타이머 = 진짜.
final class PollClock {
  final Duration interval = const Duration(seconds: 15);
  final List<PollTimer> _all = <PollTimer>[];

  /// 살아 있는 예약.
  List<PollTimer> get active => <PollTimer>[
    for (final PollTimer t in _all)
      if (t.isActive) t,
  ];

  Future<void> run(Future<void> Function() body) => runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      createTimer:
          (
            Zone self,
            ZoneDelegate parent,
            Zone zone,
            Duration d,
            void Function() f,
          ) {
            if (d != interval) return parent.createTimer(zone, d, f);
            final PollTimer t = PollTimer(f);
            _all.add(t);
            return t;
          },
    ),
  );
}

/// 손으로 울리는 예약.
final class PollTimer implements Timer {
  PollTimer(this._f);

  final void Function() _f;

  @override
  bool isActive = true;

  @override
  int get tick => 0;

  @override
  void cancel() => isActive = false;

  void fire() {
    expect(isActive, isTrue);
    isActive = false;
    _f();
  }
}

Map<String, Object?> _device({
  String role = 'viewer',
  String status = 'ACTIVE',
  Object? owner = '11111111-2222-4333-8444-555555555555',
}) => <String, Object?>{'owner_uid': owner, 'role': role, 'status': status};

ReadModelRow _envelope(String code) => <String, Object?>{
  'row_version': 1,
  'lease_epoch': 1,
  'pushed_at': '2026-11-30T00:00:00Z',
  'mode': 'LIVE',
  'list_code': code,
  'as_of': jsonDecode(
    jsonEncode(
      AsOf(
        observedAt: DateTime.utc(2026, 11, 30),
        tradeDate: const TradeDate('2026-11-27'),
        source: AsOfSource.localSqlite,
        staleAfter: const Duration(hours: 26),
        label: '기준 2026-11-27 · 「한글」',
      ).toJson(),
    ),
  ),
  'empty_kind': EmptyKind.noData.wire,
  'empty_label': null,
  'filtered_empty_label': null,
  'scope_empty_label': null,
};
