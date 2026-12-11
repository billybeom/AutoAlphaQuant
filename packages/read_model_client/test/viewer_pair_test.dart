// 🆕 R310(01 §8 미결 287 · 설계 13 §8 R310) — 목록의 행과 봉투를 **한 시점의 짝**으로 읽는다(실물 원천 · 가짜 PostgREST).
//
// 🔴 짝 = 서버가 그 시점에 쥐고 있던 행과 봉투 — 낡은 행 옆의 새 기준 시각 · 새 행 옆의 옛 기준 시각 · 0행 옆의 옛 봉투를 내지 않는다.
// 🔵 서버에서 봉투가 아직인 동안(push 가 끝나는 중 · 보류된 봉투)의 짝은 그 시점의 서버 모습 그대로다 — 한 판이라는 뜻이 아니다.

import 'dart:async';
import 'dart:convert';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:http/http.dart' as http;
import 'package:read_model_client/read_model_client.dart';
import 'package:test/test.dart';

import 'support/contract_samples.dart';
import 'support/fake_postgrest.dart';
import 'support/memory_source.dart';
import 'support/poll_clock.dart';

const ReadModelTable _diff = ReadModelTables.ledgerDiff;
const ReadModelTable _ops = ReadModelTables.opsSummary;

/// 계약 표본 행(한 번만 짓는다 — 전수 시험이 수천 번 쓴다 · `main` 이 먼저 짓는다).
final ReadModelRow _diffSample = rowOf(_diff);
final ReadModelRow _opsSample = rowOf(_ops);

const String _env = 'rm_list_envelope';

/// [v] 판 push 의 봉투 — 기준 시각 글자 = `v<판>` · [label] = 빈 문장(null = 비지 않았다).
ReadModelRow _envelope(String code, int v, {String? label}) =>
    <String, Object?>{
      'row_version': v,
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
            label: 'v$v',
          ).toJson(),
        ),
      ),
      'empty_kind': EmptyKind.noData.wire,
      'empty_label': label,
      'filtered_empty_label': null,
      'scope_empty_label': null,
    };

/// [v] 판 push 의 차이 행 [n] 개(id = `v<판>-<차례>`).
List<ReadModelRow> _diffs(int v, int n) => <ReadModelRow>[
  for (int i = 1; i <= n; i++)
    <String, Object?>{
      ..._diffSample,
      'row_version': v,
      'mode': 'LIVE',
      'diff_id': 'v$v-$i',
      'open_diffs_rank': i,
    },
];

/// 리듬 행([v] 판 · 원소 하나 — 이름 = 판).
ReadModelRow _opsRow(int v) {
  final List<Object?> rhythm = _opsSample['rhythm']! as List<Object?>;
  return <String, Object?>{
    ..._opsSample,
    'row_version': v,
    'mode': 'LIVE',
    'rhythm': <Object?>[
      <String, Object?>{
        ...rhythm.first! as Map<String, Object?>,
        'title': 'v$v',
      },
    ],
  };
}

/// 낸 것 → 행의 판 · 봉투의 판(어긋나면 `v1×2 · v2` 꼴이 된다).
String _versionsOf(Object event) {
  if (event is ListResult<LedgerDiffRow>) {
    final Set<String> rows = <String>{
      for (final LedgerDiffRow d in event.rows) d.diffId.split('-').first,
    };
    final String what = event.rows.isEmpty
        ? '빔(${event.emptyLabel})'
        : '${rows.join('+')}×${event.rows.length}';
    return '$what · ${event.asOf.label}';
  }
  if (event is ListResult<OpsRhythmRow>) {
    return '${event.rows.map((OpsRhythmRow r) => r.title).join('+')} · ${event.asOf.label}';
  }
  return '$event';
}

void main() {
  // 표본 적재는 계약 픽스처를 다 읽는다(기계가 붐비면 수십 초) — 첫 시험의 시간에 들지 않게 선언 때 끝낸다.
  assert(_diffSample.isNotEmpty && _opsSample.isNotEmpty);

  late FakePostgrest server;
  late FakeSession session;

  ViewerReadSource make({Duration poll = const Duration(milliseconds: 1)}) =>
      ViewerReadSource(ViewerRest(server.client, session), pollInterval: poll);

  ViewerReadModels models(ReadModelSource s) =>
      ViewerReadModels(source: s, mode: RunMode.live);

  /// 한 판을 통째로 push(행 · 봉투 — [n] = 차이 행 수).
  void push(int v, {required int n}) {
    server.put(_diff.name, _diffs(v, n));
    server.put(_ops.name, <ReadModelRow>[_opsRow(v)]);
    server.put(_env, <ReadModelRow>[
      _envelope(
        ReadModelListCodes.ledgerWatchOpenDiffs,
        v,
        label: n == 0 ? '차이 없음' : null,
      ),
      _envelope(ReadModelListCodes.opsSummaryWatchRhythm, v),
    ]);
  }

  setUp(() {
    server = FakePostgrest();
    session = FakeSession();
  });

  Future<void> until(bool Function() ok) async {
    while (!ok()) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  /// 걸린 일이 다 흘러갈 때까지 — 실시간이 아니라 사건 큐로 센다(기계가 느려도 같은 만큼 흐른다).
  Future<void> drain() => pumpEventQueue(times: 200);

  /// 첫 읽기가 끝나 예약이 걸릴 때까지.
  Future<void> settle(PollClock clock) async {
    await until(() => clock.active.isNotEmpty);
    await drain();
  }

  /// 걸린 예약을 [pick] 차례로 하나씩 울린다(울릴 때마다 그 읽기가 끝나기를 기다린다).
  Future<void> ringEach(
    PollClock clock,
    List<PollTimer> Function(List<PollTimer>) pick,
  ) async {
    for (final PollTimer t in pick(clock.active)) {
      final int n = clock.active.length;
      t.fire();
      await until(() => clock.active.length == n);
    }
  }

  group('창구 — 한꺼번에 바뀐 행과 봉투는 늘 같은 판', () {
    for (final (String order, List<PollTimer> Function(List<PollTimer>) pick)
        in <(String, List<PollTimer> Function(List<PollTimer>))>[
          ('먼저 건 예약부터', (List<PollTimer> l) => l),
          ('나중 건 예약부터', (List<PollTimer> l) => l.reversed.toList()),
        ]) {
      test('🔴 목록이 비는 순간 — $order 울려도 부재가 서지 않는다', () async {
        final PollClock clock = PollClock();
        await clock.run(() async {
          push(1, n: 2);
          final List<Object> got = <Object>[];
          final StreamSubscription<Object> sub = models(
            make(poll: clock.interval),
          ).ledger.watchOpenDiffs().listen(got.add, onError: got.add);
          await until(() => got.isNotEmpty);
          await settle(clock);
          push(2, n: 0);
          await ringEach(clock, pick);
          await sub.cancel();
          expect(got.map(_versionsOf), <String>['v1×2 · v1', '빔(차이 없음) · v2']);
        });
      });

      test('🔴 새 행 옆의 옛 기준 시각 · 옛 행 옆의 새 기준 시각 0 — $order', () async {
        final PollClock clock = PollClock();
        await clock.run(() async {
          final ViewerReadModels m = models(make(poll: clock.interval));
          for (final (Stream<Object> s, List<String> want)
              in <(Stream<Object>, List<String>)>[
                (m.ledger.watchOpenDiffs(), <String>['v1×2 · v1', 'v2×3 · v2']),
                (m.opsSummary.watchRhythm(), <String>['v1 · v1', 'v2 · v2']),
              ]) {
            push(1, n: 2);
            final List<Object> got = <Object>[];
            final StreamSubscription<Object> sub = s.listen(
              got.add,
              onError: got.add,
            );
            await until(() => got.isNotEmpty);
            await settle(clock);
            push(2, n: 3);
            await ringEach(clock, pick);
            await sub.cancel();
            expect(got.map(_versionsOf), want);
          }
        });
      });
    }

    for (final int? maxRows in <int?>[null, 2]) {
      test(
        '🔴 읽는 도중 어느 요청 뒤에 push 가 들어와도(서버 상한 $maxRows) — 섞인 목록 0 · 끝에는 새 판',
        () async {
          for (int k = 0; k < 14; k++) {
            for (final int n in <int>[0, 3, 5]) {
              server = FakePostgrest(maxRows: maxRows);
              push(1, n: 5);
              bool done = false;
              server.after = (int i) {
                if (i == k) {
                  push(2, n: n);
                  done = true;
                }
              };
              final String last = n == 0 ? '빔(차이 없음) · v2' : 'v2×$n · v2';
              final List<Object> got = <Object>[];
              final StreamSubscription<Object> sub = models(make()).ledger
                  .watchOpenDiffs()
                  .listen(got.add, onError: got.add);
              await until(
                () => done && got.isNotEmpty && _versionsOf(got.last) == last,
              );
              await sub.cancel();
              expect(
                got.map(_versionsOf).toList(),
                anyOf(
                  equals(<String>['v1×5 · v1', last]),
                  equals(<String>[last]),
                ),
                reason: '요청 $k 뒤 · 새 판 $n 행',
              );
            }
          }
        },
      );
    }
  });

  group('실물 원천 watchPair — 봉투 → 행 → 봉투', () {
    const String code = ReadModelListCodes.ledgerWatchOpenDiffs;
    final ReadModelQuery rowsQ = ReadModelQuery(
      _diff,
      equals: const <String, Object?>{'mode': 'LIVE'},
      notNull: const <String>['open_diffs_rank'],
      orderBy: const <ReadModelOrder>[ReadModelOrder('open_diffs_rank')],
    );
    final ReadModelQuery envQ = ReadModelQuery(
      ReadModelTables.listEnvelope,
      equals: const <String, Object?>{'mode': 'LIVE', 'list_code': code},
    );

    /// 받은 요청의 표 차례(봉 · 행 · 기 = 봉투 · 행 · 기기).
    String path() => <String>[
      for (final http.Request r in server.requests)
        switch (r.url.pathSegments.last) {
          _env => '봉',
          'app_device' => '기',
          _ => '행',
        },
    ].join();

    /// 짝 → 봉투의 판 · 행의 판들(글자).
    String ver(Object e) => e is ReadModelPair
        ? '봉${e.envelope.map((ReadModelRow r) => r['row_version']).join('+')}'
              ' 행${e.rows.map((ReadModelRow r) => r['row_version']).join('+')}'
        : '$e';

    void rowsOnly(int v, int n) => server.put(_diff.name, _diffs(v, n));
    void envOnly(int v) => server.put(_env, <ReadModelRow>[_envelope(code, v)]);

    /// 주기를 손으로 울리며 한 구독을 돌린다.
    Future<void> drive(
      Future<void> Function(
        PollClock clock,
        List<Object> got,
        StreamSubscription<Object> sub,
      )
      body,
    ) async {
      final PollClock clock = PollClock();
      await clock.run(() async {
        final List<Object> got = <Object>[];
        final StreamSubscription<Object> sub = make(poll: clock.interval)
            .watchPair(rowsQ, envQ)
            .listen(got.add, onError: got.add, onDone: () => got.add('닫힘'));
        await body(clock, got, sub);
        await sub.cancel();
      });
      expect(server.maxInFlight, lessThanOrEqualTo(1), reason: '겹친 요청 0');
    }

    /// 다음 주기를 울리고 그 읽기가 끝날 때까지(요청 차례를 새로 센다).
    Future<void> ring(PollClock clock) async {
      server.requests.clear();
      final int n = clock.active.length;
      expect(n, 1, reason: '구독 하나 = 예약 하나');
      clock.active.single.fire();
      await until(() => clock.active.isNotEmpty);
    }

    setUp(() {
      rowsOnly(1, 2);
      envOnly(1);
    });

    test('듣기 전 = 요청 0 · 듣자마자 한 번 · 첫 값만 받고 끝(first) = 그 뒤 요청 0', () async {
      final Stream<ReadModelPair> s = make(poll: const Duration(hours: 1))
          .watchPair(rowsQ, envQ);
      await drain();
      expect(server.requests, isEmpty);
      final ReadModelPair p = await s.first;
      expect(p.rows, _diffs(1, 2));
      expect(p.envelope, <ReadModelRow>[_envelope(code, 1)]);
      expect(path(), '봉행봉');
    });

    test('조회는 받은 그대로 나간다(조건 · 차례 · 개수가 서로 섞이지 않는다)', () async {
      final ReadModelQuery capped = ReadModelQuery(
        _diff,
        equals: const <String, Object?>{'mode': 'LIVE'},
        orderBy: const <ReadModelOrder>[ReadModelOrder('open_diffs_rank')],
        limit: 1,
      );
      await make().watchPair(capped, envQ).first;
      final List<Map<String, String>> q = <Map<String, String>>[
        for (final http.Request r in server.requests) r.url.queryParameters,
      ];
      expect(q[0]['and'], '(mode.eq."LIVE",list_code.eq."$code")');
      expect(q[0].containsKey('limit'), isFalse);
      expect(q[1]['and'], '(mode.eq."LIVE")');
      expect(q[1]['order'], startsWith('open_diffs_rank.asc,'));
      expect(q[1]['limit'], '1');
      expect(q[2], q[0]);
    });

    test('평소(그대로) = 요청 둘 · 내지 않는다 · 어느 쪽이 바뀌어도 낸다(확인 하나 더)', () async {
      await drive((PollClock clock, List<Object> got, _) async {
        await until(() => clock.active.isNotEmpty);
        expect(path(), '봉행봉');
        for (int i = 0; i < 3; i++) {
          await ring(clock);
          expect(path(), '봉행', reason: '그대로면 뒤 봉투를 묻지 않는다');
        }
        expect(got.map(ver), <String>['봉1 행1+1']);
        rowsOnly(2, 1);
        await ring(clock);
        expect(path(), '봉행봉');
        envOnly(2);
        await ring(clock);
        expect(path(), '봉행봉');
        server.put(_env, <ReadModelRow>[]);
        await ring(clock);
        expect(path(), '봉기행봉기');
        rowsOnly(3, 0);
        await ring(clock);
        expect(path(), '봉기행기봉기');
        await ring(clock);
        expect(path(), '봉기행기');
        expect(got.map(ver), <String>[
          '봉1 행1+1',
          '봉1 행2',
          '봉2 행2',
          '봉 행2',
          '봉 행',
        ]);
      });
    });

    test('🔴 행을 읽는 사이 봉투가 바뀌면 새 봉투로 한 번 더 — 앞의 행 · 앞의 봉투는 버린다', () async {
      server.after = (int i) {
        if (i == 1) {
          rowsOnly(2, 1);
          envOnly(2);
        }
      };
      await drive((PollClock clock, List<Object> got, _) async {
        await until(() => clock.active.isNotEmpty);
        expect(path(), '봉행봉행봉');
        expect(got.map(ver), <String>['봉2 행2']);
      });
    });

    test('🔴 봉투를 읽은 뒤 행을 읽기 전에 push — 새 행 옆의 옛 봉투를 내지 않는다', () async {
      server.after = (int i) {
        if (i == 0) {
          rowsOnly(2, 1);
          envOnly(2);
        }
      };
      await drive((PollClock clock, List<Object> got, _) async {
        await until(() => clock.active.isNotEmpty);
        expect(path(), '봉행봉행봉');
        expect(got.map(ver), <String>['봉2 행2']);
      });
    });

    test('봉투 판만 커졌다(같은 글자 · 같은 기준 시각) = 바뀐 것이다', () async {
      server.after = (int i) {
        if (i == 1) {
          server.put(_env, <ReadModelRow>[
            <String, Object?>{..._envelope(code, 1), 'row_version': 2},
          ]);
        }
      };
      await drive((PollClock clock, List<Object> got, _) async {
        await until(() => clock.active.isNotEmpty);
        expect(path(), '봉행봉행봉');
        expect(got.map(ver), <String>['봉2 행1+1']);
      });
    });

    test('봉투가 사이에 생겼다 · 사라졌다 = 바뀐 것이다', () async {
      server.put(_env, <ReadModelRow>[]);
      server.after = (int i) {
        if (i == 2) envOnly(1);
      };
      await drive((PollClock clock, List<Object> got, _) async {
        await until(() => clock.active.isNotEmpty);
        expect(path(), '봉기행봉행봉');
        expect(got.map(ver), <String>['봉1 행1+1']);
        server.after = (int i) {
          if (i == 1) server.put(_env, <ReadModelRow>[]);
        };
        rowsOnly(2, 1);
        await ring(clock);
        expect(path(), '봉행봉기행봉기');
        expect(got.map(ver).last, '봉 행2');
      });
    });

    test('한 번 더 읽어도 바뀌면 unsteady — 끝없이 되풀이하지 않는다 · 다음 주기에 낫는다', () async {
      int v = 1;
      server.after = (int i) {
        rowsOnly(++v, 1);
        envOnly(v);
      };
      await drive((PollClock clock, List<Object> got, _) async {
        await until(() => clock.active.isNotEmpty);
        expect(path(), '봉행봉행봉');
        expect(
          got.single,
          isA<ReadModelSourceFailure>().having(
            (ReadModelSourceFailure f) => f.kind,
            'kind',
            ReadModelSourceFailureKind.unsteady,
          ),
        );
        server.after = null;
        await ring(clock);
        expect(path(), '봉행봉');
        expect(got.map(ver).last, '봉$v 행$v');
        expect(got, hasLength(2));
      });
    });

    test('나눠 읽는 목록 — 쪽 사이 어디에 push 가 들어와도 행 · 봉투가 한 판', () async {
      // 첫 짝까지 = 봉 · 행 세 쪽 + 다시 두 쪽 · 봉 = 일곱 요청.
      for (int k = 0; k < 7; k++) {
        server = FakePostgrest(maxRows: 2);
        rowsOnly(1, 5);
        envOnly(1);
        bool pushed = false;
        server.after = (int i) {
          if (i == k) {
            rowsOnly(2, 4);
            envOnly(2);
            pushed = true;
          }
        };
        final ReadModelPair p = await make().watchPair(rowsQ, envQ).first;
        expect(pushed, isTrue, reason: '요청 $k 까지 가지 않았다');
        expect(
          ver(p),
          anyOf('봉1 행1+1+1+1+1', '봉2 행2+2+2+2'),
          reason: '요청 $k 뒤',
        );
        server.after = null;
      }
    });

    for (final int? maxRows in <int?>[null, 2]) {
      for (int a = 0; a < 9; a++) {
        test(
          '🔴 나뉘어 들어오는 push(행 묶음 = 요청 $a 뒤 · 묶음 · 봉투)가 어느 요청 사이에 걸려도 낸 짝 = 서버가 그 시점에 가졌던 짝(서버 상한 $maxRows)',
          () async {
            int schedules = 0;
            for (int b = a; b < 9; b++) {
              for (int c = b; c < 9; c++) {
                schedules++;
                server = FakePostgrest(maxRows: maxRows);
                List<ReadModelRow> rows = _diffs(1, 5);
                int env = 1;
                final Set<String> had = <String>{};
                void commit() {
                  server.put(_diff.name, rows);
                  envOnly(env);
                  had.add(
                    jsonEncode(<Object?>[
                      rows,
                      <ReadModelRow>[_envelope(code, env)],
                    ]),
                  );
                }

                commit();
                server.after = (int i) {
                  if (i == a) {
                    rows = <ReadModelRow>[
                      ..._diffs(2, 5).take(2),
                      ...rows.skip(2),
                    ];
                    commit();
                  }
                  if (i == b) {
                    rows = _diffs(2, 4);
                    commit();
                  }
                  if (i == c) {
                    env = 2;
                    commit();
                  }
                };
                final List<Object> got = <Object>[];
                final PollClock clock = PollClock();
                await clock.run(() async {
                  final StreamSubscription<Object> sub = make(
                    poll: clock.interval,
                  ).watchPair(rowsQ, envQ).listen(got.add, onError: got.add);
                  await until(() => clock.active.isNotEmpty);
                  while (server.requests.length <= 9) {
                    clock.active.single.fire();
                    await until(() => clock.active.isNotEmpty);
                  }
                  clock.active.single.fire();
                  await until(() => clock.active.isNotEmpty);
                  await sub.cancel();
                });
                final String why = '행 $a · 행 $b · 봉투 $c';
                expect(ver(got.last), '봉2 행2+2+2+2', reason: why);
                for (final ReadModelPair p in got.whereType<ReadModelPair>()) {
                  expect(
                    had,
                    contains(jsonEncode(<Object?>[p.rows, p.envelope])),
                    reason: '$why → ${ver(p)}',
                  );
                }
              }
            }
            expect(schedules, (9 - a) * (10 - a) ~/ 2);
          },
        );
      }
    }

    test('봉투가 없을 때(0행) 봉투를 읽던 중에 멈춤 · 취소 = 기기도 묻지 않는다(앞 봉투 · 뒤 봉투)', () async {
      for (final (int at, String want) in <(int, String)>[
        (0, '봉'),
        (3, '봉기행봉'),
      ]) {
        for (final bool cancel in <bool>[false, true]) {
          server = FakePostgrest();
          rowsOnly(1, 1);
          server.put(_env, <ReadModelRow>[]);
          final Completer<void> gate = Completer<void>();
          server.hook = (_, int i) async {
            if (i == at) await gate.future;
            return null;
          };
          await drive((
            PollClock clock,
            List<Object> got,
            StreamSubscription<Object> sub,
          ) async {
            await until(() => server.requests.length == at + 1);
            sub.pause();
            final Future<void>? ended = cancel ? sub.cancel() : null;
            gate.complete();
            await drain();
            expect(path(), want, reason: '취소 $cancel');
            expect(got, isEmpty);
            if (!cancel) {
              sub.resume();
              await until(() => got.isNotEmpty);
              expect(path(), '$want봉기행봉기');
            }
            await ended;
          });
        }
      }
    });

    test('서버가 행 → 봉투 사이(push 가 덜 끝남) = 그 시점의 짝 그대로 · 봉투가 오면 다시 낸다', () async {
      await drive((PollClock clock, List<Object> got, _) async {
        await until(() => clock.active.isNotEmpty);
        rowsOnly(2, 3);
        await ring(clock);
        envOnly(2);
        await ring(clock);
        expect(got.map(ver), <String>['봉1 행1+1', '봉1 행2+2+2', '봉2 행2+2+2']);
      });
    });

    for (final (int at, String name) in <(int, String)>[
      (0, '앞 봉투'),
      (1, '행'),
      (2, '뒤 봉투'),
    ]) {
      test(
        '$name 을(를) 못 읽음 = 오류 하나 · 짝 0 · 닫지 않고 다음 주기에 · 🔴 되살아나면 같은 짝도 낸다',
        () async {
          await drive((PollClock clock, List<Object> got, _) async {
            await until(() => clock.active.isNotEmpty);
            final String first = ver(got.single);
            // 행이 바뀌어야 뒤 봉투까지 묻는다.
            rowsOnly(2, 1);
            server.hook = (_, int i) =>
                i == at ? throw http.ClientException('끊김') : null;
            await ring(clock);
            expect(path(), '봉행봉'.substring(0, at + 1));
            expect(
              got.last,
              isA<ReadModelSourceFailure>().having(
                (ReadModelSourceFailure f) => f.kind,
                'kind',
                ReadModelSourceFailureKind.network,
              ),
            );
            expect(got, hasLength(2));
            server.hook = null;
            rowsOnly(1, 2);
            await ring(clock);
            expect(path(), '봉행봉', reason: '오류 뒤 = 낼 것이 있으니 확인도 한다');
            expect(ver(got.last), first, reason: '같은 짝이라도 오류 뒤에는 낸다');
            await ring(clock);
            expect(path(), '봉행');
            expect(got, hasLength(3));
          });
        },
      );

      test('$name 을(를) 읽던 중에 멈춤 = 남은 것을 묻지 않는다 · 다시 들으면 처음부터', () async {
        await drive((
          PollClock clock,
          List<Object> got,
          StreamSubscription<Object> sub,
        ) async {
          await until(() => clock.active.isNotEmpty);
          rowsOnly(2, 1);
          final Completer<void> gate = Completer<void>();
          server.hook = (_, int i) async {
            if (i == at) await gate.future;
            return null;
          };
          server.requests.clear();
          clock.active.single.fire();
          await until(() => server.requests.length == at + 1);
          sub.pause();
          server.hook = null;
          gate.complete();
          await drain();
          expect(server.requests, hasLength(at + 1), reason: '멈춘 동안 남은 것 0');
          expect(got, hasLength(1), reason: '멈춘 동안 내지 않는다');
          sub.resume();
          await until(() => got.length > 1);
          await until(() => clock.active.isNotEmpty);
          // 뒤 봉투까지 다 읽은 뒤에 멈춘 것 = 읽기는 끝났다(다시 들을 때 그 값 한 번).
          expect(path(), at == 2 ? '봉행봉' : '${'봉행'.substring(0, at + 1)}봉행봉');
          expect(got.map(ver), <String>['봉1 행1+1', '봉1 행2']);
          expect(clock.active, hasLength(1));
        });
      });

      test('$name 을(를) 기다리던 중에 취소 = 곧바로 끝난다 · 늦은 값 · 오류 0 · 남은 요청 0', () async {
        for (final bool late in <bool>[true, false]) {
          server = FakePostgrest();
          rowsOnly(1, 2);
          envOnly(1);
          final Completer<void> gate = Completer<void>();
          server.hook = (_, int i) async {
            if (i == at) {
              await gate.future;
              if (late) throw http.ClientException('늦은 오류');
            }
            return null;
          };
          final PollClock clock = PollClock();
          await clock.run(() async {
            final List<Object> got = <Object>[];
            final StreamSubscription<Object> sub = make(poll: clock.interval)
                .watchPair(rowsQ, envQ)
                .listen(got.add, onError: got.add);
            await until(() => server.requests.length == at + 1);
            bool done = false;
            unawaited(sub.cancel().then((_) => done = true));
            await Future<void>.delayed(Duration.zero);
            expect(done, isTrue);
            gate.complete();
            await drain();
            expect(got, isEmpty);
            expect(server.requests, hasLength(at + 1));
            expect(clock.active, isEmpty);
          });
        }
      });

      test('$name 에서 폐기가 보이면 revoked — 짝을 내지 않는다', () async {
        await drive((PollClock clock, List<Object> got, _) async {
          await until(() => clock.active.isNotEmpty);
          rowsOnly(2, 1);
          server.hook = (_, int i) {
            if (i == at) server.deviceRows.single['status'] = 'REVOKED';
            return null;
          };
          await ring(clock);
          expect(path(), '${'봉행봉'.substring(0, at + 1)}기');
          expect(
            got.last,
            isA<ReadModelSourceFailure>().having(
              (ReadModelSourceFailure f) => f.kind,
              'kind',
              ReadModelSourceFailureKind.revoked,
            ),
          );
          expect(got, hasLength(2));
        });
      });
    }

    test('이미 낸 짝과 같은 읽기를 기다리던 중에 취소 = 다음 예약을 걸지 않는다 · 남은 요청 0', () async {
      await drive((
        PollClock clock,
        List<Object> got,
        StreamSubscription<Object> sub,
      ) async {
        await until(() => clock.active.isNotEmpty);
        final Completer<void> gate = Completer<void>();
        server.requests.clear();
        server.hook = (_, int i) async {
          if (i == 1) await gate.future;
          return null;
        };
        clock.active.single.fire();
        await until(() => server.requests.length == 2);
        await sub.cancel();
        gate.complete();
        await drain();
        expect(clock.active, isEmpty);
        expect(path(), '봉행');
        expect(got, hasLength(1));
      });
    });

    test('쉬는 사이 취소 = 예약을 걷는다 · 멈춘 사이 주기 = 요청 0 · 다시 들으면 한 번', () async {
      await drive((
        PollClock clock,
        List<Object> got,
        StreamSubscription<Object> sub,
      ) async {
        await until(() => clock.active.isNotEmpty);
        server.requests.clear();
        sub.pause();
        clock.active.single.fire();
        await drain();
        expect(server.requests, isEmpty);
        sub.resume();
        await until(() => clock.active.isNotEmpty);
        expect(path(), '봉행');
        await sub.cancel();
        expect(clock.active, isEmpty);
        expect(got, hasLength(1));
      });
    });

    test('틀린 조건 값(어느 쪽이든) = 스트림 오류(동기 예외 0)', () async {
      final ReadModelQuery bad = ReadModelQuery(
        _diff,
        equals: const <String, Object?>{'diff_id': <int>[]},
      );
      for (final (ReadModelQuery a, ReadModelQuery b)
          in <(ReadModelQuery, ReadModelQuery)>[(bad, envQ), (rowsQ, bad)]) {
        await expectLater(make().watchPair(a, b).first, throwsArgumentError);
      }
    });

    test('받은 짝은 바꿀 수 없다', () async {
      final ReadModelPair p = await make().watchPair(rowsQ, envQ).first;
      expect(p.rows.clear, throwsUnsupportedError);
      expect(p.envelope.clear, throwsUnsupportedError);
    });
  });

  group('창구가 쓰는 길', () {
    const DateRange all = DateRange(
      from: TradeDate('2000-01-01'),
      to: TradeDate('2099-12-31'),
    );
    final List<(String, String, Stream<Object> Function(ViewerReadModels))>
    windows = <(String, String, Stream<Object> Function(ViewerReadModels))>[
      (
        ReadModelListCodes.journalWatchTimeline,
        'rm_journal',
        (ViewerReadModels m) => m.journal.watchTimeline(range: all),
      ),
      (
        ReadModelListCodes.journalWatchBlindReviewQueue,
        'rm_blind_review',
        (ViewerReadModels m) => m.journal.watchBlindReviewQueue(),
      ),
      (
        ReadModelListCodes.rebalanceWatchEvents,
        'rm_rebalance_event',
        (ViewerReadModels m) => m.rebalance.watchEvents(),
      ),
      (
        ReadModelListCodes.ledgerWatchOpenDiffs,
        'rm_ledger_diff',
        (ViewerReadModels m) => m.ledger.watchOpenDiffs(),
      ),
      (
        ReadModelListCodes.opsSummaryWatchRhythm,
        'rm_ops_summary',
        (ViewerReadModels m) => m.opsSummary.watchRhythm(),
      ),
    ];

    test('🔴 봉투가 있는 창구 다섯 = 짝 하나(따로 읽기 0 · 한 번 읽기 0)', () async {
      for (final (
            String code,
            String table,
            Stream<Object> Function(ViewerReadModels) read,
          )
          in windows) {
        final _Spy spy = _Spy();
        final StreamSubscription<Object> sub = read(models(spy))
            .listen((_) {}, onError: (Object _) {});
        await pumpEventQueue();
        await sub.cancel();
        expect(spy.calls, hasLength(1), reason: code);
        expect(spy.calls.single.$1, 'watchPair', reason: code);
        expect(spy.calls.single.$2.single.table.name, table, reason: code);
        expect(spy.calls.single.$2.single.equals['mode'], 'LIVE', reason: code);
        expect(spy.calls.single.$3!.table.name, _env, reason: code);
        expect(spy.calls.single.$3!.equals, <String, Object?>{
          'mode': 'LIVE',
          'list_code': code,
        }, reason: code);
      }
    });

    test('원천이 닫히면 창구도 닫힌다 · 원천 오류 하나 = 창구 오류 하나', () async {
      for (final (
            String code,
            _,
            Stream<Object> Function(ViewerReadModels) read,
          )
          in windows) {
        final StreamController<ReadModelPair> pair =
            StreamController<ReadModelPair>();
        final List<Object> got = <Object>[];
        read(models(_Spy(pair.stream)))
            .listen(got.add, onError: got.add, onDone: () => got.add('닫힘'));
        pair.addError(
          const ReadModelSourceFailure(ReadModelSourceFailureKind.network),
        );
        await pair.close();
        await pumpEventQueue();
        expect(got, <Object>[
          isA<ReadModelSourceFailure>(),
          '닫힘',
        ], reason: code);
      }
    });
  });

  group('메모리 원천 watchPair — 실물만큼만 깨운다', () {
    test(
      '두 표 가운데 하나가 바뀌면 그때의 둘 · 다른 표 · 같은 값은 깨우지 않는다 · 오류 하나 · 오류 뒤 같은 값',
      () async {
        final MemorySource mem = MemorySource();
        final ReadModelQuery rowsQ = ReadModelQuery(
          _diff,
          equals: const <String, Object?>{'mode': 'LIVE'},
        );
        final ReadModelQuery envQ = ReadModelQuery(
          ReadModelTables.listEnvelope,
          equals: const <String, Object?>{'mode': 'LIVE'},
        );
        final List<Object> got = <Object>[];
        final StreamSubscription<ReadModelPair> sub = mem
            .watchPair(rowsQ, envQ)
            .listen(got.add, onError: got.add);
        await pumpEventQueue();
        mem.put(_diff.name, _diffs(1, 1));
        await pumpEventQueue();
        mem.put(_env, <ReadModelRow>[
          _envelope(ReadModelListCodes.ledgerWatchOpenDiffs, 1),
        ]);
        await pumpEventQueue();
        mem.put(_ops.name, <ReadModelRow>[_opsRow(1)]);
        await pumpEventQueue();
        mem.put(_diff.name, _diffs(1, 1));
        await pumpEventQueue();
        mem.failure = Exception('끊김');
        mem.put(_diff.name, _diffs(1, 1));
        await pumpEventQueue();
        mem.failure = null;
        mem.put(_diff.name, _diffs(1, 1));
        await pumpEventQueue();
        await sub.cancel();
        await mem.close();
        expect(
          <Object>[
            for (final Object e in got)
              e is ReadModelPair ? (e.rows.length, e.envelope.length) : '오류',
          ],
          <Object>[(0, 0), (1, 0), (1, 1), '오류', (1, 1)],
        );
      },
    );
  });
}

/// 부름만 적는 원천.
final class _Spy implements ReadModelSource {
  _Spy([this.pair = const Stream<ReadModelPair>.empty()]);

  final Stream<ReadModelPair> pair;

  final List<(String, List<ReadModelQuery>, ReadModelQuery?)> calls =
      <(String, List<ReadModelQuery>, ReadModelQuery?)>[];

  @override
  Future<List<ReadModelRow>> select(ReadModelQuery query) async {
    calls.add(('select', <ReadModelQuery>[query], null));
    return const <ReadModelRow>[];
  }

  @override
  Stream<List<ReadModelRow>> watch(ReadModelQuery query) {
    calls.add(('watch', <ReadModelQuery>[query], null));
    return const Stream<List<ReadModelRow>>.empty();
  }

  @override
  Stream<ReadModelPair> watchPair(
    ReadModelQuery rows,
    ReadModelQuery envelope,
  ) {
    calls.add(('watchPair', <ReadModelQuery>[rows], envelope));
    return pair;
  }

  @override
  Future<ReadModelPair> selectPair(
    ReadModelQuery rows,
    ReadModelQuery envelope,
  ) async {
    calls.add(('selectPair', <ReadModelQuery>[rows], envelope));
    return (rows: const <ReadModelRow>[], envelope: const <ReadModelRow>[]);
  }
}
