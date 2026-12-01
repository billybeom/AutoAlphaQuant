// 🆕 E11l2c — 읽기 모델 push 일 · 로컬 상태 · row_version 정책 시험(설계 13 §8 R263 · 01 §8 미결 241).
//
// ① 리스 없음 = 아무것도 안 함 ② 판 = (epoch << 40) + 순번 · 단조 · 새 epoch 가 옛 판을 넘는다 ③ 상태 OK · LAG · FAILED 갈래
// ④ 나눠 보내기 · 합 ⑤ 리스 거부 = 그 자리에서 멈춤 ⑥ 행을 못 만듦 · 원천 오류 ⑦ 봉투 = 마지막 표 · 같은 목록 하나 ⑧ 계약 차례 · 원천 없는 표 0.
// 🆕 미결 242(설계 13 §8 R275 · 01 §48 K339 · K340) ⑨ 목록에서 빠진 행 = 같은 키 · 큰 판 · 차례 null 로 한 번 다시 보냄(직전 소속 = 곁 행)
// ⑩ 판정 밖(다른 모드 · 못 읽은 범위) = 다시 보내지 않고 소속에 둠 ⑪ 보냄 실패 = 직전 ∪ 이번 · 원천 · 빌더 실패 = 그대로
// ⑫ 봉투 빈 문장 2 · 차례 열 없는 표 = 소속 0 · 차례 열 = 목록 열 중 bigint 9.
// 🆕 미결 279(설계 13 §8 R293) 행을 다 보내지 못한 표의 봉투는 이번에 보내지 않는다 — ⑬ 보내기 실패 ⑭ 다 실패 ⑮ 행을 못 만듦 · 원천 오류
// ⑯ 나눠 보내다 끊김 ⑰ 리스 ⑱ 행 0 · 빠진 행 ⑲ 같은 봉투를 두 표 ⑳ 건너뛴 행 · 못 읽은 범위 ㉑ 서버 봉투의 기준 시각.
// 🆕 미결 284(설계 13 §8 R296) 서버가 받은 뒤 로컬에 적기 전에 죽어도 같은 판을 다시 쓰지 않는다 — ㉒ 다음 push 의 판 · 빠진 행 ㉓ 죽은
// push 에서 처음 들어간 행 ㉔ 나눠 보내는 중간 ㉕ 봉투 표 ㉖ 보내기 앞에 적힘 · 상태 뜻 ㉗ 행 0 · ROW: · 원천 · 리스 ㉘ 건너뛴 행 = 소속 «보냄 실패».

import 'dart:io';

import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

final DateTime _t0 = DateTime.utc(2026, 12, 8, 9);

/// 받은 호출을 적고 차례대로 답한다.
class _Pusher implements ReadModelPusher {
  _Pusher([this.answer]);

  final List<(String table, int epoch, List<Map<String, Object?>> rows)> calls =
      <(String, int, List<Map<String, Object?>>)>[];
  ReadModelPushResult Function(String table, int i)? answer;

  @override
  Future<ReadModelPushResult> push({
    required String deviceId,
    required int epoch,
    required ReadModelTable table,
    required List<Map<String, Object?>> rows,
  }) async {
    calls.add((table.name, epoch, rows));
    return answer?.call(table.name, calls.length - 1) ??
        ReadModelPushResult.answered(
          code: null,
          epoch: epoch,
          accepted: rows.length,
          skipped: 0,
        );
  }
}

/// 🆕 미결 284 — 프로세스가 죽은 꼴(보내다 던진다 — 뒤의 로컬 기록이 하나도 없다).
class _Died implements Exception {}

/// [table] 의 [call] 번째 호출에서 죽는다([took] = 서버는 받았다).
class _Die {
  _Die(this.table, {required this.call, required this.took});

  final String table;
  final int call;
  final bool took;
}

/// 🆕 미결 284 — `rm_push` 흉내: 같은 키는 **큰 판만** 받고 나머지는 건너뛴다(성공으로 답한다).
class _Server implements ReadModelPusher {
  /// 표 → 키(알림 = `alert_id` · 봉투 = `list_code` · 그 밖 = 표에 한 행) → 행.
  final Map<String, Map<Object?, Map<String, Object?>>> rows =
      <String, Map<Object?, Map<String, Object?>>>{};

  /// 마지막으로 받은 호출의 행.
  List<Map<String, Object?>> lastRows = const <Map<String, Object?>>[];

  /// 다음 [run] 에서 죽을 자리(한 번 죽으면 지운다).
  _Die? die;
  int _calls = 0;

  Object? _key(Map<String, Object?> r) => r['alert_id'] ?? r['list_code'];

  Map<String, Object?>? row(String table, Object? key) => rows[table]?[key];

  /// 서버 목록 — 차례 열이 null 이 아닌 행을 차례대로.
  List<Object?> listed(String table) {
    final List<Map<String, Object?>> l =
        rows[table]!.values
            .where((Map<String, Object?> r) => r['inbox_rank'] != null)
            .toList()
          ..sort(
            (Map<String, Object?> a, Map<String, Object?> b) =>
                (a['inbox_rank']! as int).compareTo(b['inbox_rank']! as int),
          );
    return <Object?>[for (final Map<String, Object?> r in l) _key(r)];
  }

  /// 서버가 가진 가장 큰 판.
  int lastVersion(String table) => rows[table]!.values
      .map((Map<String, Object?> r) => r['row_version']! as int)
      .reduce((int a, int b) => a > b ? a : b);

  /// 서버 행의 판을 [n] 만큼 올린다.
  void bump(String table, int n) {
    for (final Map<String, Object?> r in rows[table]!.values) {
      r['row_version'] = (r['row_version']! as int) + n;
    }
  }

  @override
  Future<ReadModelPushResult> push({
    required String deviceId,
    required int epoch,
    required ReadModelTable table,
    required List<Map<String, Object?>> rows,
  }) async {
    final _Die? d = die;
    final bool dies = d != null && d.table == table.name && _calls++ == d.call;
    if (dies) {
      die = null;
      _calls = 0;
      if (!d.took) throw _Died();
    }
    lastRows = rows;
    final Map<Object?, Map<String, Object?>> have = this.rows.putIfAbsent(
      table.name,
      () => <Object?, Map<String, Object?>>{},
    );
    int accepted = 0;
    for (final Map<String, Object?> r in rows) {
      final int old = have[_key(r)]?['row_version'] as int? ?? 0;
      if ((r['row_version']! as int) <= old) continue;
      have[_key(r)] = <String, Object?>{...r};
      accepted++;
    }
    if (dies) throw _Died();
    return ReadModelPushResult.answered(
      code: null,
      epoch: epoch,
      accepted: accepted,
      skipped: rows.length - accepted,
    );
  }
}

/// 워치독 표 원천(행 n 개 · 키 = mode 하나라 행마다 mode 를 바꿀 수 없으니 n ≤ 3 — 나눠 보내기는 알림 표로).
ReadModelRowInput _watchdog(RunMode mode) => ReadModelRowInput(
  mode: mode,
  rowVersion: 0,
  dtos: <String, Map<String, Object?>>{
    'WatchdogBoardVm': <String, Object?>{
      'rows': <Object?>[],
      'as_of': <String, Object?>{'label': 'x'},
      'empty_label': null,
      'holiday_notice': null,
      'limit_notice': null,
      'last_received_text': null,
    },
  },
);

ReadModelRowInput _alert(int i) => ReadModelRowInput(
  mode: RunMode.live,
  rowVersion: 0,
  dtos: <String, Map<String, Object?>>{
    'AlertItem': <String, Object?>{
      'alert_id': 'al_$i',
      'level': 'P2',
      'raised_at': '2026-12-08T09:00:00Z',
      'code': 'X',
      'title': 't',
      'body_text': 'b',
      'action_line': 'a',
      'grouped_count': 1,
    },
  },
);

/// 🆕 미결 242 — 차례가 붙은 알림 행([rank] null = 목록 밖).
ReadModelRowInput _ranked(int i, int? rank, {RunMode mode = RunMode.live}) =>
    ReadModelRowInput(
      mode: mode,
      rowVersion: 0,
      dtos: _alert(i).dtos,
      list: <String, Object?>{'inbox_rank': rank},
    );

ReadModelEnvelopeDraft _env(String code, {RunMode mode = RunMode.live}) =>
    ReadModelEnvelopeDraft(
      mode: mode,
      listCode: code,
      asOf: const <String, Object?>{'label': 'x'},
      emptyKind: EmptyKind.noData,
    );

void main() {
  late Directory dir;
  late Database db;
  late SqliteReadModelPushStatus status;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_rm_push_');
    db = openLocalLedger(dir.path, RunMode.live, clock: () => _t0);
    status = SqliteReadModelPushStatus(db);
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  ReadModelPushJob job(
    _Pusher p,
    Map<String, ReadModelSnapshotSource> sources, {
    int chunk = 200,
    RunMode? mode,
  }) => ReadModelPushJob(
    pusher: p,
    status: status,
    sources: sources,
    nowUtc: () => _t0,
    chunkSize: chunk,
    mode: mode,
  );

  Future<ReadModelSnapshot> Function() src(ReadModelSnapshot s) =>
      () async => s;

  test('① 리스 없음(기기 id 없음 · epoch 0) = 호출 0 · 상태 0', () async {
    final _Pusher p = _Pusher();
    final ReadModelPushJob j = job(p, <String, ReadModelSnapshotSource>{
      'rm_watchdog': src(
        ReadModelSnapshot(rows: <ReadModelRowInput>[_watchdog(RunMode.live)]),
      ),
    });
    expect((await j.run(deviceId: null, epoch: 3)).noLease, isTrue);
    expect((await j.run(deviceId: 'd', epoch: 0)).noLease, isTrue);
    expect((await j.run(deviceId: '', epoch: 3)).noLease, isTrue);
    expect(p.calls, isEmpty);
    expect(status.row('rm_watchdog'), isNull);
  });

  test(
    '② 판 = (epoch << 40) + 순번 · 같은 epoch 단조 · 새 epoch 가 옛 판을 넘는다 · 행마다 같은 판',
    () async {
      final _Pusher p = _Pusher();
      final ReadModelPushJob j = job(p, <String, ReadModelSnapshotSource>{
        'rm_watchdog': src(
          ReadModelSnapshot(
            rows: <ReadModelRowInput>[
              _watchdog(RunMode.live),
              _watchdog(RunMode.simBroker),
            ],
          ),
        ),
      });
      await j.run(deviceId: 'd', epoch: 3);
      await j.run(deviceId: 'd', epoch: 3);
      final List<int> v3 = <int>[
        for (final (String, int, List<Map<String, Object?>>) c in p.calls)
          c.$3.first['row_version']! as int,
      ];
      expect(v3, <int>[(3 << 40) + 1, (3 << 40) + 2]);
      expect(
        p.calls.first.$3
            .map((Map<String, Object?> r) => r['row_version'])
            .toSet(),
        hasLength(1),
      );
      await j.run(deviceId: 'd2', epoch: 4);
      expect(p.calls.last.$3.first['row_version'], (4 << 40) + 1);
      expect((4 << 40) + 1, greaterThan(v3.last));
      expect(
        status.nextRowVersion('rm_watchdog', 3),
        (4 << 40) + 2,
        reason: '옛 epoch 로 불러도 판은 내려가지 않는다',
      );
      expect(() => readModelRowVersionFloor(0), throwsArgumentError);
      expect(() => readModelRowVersionFloor(1 << 22), throwsArgumentError);
    },
  );

  test('③ 상태 — OK(snapshot:n · 시각) · LAG(망 · 서버 · 로그인) · FAILED(시크릿 · 행 틀림 · 표 모름 · 응답 꼴)', () async {
    final Map<String, ReadModelSnapshotSource> one =
        <String, ReadModelSnapshotSource>{
          'rm_watchdog': src(
            ReadModelSnapshot(
              rows: <ReadModelRowInput>[_watchdog(RunMode.live)],
            ),
          ),
        };
    await job(_Pusher(), one).run(deviceId: 'd', epoch: 3);
    final ReadModelPushStatusRow ok = status.row('rm_watchdog')!;
    expect(
      (ok.status, ok.lastPushedKey, ok.lastOkAtUtc),
      (ReadModelPushStates.ok, 'snapshot:1', _t0),
    );
    for (final (ReadModelPushResult r, String want) c
        in <(ReadModelPushResult, String)>[
          (
            const ReadModelPushResult.failed(ReadModelPushFailure.network),
            ReadModelPushStates.lag,
          ),
          (
            const ReadModelPushResult.failed(
              ReadModelPushFailure.server,
              statusCode: 503,
            ),
            ReadModelPushStates.lag,
          ),
          (
            const ReadModelPushResult.failed(ReadModelPushFailure.notSignedIn),
            ReadModelPushStates.lag,
          ),
          (
            const ReadModelPushResult.failed(ReadModelPushFailure.config),
            ReadModelPushStates.lag,
          ),
          (
            const ReadModelPushResult.failed(
              ReadModelPushFailure.secretBlocked,
              secretFindings: 1,
            ),
            ReadModelPushStates.failed,
          ),
          (
            const ReadModelPushResult.failed(ReadModelPushFailure.badResponse),
            ReadModelPushStates.failed,
          ),
          (
            const ReadModelPushResult.answered(
              code: ReadModelPushResultCodes.rowsInvalid,
              epoch: 3,
              accepted: 0,
              skipped: 0,
            ),
            ReadModelPushStates.failed,
          ),
          (
            const ReadModelPushResult.answered(
              code: ReadModelPushResultCodes.tableUnknown,
              epoch: 3,
              accepted: 0,
              skipped: 0,
            ),
            ReadModelPushStates.failed,
          ),
        ]) {
      final ReadModelPushReport rep = await job(
        _Pusher((String t, int i) => c.$1),
        one,
      ).run(deviceId: 'd', epoch: 3);
      final ReadModelPushStatusRow row = status.row('rm_watchdog')!;
      expect(row.status, c.$2, reason: '${c.$1}');
      expect(row.lastPushedKey, 'snapshot:1', reason: '실패가 마지막 성공 글자를 지우지 않는다');
      expect(row.lastOkAtUtc, _t0);
      expect(rep.failed.isNotEmpty, c.$2 == ReadModelPushStates.failed);
    }
  });

  test('④ 나눠 보내기 — 450행 · 200씩 = 3번 · 합 · 빈 원천 = 호출 0 · OK', () async {
    final _Pusher p = _Pusher();
    final ReadModelPushReport rep = await job(
      p,
      <String, ReadModelSnapshotSource>{
        'rm_alert': src(
          ReadModelSnapshot(
            rows: <ReadModelRowInput>[for (int i = 0; i < 450; i++) _alert(i)],
          ),
        ),
        'rm_watchdog': src(const ReadModelSnapshot()),
      },
    ).run(deviceId: 'd', epoch: 3);
    expect(p.calls.map((c) => c.$3.length).toList(), <int>[200, 200, 50]);
    final ReadModelTablePush a = rep.tables.firstWhere(
      (ReadModelTablePush t) => t.table == 'rm_alert',
    );
    expect(
      (a.outcome, a.rows, a.accepted),
      (ReadModelPushOutcome.ok, 450, 450),
    );
    expect(status.row('rm_watchdog')!.status, ReadModelPushStates.ok);
    expect(status.row('rm_watchdog')!.lastPushedKey, 'snapshot:0');
    // 둘째 묶음에서 실패 → 그 표 멈춤 · 앞 묶음 수는 보고에 남는다.
    final _Pusher q = _Pusher(
      (String t, int i) => i == 1
          ? const ReadModelPushResult.failed(ReadModelPushFailure.network)
          : const ReadModelPushResult.answered(
              code: null,
              epoch: 3,
              accepted: 200,
              skipped: 0,
            ),
    );
    final ReadModelPushReport r2 = await job(
      q,
      <String, ReadModelSnapshotSource>{
        'rm_alert': src(
          ReadModelSnapshot(
            rows: <ReadModelRowInput>[for (int i = 0; i < 450; i++) _alert(i)],
          ),
        ),
      },
    ).run(deviceId: 'd', epoch: 3);
    expect(q.calls, hasLength(2));
    expect(
      (r2.tables.single.outcome, r2.tables.single.accepted),
      (ReadModelPushOutcome.lag, 200),
    );
  });

  test('⑤ 리스 거부 = 그 자리에서 멈춤 · 뒤 표 notTried · 상태 LAG', () async {
    for (final String code in <String>[
      LeaseRpcResultCodes.lost,
      LeaseRpcResultCodes.deviceNotEligible,
    ]) {
      final _Pusher p = _Pusher(
        (String t, int i) => ReadModelPushResult.answered(
          code: code,
          epoch: 5,
          accepted: 0,
          skipped: 0,
        ),
      );
      final ReadModelPushReport rep = await job(
        p,
        <String, ReadModelSnapshotSource>{
          'rm_alert': src(
            ReadModelSnapshot(
              rows: <ReadModelRowInput>[_alert(1)],
              envelopes: <ReadModelEnvelopeDraft>[
                _env(ReadModelListCodes.journalWatchTimeline),
              ],
            ),
          ),
          'rm_watchdog': src(
            ReadModelSnapshot(
              rows: <ReadModelRowInput>[_watchdog(RunMode.live)],
            ),
          ),
        },
      ).run(deviceId: 'd', epoch: 3);
      expect(p.calls, hasLength(1));
      expect(
        rep.tables.map((ReadModelTablePush t) => (t.table, t.outcome)).toList(),
        <(String, ReadModelPushOutcome)>[
          ('rm_alert', ReadModelPushOutcome.lag),
          ('rm_watchdog', ReadModelPushOutcome.notTried),
          ('rm_list_envelope', ReadModelPushOutcome.notTried),
        ],
      );
      expect(status.row('rm_alert')!.status, ReadModelPushStates.lag);
      expect(rep.failed, isEmpty);
    }
  });

  test('⑥ 행을 못 만듦 = FAILED · 그 표 호출 0 · 원천 오류 = LAG · 다른 표는 간다', () async {
    final _Pusher p = _Pusher();
    final ReadModelPushReport rep = await job(
      p,
      <String, ReadModelSnapshotSource>{
        'rm_advice': src(
          ReadModelSnapshot(
            rows: <ReadModelRowInput>[
              const ReadModelRowInput(
                mode: RunMode.live,
                rowVersion: 0,
                dtos: <String, Map<String, Object?>>{
                  'AdviceItem': <String, Object?>{
                    'advice_id': 'ad1',
                    'trade_date': '2026-12-08',
                  },
                },
              ),
            ],
          ),
        ),
        'rm_safety_state': () async => throw StateError('뷰 아직'),
        'rm_watchdog': src(
          ReadModelSnapshot(rows: <ReadModelRowInput>[_watchdog(RunMode.live)]),
        ),
      },
    ).run(deviceId: 'd', epoch: 3);
    expect(p.calls.map((c) => c.$1).toList(), <String>['rm_watchdog']);
    final Map<String, ReadModelTablePush> by = <String, ReadModelTablePush>{
      for (final ReadModelTablePush t in rep.tables) t.table: t,
    };
    expect(by['rm_advice']!.outcome, ReadModelPushOutcome.failed);
    expect(by['rm_advice']!.reason, startsWith('ROW:'));
    expect(by['rm_safety_state']!.outcome, ReadModelPushOutcome.lag);
    expect(by['rm_safety_state']!.reason, 'SOURCE:StateError');
    expect(status.row('rm_advice')!.status, ReadModelPushStates.failed);
    expect(status.row('rm_safety_state')!.status, ReadModelPushStates.lag);
    expect(rep.failed.map((ReadModelTablePush t) => t.table), <String>[
      'rm_advice',
    ]);
  });

  test('⑦ 봉투 = 마지막 표 하나 · (mode · list_code) 하나씩 · 판 = 봉투 표 판', () async {
    final _Pusher p = _Pusher();
    await job(p, <String, ReadModelSnapshotSource>{
      'rm_alert': src(
        ReadModelSnapshot(
          rows: <ReadModelRowInput>[_alert(1)],
          envelopes: <ReadModelEnvelopeDraft>[
            _env(ReadModelListCodes.journalWatchTimeline),
            _env(ReadModelListCodes.journalWatchTimeline),
            _env(
              ReadModelListCodes.journalWatchTimeline,
              mode: RunMode.simBroker,
            ),
          ],
        ),
      ),
    }).run(deviceId: 'd', epoch: 3);
    expect(p.calls.map((c) => c.$1).toList(), <String>[
      'rm_alert',
      'rm_list_envelope',
    ]);
    final List<Map<String, Object?>> env = p.calls.last.$3;
    expect(env, hasLength(2));
    expect(env.map((Map<String, Object?> r) => r['mode']).toSet(), <Object?>{
      'LIVE',
      'SIM_BROKER',
    });
    expect(env.first['row_version'], (3 << 40) + 1);
    expect(
      env.first.keys,
      containsAll(<String>['list_code', 'as_of', 'empty_kind', 'empty_label']),
    );
  });

  test('⑧ 계약 차례 · 원천 없는 표 0 · 봉투 표 · 모르는 표 원천 = 거부', () async {
    final _Pusher p = _Pusher();
    await job(p, <String, ReadModelSnapshotSource>{
      'rm_watchdog': src(
        ReadModelSnapshot(rows: <ReadModelRowInput>[_watchdog(RunMode.live)]),
      ),
      'rm_alert': src(ReadModelSnapshot(rows: <ReadModelRowInput>[_alert(1)])),
    }).run(deviceId: 'd', epoch: 3);
    expect(p.calls.map((c) => c.$1).toList(), <String>[
      'rm_alert',
      'rm_watchdog',
    ]);
    expect(
      () => job(p, <String, ReadModelSnapshotSource>{
        'rm_list_envelope': src(const ReadModelSnapshot()),
      }),
      throwsArgumentError,
    );
    expect(
      () => job(p, <String, ReadModelSnapshotSource>{
        'app_device': src(const ReadModelSnapshot()),
      }),
      throwsArgumentError,
    );
    expect(
      () => job(p, const <String, ReadModelSnapshotSource>{}, chunk: 0),
      throwsArgumentError,
    );
  });
  // ───── 🆕 미결 242(R275) ─────

  /// 알림 표에 보낸 행(그 호출들을 잇는다).
  List<Map<String, Object?>> sent(_Pusher p, {int from = 0}) => p.calls
      .skip(from)
      .where(
        ((String, int, List<Map<String, Object?>>) c) => c.$1 == 'rm_alert',
      )
      .expand(((String, int, List<Map<String, Object?>>) c) => c.$3)
      .toList();

  List<Object?> ids(Iterable<Map<String, Object?>> rows) => <Object?>[
    for (final Map<String, Object?> r in rows) r['alert_id'],
  ];

  Map<String, ReadModelSnapshotSource> alerts(
    List<ReadModelRowInput> rows, {
    List<Map<String, Object?>> unread = const <Map<String, Object?>>[],
  }) => <String, ReadModelSnapshotSource>{
    'rm_alert': src(ReadModelSnapshot(rows: rows, unread: unread)),
  };

  test('⑨ 목록에서 빠진 행 = 같은 키 · 큰 판 · 차례 null 로 한 번 다시 보냄 · 본문 = 마지막으로 보낸 꼴 · 상태 줄 무변경', () async {
    final _Pusher p = _Pusher();
    await job(
      p,
      alerts(<ReadModelRowInput>[_ranked(1, 1), _ranked(2, 2), _ranked(3, 3)]),
    ).run(deviceId: 'd', epoch: 3);
    expect(status.members('rm_alert'), hasLength(3));
    // 둘째 깨어남 — al_2 가 7일이 지나 목록 밖(원천에 없음) · al_3 이 2위로.
    final int before = p.calls.length;
    await job(
      p,
      alerts(<ReadModelRowInput>[_ranked(1, 1), _ranked(3, 2)]),
    ).run(deviceId: 'd', epoch: 3);
    final List<Map<String, Object?>> second = sent(p, from: before);
    expect(second, hasLength(3), reason: '이번 둘 + 빠진 하나');
    final Map<String, Object?> gone = second.singleWhere(
      (Map<String, Object?> r) => r['alert_id'] == 'al_2',
    );
    expect(gone.containsKey('inbox_rank'), isTrue);
    expect(gone['inbox_rank'], isNull);
    expect(gone['row_version'], (3 << 40) + 2, reason: '이 판(큰 판)');
    expect(gone['mode'], 'LIVE');
    expect(gone['title'], 't', reason: '본문 = 마지막으로 보낸 꼴(rm_push 는 행 전체를 덮는다)');
    expect(gone.keys.toSet(), sent(p).first.keys.toSet(), reason: '같은 열');
    expect(
      second
          .singleWhere((Map<String, Object?> r) => r['alert_id'] == 'al_3')
          .cast<String, Object?>()['inbox_rank'],
      2,
    );
    expect(ids(status.members('rm_alert')).toSet(), <Object?>{'al_1', 'al_3'});
    expect(status.row('rm_alert')!.lastPushedKey, 'snapshot:3');
    expect(status.row('rm_alert')!.status, ReadModelPushStates.ok);
    // 셋째 — 다시 보내지 않는다(한 번이면 서버 행 = 목록 밖).
    final int before3 = p.calls.length;
    await job(
      p,
      alerts(<ReadModelRowInput>[_ranked(1, 1), _ranked(3, 2)]),
    ).run(deviceId: 'd', epoch: 3);
    expect(ids(sent(p, from: before3)), <Object?>['al_1', 'al_3']);
    // 목록이 통째로 비면 = 둘 다 null 로.
    final int before4 = p.calls.length;
    await job(
      p,
      alerts(const <ReadModelRowInput>[]),
    ).run(deviceId: 'd', epoch: 3);
    final List<Map<String, Object?>> fourth = sent(p, from: before4);
    expect(ids(fourth).toSet(), <Object?>{'al_1', 'al_3'});
    expect(
      fourth.every((Map<String, Object?> r) => r['inbox_rank'] == null),
      isTrue,
    );
    expect(status.members('rm_alert'), isEmpty);
    // 목록 안에 있되 차례 null 로 온 행 = 소속 아님(그 push 가 이미 null 을 보냈다).
    await job(
      p,
      alerts(<ReadModelRowInput>[_ranked(5, 1), _ranked(6, null)]),
    ).run(deviceId: 'd', epoch: 3);
    expect(ids(status.members('rm_alert')), <Object?>['al_5']);
    // 새 epoch(새 기기)도 직전 소속을 이어 빠진 행을 null 로 — 판은 새 epoch 바닥 위.
    final int before5 = p.calls.length;
    await job(
      p,
      alerts(const <ReadModelRowInput>[]),
    ).run(deviceId: 'd2', epoch: 4);
    final Map<String, Object?> carried = sent(p, from: before5).single;
    expect(carried['alert_id'], 'al_5');
    expect(carried['row_version'], greaterThan(4 << 40));
  });

  test(
    '⑩ 판정 밖 — 다른 모드 행 · 이번에 못 읽은 범위 = 다시 보내지 않고 소속에 둔다 · 풀리면 그때 null',
    () async {
      final _Pusher p = _Pusher();
      await job(
        p,
        alerts(<ReadModelRowInput>[
          _ranked(1, 1, mode: RunMode.simInternal),
          _ranked(2, 1),
          _ranked(3, 2),
        ]),
      ).run(deviceId: 'd', epoch: 3);
      // 이번 push 는 LIVE 만 읽었다 — SIM_INTERNAL al_1 은 판정 0 · al_3 은 못 읽은 범위.
      final int b = p.calls.length;
      await job(
        p,
        alerts(
          <ReadModelRowInput>[_ranked(2, 1)],
          unread: <Map<String, Object?>>[
            <String, Object?>{'alert_id': 'al_3'},
          ],
        ),
        mode: RunMode.live,
      ).run(deviceId: 'd', epoch: 3);
      expect(ids(sent(p, from: b)), <Object?>['al_2']);
      expect(ids(status.members('rm_alert')).toSet(), <Object?>{
        'al_1',
        'al_2',
        'al_3',
      }, reason: '판정 밖 = 소속에 그대로');
      // 범위가 풀림 = al_3 null · 다른 모드 al_1 은 계속 둔다.
      final int b2 = p.calls.length;
      await job(
        p,
        alerts(<ReadModelRowInput>[_ranked(2, 1)]),
        mode: RunMode.live,
      ).run(deviceId: 'd', epoch: 3);
      final List<Map<String, Object?>> got = sent(p, from: b2);
      expect(ids(got), <Object?>['al_2', 'al_3']);
      expect(got.last['inbox_rank'], isNull);
      expect(ids(status.members('rm_alert')).toSet(), <Object?>{
        'al_1',
        'al_2',
      });
      // 빈 맵 = 표 전체 못 읽음.
      final int b3 = p.calls.length;
      await job(
        p,
        alerts(
          const <ReadModelRowInput>[],
          unread: <Map<String, Object?>>[<String, Object?>{}],
        ),
      ).run(deviceId: 'd', epoch: 3);
      expect(sent(p, from: b3), isEmpty);
      expect(status.members('rm_alert'), hasLength(2));
    },
  );

  test('⑪ 보냄 실패 = 직전 ∪ 이번(빠진 행은 다음에 다시) · 원천 · 빌더 실패 = 소속 그대로', () async {
    await job(
      _Pusher(),
      alerts(<ReadModelRowInput>[_ranked(1, 1), _ranked(2, 2)]),
    ).run(deviceId: 'd', epoch: 3);
    // 망 실패 — al_2 빠짐 · al_4 새로. 소속 = al_1 · al_2 · al_4.
    final _Pusher down = _Pusher(
      (String t, int i) =>
          const ReadModelPushResult.failed(ReadModelPushFailure.network),
    );
    final ReadModelPushReport lag = await job(
      down,
      alerts(<ReadModelRowInput>[_ranked(1, 1), _ranked(4, 2)]),
    ).run(deviceId: 'd', epoch: 3);
    expect(lag.tables.single.outcome, ReadModelPushOutcome.lag);
    expect(ids(sent(down)), <Object?>['al_1', 'al_4', 'al_2']);
    expect(ids(status.members('rm_alert')).toSet(), <Object?>{
      'al_1',
      'al_2',
      'al_4',
    });
    // 다음 — al_4 도 빠짐 → al_2 · al_4 둘 다 null(앞 묶음이 들어갔을 수 있다).
    final _Pusher up = _Pusher();
    await job(
      up,
      alerts(<ReadModelRowInput>[_ranked(1, 1)]),
    ).run(deviceId: 'd', epoch: 3);
    expect(
      ids(sent(up).where((Map<String, Object?> r) => r['inbox_rank'] == null))
          .toSet(),
      <Object?>{'al_2', 'al_4'},
    );
    expect(ids(status.members('rm_alert')), <Object?>['al_1']);
    // 원천 실패 · 빌더 실패 = 소속 그대로(보낸 것 0).
    await job(_Pusher(), <String, ReadModelSnapshotSource>{
      'rm_alert': () async => throw StateError('x'),
    }).run(deviceId: 'd', epoch: 3);
    await job(
      _Pusher(),
      alerts(<ReadModelRowInput>[_ranked(9, 0)]),
    ).run(deviceId: 'd', epoch: 3);
    expect(ids(status.members('rm_alert')), <Object?>['al_1']);
    // 곁 행이 깨져 있으면 = 빈 소속(던지지 않는다).
    db.execute(
      "UPDATE read_model_push SET last_pushed_key = '{' WHERE table_name = 'rm_alert#members'",
    );
    expect(status.members('rm_alert'), isEmpty);
  });

  test(
    '⑫ 봉투 빈 문장 2(K340) · 차례 열 없는 표 = 소속 곁 행 0 · 차례 열 = 목록 열 중 bigint 9',
    () async {
      final _Pusher p = _Pusher();
      await job(p, <String, ReadModelSnapshotSource>{
        'rm_watchdog': src(
          ReadModelSnapshot(
            rows: <ReadModelRowInput>[_watchdog(RunMode.live)],
            envelopes: <ReadModelEnvelopeDraft>[
              const ReadModelEnvelopeDraft(
                mode: RunMode.live,
                listCode: ReadModelListCodes.journalWatchTimeline,
                asOf: <String, Object?>{'label': 'x'},
                emptyKind: EmptyKind.noData,
                filteredEmptyLabel: '조건에 맞는 기록이 없습니다',
                scopeEmptyLabel: '이 회차에 묶인 기록이 없습니다',
              ),
              _env(ReadModelListCodes.ledgerWatchOpenDiffs),
            ],
          ),
        ),
      }).run(deviceId: 'd', epoch: 3);
      final List<Map<String, Object?>> env = p.calls.last.$3;
      final Map<String, Object?> j = env.firstWhere(
        (Map<String, Object?> r) =>
            r['list_code'] == ReadModelListCodes.journalWatchTimeline,
      );
      expect(j['filtered_empty_label'], '조건에 맞는 기록이 없습니다');
      expect(j['scope_empty_label'], '이 회차에 묶인 기록이 없습니다');
      final Map<String, Object?> d = env.firstWhere(
        (Map<String, Object?> r) =>
            r['list_code'] == ReadModelListCodes.ledgerWatchOpenDiffs,
      );
      expect(d['filtered_empty_label'], isNull);
      expect(d['scope_empty_label'], isNull);
      expect(
        db.select(
          "SELECT table_name FROM read_model_push WHERE table_name LIKE '%#members'",
        ),
        isEmpty,
        reason: '워치독 · 봉투 = 차례 열 0',
      );
      expect(readModelRankColumns(ReadModelTables.advice), <String>[
        'inbox_rank',
        'history_rank',
      ]);
      expect(
        readModelRankColumns(ReadModelTables.configView),
        isEmpty,
        reason: 'range_presets = jsonb',
      );
      expect(readModelRankColumns(ReadModelTables.listEnvelope), isEmpty);
      expect(
        ReadModelTables.all
            .where((ReadModelTable t) => readModelRankColumns(t).isNotEmpty)
            .map((ReadModelTable t) => t.name)
            .toSet(),
        <String>{
          'rm_journal',
          'rm_holding',
          'rm_performance_point',
          'rm_rebalance_event',
          'rm_alert',
          'rm_advice',
          'rm_ledger_diff',
          'rm_blind_review',
        },
      );
      expect(
        <String>[
          for (final ReadModelTable t in ReadModelTables.all)
            ...readModelRankColumns(t),
        ],
        hasLength(9),
        reason: 'K339 차례 열 9',
      );
    },
  );

  // ───── 🆕 미결 279(R293) — 행을 다 보내지 못한 표의 봉투는 이번에 보내지 않는다 ─────

  const String journalList = ReadModelListCodes.journalWatchTimeline;
  const String diffList = ReadModelListCodes.ledgerWatchOpenDiffs;

  /// 서버가 받았다.
  const ReadModelPushResult took = ReadModelPushResult.answered(
    code: null,
    epoch: 3,
    accepted: 1,
    skipped: 0,
  );
  const ReadModelPushResult down = ReadModelPushResult.failed(
    ReadModelPushFailure.network,
  );
  ReadModelPushResult refused(String code) => ReadModelPushResult.answered(
    code: code,
    epoch: 4,
    accepted: 0,
    skipped: 0,
  );

  /// 봉투 하나([label] = 기준 시각 글자 — 어느 push · 어느 표의 봉투인지 가린다).
  ReadModelEnvelopeDraft envelope(
    String code, {
    RunMode mode = RunMode.live,
    String label = 'x',
  }) => ReadModelEnvelopeDraft(
    mode: mode,
    listCode: code,
    asOf: <String, Object?>{'label': label},
    emptyKind: EmptyKind.noData,
  );

  /// 나간 봉투 (모드, 목록, 기준 시각 글자) — 나간 차례.
  List<(Object?, Object?, Object?)> envelopesSent(
    _Pusher p,
  ) => <(Object?, Object?, Object?)>[
    for (final (String t, int _, List<Map<String, Object?>> rows) in p.calls)
      if (t == 'rm_list_envelope')
        for (final Map<String, Object?> r in rows)
          (
            r['mode'],
            r['list_code'],
            (r['as_of']! as Map<String, Object?>)['label'],
          ),
  ];

  List<String> called(_Pusher p) => <String>[
    for (final (String t, int _, List<Map<String, Object?>> _) in p.calls) t,
  ];

  /// 알림 표(봉투 = 일지 목록) · 워치독 표(봉투 = 원장 차이 목록) — 알림이 먼저 간다(계약 차례).
  Map<String, ReadModelSnapshotSource> two({
    List<ReadModelRowInput>? rows,
    List<Map<String, Object?>> unread = const <Map<String, Object?>>[],
    String label = 'x',
  }) => <String, ReadModelSnapshotSource>{
    'rm_alert': src(
      ReadModelSnapshot(
        rows: rows ?? <ReadModelRowInput>[_ranked(1, 1)],
        envelopes: <ReadModelEnvelopeDraft>[
          envelope(journalList, label: label),
        ],
        unread: unread,
      ),
    ),
    'rm_watchdog': src(
      ReadModelSnapshot(
        rows: <ReadModelRowInput>[_watchdog(RunMode.live)],
        envelopes: <ReadModelEnvelopeDraft>[envelope(diffList, label: label)],
      ),
    ),
  };

  /// [table] 의 호출에만 [r] 로 답한다.
  _Pusher only(String table, ReadModelPushResult r) =>
      _Pusher((String t, int i) => t == table ? r : took);

  Map<String, ReadModelPushOutcome> outcomes(ReadModelPushReport rep) =>
      <String, ReadModelPushOutcome>{
        for (final ReadModelTablePush t in rep.tables) t.table: t.outcome,
      };

  test(
    '⑬ 행 보내기 실패(시크릿 차단 · 망 · 서버 · 로그인 · 연결 · 응답 꼴 · 거부) = 그 표의 봉투만 빠진다',
    () async {
      for (final (ReadModelPushResult r, ReadModelPushOutcome want) c
          in <(ReadModelPushResult, ReadModelPushOutcome)>[
            (
              const ReadModelPushResult.failed(
                ReadModelPushFailure.secretBlocked,
                secretFindings: 1,
              ),
              ReadModelPushOutcome.failed,
            ),
            (down, ReadModelPushOutcome.lag),
            for (final ReadModelPushFailure f in <ReadModelPushFailure>[
              ReadModelPushFailure.server,
              ReadModelPushFailure.notSignedIn,
              ReadModelPushFailure.unauthorized,
              ReadModelPushFailure.config,
            ])
              (ReadModelPushResult.failed(f), ReadModelPushOutcome.lag),
            (
              const ReadModelPushResult.failed(
                ReadModelPushFailure.badResponse,
              ),
              ReadModelPushOutcome.failed,
            ),
            for (final String code in ReadModelPushResultCodes.values)
              (refused(code), ReadModelPushOutcome.failed),
          ]) {
        // 앞 표(알림)가 실패 — 뒤 표의 봉투만 간다.
        final _Pusher p = only('rm_alert', c.$1);
        final ReadModelPushReport rep = await job(
          p,
          two(),
        ).run(deviceId: 'd', epoch: 3);
        expect(outcomes(rep), <String, ReadModelPushOutcome>{
          'rm_alert': c.$2,
          'rm_watchdog': ReadModelPushOutcome.ok,
          'rm_list_envelope': ReadModelPushOutcome.ok,
        }, reason: '${c.$1}');
        expect(envelopesSent(p), <(Object?, Object?, Object?)>[
          ('LIVE', diffList, 'x'),
        ], reason: '${c.$1}');
        // 뒤 표(워치독)가 실패 — 먼저 다 간 앞 표의 봉투는 간다.
        final _Pusher q = only('rm_watchdog', c.$1);
        await job(q, two()).run(deviceId: 'd', epoch: 3);
        expect(envelopesSent(q), <(Object?, Object?, Object?)>[
          ('LIVE', journalList, 'x'),
        ], reason: '${c.$1}');
      }
    },
  );

  test(
    '⑭ 봉투를 낸 표가 다 실패 = 봉투 표 호출 0 · 판 0 · 상태 0 · 보고 0(서버의 옛 봉투 그대로)',
    () async {
      final _Pusher p = _Pusher((String t, int i) => down);
      final ReadModelPushReport rep = await job(
        p,
        two(),
      ).run(deviceId: 'd', epoch: 3);
      expect(called(p), <String>['rm_alert', 'rm_watchdog']);
      expect(outcomes(rep).keys, <String>['rm_alert', 'rm_watchdog']);
      expect(status.row('rm_list_envelope'), isNull);
      // 봉투 판을 쓰지 않았다 — 다음 성공이 그 epoch 의 첫 판.
      final _Pusher up = _Pusher();
      await job(up, two()).run(deviceId: 'd', epoch: 3);
      expect(up.calls.last.$1, 'rm_list_envelope');
      expect(up.calls.last.$3.first['row_version'], (3 << 40) + 1);
    },
  );

  test('⑮ 행을 못 만듦(ROW:) · 원천 오류 = 그 표의 봉투 0 · 다른 표의 봉투는 간다', () async {
    final _Pusher p = _Pusher();
    final ReadModelPushReport rep = await job(
      p,
      <String, ReadModelSnapshotSource>{
        // 첫 행은 서고 둘째 행(차례 0)에서 못 만든다 — 그 표는 한 행도 안 보낸다.
        ...two(rows: <ReadModelRowInput>[_ranked(1, 1), _ranked(2, 0)]),
        'rm_safety_state': () async => throw StateError('뷰 아직'),
      },
    ).run(deviceId: 'd', epoch: 3);
    expect(outcomes(rep), <String, ReadModelPushOutcome>{
      'rm_alert': ReadModelPushOutcome.failed,
      'rm_safety_state': ReadModelPushOutcome.lag,
      'rm_watchdog': ReadModelPushOutcome.ok,
      'rm_list_envelope': ReadModelPushOutcome.ok,
    });
    expect(called(p), <String>['rm_watchdog', 'rm_list_envelope']);
    expect(envelopesSent(p), <(Object?, Object?, Object?)>[
      ('LIVE', diffList, 'x'),
    ]);
  });

  test('⑯ 나눠 보내다 끊김(첫 · 가운데 · 마지막 묶음) = 봉투 0 · 다 갔으면 간다', () async {
    final List<ReadModelRowInput> five = <ReadModelRowInput>[
      for (int i = 0; i < 5; i++) _ranked(i, i + 1),
    ];
    for (int broken = 0; broken < 3; broken++) {
      final _Pusher p = _Pusher((String t, int i) => i == broken ? down : took);
      final ReadModelPushReport rep = await job(
        p,
        two(rows: five),
        chunk: 2,
      ).run(deviceId: 'd', epoch: 3);
      expect(outcomes(rep)['rm_alert'], ReadModelPushOutcome.lag);
      expect(envelopesSent(p), <(Object?, Object?, Object?)>[
        ('LIVE', diffList, 'x'),
      ], reason: '묶음 $broken');
    }
    final _Pusher p = _Pusher();
    await job(p, two(rows: five), chunk: 2).run(deviceId: 'd', epoch: 3);
    expect(called(p), <String>[
      'rm_alert',
      'rm_alert',
      'rm_alert',
      'rm_watchdog',
      'rm_list_envelope',
    ]);
    expect(envelopesSent(p), <(Object?, Object?, Object?)>[
      ('LIVE', journalList, 'x'),
      ('LIVE', diffList, 'x'),
    ]);
  });

  test(
    '⑰ 리스를 잃음 = 먼저 다 간 표의 봉투도 이번에는 0 · 보고 = notTried(봉투를 낸 표가 있었으면)',
    () async {
      for (final String code in <String>[
        LeaseRpcResultCodes.lost,
        LeaseRpcResultCodes.deviceNotEligible,
      ]) {
        // 뒤 표에서 잃음 = 앞 표의 봉투는 모았지만 리스가 없다.
        final _Pusher late = only('rm_watchdog', refused(code));
        final ReadModelPushReport r1 = await job(
          late,
          two(),
        ).run(deviceId: 'd', epoch: 3);
        expect(outcomes(r1), <String, ReadModelPushOutcome>{
          'rm_alert': ReadModelPushOutcome.ok,
          'rm_watchdog': ReadModelPushOutcome.lag,
          'rm_list_envelope': ReadModelPushOutcome.notTried,
        });
        expect(envelopesSent(late), isEmpty);
        // 나눠 보내는 중간(둘째 묶음)에 잃음.
        final _Pusher mid = _Pusher(
          (String t, int i) => i == 1 ? refused(code) : took,
        );
        final ReadModelPushReport r2 = await job(
          mid,
          two(rows: <ReadModelRowInput>[_ranked(1, 1), _ranked(2, 2)]),
          chunk: 1,
        ).run(deviceId: 'd', epoch: 3);
        expect(outcomes(r2), <String, ReadModelPushOutcome>{
          'rm_alert': ReadModelPushOutcome.lag,
          'rm_watchdog': ReadModelPushOutcome.notTried,
          'rm_list_envelope': ReadModelPushOutcome.notTried,
        });
        expect(called(mid), <String>['rm_alert', 'rm_alert']);
        expect(status.row('rm_list_envelope'), isNull);
        // 봉투를 낸 표가 없었으면 보고에도 없다.
        final ReadModelPushReport r3 = await job(
          only('rm_alert', refused(code)),
          alerts(<ReadModelRowInput>[_ranked(1, 1)]),
        ).run(deviceId: 'd', epoch: 3);
        expect(outcomes(r3).keys, <String>['rm_alert']);
      }
    },
  );

  test('⑱ 행이 0 인 표 = 보낼 것 없음(OK) → 봉투는 간다 · 빠진 행(차례 null)을 못 보냈으면 0', () async {
    const List<ReadModelRowInput> none = <ReadModelRowInput>[];
    final _Pusher p = _Pusher();
    await job(p, two(rows: none)).run(deviceId: 'd', epoch: 3);
    expect(called(p), <String>['rm_watchdog', 'rm_list_envelope']);
    expect(envelopesSent(p), <(Object?, Object?, Object?)>[
      ('LIVE', journalList, 'x'),
      ('LIVE', diffList, 'x'),
    ]);
    // 목록이 비었는데 빠진 행을 못 보냄 = 서버 목록에는 아직 그 행이 있다 — «비었다»는 봉투가 먼저 가면 안 된다.
    await job(_Pusher(), two()).run(deviceId: 'd', epoch: 3);
    final _Pusher q = only('rm_alert', down);
    await job(q, two(rows: none)).run(deviceId: 'd', epoch: 3);
    expect(ids(sent(q)), <Object?>['al_1']);
    expect(envelopesSent(q), <(Object?, Object?, Object?)>[
      ('LIVE', diffList, 'x'),
    ]);
  });

  test(
    '⑲ 같은 봉투(모드 · 목록)를 두 표가 냄 = 하나라도 다 못 보냈으면 0(까닭 · 차례 무관) · 다른 모드는 따로',
    () async {
      Map<String, ReadModelSnapshotSource> both({
        int alertRank = 1,
        List<Map<String, Object?>> unread = const <Map<String, Object?>>[],
      }) => <String, ReadModelSnapshotSource>{
        'rm_alert': src(
          ReadModelSnapshot(
            rows: <ReadModelRowInput>[_ranked(1, alertRank)],
            envelopes: <ReadModelEnvelopeDraft>[
              envelope(journalList, label: '알림'),
              envelope(journalList, mode: RunMode.simBroker, label: '알림'),
            ],
            unread: unread,
          ),
        ),
        'rm_watchdog': src(
          ReadModelSnapshot(
            rows: <ReadModelRowInput>[_watchdog(RunMode.live)],
            envelopes: <ReadModelEnvelopeDraft>[
              envelope(journalList, label: '워치독'),
            ],
          ),
        ),
      };
      const ReadModelPushResult blocked = ReadModelPushResult.failed(
        ReadModelPushFailure.secretBlocked,
        secretFindings: 1,
      );
      const ReadModelPushResult stale = ReadModelPushResult.answered(
        code: null,
        epoch: 3,
        accepted: 0,
        skipped: 1,
      );
      for (final ReadModelPushResult r in <ReadModelPushResult>[
        down,
        blocked,
        refused(ReadModelPushResultCodes.rowsInvalid),
        stale,
      ]) {
        final _Pusher a = only('rm_alert', r);
        await job(a, both()).run(deviceId: 'd', epoch: 3);
        expect(envelopesSent(a), isEmpty, reason: '앞 표 $r');
        final _Pusher w = only('rm_watchdog', r);
        await job(w, both()).run(deviceId: 'd', epoch: 3);
        expect(envelopesSent(w), <(Object?, Object?, Object?)>[
          ('SIM_BROKER', journalList, '알림'),
        ], reason: '뒤 표 $r — 그 표가 낸 (모드 · 목록)만');
      }
      final _Pusher noRow = _Pusher();
      await job(noRow, both(alertRank: 0)).run(deviceId: 'd', epoch: 3);
      expect(called(noRow), <String>['rm_watchdog'], reason: '앞 표 ROW:');
      final _Pusher partly = _Pusher();
      await job(
        partly,
        both(unread: <Map<String, Object?>>[<String, Object?>{}]),
      ).run(deviceId: 'd', epoch: 3);
      expect(envelopesSent(partly), isEmpty, reason: '앞 표 못 읽은 범위');
      final _Pusher ok = _Pusher();
      await job(ok, both()).run(deviceId: 'd', epoch: 3);
      expect(envelopesSent(ok), <(Object?, Object?, Object?)>[
        ('LIVE', journalList, '워치독'),
        ('SIM_BROKER', journalList, '알림'),
      ], reason: '둘 다 감 = 뒤 것 하나(전과 같다)');
    },
  );

  test('⑳ 받아들여졌어도(OK) 이번 모습이 다 서지 않은 표 = 봉투 0 — 건너뛴 행 · 이번에 못 읽은 범위', () async {
    // 건너뜀 = 서버 판이 더 크거나 같다(전원이 끊겨 마지막 로컬 기록을 잃은 때처럼) → 서버 행 = 옛 모습.
    for (final (int accepted, int skipped) c in <(int, int)>[(0, 1), (1, 1)]) {
      final _Pusher p = only(
        'rm_alert',
        ReadModelPushResult.answered(
          code: null,
          epoch: 3,
          accepted: c.$1,
          skipped: c.$2,
        ),
      );
      final ReadModelPushReport rep = await job(
        p,
        two(),
      ).run(deviceId: 'd', epoch: 3);
      expect(outcomes(rep)['rm_alert'], ReadModelPushOutcome.ok, reason: '$c');
      expect(
        status.row('rm_alert')!.status,
        ReadModelPushStates.ok,
        reason: '표 결과 · 상태 = 전과 같다(R263 C3)',
      );
      expect(envelopesSent(p), <(Object?, Object?, Object?)>[
        ('LIVE', diffList, 'x'),
      ], reason: '$c');
    }
    final _Pusher q = _Pusher();
    final ReadModelPushReport rep = await job(
      q,
      two(
        unread: <Map<String, Object?>>[
          <String, Object?>{'alert_id': 'al_9'},
        ],
      ),
    ).run(deviceId: 'd', epoch: 3);
    expect(outcomes(rep)['rm_alert'], ReadModelPushOutcome.ok);
    expect(envelopesSent(q), <(Object?, Object?, Object?)>[
      ('LIVE', diffList, 'x'),
    ], reason: '그 범위의 행은 보내지 않았다');
  });

  test('㉑ 서버 봉투의 기준 시각 = 행이 다 간 push 의 것 — 막힌 동안 옛것 · 풀리면 큰 판으로 새것', () async {
    // 서버 흉내 — 봉투 = 목록마다 하나 · 큰 판만 받는다.
    final Map<Object?, Map<String, Object?>> server =
        <Object?, Map<String, Object?>>{};
    Future<void> wake(String label, {ReadModelPushResult? alert}) async {
      final _Pusher p = only('rm_alert', alert ?? took);
      await job(p, two(label: label)).run(deviceId: 'd', epoch: 3);
      for (final (String t, int _, List<Map<String, Object?>> rows)
          in p.calls) {
        if (t != 'rm_list_envelope') continue;
        for (final Map<String, Object?> r in rows) {
          final int have = server[r['list_code']]?['row_version'] as int? ?? 0;
          expect(r['row_version'], greaterThan(have), reason: label);
          server[r['list_code']] = r;
        }
      }
    }

    Object? asOf(String code) =>
        (server[code]?['as_of'] as Map<String, Object?>?)?['label'];

    await wake('09:00');
    expect((asOf(journalList), asOf(diffList)), ('09:00', '09:00'));
    await wake(
      '10:00',
      alert: const ReadModelPushResult.failed(
        ReadModelPushFailure.secretBlocked,
        secretFindings: 1,
      ),
    );
    expect(
      (asOf(journalList), asOf(diffList)),
      ('09:00', '10:00'),
      reason: '막힌 표의 봉투 = 옛 기준 시각(신선도 배너가 뜬다)',
    );
    await wake('11:00', alert: down);
    expect((asOf(journalList), asOf(diffList)), ('09:00', '11:00'));
    await wake('12:00');
    expect((asOf(journalList), asOf(diffList)), ('12:00', '12:00'));
  });

  // ───── 🆕 미결 284(R296) — 서버가 받은 뒤 로컬에 적기 전에 죽어도 같은 판을 다시 쓰지 않는다 ─────

  /// 프로세스가 죽고 다시 뜬 꼴 — 원장을 닫고 같은 폴더를 다시 연다.
  void reboot() {
    db.close();
    db = openLocalLedger(dir.path, RunMode.live, clock: () => _t0);
    status = SqliteReadModelPushStatus(db);
  }

  /// [server] 로 한 번 보낸다 — 죽었으면 앱을 다시 띄우고 null.
  Future<ReadModelPushReport?> wake(
    _Server server,
    Map<String, ReadModelSnapshotSource> sources, {
    int chunk = 200,
    int epoch = 3,
  }) async {
    try {
      return await ReadModelPushJob(
        pusher: server,
        status: status,
        sources: sources,
        nowUtc: () => _t0,
        chunkSize: chunk,
      ).run(deviceId: 'd', epoch: epoch);
    } on _Died {
      reboot();
      return null;
    }
  }

  int tableVersion(String table) => status.row(table)!.rowVersion;

  test('㉒ 서버가 받은 뒤 죽음 = 다음 push 는 더 큰 판 · 건너뜀 0 · 그 push 에서 빠진 행의 차례 null 이 서버에 닿는다', () async {
    for (final bool took in <bool>[true, false]) {
      final _Server s = _Server();
      db.execute('DELETE FROM read_model_push');
      await wake(s, alerts(<ReadModelRowInput>[_ranked(1, 1), _ranked(2, 2)]));
      final int v1 = s.lastVersion('rm_alert');
      // 같은 목록을 보내다 죽음 — 서버가 받았거나([took]) 닿지 못했다.
      s.die = _Die('rm_alert', call: 0, took: took);
      expect(
        await wake(
          s,
          alerts(<ReadModelRowInput>[_ranked(1, 1), _ranked(2, 2)]),
        ),
        isNull,
      );
      expect(
        tableVersion('rm_alert'),
        v1 + 1,
        reason: '죽은 push 의 판도 쓴 판이다(보내기 앞에 적는다)',
      );
      // 다음 깨어남 — al_2 가 목록을 빠졌다.
      final ReadModelPushReport rep = (await wake(
        s,
        alerts(<ReadModelRowInput>[_ranked(1, 1)]),
      ))!;
      expect(rep.tables.single.rowVersion, v1 + 2, reason: 'took=$took');
      expect(rep.tables.single.skipped, 0, reason: 'took=$took');
      expect(s.listed('rm_alert'), <Object?>['al_1'], reason: 'took=$took');
      expect(s.row('rm_alert', 'al_2')!['inbox_rank'], isNull);
      expect(ids(status.members('rm_alert')), <Object?>['al_1']);
      // 거듭 죽어도 판은 한 번에 하나씩 오른다.
      for (int i = 0; i < 2; i++) {
        s.die = _Die('rm_alert', call: 0, took: took);
        await wake(s, alerts(<ReadModelRowInput>[_ranked(1, 1)]));
      }
      expect(tableVersion('rm_alert'), v1 + 4);
    }
  });

  test('㉓ 죽은 push 에서 처음 들어간 행이 그다음에 빠짐 = 그 행도 서버 목록에서 빠진다', () async {
    final _Server s = _Server();
    await wake(s, alerts(<ReadModelRowInput>[_ranked(1, 1)]));
    s.die = _Die('rm_alert', call: 0, took: true);
    await wake(s, alerts(<ReadModelRowInput>[_ranked(4, 1), _ranked(1, 2)]));
    expect(s.listed('rm_alert'), <Object?>['al_4', 'al_1'], reason: '서버는 받았다');
    expect(ids(status.members('rm_alert')).toSet(), <Object?>{
      'al_1',
      'al_4',
    }, reason: '보내기 앞에 소속 = 직전 ∪ 이번');
    await wake(s, alerts(<ReadModelRowInput>[_ranked(1, 1)]));
    expect(s.listed('rm_alert'), <Object?>['al_1']);
    expect(ids(status.members('rm_alert')), <Object?>['al_1']);
  });

  test(
    '㉔ 나눠 보내는 중간(첫 · 가운데 · 마지막 묶음)에 죽음 = 다음 push 가 전부 큰 판 · 건너뜀 0 · 빠진 행도 닿는다',
    () async {
      List<ReadModelRowInput> list(Iterable<int> who) => <ReadModelRowInput>[
        for (final (int i, int a) in who.indexed) _ranked(a, i + 1),
      ];
      for (int call = 0; call < 3; call++) {
        for (final bool took in <bool>[true, false]) {
          final String why = '묶음 $call · 서버 받음 $took';
          final _Server s = _Server();
          db.execute('DELETE FROM read_model_push');
          await wake(s, alerts(list(<int>[0, 1, 2, 3, 4])), chunk: 2);
          // 둘째 — al_9 가 맨 앞에 들어오고 al_4 가 빠진다(빠진 행 = 마지막 묶음).
          s.die = _Die('rm_alert', call: call, took: took);
          expect(
            await wake(s, alerts(list(<int>[9, 0, 1, 2, 3])), chunk: 2),
            isNull,
            reason: why,
          );
          // 셋째 — al_9 · al_3 도 빠진다.
          final ReadModelPushReport rep = (await wake(
            s,
            alerts(list(<int>[0, 1, 2])),
            chunk: 2,
          ))!;
          expect(
            rep.tables.single.outcome,
            ReadModelPushOutcome.ok,
            reason: why,
          );
          expect(rep.tables.single.skipped, 0, reason: why);
          expect(s.listed('rm_alert'), <Object?>[
            'al_0',
            'al_1',
            'al_2',
          ], reason: why);
          expect(ids(status.members('rm_alert')), <Object?>[
            'al_0',
            'al_1',
            'al_2',
          ], reason: why);
        }
      }
    },
  );

  test('㉕ 봉투 표를 보내다 죽음 = 다음 봉투는 더 큰 판 — 새 기준 시각이 서버에 앉는다', () async {
    for (final bool took in <bool>[true, false]) {
      final _Server s = _Server();
      db.execute('DELETE FROM read_model_push');
      await wake(s, two(label: '09:00'));
      final int v1 = s.lastVersion('rm_list_envelope');
      s.die = _Die('rm_list_envelope', call: 0, took: took);
      expect(await wake(s, two(label: '10:00')), isNull);
      expect(tableVersion('rm_list_envelope'), v1 + 1);
      expect(
        status.row('rm_list_envelope')!.status,
        ReadModelPushStates.lag,
        reason: '받아들여졌는지 모른다 = 다음 깨어남에 다시',
      );
      final ReadModelPushReport rep = (await wake(s, two(label: '11:00')))!;
      expect(rep.tables.last.table, 'rm_list_envelope');
      expect(rep.tables.last.rowVersion, v1 + 2);
      expect(rep.tables.last.skipped, 0);
      expect(
        (s.rows['rm_list_envelope']![journalList]!['as_of']!
            as Map<String, Object?>)['label'],
        '11:00',
        reason: 'took=$took',
      );
      expect(status.row('rm_list_envelope')!.status, ReadModelPushStates.ok);
    }
  });

  test('㉖ 판은 보내기 앞에 적힌다 — 첫 호출 때 이미 쓴 판 · 마지막 성공 글자 · 시각은 그대로 · 사람이 볼 일(FAILED)은 가리지 않는다', () async {
    final List<(String, int, String, String, DateTime?)> seen =
        <(String, int, String, String, DateTime?)>[];
    ReadModelPushResult look(String t, int i, ReadModelPushResult r) {
      final ReadModelPushStatusRow row = status.row(t)!;
      seen.add((
        t,
        row.rowVersion,
        row.status,
        row.lastPushedKey,
        row.lastOkAtUtc,
      ));
      return r;
    }

    const ReadModelPushResult blocked = ReadModelPushResult.failed(
      ReadModelPushFailure.secretBlocked,
      secretFindings: 1,
    );
    final int v = 3 << 40;
    Future<void> push(ReadModelPushResult alert) => job(
      _Pusher((String t, int i) => look(t, i, t == 'rm_alert' ? alert : took)),
      alerts(<ReadModelRowInput>[_ranked(1, 1)]),
    ).run(deviceId: 'd', epoch: 3);

    await push(took); // 처음
    await push(took); // OK 뒤
    await push(down); // OK 뒤 → LAG
    await push(blocked); // LAG 뒤 → FAILED
    await push(took); // FAILED 뒤 → OK
    expect(seen, <(String, int, String, String, DateTime?)>[
      ('rm_alert', v + 1, ReadModelPushStates.lag, '', null),
      ('rm_alert', v + 2, ReadModelPushStates.lag, 'snapshot:1', _t0),
      ('rm_alert', v + 3, ReadModelPushStates.lag, 'snapshot:1', _t0),
      ('rm_alert', v + 4, ReadModelPushStates.lag, 'snapshot:1', _t0),
      ('rm_alert', v + 5, ReadModelPushStates.failed, 'snapshot:1', _t0),
    ]);
    expect(status.row('rm_alert')!.status, ReadModelPushStates.ok);
    expect(tableVersion('rm_alert'), v + 5, reason: '시도 하나 = 판 하나');
    // FAILED 뒤 보내다 죽음 = FAILED 그대로(사람이 볼 일이 «다음에 다시»로 가려지지 않는다).
    await push(blocked);
    final _Server s = _Server()..die = _Die('rm_alert', call: 0, took: true);
    expect(await wake(s, alerts(<ReadModelRowInput>[_ranked(1, 1)])), isNull);
    expect(status.row('rm_alert')!.status, ReadModelPushStates.failed);
    expect(tableVersion('rm_alert'), v + 7);
    // 다음 성공 = OK.
    await wake(s, alerts(<ReadModelRowInput>[_ranked(1, 1)]));
    expect(status.row('rm_alert')!.status, ReadModelPushStates.ok);
    // OK 뒤 보내다 죽음 = LAG(받아들여졌는지 모른다) · 마지막 성공은 남는다.
    s.die = _Die('rm_alert', call: 0, took: true);
    await wake(s, alerts(<ReadModelRowInput>[_ranked(1, 1)]));
    final ReadModelPushStatusRow dead = status.row('rm_alert')!;
    expect(
      (dead.status, dead.lastPushedKey, dead.lastOkAtUtc),
      (ReadModelPushStates.lag, 'snapshot:1', _t0),
    );
  });

  test('㉗ 보낼 것이 없는 표 · 행을 못 만듦 · 원천 오류 · 리스 거부 = 상태 뜻 · 판 쓰임이 전과 같다', () async {
    final int v = 3 << 40;
    // 행 0 · 빠진 행 0 = 호출 0 · OK · snapshot:0.
    final _Pusher none = _Pusher();
    await job(
      none,
      alerts(const <ReadModelRowInput>[]),
    ).run(deviceId: 'd', epoch: 3);
    expect(none.calls, isEmpty);
    final ReadModelPushStatusRow empty = status.row('rm_alert')!;
    expect(
      (empty.status, empty.rowVersion, empty.lastPushedKey, empty.lastOkAtUtc),
      (ReadModelPushStates.ok, v + 1, 'snapshot:0', _t0),
    );
    // 행을 못 만듦 = FAILED · 판 하나.
    await job(
      none,
      alerts(<ReadModelRowInput>[_ranked(9, 0)]),
    ).run(deviceId: 'd', epoch: 3);
    expect(
      (status.row('rm_alert')!.status, tableVersion('rm_alert')),
      (ReadModelPushStates.failed, v + 2),
    );
    // 원천 오류 = LAG · 판 하나.
    await job(none, <String, ReadModelSnapshotSource>{
      'rm_alert': () async => throw StateError('x'),
    }).run(deviceId: 'd', epoch: 3);
    expect(
      (status.row('rm_alert')!.status, tableVersion('rm_alert')),
      (ReadModelPushStates.lag, v + 3),
    );
    expect(none.calls, isEmpty);
    expect(status.members('rm_alert'), isEmpty);
    // 리스 거부 = LAG(FAILED 뒤여도) · 판 하나 · 뒤 표의 판은 그대로.
    for (final String code in <String>[
      LeaseRpcResultCodes.lost,
      LeaseRpcResultCodes.deviceNotEligible,
    ]) {
      db.execute('DELETE FROM read_model_push');
      status.recordFailed('rm_alert', v + 3);
      await job(
        only('rm_alert', refused(code)),
        two(),
      ).run(deviceId: 'd', epoch: 3);
      expect(
        (status.row('rm_alert')!.status, tableVersion('rm_alert')),
        (ReadModelPushStates.lag, v + 4),
      );
      expect(status.row('rm_watchdog'), isNull, reason: '시도하지 않았다');
      expect(status.row('rm_list_envelope'), isNull);
    }
  });

  test(
    '㉘ 건너뛴 행이 있는 push = 소속을 «보냄 실패»(직전 ∪ 이번)로 — 빠진 행을 다음에 다시 보낸다 · 상태는 OK 그대로',
    () async {
      final _Server s = _Server();
      await wake(s, alerts(<ReadModelRowInput>[_ranked(1, 1), _ranked(2, 2)]));
      // 서버 판이 앞서 있다(옛 원장을 되살린 때처럼 — 까닭과 무관) — 다음 push 는 전부 건너뛴다.
      s.bump('rm_alert', 1);
      final ReadModelPushReport rep = (await wake(
        s,
        alerts(<ReadModelRowInput>[_ranked(1, 1), _ranked(4, 2)]),
      ))!;
      expect(
        (
          rep.tables.single.outcome,
          rep.tables.single.accepted,
          rep.tables.single.skipped,
        ),
        (ReadModelPushOutcome.ok, 1, 2),
        reason: '새 행만 들어갔다',
      );
      final ReadModelPushStatusRow row = status.row('rm_alert')!;
      expect(
        (row.status, row.lastPushedKey, row.lastOkAtUtc),
        (ReadModelPushStates.ok, 'snapshot:3', _t0),
        reason: '상태 뜻 = 전과 같다(R263 C3)',
      );
      expect(ids(status.members('rm_alert')).toSet(), <Object?>{
        'al_1',
        'al_2',
        'al_4',
      });
      expect(
        s.row('rm_alert', 'al_2')!['inbox_rank'],
        2,
        reason: 'null 이 닿지 않았다',
      );
      // 다음 — 판이 서버를 넘는다 → al_2(앞서 빠짐) · al_4(이번에 빠짐) 둘 다 null.
      final ReadModelPushReport next = (await wake(
        s,
        alerts(<ReadModelRowInput>[_ranked(1, 1)]),
      ))!;
      expect(next.tables.single.skipped, 0);
      expect(s.listed('rm_alert'), <Object?>['al_1']);
      expect(ids(status.members('rm_alert')), <Object?>['al_1']);
      // 그다음 = 다시 보내지 않는다.
      await wake(s, alerts(<ReadModelRowInput>[_ranked(1, 1)]));
      expect(ids(s.lastRows), <Object?>['al_1']);
    },
  );
}
