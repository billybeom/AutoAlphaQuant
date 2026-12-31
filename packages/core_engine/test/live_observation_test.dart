// 🆕 E15e1 — M1-22 실전 드라이런 관찰 창(설계 13 §8 R89 AC2~AC8 · 앱 06 M1-22 · 01 §10-2 G-43).

import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:test/test.dart';

final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);

/// 한국 시각 → UTC.
DateTime _k(String day, int h, [int m = 0]) => DateTime.utc(
  int.parse(day.substring(0, 4)),
  int.parse(day.substring(5, 7)),
  int.parse(day.substring(8, 10)),
  h,
  m,
).subtract(const Duration(hours: 9));

/// 실전 커밋 = 01-12(화) 15:00(09:10 뒤 — 그날 회차 없음).
final DateTime _since = _k('2027-01-12', 15);

final LiveObservationConfig _two = LiveObservationConfig(
  requiredTradingDays: 2,
);

/// 그날 09:10 회차 + 09:20 대사.
List<LiveObservationRun> _runs(Iterable<String> days, {bool ok = true}) =>
    <LiveObservationRun>[
      for (final String d in days)
        LiveObservationRun(d, _k(d, 9, 10), succeeded: ok),
    ];
List<LiveObservationRecon> _recons(
  Iterable<String> days, {
  bool matched = true,
}) => <LiveObservationRecon>[
  for (final String d in days)
    LiveObservationRecon(_k(d, 9, 20), matched: matched),
];

LiveObservationFacts _facts({
  DateTime? asOf,
  RunMode? runMode = RunMode.live,
  ExecPolicy? exec = ExecPolicy.dryRun,
  DateTime? since,
  bool noSince = false,
  List<LiveObservationRun> runs = const <LiveObservationRun>[],
  List<LiveObservationRecon> recons = const <LiveObservationRecon>[],
  int unknown = 0,
  bool kill = false,
  List<String> flags = const <String>[],
}) => LiveObservationFacts(
  asOfUtc: asOf ?? _k('2027-01-14', 18),
  runMode: runMode,
  execPolicy: exec,
  currentSinceUtc: noSince ? null : (since ?? _since),
  runs: runs,
  recons: recons,
  unknownOrders: unknown,
  killSwitchActive: kill,
  blockingFlags: flags,
);

LiveObservationReport _judge(
  LiveObservationFacts f, [
  LiveObservationConfig? c,
]) => judgeLiveObservation(f, kr: _kr, config: c ?? _two);

const List<String> _two13 = <String>['2027-01-13', '2027-01-14'];

void main() {
  test('관찰 중 아님 — 모드 없음 · 실전 집행 · 모의 · 시작점 없음 = VM · 칩 줄 없음', () {
    for (final LiveObservationFacts f in <LiveObservationFacts>[
      _facts(runMode: null, exec: null),
      _facts(exec: ExecPolicy.execute),
      _facts(runMode: RunMode.simInternal, exec: ExecPolicy.execute),
      _facts(runMode: RunMode.simBroker),
      _facts(noSince: true),
    ]) {
      final LiveObservationReport r = _judge(
        LiveObservationFacts(
          asOfUtc: f.asOfUtc,
          runMode: f.runMode,
          execPolicy: f.execPolicy,
          currentSinceUtc: f.currentSinceUtc,
          runs: _runs(_two13),
          recons: _recons(_two13),
          unknownOrders: 0,
          killSwitchActive: false,
          blockingFlags: const <String>[],
        ),
      );
      expect(r.observing, isFalse);
      expect(r.promotionAvailable, isFalse);
      expect(r.vm, isNull);
      expect(r.promotionLabel, isNull);
    }
  });

  test('무결 이틀 = 승격 가능 · VM · 칩 줄 · 마감 문구 · «DRY_RUN» 글자 0', () {
    final LiveObservationReport r = _judge(
      _facts(runs: _runs(_two13), recons: _recons(_two13)),
    );
    expect(r.observing, isTrue);
    expect(r.observedTradingDays, 2);
    expect(r.promotionAvailable, isTrue);
    expect(r.block, isNull);
    expect(r.promotionLabel, '실제 주문을 켤 수 있습니다. 필요한 정상 거래일을 채웠습니다(2/2)');
    final LiveDryRunObservationVm vm = r.vm!;
    expect(vm.observedTradingDays, 2);
    expect(vm.requiredTradingDays, 2);
    expect(vm.progressText, '정상 거래일 2/2');
    expect(vm.promotionAvailable, isTrue);
    expect(
      vm.stateLabel,
      '실전 관찰 중 · 정기 리밸런싱 2027-02-01 09:10 전에 실제 주문을 켜야 첫 주문이 나갑니다',
    );
    for (final String s in <String>[
      vm.progressText,
      vm.stateLabel,
      r.promotionLabel!,
    ]) {
      expect(s, isNot(contains('DRY_RUN')));
    }
  });

  test('하루 = 승격 불가(픽스처 문구 1/2)', () {
    final LiveObservationReport r = _judge(
      _facts(runs: _runs(_two13.take(1)), recons: _recons(_two13.take(1))),
    );
    expect(r.promotionAvailable, isFalse);
    expect(r.block, LiveObservationBlock.notEnoughDays);
    expect(r.promotionLabel, '실제 주문을 켤 수 없습니다. 정상 거래일이 아직 모자랍니다(1/2)');
    expect(r.vm!.progressText, '정상 거래일 1/2');
    expect(r.vm!.promotionAvailable, isFalse);
  });

  test('오늘 회차가 아직 없으면 끊지 않는다', () {
    expect(
      _judge(
        _facts(
          asOf: _k('2027-01-14', 8),
          runs: _runs(_two13.take(1)),
          recons: _recons(_two13.take(1)),
        ),
      ).observedTradingDays,
      1,
    );
  });

  test('🔴 최근 연속 — 앞에서 채워도 한 세션 빠지면 다시 센다', () {
    const List<String> days = <String>[
      '2027-01-13',
      '2027-01-14',
      '2027-01-18',
    ];
    final LiveObservationReport r = _judge(
      _facts(
        asOf: _k('2027-01-18', 18),
        runs: _runs(days),
        recons: _recons(days),
      ),
    );
    expect(r.observedTradingDays, 1);
    expect(r.promotionAvailable, isFalse);
  });

  test('실패 회차 · 대사 불일치 · 대사 없음(15:00 뒤 배치 없음) = 무결 아님', () {
    final List<LiveObservationFacts> bad = <LiveObservationFacts>[
      _facts(
        runs: <LiveObservationRun>[
          ..._runs(_two13.take(1)),
          ..._runs(_two13.skip(1), ok: false),
        ],
        recons: _recons(_two13),
      ),
      _facts(
        runs: _runs(_two13),
        recons: <LiveObservationRecon>[
          ..._recons(_two13),
          LiveObservationRecon(_k('2027-01-14', 15, 45), matched: false),
        ],
      ),
      _facts(runs: _runs(_two13), recons: _recons(_two13.take(1))),
    ];
    for (final LiveObservationFacts f in bad) {
      final LiveObservationReport r = _judge(f);
      expect(r.observedTradingDays, 1);
      expect(r.promotionAvailable, isFalse);
    }
  });

  test('시작점 앞 회차 · 대사는 세지 않는다(같은 날 커밋 앞)', () {
    // 01-13 10:00 커밋 — 그날 09:10 회차 · 09:20 대사는 커밋 앞.
    final DateTime at = _k('2027-01-13', 10);
    final LiveObservationReport early = _judge(
      _facts(since: at, runs: _runs(_two13), recons: _recons(_two13)),
    );
    expect(early.observedTradingDays, 1);
    // 회차만 커밋 앞(대사는 뒤) — 역시 세지 않는다.
    final LiveObservationReport runOnly = _judge(
      _facts(
        since: at,
        runs: _runs(_two13),
        recons: <LiveObservationRecon>[
          LiveObservationRecon(_k('2027-01-13', 11), matched: true),
          ..._recons(_two13.skip(1)),
        ],
      ),
    );
    expect(runOnly.observedTradingDays, 1);
    // 대사만 커밋 앞(회차는 뒤) — 역시 세지 않는다.
    final LiveObservationReport reconOnly = _judge(
      _facts(
        since: at,
        runs: <LiveObservationRun>[
          LiveObservationRun(
            '2027-01-13',
            _k('2027-01-13', 10, 30),
            succeeded: true,
          ),
          ..._runs(_two13.skip(1)),
        ],
        recons: _recons(_two13),
      ),
    );
    expect(reconOnly.observedTradingDays, 1);
  });

  test('강등 뒤 = 현재 행 시각부터 다시(앞 무결 날 무시)', () {
    const List<String> days = <String>[
      '2027-01-13',
      '2027-01-14',
      '2027-01-15',
      '2027-01-19',
    ];
    final LiveObservationReport r = _judge(
      _facts(
        since: _k('2027-01-18', 10),
        asOf: _k('2027-01-19', 18),
        runs: _runs(days),
        recons: _recons(days),
      ),
    );
    expect(r.observedTradingDays, 1);
  });

  test('휴장 · 주말은 건너뛰고 끊지 않는다(설 02-08 · 02-09)', () {
    const List<String> days = <String>['2027-02-05', '2027-02-10'];
    final LiveObservationReport r = _judge(
      _facts(
        since: _k('2027-02-05', 8),
        asOf: _k('2027-02-10', 18),
        runs: _runs(days),
        recons: _recons(days),
      ),
    );
    expect(r.observedTradingDays, 2);
    expect(r.promotionAvailable, isTrue);
    expect(
      r.vm!.stateLabel,
      '실전 관찰 중 · 정기 리밸런싱 2027-03-02 09:10 전에 실제 주문을 켜야 첫 주문이 나갑니다',
    );
  });

  group('승격을 막는 사유(AC5 · 차례 = 킬스위치 → 플래그 → UNKNOWN → 일수)', () {
    LiveObservationReport blocked({
      bool kill = false,
      List<String> flags = const <String>[],
      int unknown = 0,
    }) => _judge(
      _facts(
        runs: _runs(_two13),
        recons: _recons(_two13),
        kill: kill,
        flags: flags,
        unknown: unknown,
      ),
    );

    test('킬스위치', () {
      final LiveObservationReport r = blocked(kill: true, unknown: 2);
      expect(r.promotionAvailable, isFalse);
      expect(r.vm!.promotionAvailable, isFalse);
      expect(r.block, LiveObservationBlock.killSwitch);
      expect(r.promotionLabel, '실제 주문을 켤 수 없습니다. 킬스위치가 켜져 있습니다.');
    });

    test('주문 차단 플래그', () {
      final LiveObservationReport r = blocked(
        flags: <String>['RECON_MISMATCH'],
        unknown: 2,
      );
      expect(r.block, LiveObservationBlock.tradingBlock);
      expect(r.promotionLabel, '실제 주문을 켤 수 없습니다. 주문 차단 표시 1개: 증권사 기록과 어긋납니다');
    });

    test('🔴 걸린 표시를 모두 이름으로 말한다 · 모르는 표시 = 코드 0 · 예외 0(미결 650)', () {
      expect(
        blocked(flags: <String>['JOURNAL_MISSING', 'RECON_MISMATCH'])
            .promotionLabel,
        '실제 주문을 켤 수 없습니다. 주문 차단 표시 2개: 일지가 비어 있습니다 · 증권사 기록과 어긋납니다',
      );
      final LiveObservationReport x = blocked(flags: <String>['BRAND_NEW']);
      expect(x.promotionAvailable, isFalse);
      expect(x.promotionLabel, '실제 주문을 켤 수 없습니다. 주문 차단 표시 1개: 이름을 모르는 표시');
    });

    test('확인 안 된 주문', () {
      final LiveObservationReport r = blocked(unknown: 2);
      expect(r.block, LiveObservationBlock.unknownOrders);
      expect(r.promotionLabel, '실제 주문을 켤 수 없습니다. 확인 안 된 주문 2건');
      expect(r.observedTradingDays, 2);
    });
  });

  group('설정(AC6 — 기본값 없음 · 리터럴 grep 0)', () {
    test('일수 = 설정 값 · 넘친 날은 VM 수에만 · 문구는 n ≤ m', () {
      final LiveObservationReport three = _judge(
        _facts(runs: _runs(_two13), recons: _recons(_two13)),
        LiveObservationConfig(requiredTradingDays: 3),
      );
      expect(three.promotionAvailable, isFalse);
      expect(three.promotionLabel, '실제 주문을 켤 수 없습니다. 정상 거래일이 아직 모자랍니다(2/3)');
      final LiveObservationReport one = _judge(
        _facts(runs: _runs(_two13), recons: _recons(_two13)),
        LiveObservationConfig(requiredTradingDays: 1),
      );
      expect(one.observedTradingDays, 2);
      expect(one.vm!.observedTradingDays, 2);
      expect(one.vm!.progressText, '정상 거래일 1/1');
      expect(
        () => LiveObservationConfig(requiredTradingDays: 0),
        throwsArgumentError,
      );
    });

    test('🔴 lib 에 관찰 일수 숫자를 적지 않는다(06 M1-22 «리터럴 grep 0»)', () {
      final RegExp literal = RegExp(
        r'requiredTradingDays\s*[:=]\s*\d|live_dry_run_observation_trading_days\D{0,8}\d',
      );
      final List<String> hits = <String>[
        for (final FileSystemEntity e in Directory(
          'lib',
        ).listSync(recursive: true))
          if (e is File && e.path.endsWith('.dart'))
            for (final String line in e.readAsLinesSync())
              if (literal.hasMatch(line)) '${e.path}: $line',
      ];
      expect(hits, isEmpty);
      expect(
        kLiveDryRunObservationKey,
        'operations.live_dry_run_observation_trading_days',
      );
    });
  });

  test('오늘이 정기 집행일이면 오늘을 마감으로 말한다', () {
    expect(
      _judge(_facts(asOf: _k('2027-02-01', 8))).vm!.stateLabel,
      '실전 관찰 중 · 정기 리밸런싱 2027-02-01 09:10 전에 실제 주문을 켜야 첫 주문이 나갑니다',
    );
    expect(
      _judge(_facts(asOf: _k('2027-01-29', 18))).vm!.stateLabel,
      contains('2027-02-01'),
    );
    // 🆕 E15f1 정정 — 월말 판정(01-29) 뒤 주말에도 그 집행(02-01)을 말한다(전엔 03-02).
    expect(
      _judge(_facts(asOf: _k('2027-01-30', 12))).vm!.stateLabel,
      contains('2027-02-01'),
    );
    // 집행일 09:10 뒤 = 다음 달 집행.
    expect(
      _judge(_facts(asOf: _k('2027-02-01', 10))).vm!.stateLabel,
      contains('2027-03-02'),
    );
  });

  group('🆕 R457(미결 635 ㉮) — 세지 못한 날과 까닭을 칩 줄에 말한다(판정 숫자는 그대로)', () {
    // 실전 확정 = 01-25(월) 13:00 → 관찰 거래일 = 01-26 ~ 01-29 · 첫 주문 02-01 09:10.
    final DateTime since = _k('2027-01-25', 13);
    const String short = '실제 주문을 켤 수 없습니다. 정상 거래일이 아직 모자랍니다';
    const String full = '실제 주문을 켤 수 있습니다. 필요한 정상 거래일을 채웠습니다(2/2)';
    LiveObservationRecon rc(String day, int h, int m, ReconAction? a) =>
        LiveObservationRecon(
          _k(day, h, m),
          matched: a == ReconAction.matched,
          action: a,
        );
    List<LiveObservationRecon> clean(Iterable<String> days) =>
        <LiveObservationRecon>[
          for (final String d in days) rc(d, 9, 20, ReconAction.matched),
        ];
    LiveObservationReport at(
      String day,
      int hour, {
      required List<String> runDays,
      required List<LiveObservationRecon> recons,
      List<LiveObservationRun> badRuns = const <LiveObservationRun>[],
    }) => _judge(
      _facts(
        since: since,
        asOf: _k(day, hour),
        runs: <LiveObservationRun>[..._runs(runDays), ...badRuns],
        recons: recons,
      ),
    );

    test('계좌 조회가 한 번 실패한 날 — 같은 날 다시 맞아도 세지 않고, 그 날짜와 까닭을 말한다', () {
      final LiveObservationReport r = at(
        '2027-01-27',
        18,
        runDays: <String>['2027-01-26', '2027-01-27'],
        recons: <LiveObservationRecon>[
          rc('2027-01-26', 7, 5, ReconAction.unavailable),
          ...clean(<String>['2027-01-26', '2027-01-27']),
        ],
      );
      expect(r.observedTradingDays, 1);
      expect(r.block, LiveObservationBlock.notEnoughDays);
      expect(r.promotionLabel, '$short(1/2)\n01-26: 계좌 조회가 한 번 실패해 세지 않았습니다');
      expect(r.vm!.progressText, '정상 거래일 1/2');
    });

    test('오늘 조회가 실패했으면 2/2 여도 말한다 — 자정 뒤에는 그날이 까닭으로 남는다', () {
      const List<String> days = <String>[
        '2027-01-26',
        '2027-01-27',
        '2027-01-28',
        '2027-01-29',
      ];
      final List<LiveObservationRecon> recons = <LiveObservationRecon>[
        ...clean(days),
        rc('2027-01-28', 7, 5, ReconAction.unavailable),
      ];
      final LiveObservationReport today = at(
        '2027-01-28',
        18,
        runDays: days.take(3).toList(),
        recons: <LiveObservationRecon>[
          for (final LiveObservationRecon r in recons)
            if (r.runAtUtc.isBefore(_k('2027-01-28', 18))) r,
        ],
      );
      expect(today.observedTradingDays, 2);
      expect(today.promotionAvailable, isTrue);
      expect(
        today.promotionLabel,
        '$full\n01-28(오늘): 계좌 조회가 한 번 실패해 세지 않습니다. '
        '자정이 지나면 처음부터 다시 셉니다',
      );
      for (final (String day, int hour) in <(String, int)>[
        ('2027-01-29', 18),
        ('2027-01-31', 20),
        ('2027-02-01', 9),
      ]) {
        final LiveObservationReport next = at(
          day,
          hour,
          runDays: days,
          recons: recons,
        );
        expect(next.observedTradingDays, 1, reason: day);
        expect(next.promotionAvailable, isFalse, reason: day);
        expect(
          next.promotionLabel,
          '$short(1/2)\n01-28: 계좌 조회가 한 번 실패해 세지 않았습니다',
          reason: day,
        );
      }
    });

    test('까닭을 가른다 — 조회 실패 여러 번 · 어긋남 · 결론 모름 · 회차 실패 · 기록 없음(폰 꺼짐) · 대사 없음 · 회차 없음', () {
      String? lineOf({
        List<LiveObservationRecon> extra = const <LiveObservationRecon>[],
        bool run27 = true,
        bool recon27 = true,
        List<LiveObservationRun> badRuns = const <LiveObservationRun>[],
      }) {
        final LiveObservationReport r = at(
          '2027-01-28',
          18,
          runDays: <String>[
            '2027-01-26',
            if (run27) '2027-01-27',
            '2027-01-28',
          ],
          recons: <LiveObservationRecon>[
            ...clean(<String>[
              '2027-01-26',
              if (recon27) '2027-01-27',
              '2027-01-28',
            ]),
            ...extra,
          ],
          badRuns: badRuns,
        );
        expect(r.observedTradingDays, 1);
        expect(r.promotionLabel, startsWith('$short(1/2)\n01-27: '));
        return r.promotionLabel!.split('\n').last;
      }

      expect(
        lineOf(
          extra: <LiveObservationRecon>[
            rc('2027-01-27', 7, 5, ReconAction.unavailable),
            rc('2027-01-27', 15, 45, ReconAction.unavailable),
          ],
        ),
        '01-27: 계좌 조회가 2번 실패해 세지 않았습니다',
      );
      for (final ReconAction a in <ReconAction>[
        ReconAction.transient,
        ReconAction.blocked,
      ]) {
        expect(
          lineOf(
            extra: <LiveObservationRecon>[
              rc('2027-01-27', 7, 5, ReconAction.unavailable),
              rc('2027-01-27', 15, 45, a),
            ],
          ),
          '01-27: 장부와 계좌가 맞지 않은 적이 있어 세지 않았습니다',
        );
      }
      expect(
        lineOf(extra: <LiveObservationRecon>[rc('2027-01-27', 7, 5, null)]),
        '01-27: 계좌 확인이 정상으로 끝나지 않아 세지 않았습니다',
      );
      expect(
        lineOf(run27: false, badRuns: _runs(<String>['2027-01-27'], ok: false)),
        '01-27: 09:10 주문 작업이 정상으로 끝나지 않아 세지 않았습니다',
      );
      expect(
        lineOf(run27: false, recon27: false),
        '01-27: 기록이 없어 세지 않았습니다(폰이 꺼져 있었거나 앱이 실행되지 않았습니다)',
      );
      expect(lineOf(recon27: false), '01-27: 계좌 확인 기록이 없어 세지 않았습니다');
      expect(lineOf(run27: false), '01-27: 09:10 주문 작업 기록이 없어 세지 않았습니다');
    });

    test('말하지 않는 때 — 확정한 날 · 아직 안 돈 오늘 · 다 채운 뒤의 옛날 · 다른 까닭으로 막힌 때', () {
      // 확정한 날(01-25 13:00 — 그날 09:10 은 확정 앞)과 아직 회차가 없는 오늘은 빠진 날이 아니다.
      expect(
        at(
          '2027-01-27',
          8,
          runDays: <String>['2027-01-26'],
          recons: clean(<String>['2027-01-26']),
        ).promotionLabel,
        '$short(1/2)',
      );
      // 오늘 회차가 실패해도(다시 돌 수 있다) 오늘은 말하지 않는다.
      expect(
        at(
          '2027-01-27',
          10,
          runDays: <String>['2027-01-26'],
          recons: clean(<String>['2027-01-26']),
          badRuns: _runs(<String>['2027-01-27'], ok: false),
        ).promotionLabel,
        '$short(1/2)',
      );
      // 01-26 에 빠졌지만 그 뒤 이틀을 채웠다 — 옛날 일은 말하지 않는다.
      final List<LiveObservationRecon> old = <LiveObservationRecon>[
        rc('2027-01-26', 7, 5, ReconAction.unavailable),
        ...clean(<String>['2027-01-26', '2027-01-27', '2027-01-28']),
      ];
      const List<String> three = <String>[
        '2027-01-26',
        '2027-01-27',
        '2027-01-28',
      ];
      expect(
        at('2027-01-28', 18, runDays: three, recons: old).promotionLabel,
        full,
      );
      // 킬스위치로 막힌 때는 그 까닭만 말한다.
      expect(
        _judge(
          _facts(
            since: since,
            asOf: _k('2027-01-27', 18),
            runs: _runs(three.take(2)),
            recons: old,
            kill: true,
          ),
        ).promotionLabel,
        '실제 주문을 켤 수 없습니다. 킬스위치가 켜져 있습니다.',
      );
    });

    test('🔴 판정 숫자는 결론 글자와 무관하다 — 결론을 주든 안 주든 같은 일수 · 같은 막힘', () {
      const List<String> days = <String>[
        '2027-01-26',
        '2027-01-27',
        '2027-01-28',
        '2027-01-29',
      ];
      final List<LiveObservationRecon> withAction = <LiveObservationRecon>[
        ...clean(days),
        rc('2027-01-26', 7, 5, ReconAction.unavailable),
        rc('2027-01-28', 15, 45, ReconAction.transient),
      ];
      final List<LiveObservationRecon> bare = <LiveObservationRecon>[
        for (final LiveObservationRecon r in withAction)
          LiveObservationRecon(r.runAtUtc, matched: r.matched),
      ];
      for (final (String day, int hour) in <(String, int)>[
        ('2027-01-26', 18),
        ('2027-01-27', 18),
        ('2027-01-28', 9),
        ('2027-01-28', 18),
        ('2027-01-29', 18),
        ('2027-01-30', 12),
        ('2027-02-01', 9),
      ]) {
        final List<String> runDays = <String>[
          for (final String d in days)
            if (!_k(d, 9, 10).isAfter(_k(day, hour))) d,
        ];
        List<LiveObservationRecon> seen(List<LiveObservationRecon> all) =>
            <LiveObservationRecon>[
              for (final LiveObservationRecon r in all)
                if (!r.runAtUtc.isAfter(_k(day, hour))) r,
            ];
        final LiveObservationReport a = at(
          day,
          hour,
          runDays: runDays,
          recons: seen(withAction),
        );
        final LiveObservationReport b = at(
          day,
          hour,
          runDays: runDays,
          recons: seen(bare),
        );
        final String why = '$day $hour시';
        expect(a.observedTradingDays, b.observedTradingDays, reason: why);
        expect(a.block, b.block, reason: why);
        expect(a.promotionAvailable, b.promotionAvailable, reason: why);
        expect(a.vm!.progressText, b.vm!.progressText, reason: why);
        expect(a.vm!.stateLabel, b.vm!.stateLabel, reason: why);
        expect(
          a.observedTradingDays,
          cleanTradingDayStreakOf(
            runs: _runs(runDays),
            recons: seen(bare),
            sinceUtc: since,
            asOfUtc: _k(day, hour),
            kr: _kr,
          ),
          reason: why,
        );
      }
    });
  });

  test('달력 범위 끝 날(2027-12-30) — 다음 세션을 묻지 않고 답한다 · 마감 날짜 없음 문구', () {
    const List<String> days = <String>['2027-12-29', '2027-12-30'];
    final LiveObservationReport r = _judge(
      _facts(
        since: _k('2027-12-28', 16),
        asOf: _k('2027-12-30', 18),
        runs: _runs(days),
        recons: _recons(days),
      ),
    );
    expect(r.observedTradingDays, 2);
    expect(r.vm!.stateLabel, '실전 관찰 중');
  });
}
