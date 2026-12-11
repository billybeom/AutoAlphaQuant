// 🆕 R345(01 §8 미결 313 · 설계 13 §8 R345) — 시리즈 머리 행과 점을 **한 시점의 짝**으로 읽는다(머리 → 점 → 머리 · 실물 원천 ·
// 가짜 PostgREST).
//
// 🔴 짝 = 서버가 그 시점에 쥐고 있던 머리와 점 — 옛 머리(기준 시각 · 기간 글자 · 눈금) 옆의 새 점 · 새 머리 옆의 옛 점을 내지 않는다.
// 🔵 서버는 점 → 머리 차례로 받는다(계약 표 차례) — 덜 끝난 push(새 점 · 옛 머리)는 앞뒤 머리가 같아 그 시점 그대로 남는다.

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:http/http.dart' as http;
import 'package:read_model_client/read_model_client.dart';
import 'package:test/test.dart';

import 'support/contract_samples.dart';
import 'support/fake_postgrest.dart';
import 'support/memory_source.dart';

const ReadModelTable _head = ReadModelTables.performanceSeries;
const ReadModelTable _point = ReadModelTables.performancePoint;

/// 계약 표본 행(한 번만 짓는다).
final ReadModelRow _headSample = rowOf(_head);
final ReadModelRow _pointSample = rowOf(_point);

/// 이 시험이 읽는 시리즈 키.
const Map<String, Object?> _key = <String, Object?>{
  'mode': 'LIVE',
  'metric': 'TWR',
  'granularity': 'DAILY',
  'cumulative': true,
};

/// [v] 판 push 의 머리 — 기간 글자 = `v<판>`.
ReadModelRow _headOf(int v) => <String, Object?>{
  ..._headSample,
  ..._key,
  'row_version': v,
  'period_label': 'v$v',
};

/// [v] 판 push 의 점 [n] 개 — 날짜 글자 = `v<판>`.
List<ReadModelRow> _pointsOf(int v, int n) => <ReadModelRow>[
  for (int i = 1; i <= n; i++)
    <String, Object?>{
      ..._pointSample,
      ..._key,
      'row_version': v,
      'date': '2026-11-${(i + 9).toString().padLeft(2, '0')}',
      'date_text': 'v$v',
      'series_rank': i,
    },
];

void main() {
  assert(_headSample.isNotEmpty && _pointSample.isNotEmpty);

  late FakePostgrest server;

  ViewerReadSource make() =>
      ViewerReadSource(ViewerRest(server.client, FakeSession()));

  ViewerReadModels models(ReadModelSource s) =>
      ViewerReadModels(source: s, mode: RunMode.live);

  Future<PerformanceSeries> read(ReadModelSource s) => models(s).performance
      .series(
        metric: PerfMetric.twr,
        granularity: PerfGranularity.daily,
        cumulative: true,
      );

  /// 받은 요청의 표 차례(머 · 점 · 기 = 머리 · 점 · 기기).
  String path() => <String>[
    for (final http.Request r in server.requests)
      switch (r.url.pathSegments.last) {
        'rm_performance_series' => '머',
        'rm_performance_point' => '점',
        'app_device' => '기',
        _ => '?',
      },
  ].join();

  /// 시리즈 → 머리의 판 · 점의 판들(어긋나면 `머v1 점v2×2` 꼴이 된다).
  String ver(PerformanceSeries s) =>
      '머${s.periodLabel} 점${s.points.map((PerfPoint p) => p.dateText).toSet().join('+')}'
      '×${s.points.length}';

  void pointsOnly(int v, int n) => server.put(_point.name, _pointsOf(v, n));
  void headOnly(int v) => server.put(_head.name, <ReadModelRow>[_headOf(v)]);

  /// 한 판을 통째로 push — 서버가 받는 차례 그대로(점 → 머리).
  void push(int v, int n) {
    pointsOnly(v, n);
    headOnly(v);
  }

  setUp(() {
    server = FakePostgrest();
    push(1, 2);
  });

  group('실물 원천 selectPair — 머리 → 점 → 머리', () {
    test('그대로면 요청 셋(머리 · 점 · 머리) · 짝 = 그 시점', () async {
      final PerformanceSeries s = await read(make());
      expect(path(), '머점머');
      expect(ver(s), '머v1 점v1×2');
    });

    test('조회는 받은 그대로 나간다 — 머리 = 그 키 하나 · 점 = 그 키 · 차례 열이 비지 않은 것 · 차례 열 오름', () async {
      await read(make());
      final List<Map<String, String>> q = <Map<String, String>>[
        for (final http.Request r in server.requests) r.url.queryParameters,
      ];
      const String key =
          'mode.eq."LIVE",metric.eq."TWR",granularity.eq."DAILY",cumulative.eq.true';
      expect(q[0]['and'], '($key)');
      expect(q[1]['and'], '($key,series_rank.not.is.null)');
      expect(q[1]['order'], startsWith('series_rank.asc,'));
      expect(q[2], q[0]);
    });

    for (final (String name, int at) in <(String, int)>[
      ('머리를 읽은 뒤 점을 읽기 전', 0),
      ('점을 읽은 뒤 뒤 머리를 읽기 전', 1),
    ]) {
      test(
        '🔴 $name 에 push 가 다 끝났다 — 옛 머리 옆의 새 점 · 새 머리 옆의 옛 점을 내지 않는다',
        () async {
          server.after = (int i) {
            if (i == at) push(2, 3);
          };
          final PerformanceSeries s = await read(make());
          expect(path(), '머점머점머');
          expect(ver(s), '머v2 점v2×3');
        },
      );
    }

    test('머리 판만 커졌다(같은 글자) = 바뀐 것이다 — 새 머리로 한 번 더', () async {
      server.after = (int i) {
        if (i == 1) {
          server.put(_head.name, <ReadModelRow>[
            <String, Object?>{..._headOf(1), 'row_version': 2},
          ]);
        }
      };
      final PerformanceSeries s = await read(make());
      expect(path(), '머점머점머');
      expect(ver(s), '머v1 점v1×2');
    });

    test('한 번 더 읽어도 머리가 바뀌면 unsteady — 끝없이 되풀이하지 않는다 · 시리즈를 내지 않는다', () async {
      int v = 1;
      server.after = (int i) {
        if (i.isOdd) push(++v, 1);
      };
      await expectLater(
        read(make()),
        throwsA(
          isA<ReadModelSourceFailure>().having(
            (ReadModelSourceFailure f) => f.kind,
            'kind',
            ReadModelSourceFailureKind.unsteady,
          ),
        ),
      );
      expect(path(), '머점머점머');
    });

    test(
      '🔵 덜 끝난 push(새 점 · 옛 머리) = 그 시점의 서버 모습 그대로(앞뒤 머리가 같다 — 서버 쪽 어긋남)',
      () async {
        server.after = (int i) {
          if (i == 0) pointsOnly(2, 1);
        };
        final PerformanceSeries s = await read(make());
        expect(path(), '머점머');
        expect(ver(s), '머v1 점v2×1');
      },
    );

    test(
      '머리 행 없음 = ReadModelRowMissing(점만으로 짓지 않는다) · 머리가 사이에 생겼다 = 바뀐 것',
      () async {
        server.put(_head.name, <ReadModelRow>[]);
        await expectLater(read(make()), throwsA(isA<ReadModelRowMissing>()));
        expect(path(), '머기점머기');
        server.requests.clear();
        server.after = (int i) {
          if (i == 2) headOnly(1);
        };
        final PerformanceSeries s = await read(make());
        expect(path(), '머기점머점머');
        expect(ver(s), '머v1 점v1×2');
      },
    );

    test('폐기된 기기 = revoked(머리 0행 → 자기 기기 행) — 점 · 뒤 머리를 묻지 않는다', () async {
      server.deviceRows
        ..clear()
        ..add(<String, Object?>{
          'owner_uid': 'u',
          'role': 'viewer',
          'status': 'REVOKED',
        });
      await expectLater(
        read(make()),
        throwsA(
          isA<ReadModelSourceFailure>().having(
            (ReadModelSourceFailure f) => f.kind,
            'kind',
            ReadModelSourceFailureKind.revoked,
          ),
        ),
      );
      expect(path(), '머기');
    });

    test('점 읽기 실패 = 그 실패(머리만으로 내지 않는다 · 뒤 머리를 묻지 않는다)', () async {
      server.hook = (http.Request r, int i) =>
          i == 1 ? FakePostgrest.error(503, 'PGRST000') : null;
      await expectLater(
        read(make()),
        throwsA(
          isA<ReadModelSourceFailure>().having(
            (ReadModelSourceFailure f) => f.kind,
            'kind',
            ReadModelSourceFailureKind.server,
          ),
        ),
      );
      expect(path(), '머점');
    });

    test('점의 차례 · 키가 어긋나면 못 읽음(FormatException) — 짝이어도 검사는 그대로', () async {
      server.put(_point.name, <ReadModelRow>[
        ..._pointsOf(1, 1),
        <String, Object?>{..._pointsOf(1, 2).last, 'series_rank': 0},
      ]);
      await expectLater(read(make()), throwsA(isA<FormatException>()));
    });

    test('받은 짝은 바꿀 수 없다', () async {
      final ReadModelPair p = await make().selectPair(
        ReadModelQuery(_point, equals: _key),
        ReadModelQuery(_head, equals: _key),
      );
      expect(() => p.rows.add(<String, Object?>{}), throwsUnsupportedError);
      expect(() => p.envelope.add(<String, Object?>{}), throwsUnsupportedError);
    });
  });

  group('창구가 쓰는 길', () {
    test('🔴 시리즈 = 짝 하나(따로 읽기 0) — 행 = 점 조회 · 머리 = 시리즈 키 한 행', () async {
      final _Spy spy = _Spy();
      await expectLater(read(spy), throwsA(isA<ReadModelRowMissing>()));
      expect(spy.calls, hasLength(1));
      final (ReadModelQuery rows, ReadModelQuery head) = spy.calls.single;
      expect(rows.table, _point);
      expect(rows.equals, _key);
      expect(rows.notNull, <String>['series_rank']);
      expect(rows.orderBy.single.column, 'series_rank');
      expect(rows.limit, isNull);
      expect(head.table, _head);
      expect(head.equals, _key);
      expect(head.notNull, isEmpty);
      expect(head.limit, isNull);
    });

    test('구간 지정 = 원천 호출 0(앞 그대로)', () async {
      final _Spy spy = _Spy();
      await expectLater(
        models(spy).performance.series(
          metric: PerfMetric.twr,
          granularity: PerfGranularity.daily,
          cumulative: true,
          range: const DateRange(
            from: TradeDate('2026-11-01'),
            to: TradeDate('2026-11-30'),
          ),
        ),
        throwsUnsupportedError,
      );
      expect(spy.calls, isEmpty);
    });

    test('메모리 원천 — 머리 → 점 차례로 묻는다 · 같은 짝', () async {
      final MemorySource mem = MemorySource()
        ..put(_head.name, <ReadModelRow>[_headOf(1)])
        ..put(_point.name, _pointsOf(1, 2));
      addTearDown(mem.close);
      final PerformanceSeries s = await read(mem);
      expect(ver(s), '머v1 점v1×2');
      expect(
        <String>[for (final ReadModelQuery q in mem.queries) q.table.name],
        <String>[_head.name, _point.name],
      );
    });
  });
}

/// 짝 부름만 적는 원천(그 밖 부름 = 실패).
final class _Spy implements ReadModelSource {
  final List<(ReadModelQuery, ReadModelQuery)> calls =
      <(ReadModelQuery, ReadModelQuery)>[];

  @override
  Future<List<ReadModelRow>> select(ReadModelQuery query) =>
      throw StateError('select');

  @override
  Stream<List<ReadModelRow>> watch(ReadModelQuery query) =>
      throw StateError('watch');

  @override
  Stream<ReadModelPair> watchPair(
    ReadModelQuery rows,
    ReadModelQuery envelope,
  ) => throw StateError('watchPair');

  @override
  Future<ReadModelPair> selectPair(
    ReadModelQuery rows,
    ReadModelQuery envelope,
  ) async {
    calls.add((rows, envelope));
    return (rows: const <ReadModelRow>[], envelope: const <ReadModelRow>[]);
  }
}
