// 모의 첫 달 이어 돌리기(설계 13 §8 R379) — 개시 12-29 → 월말 세션 12-30 → 휴장 12-31 · 01-01 → 첫 계획 · 첫 주문 01-04 →
// 다음 날 대사 01-05 를 **한 원장에서 날짜를 이어** 돌린다.
//
// 재료: 실물 SQLite 원장(임시 폴더) · 앱의 진짜 엔진 · 잡 실행기 · 알람 계획 · 개시 창구 · 시드 묶음. 가짜 = 시계 · 시세 · 매크로
// (날짜로만 정해지는 연습 값) · 바깥 망 0.
//
// 🔴 못 보는 것 — 실제 KIS · FRED 응답의 꼴과 시각, 실기기의 알람 · 절전, Supabase · healthchecks · 파일 백업.

import 'dart:convert';
import 'dart:math' show Random;

import 'package:app_operator_android/app/operator_command_api.dart';
import 'package:app_operator_android/app/operator_pledge.dart'
    show OperatorSafetyActions;
import 'package:app_operator_android/app/operator_rule_change.dart'
    show OperatorRuleChangeGateRepository;
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_settings_actions.dart';
import 'package:app_operator_android/engine/data_job_runners.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/job_runners.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operations_loader.dart';
import 'package:app_operator_android/engine/operator_engine.dart';
import 'package:app_operator_android/engine/seed_loader.dart';
import 'package:app_operator_android/platform/engine_host.dart'
    show alarmPlanFor;
import 'package:app_operator_android/platform/human_inputs_loader.dart';
import 'package:app_operator_android/secret/secret_handoff.dart';
import 'package:broker_gateway/broker_gateway.dart'
    show KisCredentials, KisPrice;
import 'package:core_engine/core_engine.dart'
    show
        DailyQuoteFeed,
        ExchangeCalendar,
        Market,
        OperationsConfig,
        PriceAdjust,
        PingStatus,
        QuoteBar,
        QuoteFeedDown,
        QuoteFetch,
        QuoteKind,
        RuleChangeGateTexts,
        TrustedClock,
        frozenExchangeCalendar,
        kRuleChangeCooling,
        p0sRegimeConfigHash;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show FredClient, OfrClient, P0sHumanDecision;
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;
import 'package:sqlite3/sqlite3.dart' show Row;
import 'package:trading_runtime/trading_runtime.dart'
    show FgsStatus, JobCalendars, JobRun, JobStatus;

import 'support.dart';

const String _dev = '3f2b8c1e-9a4d-4b6f-8e2a-1c5d7f9b0a3e';

/// 기기 시계 = 서버 시각(시각 확인이 된 폰).
class _Trusted implements TrustedClock {
  _Trusted(this.clock);
  final Clock clock;
  @override
  DateTime? trustedNowUtc() => clock.nowUtc();
}

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);
DateTime _day(String iso) => DateTime.parse('${iso}T00:00:00Z');

/// [from] ~ [to](둘 다 포함) 날마다.
Iterable<DateTime> _days(DateTime from, DateTime to) =>
    Iterable<DateTime>.generate(
      to.isBefore(from) ? 0 : to.difference(from).inDays + 1,
      (int i) => from.add(Duration(days: i)),
    );

/// 시드 끝(금) — 연습 시세의 기준일.
const String _anchor = '2026-08-14';

/// 연습 시세 — 날짜만으로 정해지는 값 · 바깥 망 0 · 가짜 시계가 가리키는 때까지 나온 것만 준다.
class _Market implements DailyQuoteFeed {
  _Market(this._clock);

  final Clock _clock;

  /// 시세 창구 장애 — 참이면 그 시장 일봉을 못 준다(KST 시각 · 시장).
  bool Function(DateTime kst, Market market) down = (_, _) => false;

  final Map<String, ExchangeCalendar> _cal = <String, ExchangeCalendar>{
    'KR': frozenExchangeCalendar(Market.kr),
    'US': frozenExchangeCalendar(Market.us),
  };

  static const Map<String, double> _base = <String, double>{
    '^GSPC': 7785.76,
    'SPY': 776.34,
    'RSP': 222.77,
    'KQ11': 864.65,
  };
  static const Map<String, double> _krBase = <String, double>{
    '133690': 150000,
    '411060': 25000,
    '0085P0': 10000,
    '214980': 110000,
    '229200': 15000,
  };

  double closeOf(String symbol, String day) {
    final int n = _day(day).difference(_day(_anchor)).inDays;
    final double wave = ((n * 37) % 11 - 5) / 1000;
    final double f = (1 + 0.0004 * n) * (1 + wave);
    final double? kr = _krBase[symbol];
    if (kr != null) return ((kr * f) / 5).roundToDouble() * 5;
    final double? b = _base[symbol];
    if (b == null) throw ArgumentError.value(symbol, 'symbol', '연습 시세 없음');
    return (b * f * 100).roundToDouble() / 100;
  }

  DateTime get _kst => _clock.nowUtc().add(const Duration(hours: 9));

  @override
  MarketDataSource get source => MarketDataSource.kis;

  @override
  Future<QuoteFetch> daily({
    required Market market,
    required String symbol,
    required QuoteKind kind,
    PriceAdjust adjust = PriceAdjust.raw,
    required String from,
    required String to,
  }) async {
    if (down(_kst, market)) {
      throw const QuoteFeedDown('연습 — 시세 창구 장애', attempts: 3);
    }
    final ExchangeCalendar cal = _cal[market.code]!;
    // 장이 끝난 봉만(KR 15:30 · US 다음 날 06:00 KST).
    bool closed(DateTime d) => !_kst.isBefore(
      market == Market.kr
          ? DateTime.utc(d.year, d.month, d.day, 15, 30)
          : DateTime.utc(d.year, d.month, d.day + 1, 6),
    );
    QuoteBar barOf(String day) {
      final double c = closeOf(symbol, day);
      return QuoteBar(
        date: day,
        open: c,
        high: c * 1.01,
        low: c * 0.99,
        close: c,
        volume: 1000000,
      );
    }

    final List<QuoteBar> bars = _days(_day(from), _day(to))
        .where((DateTime d) => cal.isSession(TradeDate(_iso(d))) && closed(d))
        .map((DateTime d) => barOf(_iso(d)))
        .toList();
    return QuoteFetch(
      bars: bars,
      pageBodies: <String>['$symbol $from $to ${bars.length}'],
      attempts: 1,
    );
  }

  Future<KisPrice> price(String code) async {
    final String today = _iso(_kst);
    final double c = closeOf(code, today);
    Decimal won(double v) => Decimal.fromInt((v / 5).round() * 5);
    return KisPrice(
      price: c,
      basePrice: won(c),
      tickSize: Decimal.fromInt(5),
      upperLimit: won(c * 1.3),
      lowerLimit: won(c * 0.7),
      halted: false,
    );
  }

  /// FRED CSV · OFR CSV(그 밖의 주소 = 404).
  late final http.Client net = MockClient(
    (http.Request r) async => switch (r.url.host) {
      'fred.stlouisfed.org' => http.Response(
        _fred(
          r.url.queryParameters['id']!,
          _day(r.url.queryParameters['cosd']!),
        ),
        200,
      ),
      'www.financialresearch.gov' => http.Response(_ofr(), 200),
      _ => http.Response('', 404),
    },
  );

  // 계열마다 (관측하는 날인가 · 발표까지 며칠 · 값) — 발표된 관측만 준다.
  String _fred(String id, DateTime from) {
    final (bool Function(DateTime) observed, int lag, double v) = switch (id) {
      'NFCI' => ((DateTime d) => d.weekday == DateTime.friday, 5, -0.55),
      'CFNAIMA3' => ((DateTime d) => d.day == 1, 55, -0.05),
      'SAHMREALTIME' => ((DateTime d) => d.day == 1, 35, 0.0),
      'T10Y3M' => (_weekday, 1, 0.83),
      'VIXCLS' => (_weekday, 1, 14.5),
      'VXVCLS' => (_weekday, 1, 18.5),
      _ => throw ArgumentError.value(id),
    };
    return <String>[
      'observation_date,$id',
      ..._days(from, _kst)
          .where(observed)
          .where(
            (DateTime d) =>
                !_kst.isBefore(d.add(Duration(days: lag, hours: 7))),
          )
          .map((DateTime d) => '${_iso(d)},$v'),
      '',
    ].join('\n');
  }

  // 이틀 늦게 나온다.
  String _ofr() => <String>[
    'date,OFR FSI,Credit',
    ..._days(
      _day('2026-08-01'),
      _kst.subtract(const Duration(days: 2)),
    ).where(_weekday).map((DateTime d) => '${_iso(d)},-2.7,-1.1'),
    '',
  ].join('\n');

  static bool _weekday(DateTime d) => d.weekday <= DateTime.friday;

  JobParts parts({bool fillsDown = false}) => JobParts(
    quoteFeed: (RunMode m) async =>
        fillsDown ? throw StateError('연습 — 체결 조회 장애') : this,
    priceFetch: (RunMode m) async => price,
    fred: FredClient(net, sleep: (Duration _) async {}),
    ofr: OfrClient(net, sleep: (Duration _) async {}),
    regimeConfigHash: p0sRegimeConfigHash(),
  );
}

/// 돌아간 회차 하나.
typedef _Ran = ({DateTime at, String job, JobRun<Object?> run});

/// 운영 폰 하나 — 원장 · 엔진 · 알람을 앱과 같은 부품으로 잇는다.
class _Phone {
  _Phone(this.operations, this.human, DateTime start)
    : clock = FakeClock(start) {
    files = openFiles(tempLedgerDir(), clock);
    addTearDown(files.close);
    final _Trusted trusted = _Trusted(clock);
    market = _Market(clock);
    rt = OperatorRuntime(
      files: files,
      clock: clock,
      deviceId: _dev,
      trusted: trusted,
      humanDecision: human,
    );
    engine = OperatorEngine(
      openFiles: () => rt.files,
      calendars: cals,
      heartbeat: heart,
      clock: clock,
      bootInputs: BootInputs(trusted: trusted, deviceId: _dev),
      operations: operations,
      runners: (JobContext c) => <String, JobRunner>{
        ...composeJobRunners(c, parts: market.parts()),
        // 마감 체결 조회만 죽은 저녁(R404) — 시세 수집은 된다.
        if (closeDown(clock.now.add(const Duration(hours: 9))))
          'kr_order_close': composeJobRunners(
            c,
            parts: market.parts(fillsDown: true),
          )['kr_order_close']!,
      },
      seed: () => loadSeedAssets(rootBundle),
      fgs: (FgsStatus s) async => shown.add((clock.now, s)),
    );
    rt.attachWake(() => _pending = wake());
  }

  final OperationsConfig operations;
  final P0sHumanDecision human;
  final FakeClock clock;
  late final LedgerFiles files;
  late final _Market market;
  late final OperatorRuntime rt;
  late final OperatorEngine engine;
  final JobCalendars cals = calendars();
  final RecordingHeartbeat heart = RecordingHeartbeat();
  final List<(DateTime, FgsStatus)> shown = <(DateTime, FgsStatus)>[];
  final List<_Ran> ran = <_Ran>[];
  Future<void>? _pending;

  /// 🆕 R404 — 참인 동안(KST) 마감 체결 조회가 던진다.
  bool Function(DateTime kst) closeDown = (_) => false;

  /// 깨어남 하나(앱의 `OperatorHost` 가 하는 순서 — 엔진 → 화면 되비침).
  Future<void> wake() async {
    final EngineWakeReport r = await engine.wake();
    rt.onWake(r);
    for (int i = 0; i < r.runs.length; i++) {
      ran.add((at: clock.now, job: r.plan!.runNow[i].spec.job, run: r.runs[i]));
    }
  }

  /// 앱이 거는 알람 차례 그대로 [end] 까지 — 알람 5초 뒤에 깨어난다.
  Future<void> alarmsUntil(DateTime end) async {
    DateTime next() =>
        alarmPlanFor(nowUtc: clock.now, calendars: cals).items.first.atUtc;
    for (DateTime at = next(); !at.isAfter(end); at = next()) {
      clock.now = at.add(const Duration(seconds: 5));
      await wake();
    }
    clock.now = end;
  }

  /// 폰이 [back] 까지 꺼져 있다가 켜진다.
  Future<void> offUntil(DateTime back) async {
    clock.now = back;
    await wake();
  }

  /// 온보딩의 모의 개시 — 화면이 부르는 창구 셋(운영 방식 → 가상 초기금 1천만 원 → 시작).
  Future<void> open() async {
    final OperatorSettingsActions acts = OperatorSettingsActions(
      secrets: SecretHandoff(),
      vault: MemorySecretVault(),
      clientOf: (KisCredentials c) => throw UnimplementedError(),
      clock: clock,
      sim: files.sim,
      wake: rt.wakeNow,
    );
    await acts.run(
      SettingsActionId.onboardingOperatingModeSelect,
      args: <String, String>{'operating_mode': 'AUTO_TRADE'},
    );
    final CommandReceipt opened = await OperatorCommandApi(rt)
        .submitSelfReportBalance(
          const SelfReportSubmission(
            purpose: SelfReportPurpose.simOpening,
            input: SelfReportInput(cashKrwText: '10,000,000'),
            declaredComplete: true,
          ),
        );
    expect(opened.state, CommandState.executed, reason: opened.stateLabel);
    await _pending;
    final ActionResult done = await acts.run(
      SettingsActionId.onboardingDryRunStart,
    );
    expect(done.level, UiLevel.ok, reason: done.headline);
    await _pending;
  }

  List<Row> q(String sql) => files.sim.select(sql).toList();

  int count(String table) =>
      q('SELECT COUNT(*) AS n FROM $table').single['n']! as int;

  /// 날(KST)마다 돌아간 잡 — `+` 성공 · `-` 휴장이라 본체 0 · `!` 실패.
  Map<String, String> journal() {
    final Map<String, List<String>> out = <String, List<String>>{};
    for (final _Ran r in ran) {
      final String day = _iso(r.at.add(const Duration(hours: 9))).substring(5);
      final String mark = switch (r.run.status) {
        JobStatus.success => '+',
        JobStatus.holiday => '-',
        JobStatus.failed => '!',
      };
      (out[day] ??= <String>[]).add('${r.job}$mark');
    }
    return <String, String>{
      for (final MapEntry<String, List<String>> e in out.entries)
        e.key: e.value.join(' '),
    };
  }

  /// [job] 의 [session] 회차들.
  List<JobRun<Object?>> runsOf(String job, String session) => ran
      .where((_Ran r) => r.job == job && r.run.sessionDay.yyyyMmDd == session)
      .map((_Ran r) => r.run)
      .toList();

  /// 낸 주문 — «날 계좌 전략 종목 방향 수량 상태».
  List<String> orders() => <String>[
    for (final Row r in q(
      'SELECT trade_date, account, strategy_id, symbol, side, quantity, status '
      'FROM order_intents ORDER BY account, strategy_id, symbol',
    ))
      r.values.join(' '),
  ];

  /// [orders] 가운데 거부되지 않은 것(브로커까지 간 것).
  List<String> sent() =>
      orders().where((String o) => !o.endsWith(' REJECTED')).toList();

  /// 계획 id → 계획이 사고팔 대상(«결정 전략 종목 방향»).
  Map<String, Set<String>> plans() => <String, Set<String>>{
    for (final Row r in q('SELECT plan_id, outputs FROM plan_snapshot'))
      r['plan_id']! as String: _rowsOf(_outputs(r), 'targets')
          .map(
            (Map<String, Object?> t) =>
                '${t['logical_decision_id']} ${t['strategy_id']} ${t['symbol']} ${t['side']}',
          )
          .toSet(),
  };

  Map<String, Object?> _outputs(Row r) =>
      jsonDecode(r['outputs']! as String) as Map<String, Object?>;

  /// 계획 출력의 표 [key](대상 · 비중).
  List<Map<String, Object?>> _rowsOf(Map<String, Object?> out, String key) =>
      (out[key]! as List<Object?>).cast<Map<String, Object?>>();

  /// 알림함 — «KST 날 코드».
  List<String> alerts() => <String>[
    for (final Row r in q(
      'SELECT raised_at, code FROM alert_event ORDER BY raised_at',
    ))
      '${_iso(DateTime.parse(r['raised_at']! as String).add(const Duration(hours: 9)))} ${r['code']}',
  ];
}

/// 🔴 첫 주문 넷(연습 시세 01-04: 0085P0 10,520 · 411060 26,300 · 133690 157,785 → 지정가 10,570 · 26,430 · 158,570).
///
/// 계좌 = 일반 380만(C) · 연금 420만(B) · ISA 200만(A — 계절이 아니라 대기). 첫 달 B = 42% ÷ 6 = 70만(8 : 2).
/// * B 133690 = 56만 ÷ 158,570 = 3 · B 411060 = 14만 ÷ 26,430 = 5.
/// * C 0085P0 604.5만 · 411060 80만을 사고 싶지만 일반 계좌는 380만 → 비례로 줄여 317 · 16, 남은 돈으로
///   채권 두 주를 더 담아 319 · 16(319 × 10,570 + 16 × 26,430 = 3,794,710 · R417).
const List<String> _firstOrders = <String>[
  '2027-01-04 general P0S_C 0085P0 BUY 319 FILLED',
  '2027-01-04 general P0S_C 411060 BUY 16 FILLED',
  '2027-01-04 pension P0S_B 133690 BUY 3 FILLED',
  '2027-01-04 pension P0S_B 411060 BUY 5 FILLED',
];

/// 온전한 첫 계획의 대상 넷 — 하나라도 빠지면 부분 계획이다.
const Set<String> _wholePlan = <String>{
  'B-SMA-2026-12-30 P0S_B 133690 BUY',
  'B-SMA-2026-12-30 P0S_B 411060 BUY',
  'C-REBAL-2026-12-30 P0S_C 0085P0 BUY',
  'C-REBAL-2026-12-30 P0S_C 411060 BUY',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late OperationsConfig ops;
  late P0sHumanDecision human;
  setUpAll(() async {
    ops = await loadOperationsConfig(rootBundle);
    human = await loadP0sHumanDecision(rootBundle);
  });
  tearDownAll(deleteTempDirs);

  /// [at] 에 개시한 폰(기본 = 12-29 08:40 — 09:10 주문 잡 앞).
  Future<_Phone> opened([DateTime? at]) async {
    final _Phone p = _Phone(ops, human, at ?? kst(2026, 12, 29, 8, 40));
    await p.open();
    return p;
  }

  test('🔴 개시 12-29 08:40 → 월말 12-30 → 첫 계획 · 첫 주문 01-04 → 대사 01-05', () async {
    final _Phone p = await opened();
    await p.alarmsUntil(kst(2027, 1, 5, 21, 0));

    // ① 날마다 잡 — 실패 0 · 휴장은 본체 0 · 미국 시세는 한국 휴장에도 받는다(세션 = 앞 날).
    const String close = 'kr_order_close+ daily_data+ daily_signal+';
    const String closed =
        'seasonal_a- kr_order- kr_order_close- daily_data- daily_signal- equity_snapshot-';
    expect(p.journal(), <String, String>{
      '12-29': 'kr_order+ $close equity_snapshot+',
      '12-30':
          'daily_reconcile+ us_data+ seasonal_a+ kr_order+ $close equity_snapshot+',
      '12-31': 'daily_reconcile- us_data+ $closed',
      '01-01': 'daily_reconcile- us_data+ $closed',
      '01-02': 'us_data-',
      '01-04':
          'daily_reconcile+ monthly_rebalance+ seasonal_a+ kr_order+ $close equity_snapshot+',
      '01-05':
          'daily_reconcile+ us_data+ seasonal_a+ kr_order+ $close equity_snapshot+',
    });
    expect(
      p.heart.pings.where((Ping x) => x.status == PingStatus.fail),
      isEmpty,
    );
    // 잡이 도는 시각 — 월말 계획이 그날 주문보다 앞.
    DateTime ranAt(String job, String session) => p.ran
        .singleWhere(
          (_Ran r) => r.job == job && r.run.sessionDay.yyyyMmDd == session,
        )
        .at;
    const Duration late = Duration(seconds: 5);
    expect(
      ranAt('monthly_rebalance', '2026-12-30'),
      kst(2027, 1, 4, 8, 0).add(late),
    );
    expect(ranAt('kr_order', '2027-01-04'), kst(2027, 1, 4, 9, 10).add(late));

    // ② 계획 1건 — 판정 12-30 · 집행 01-04 · 배분 = A 0 · B 7%(42% ÷ 6) · 나머지 C.
    expect(p.plans(), <String, Set<String>>{'REBAL-2026-12-30': _wholePlan});
    final Row plan = p.q('SELECT * FROM plan_snapshot').single;
    expect(plan['as_of_trade_date'], '2026-12-30');
    final Map<String, Object?> out = p._outputs(plan);
    expect((out['execution_day'], out['month_index']), ('2027-01-04', 1));
    expect(
      <String, double>{
        for (final Map<String, Object?> w in p._rowsOf(out, 'weights_after'))
          w['sleeve']! as String: (w['weight']! as num).toDouble(),
      },
      <String, Matcher>{
        'A': closeTo(0, 1e-9),
        'B': closeTo(0.07, 1e-9),
        'C': closeTo(0.93, 1e-9),
        'POT': closeTo(0, 1e-9),
      },
    );
    // 대상 금액(원) — B 70만의 8 : 2 · C 930만의 65% · 금은 총액의 8% 까지.
    expect(
      p._rowsOf(out, 'targets').map((Map<String, Object?> t) {
        final Map<String, Object?> sizing =
            t['sizing']! as Map<String, Object?>;
        return double.parse(sizing['krw']! as String).round();
      }),
      <int>[560000, 140000, 6045000, 800000],
    );
    expect(p.q('SELECT state FROM planned_work').single['state'], 'DONE');

    // ③ 주문 = 그 계획의 대상 넷 · 01-04 한 번뿐(01-05 새 주문 0) · 전부 체결 · 현금을 넘지 않는다.
    expect(p.orders(), _firstOrders);
    expect(
      <String>{
        for (final Row r in p.q(
          'SELECT decision_id, strategy_id, symbol, side FROM order_intents',
        ))
          r.values.join(' '),
      },
      <String>{
        for (final String t in _wholePlan)
          t.replaceFirst('2026-12-30', '2026-12-30@2027-01-04'),
      },
    );
    expect(p.count('executions'), 4);

    // ④ 대사 — 주문 다음 날까지 전부 맞음(아침 대사 + 주문 앞 대사).
    final List<Row> recon = p.q(
      'SELECT run_at, matched FROM reconciliation_log ORDER BY run_at',
    );
    expect(recon.map((Row r) => r['matched']), everyElement(1));
    expect(
      DateTime.parse(recon.last['run_at']! as String),
      kst(2027, 1, 5, 9, 10).add(const Duration(seconds: 5)),
    );

    // ⑤ 평가 — 거래일마다 1행 · 개시 1천만 원 · 주문 뒤 보유가 선다.
    final List<Row> equity = p.q(
      'SELECT trade_date, total_equity, positions_value, breaker_level FROM equity_snapshot ORDER BY trade_date',
    );
    expect(equity.map((Row r) => r['trade_date']), <String>[
      '2026-12-29',
      '2026-12-30',
      '2027-01-04',
      '2027-01-05',
    ]);
    expect(equity.first['total_equity'], 10000000);
    expect(equity[2]['positions_value'], 319 * 10520 + 21 * 26300 + 3 * 157785);
    expect(equity.map((Row r) => r['breaker_level']), everyElement('NORMAL'));

    // ⑥ 안전 플래그 · 재개 회차 · 결측 0 · 상시 알림은 깨어날 때마다 «정상».
    expect(
      <int>[
        for (final String t in <String>[
          'trading_block',
          'resume_run',
          'data_gap',
        ])
          p.count(t),
      ],
      <int>[0, 0, 0],
    );
    expect(p.shown, isNotEmpty);
    expect(
      p.shown.map(((DateTime, FgsStatus) s) => s.$2.level).toSet(),
      <UiLevel>{UiLevel.ok},
    );
    // 알림 2건뿐 — 첫날 방어 자산 하한(전부 현금이라 첫 계획 전까지 한 번 · 설계대로) · 12월 월간 리포트.
    expect(p.alerts(), <String>[
      '2026-12-29 DEFENSIVE_FLOOR_BREACHED',
      '2027-01-04 MONTHLY_REPORT_PUBLISHED',
    ]);
  }, timeout: Timeout.none);

  for (final (String name, DateTime at) in <(String, DateTime)>[
    ('장 마감 뒤 16:30', kst(2026, 12, 29, 16, 30)),
    ('밤 22:00(그날 저녁 잡이 다 지난 뒤)', kst(2026, 12, 29, 22, 0)),
  ]) {
    test('개시가 12-29 $name 이어도 첫 계획 · 첫 주문이 같다', () async {
      final _Phone p = await opened(at);
      await p.alarmsUntil(kst(2027, 1, 5, 9, 11));
      expect(p.plans(), <String, Set<String>>{'REBAL-2026-12-30': _wholePlan});
      expect(p.orders(), _firstOrders);
      expect(p.journal().values.join(' '), isNot(contains('!')));
      expect(p.count('trading_block'), 0);
    }, timeout: Timeout.none);
  }

  test('🔴 첫 승인 요청(M5-9) — 개시 직후 같은 원장에서 낼 수 있고 · 첫 주문을 막지 않는다', () async {
    final _Phone p = await opened();
    final DateTime asked = kst(2026, 12, 29, 9, 0);
    p.clock.now = asked;
    final OperatorRuleChangeGateRepository gate =
        OperatorRuleChangeGateRepository(p.rt);
    final RuleChangeGateVm before = await gate.watchGate().first;
    expect(before.headline, RuleChangeGateTexts.headlineFirst);
    final SafetyActionResult r =
        await OperatorSafetyActions(
          p.rt,
          random: Random(7),
        ).runRuleChangeRequest(
          RuleChangeRequestSubmission(
            candidateId: before.candidates.single.candidateId,
            reason: '첫 승인',
            rollbackMethod: '이전 설정으로',
            rationaleBefore: '모의 시작',
            expectedOutcome: '실전 기동 조건',
            ruleCited: '03 §6-4',
          ),
        );
    expect((r.level, r.reasonCode), (UiLevel.ok, null), reason: r.headline);

    // 냉각 시작 = 요청한 때 → 30일 뒤 01-28 09:00(실전 커밋 마감 01-28 09:10 앞).
    final Row row = p.q('SELECT * FROM rule_change_request').single;
    expect(
      DateTime.parse(row['requested_at']! as String).add(kRuleChangeCooling),
      kst(2027, 1, 28, 9, 0),
    );
    expect(row['config_hash_after'], before.candidates.single.candidateId);

    // 요청이 걸린 채로 월말 · 첫 주문 · 다음 날 아침까지 그대로 간다.
    await p.alarmsUntil(kst(2027, 1, 5, 9, 11));
    expect(p.orders(), _firstOrders);
    expect(p.count('trading_block'), 0);
    final RuleChangeQueueRow queued =
        (await gate.watchGate().first).rows.single;
    expect(queued.stateLabel, RuleChangeGateTexts.stateCooling);
  }, timeout: Timeout.none);

  group('12-30 을 놓친 폰 — 재개 가드(R77)', () {
    test('🔴 12-31 10:00 에 켜지면 놓친 저녁 잡을 이어 돌리고 첫 주문이 평소와 같다', () async {
      final _Phone p = await opened();
      await p.alarmsUntil(kst(2026, 12, 29, 21, 0));
      await p.offUntil(kst(2026, 12, 31, 10, 0));
      await p.alarmsUntil(kst(2027, 1, 5, 9, 11));
      // 켜자마자 전날 저녁 몫 셋(평가 잡은 그날 안에만 — 소급 0).
      expect(
        p.journal()['12-31'],
        startsWith('daily_data+ daily_signal+ us_data+ '),
      );
      expect(p.journal().values.join(' '), isNot(contains('!')));
      // 원 계획은 01-04 에 다시 판정한 child 로 갈음되고 주문은 한 벌만 나간다.
      expect(p.plans().keys, <String>[
        'REBAL-2026-12-30',
        'REBAL-2026-12-30#RESUME-2027-01-04',
      ]);
      expect(p.orders(), _firstOrders);
      expect(p.count('executions'), 4);
      // 재개 플래그는 스스로 풀렸다.
      expect(
        p
            .q('SELECT flag_id, cleared_by FROM trading_block')
            .map((Row r) => r.values),
        everyElement(<Object?>['RESUME_INCOMPLETE', 'auto:RESUME']),
      );
      // 재개 결과가 알림함에 있다(R383 · 미결 483 ⓑ) — 다시 판정한 날 한 번 · 놓친 12-30 평가는 소급하지 않는다.
      expect(p.q("SELECT 1 FROM resume_run WHERE phase = 'R8'"), isNotEmpty);
      expect(
        p.alerts().where((String a) => a.contains('RESUME')),
        unorderedEquals(<String>[
          '2027-01-04 ${AlertCodes.resumeCompleted}',
          '2027-01-04 ${AlertCodes.resumeDataGap}',
        ]),
      );
    }, timeout: Timeout.none);

    test('🔴 01-04 아침에야 켜져도 월말 계획이 빈 시세를 먼저 받아 첫 주문이 평소와 같다(미결 481)', () async {
      final _Phone p = await opened();
      await p.alarmsUntil(kst(2026, 12, 29, 21, 0));
      await p.offUntil(kst(2027, 1, 4, 6, 30));
      await p.alarmsUntil(kst(2027, 1, 5, 9, 11));
      // 꺼진 사이 회차는 다 놓쳤다(12-30 저녁 · 12-31 미국) — 계획이 스스로 받는다.
      expect(p.runsOf('daily_data', '2026-12-30'), isEmpty);
      expect(p.runsOf('us_data', '2026-12-31'), isEmpty);
      // 08:00 원 계획이 온전하고 → 09:10 재개 재판정 child 가 갈음한다(R77 · 위 시험과 같다).
      expect(p.plans()['REBAL-2026-12-30'], _wholePlan);
      expect(p.plans().keys, <String>[
        'REBAL-2026-12-30',
        'REBAL-2026-12-30#RESUME-2027-01-04',
      ]);
      expect(p.orders(), _firstOrders);
      expect(p.journal().values.join(' '), isNot(contains('!')));
      expect(
        p.q("SELECT 1 FROM alert_event WHERE code = 'DATA_SOURCE_DOWN'"),
        isEmpty,
      );
    }, timeout: Timeout.none);
  });

  group('월말 한국 종가가 빈 채로 첫 계획 — 부분 계획 금지(R23 D4 · 미결 482)', () {
    test(
      '🔴 폰이 12-30 18:00 ~ 12-31 19:00 꺼져도 계획 앞에 받아 대상 넷이 다 선다 · 재개 재판정도 같다',
      () async {
        final _Phone p = await opened();
        await p.alarmsUntil(kst(2026, 12, 30, 18, 0));
        await p.offUntil(kst(2026, 12, 31, 19, 0));
        await p.alarmsUntil(kst(2027, 1, 4, 8, 30));
        expect(p.runsOf('daily_data', '2026-12-30'), isEmpty);
        expect(p.plans(), <String, Set<String>>{
          'REBAL-2026-12-30': _wholePlan,
        });
        // 재개 재판정(09:10)이 볼 종가를 하나 비운다 → 그 앞에도 먼저 받는다.
        p.files.sim.execute(
          "DELETE FROM daily_prices WHERE symbol = '411060' AND trade_date = '2026-12-30'",
        );
        await p.alarmsUntil(kst(2027, 1, 4, 15, 46));
        expect(p.plans().keys, <String>[
          'REBAL-2026-12-30',
          'REBAL-2026-12-30#RESUME-2027-01-04',
        ]);
        expect(p.orders(), _firstOrders);
      },
      timeout: Timeout.none,
    );

    test('🔴 폰이 켜져 있고 12-30 18:30 시세가 한 번 실패해도 첫 주문이 평소와 같다', () async {
      final _Phone p = await opened();
      p.market.down = (DateTime k, Market m) =>
          m == Market.kr && _iso(k) == '2026-12-30' && k.hour == 18;
      await p.alarmsUntil(kst(2027, 1, 4, 15, 46));
      // 수집 실패는 잡을 실패시키지 않는다(설계) — P1 알림은 그날 저녁에 뜬다.
      final JobRun<Object?> run = p.runsOf('daily_data', '2026-12-30').single;
      expect(run.status, JobStatus.success);
      expect(run.alerts, <String>{AlertCodes.dataSourceDown});
      expect(p.plans(), <String, Set<String>>{'REBAL-2026-12-30': _wholePlan});
      expect(p.orders(), _firstOrders);
    }, timeout: Timeout.none);

    test('🔴 01-04 08:00 에도 시세가 죽어 있으면 부분 계획 대신 실패 + P1 알림 → 09:10 에 살아나면 계획 · 주문이 그날 선다', () async {
      final _Phone p = await opened();
      p.market.down = (DateTime k, Market m) =>
          m == Market.kr &&
          k.isAfter(DateTime.utc(2026, 12, 30, 18)) &&
          k.isBefore(DateTime.utc(2027, 1, 4, 9));
      await p.alarmsUntil(kst(2027, 1, 4, 8, 30));
      expect(p.plans(), isEmpty);
      expect(
        p.runsOf('monthly_rebalance', '2026-12-30').single.status,
        JobStatus.failed,
      );
      expect(p.alerts(), contains('2027-01-04 DATA_SOURCE_DOWN'));
      await p.alarmsUntil(kst(2027, 1, 4, 15, 46));
      expect(p.plans(), <String, Set<String>>{'REBAL-2026-12-30': _wholePlan});
      expect(p.orders(), _firstOrders);
    }, timeout: Timeout.none);
  });

  test(
    '🔴 재개 재판정이 시세 때문에 막히면 주문 0 · «매매를 멈춰 두었습니다»(P0)가 그날 한 건(R383)',
    () async {
      final _Phone p = await opened();
      await p.alarmsUntil(kst(2026, 12, 30, 18, 0));
      await p.offUntil(kst(2026, 12, 31, 19, 0));
      await p.alarmsUntil(kst(2027, 1, 4, 8, 30));
      expect(p.plans().keys, <String>['REBAL-2026-12-30']);
      // 재판정이 볼 평가 종가 하나가 없고 시세 창구도 종일 죽어 있다.
      p.files.sim.execute(
        "DELETE FROM daily_prices WHERE symbol = '411060' AND trade_date = '2026-12-30'",
      );
      p.market.down = (DateTime k, Market m) =>
          m == Market.kr && k.isBefore(DateTime.utc(2027, 1, 4, 18));
      await p.alarmsUntil(kst(2027, 1, 4, 15, 46));
      // 나간 주문 0 — 네 의도 모두 재개 정지로 거부.
      expect(p.count('broker_orders'), 0);
      expect(
        p
            .q('SELECT error_message FROM order_intents')
            .map((Row r) => r['error_message']! as String),
        List<String>.filled(4, 'SAF-407: RESUME_INCOMPLETE'),
      );
      // 09:10 · 15:45 두 회차가 멈췄어도 그날 한 건 · 상단 알림이 그 문장으로 바뀌고 확인할 대상(P0)을 가리킨다.
      final List<String> halted = <String>[
        for (final Row r in p.q(
          "SELECT alert_id FROM alert_event WHERE code = 'RESUME_TRADING_HALTED' AND level = 'P0' AND source = 'RESUME'",
        ))
          r['alert_id']! as String,
      ];
      expect(halted, hasLength(1));
      expect(p.shown.last.$2.headline, '재개 뒤 매매를 멈춰 두었습니다');
      expect(p.shown.last.$2.p0AlertId, halted.single);
      // 🆕 R384(미결 488) — 그날 못 나간 월말 계획은 끝난 것이 아니다 · 시세가 살아난 다음 날 다시 판정해 한 벌만 나간다.
      await p.alarmsUntil(kst(2027, 1, 8, 16, 0));
      expect(p.sent(), hasLength(4));
      expect(p.sent(), everyElement(startsWith('2027-01-05 ')));
      expect(p.count('broker_orders'), 4);
      expect(p.count('trading_block WHERE cleared_at IS NULL'), 0);
    },
    timeout: Timeout.none,
  );

  group('🆕 R384(미결 488) — 첫 주문날이 막혔다', () {
    // 대사 불일치 깃발을 01-04 08:30 에 세우고 [clearAt] 에 사람이 푼다.
    Future<_Phone> blockedUntil(DateTime clearAt) async {
      final _Phone p = await opened();
      await p.alarmsUntil(kst(2027, 1, 4, 8, 30));
      p.files.sim.execute(
        'INSERT INTO trading_block (flag_id, set_at, reason, origin_code) '
        "VALUES ('RECON_MISMATCH', '2027-01-03T23:30:00.000Z', '시험', 'FILL_LAG')",
      );
      await p.alarmsUntil(clearAt);
      expect(p.count('broker_orders'), 0);
      p.files.sim.execute(
        "UPDATE trading_block SET cleared_at = ? WHERE flag_id = 'RECON_MISMATCH'",
        <Object?>[clearAt.toIso8601String()],
      );
      return p;
    }

    test('🔴 하루 막혔다 풀리면 다음 날 09:10 에 그날 금액으로 다시 계산해 한 벌만 나간다', () async {
      final _Phone p = await blockedUntil(kst(2027, 1, 4, 16, 0));
      // 막힌 날 네 의도 = 거부 · 계획은 끝나지 않았다.
      expect(
        p
            .q('SELECT error_message FROM order_intents')
            .map((Row r) => r['error_message']! as String),
        List<String>.filled(4, 'SAF-407: RECON_MISMATCH'),
      );
      expect(p.q('SELECT state FROM planned_work').single['state'], 'PLANNED');
      await p.alarmsUntil(kst(2027, 1, 8, 16, 0));
      expect(p.plans().keys, <String>[
        'REBAL-2026-12-30',
        'REBAL-2026-12-30#RESUME-2027-01-05',
      ]);
      // 연습 시세로 다시 계산한 네 건 — 01-05 한 번뿐(01-08 까지 더 나간 것 0).
      expect(
        p.sent().map((String o) => o.split(' ').take(5).join(' ')),
        <String>[
          for (final String o in _firstOrders)
            o
                .split(' ')
                .take(5)
                .join(' ')
                .replaceFirst('2027-01-04', '2027-01-05'),
        ],
      );
      expect(p.count('broker_orders'), 4);
      expect(p.count('executions'), 4);
      expect(
        p
            .q('SELECT state FROM planned_work ORDER BY created_at')
            .map((Row r) => r['state']),
        <String>['REEVALUATED', 'DONE'],
      );
      // 매매를 멈춘 적이 없다 — 재개 회차 · 재개 알림 0.
      expect(p.count('resume_run'), 0);
      expect(p.alerts().where((String a) => a.contains('RESUME')), isEmpty);
    }, timeout: Timeout.none);

    test('사흘 넘게 막히면 그 달은 사지 않고 다음 월말로 넘긴다(재개 사다리와 같다)', () async {
      final _Phone p = await blockedUntil(kst(2027, 1, 6, 16, 0));
      await p.alarmsUntil(kst(2027, 1, 8, 16, 0));
      expect(p.count('broker_orders'), 0);
      expect(
        p.q('SELECT state FROM planned_work').single['state'],
        'SUPERSEDED',
      );
    }, timeout: Timeout.none);
  });

  group('🆕 R389(미결 490 · 492) — 첫 주문날에 폰이 꺼졌다', () {
    // [orders] 의 앞 다섯 칸(날 계좌 전략 종목 방향).
    List<String> heads(List<String> orders) =>
        orders.map((String o) => o.split(' ').take(5).join(' ')).toList();
    List<String> firstOrdersOn(String day) => heads(
      _firstOrders
          .map((String o) => o.replaceFirst('2027-01-04', day))
          .toList(),
    );
    List<String> planStates(_Phone p) => <String>[
      for (final Row r in p.q(
        'SELECT state FROM planned_work ORDER BY created_at',
      ))
        r['state']! as String,
    ];
    void healthy(_Phone p) {
      expect(p.count('trading_block WHERE cleared_at IS NULL'), 0);
      expect(p.journal().values.join(' '), isNot(contains('!')));
      expect(
        p.alerts().where(
          (String a) =>
              a.endsWith(AlertCodes.breakerStopped) ||
              a.endsWith(AlertCodes.resumeTradingHalted) ||
              a.endsWith(AlertCodes.orderOutcomeUnknown),
        ),
        isEmpty,
      );
      expect(
        p
            .q('SELECT breaker_level FROM equity_snapshot')
            .map((Row r) => r['breaker_level']),
        everyElement('NORMAL'),
      );
    }

    test('🔴 주문 앞(08:30)에 꺼지면 다음 날 09:10 에 그날 금액으로 한 벌이 나간다(미결 490)', () async {
      final _Phone p = await opened();
      await p.alarmsUntil(kst(2027, 1, 4, 8, 30));
      await p.offUntil(kst(2027, 1, 5, 6, 30));
      await p.alarmsUntil(kst(2027, 1, 8, 16, 0));
      // 07:05 회차가 만든 계획을 09:10 · 15:45 회차가 또 갈음하지 않는다.
      expect(p.plans().keys, <String>[
        'REBAL-2026-12-30',
        'REBAL-2026-12-30#RESUME-2027-01-05',
      ]);
      expect(planStates(p), <String>['REEVALUATED', 'DONE']);
      expect(heads(p.orders()), firstOrdersOn('2027-01-05'));
      expect(p.orders(), everyElement(endsWith(' FILLED')));
      expect(p.count('broker_orders'), 4);
      expect(p.count('executions'), 4);
      healthy(p);
    }, timeout: Timeout.none);

    test(
      '🔴 주문 뒤(09:30)에 꺼져도 다음 날 첫 회차가 어제 체결을 적고 같은 매수를 다시 내지 않는다(미결 492)',
      () async {
        final _Phone p = await opened();
        await p.alarmsUntil(kst(2027, 1, 4, 9, 30));
        expect(p.sent(), hasLength(4));
        expect(p.count('executions'), 0);
        await p.offUntil(kst(2027, 1, 5, 6, 30));
        await p.alarmsUntil(kst(2027, 1, 5, 7, 30));
        expect(p.orders(), _firstOrders);
        expect(p.count('executions'), 4);
        expect(planStates(p), <String>['DONE']);
        await p.alarmsUntil(kst(2027, 1, 8, 16, 0));
        expect(p.orders(), _firstOrders);
        expect(p.plans().keys, <String>['REBAL-2026-12-30']);
        expect(p.count('executions'), 4);
        healthy(p);
      },
      timeout: Timeout.none,
    );

    test(
      '🔴 하루를 통째로(계획 앞부터) 꺼 두면 다음 날 09:10 에 그날 금액으로 한 벌이 나간다(미결 502)',
      () async {
        final _Phone p = await opened();
        await p.alarmsUntil(kst(2026, 12, 30, 21, 0));
        await p.offUntil(kst(2027, 1, 5, 6, 30));
        await p.alarmsUntil(kst(2027, 1, 8, 16, 0));
        expect(p.plans().keys, <String>['REBAL-2026-12-30']);
        expect(planStates(p), <String>['DONE']);
        expect(heads(p.orders()), firstOrdersOn('2027-01-05'));
        expect(p.orders(), everyElement(endsWith(' FILLED')));
        expect(p.count('broker_orders'), 4);
        healthy(p);
      },
      timeout: Timeout.none,
    );

    test(
      '🔴 그날 주문 시간이 지나(15:30) 켜지면 마감 회차에서 세우지 않고 다음 날 아침에 그날 금액으로 세운다',
      () async {
        final _Phone p = await opened();
        await p.alarmsUntil(kst(2026, 12, 30, 21, 0));
        await p.offUntil(kst(2027, 1, 5, 15, 30));
        await p.alarmsUntil(kst(2027, 1, 5, 21, 0));
        expect(p.plans(), isEmpty);
        await p.alarmsUntil(kst(2027, 1, 8, 16, 0));
        expect(p.plans().keys, <String>['REBAL-2026-12-30']);
        expect(heads(p.orders()), firstOrdersOn('2027-01-06'));
        expect(p.count('broker_orders'), 4);
        healthy(p);
      },
      timeout: Timeout.none,
    );

    test('🔴 주문 뒤 이틀(01-06 아침까지) 꺼져도 같다', () async {
      final _Phone p = await opened();
      await p.alarmsUntil(kst(2027, 1, 4, 9, 30));
      await p.offUntil(kst(2027, 1, 6, 6, 30));
      await p.alarmsUntil(kst(2027, 1, 8, 16, 0));
      expect(p.orders(), _firstOrders);
      expect(p.count('executions'), 4);
      expect(planStates(p), <String>['DONE']);
      healthy(p);
    }, timeout: Timeout.none);

    test('🔴 R404(미결 504) — 폰은 켜져 있는데 그날 저녁 내내 체결을 못 물었다 → 평가를 비우고 다음 날 스스로 돌아온다(주문 한 벌 · 매매 멈춤 0)', () async {
      final _Phone p = await opened();
      p.closeDown = (DateTime k) => _iso(k) == '2027-01-04' && k.hour >= 15;
      await p.alarmsUntil(kst(2027, 1, 5, 6, 30));
      expect(p.sent(), hasLength(4));
      expect(p.count('executions'), 0);
      // 01-04 평가는 없다 — 못 쓴 회차가 실패로 남고 알림은 마감이 낸 P0 한 건.
      expect(
        p.q("SELECT 1 FROM equity_snapshot WHERE trade_date = '2027-01-04'"),
        isEmpty,
      );
      expect(
        p
            .runsOf('equity_snapshot', '2027-01-04')
            .map((JobRun<Object?> r) => r.status)
            .toSet(),
        <JobStatus>{JobStatus.failed},
      );
      expect(
        p.alerts().where((String a) => a.startsWith('2027-01-04')),
        <String>[
          '2027-01-04 ${AlertCodes.orderOutcomeUnknown}',
          '2027-01-04 MONTHLY_REPORT_PUBLISHED',
        ],
      );
      // 다음 날 — 어제 체결을 적고 · 같은 매수를 다시 내지 않고 · 재개 회차가 스스로 닫히고 · 평가가 이어진다.
      await p.alarmsUntil(kst(2027, 1, 8, 21, 0));
      expect(p.orders(), _firstOrders);
      expect(p.count('executions'), 4);
      expect(planStates(p), <String>['DONE']);
      expect(p.count('trading_block WHERE cleared_at IS NULL'), 0);
      expect(p.count('incidents'), 0);
      expect(
        p
            .q(
              "SELECT trade_date, breaker_level FROM equity_snapshot WHERE trade_date > '2026-12-30' ORDER BY trade_date",
            )
            .map((Row r) => r.values.join(' ')),
        <String>[
          '2027-01-05 NORMAL',
          '2027-01-06 NORMAL',
          '2027-01-07 NORMAL',
          '2027-01-08 NORMAL',
        ],
      );
      expect(
        p.alerts().where((String a) => a.contains('RESUME')),
        unorderedEquals(<String>[
          '2027-01-05 ${AlertCodes.resumeCompleted}',
          '2027-01-05 ${AlertCodes.resumeDataGap}',
        ]),
      );
    }, timeout: Timeout.none);
  });

  test(
    '🔴 미국 월말 시세가 끝내 없으면 계획 · 주문 0(fail-closed) · «시세를 받지 못했다» P1 이 그날 한 건',
    () async {
      final _Phone p = await opened();
      p.market.down = (DateTime k, Market m) =>
          m == Market.us && !k.isBefore(DateTime.utc(2026, 12, 31));
      await p.alarmsUntil(kst(2027, 1, 4, 15, 46));
      expect(
        p
            .runsOf('monthly_rebalance', '2026-12-30')
            .map((JobRun<Object?> r) => r.status)
            .toSet(),
        <JobStatus>{JobStatus.failed},
      );
      expect(p.plans(), isEmpty);
      expect(p.orders(), isEmpty);
      expect(
        p.alerts().where((String a) => a.startsWith('2027-01-04')),
        <String>['2027-01-04 DATA_SOURCE_DOWN'],
      );
    },
    timeout: Timeout.none,
  );
}
