// 모의 한 해 이어 돌리기(설계 13 §8 R402 · 01 §8 미결 355) — R379(첫 달)를 2027-11 까지 늘린 것.
//
// 재료: 실물 SQLite 원장(임시 폴더) · 앱의 진짜 엔진 · 잡 실행기 · 알람 계획 · 개시 창구 · 시드 묶음. 가짜 = 시계 · 시세 · 매크로
// (날짜로만 정해지는 연습 값) · 바깥 망 0.
//
// 🔵 한 해 전체는 오래 걸려 평소에는 건너뛴다 — `AAQ_SIM_FULL_YEAR=1` 일 때만 돈다(평소 · CI = 짧은 구간만).
// 🔴 [knownDefect] = 아직 고치지 않은 결함(설계 01 §8 미결 516). 바른 기대가 지금은 깨지는 것까지 확인한다 → 고치면
//    그 시험이 실패하며 풀라고 말한다(기대값을 결함에 맞추지 않는다).
// 🔴 화면 · 알림의 글자는 보지 않는다 — 코드 · 상태 · 건수 · 수량만 본다.
// 🔴 못 보는 것 — 실제 KIS · FRED 응답의 꼴과 시각, 실기기의 알람 · 절전, Supabase · healthchecks · 파일 백업, 폰에서 걸리는 시간.

import 'dart:convert';
import 'dart:io';

import 'package:app_operator_android/app/operator_command_api.dart';
import 'package:app_operator_android/app/operator_pledge.dart'
    show OperatorSafetyActions;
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
        LedgerIntegrityVerdict,
        Market,
        OperationsConfig,
        PriceAdjust,
        QuoteBar,
        QuoteFeedDown,
        QuoteFetch,
        QuoteKind,
        TrustedClock,
        frozenExchangeCalendar,
        kSellUnfilledPrefix,
        p0sRegimeConfigHash;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        FredClient,
        LedgerHashStamper,
        OfrClient,
        P0sHumanDecision,
        ledgerChainVerdictOf;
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

/// 한 해 전체를 켜는 환경 변수.
const String _fullEnv = 'AAQ_SIM_FULL_YEAR';
final Object _skipFull = Platform.environment[_fullEnv] == '1'
    ? false
    : '한 해 전체 — $_fullEnv=1 일 때만';

const Timeout _long = Timeout(Duration(minutes: 5));

const String _dev = '3f2b8c1e-9a4d-4b6f-8e2a-1c5d7f9b0a3e';

/// 매도 대금이 아직 안 들어와 다음 거래일로 넘긴 매수의 줄(R435 · SQL 조건) — 낸 주문이 아니다.
/// 🔴 다른 까닭의 `SKIPPED` 는 여기 들지 않는다(말없이 빠진 주문을 놓치지 않게) · 넘긴 몫을 정말 샀는지는 `audit` ② 가 본다.
const String _carriedBuy =
    "(status = 'SKIPPED' AND substr(COALESCE(error_message, ''), 1, "
    "${kSellUnfilledPrefix.length}) = '$kSellUnfilledPrefix')";

/// 기기 시계 = 서버 시각(시각 확인이 된 폰).
class _Trusted implements TrustedClock {
  _Trusted(this.clock);
  final Clock clock;
  @override
  DateTime? trustedNowUtc() => clock.nowUtc();
}

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);
DateTime _day(String iso) => DateTime.parse('${iso}T00:00:00Z');
DateTime _kstOf(DateTime utc) => utc.add(const Duration(hours: 9));

/// [from] ~ [to](둘 다 포함) 날마다.
Iterable<DateTime> _days(DateTime from, DateTime to) =>
    Iterable<DateTime>.generate(
      to.isBefore(from) ? 0 : to.difference(from).inDays + 1,
      (int i) => from.add(Duration(days: i)),
    );

/// 꺾은선 — 날짜 사이를 곧게 잇는다(처음 앞 · 마지막 뒤는 그 값 그대로).
double _line(String day, List<(String, double)> points) {
  if (day.compareTo(points.first.$1) <= 0) return points.first.$2;
  for (int i = 1; i < points.length; i++) {
    final (String b, double vb) = points[i];
    if (day.compareTo(b) > 0) continue;
    final (String a, double va) = points[i - 1];
    final int span = _day(b).difference(_day(a)).inDays;
    return va + (vb - va) * _day(day).difference(_day(a)).inDays / span;
  }
  return points.last.$2;
}

/// 시드 끝(금) — 연습 시세의 기준일.
const String _anchor = '2026-08-14';

/// 연습 시세 — 날짜만으로 정해지는 값 · 바깥 망 0 · 가짜 시계가 가리키는 때까지 나온 것만 준다.
class _Market implements DailyQuoteFeed {
  _Market(this._clock);

  final Clock _clock;

  /// 시세 창구 장애 — 참이면 그 시장 일봉을 못 준다(KST 시각 · 시장).
  bool Function(DateTime kst, Market market) down = (_, _) => false;

  /// 그날 그 종목에 곱하는 값(1 = 평온).
  double Function(String symbol, String day) shape = (_, _) => 1;

  /// 참이면 그 종목이 거래정지다(KST 시각 · 종목) — 낼 값이 없어 주문이 나가지 않는다. 다른 종목은 그대로다.
  bool Function(DateTime kst, String symbol) halted = (_, _) => false;

  /// 매크로 값 — null = 평온한 값.
  double? Function(String series, String day) macro = (_, _) => null;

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
    final double f = (1 + 0.0004 * n) * (1 + wave) * shape(symbol, day);
    final double? kr = _krBase[symbol];
    if (kr != null) return ((kr * f) / 5).roundToDouble() * 5;
    final double? b = _base[symbol];
    if (b == null) throw ArgumentError.value(symbol, 'symbol', '연습 시세 없음');
    return (b * f * 100).roundToDouble() / 100;
  }

  DateTime get _kst => _kstOf(_clock.nowUtc());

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
      halted: halted(_kst, code),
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
          .map((DateTime d) => '${_iso(d)},${macro(id, _iso(d)) ?? v}'),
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

  JobParts parts() => JobParts(
    quoteFeed: (RunMode m) async => this,
    priceFetch: (RunMode m) async => price,
    fred: FredClient(net, sleep: (Duration _) async {}),
    ofr: OfrClient(net, sleep: (Duration _) async {}),
    regimeConfigHash: p0sRegimeConfigHash(),
  );
}

/// 아직 고치지 않은 결함 — [want] = 바른 기대(지금은 깨져야 한다) · [now] = 지금 동작. 고치면 이 시험이 실패해 풀라고 말한다.
void knownDefect(
  String issue, {
  required void Function() want,
  required void Function() now,
}) {
  bool broken = false;
  try {
    want();
  } on TestFailure {
    broken = true;
  }
  expect(
    broken,
    isTrue,
    reason: '미결 $issue — 고쳐진 듯합니다. knownDefect 를 풀고 보통 확인으로 두세요',
  );
  now();
}

/// 돌아간 회차 하나.
typedef _Ran = ({DateTime at, String job, JobRun<Object?> run});

/// 운영 폰 하나 — 원장 · 엔진 · 알람을 앱과 같은 부품으로 잇는다.
class _Phone {
  _Phone(this.operations, this.human, DateTime start, {Directory? dir})
    : clock = FakeClock(start) {
    files = openFiles(dir ?? tempLedgerDir(), clock);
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
      heartbeat: RecordingHeartbeat(),
      clock: clock,
      bootInputs: BootInputs(trusted: trusted, deviceId: _dev),
      operations: operations,
      runners: (JobContext c) => composeJobRunners(c, parts: market.parts()),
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
  final List<(DateTime, FgsStatus)> shown = <(DateTime, FgsStatus)>[];
  final List<_Ran> ran = <_Ran>[];
  Future<void>? _pending;
  String? _stampedThrough;

  /// 깨어남 하나(앱의 `OperatorHost` 가 하는 순서 — 엔진 → 화면 되비침) · 날이 바뀐 첫 깨어남에 어제까지 해시 스탬프를 찍는다.
  ///
  /// 🔵 모의 원장은 앱에서 스탬프가 돌지 않는다(리스 세대 0 = `DailyArchiveJob` 할 일 없음) — 실전 원장이 날마다 하는 일을 대신한다.
  Future<void> wake() async {
    final EngineWakeReport r = await engine.wake();
    rt.onWake(r);
    for (int i = 0; i < r.runs.length; i++) {
      ran.add((at: clock.now, job: r.plan!.runNow[i].spec.job, run: r.runs[i]));
    }
    final String yesterday = _iso(
      _kstOf(clock.now).subtract(const Duration(days: 1)),
    );
    if (_stampedThrough != yesterday) {
      LedgerHashStamper(files.sim, clock: clock).stampThrough(yesterday);
      _stampedThrough = yesterday;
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

  /// 지금 원장 파일을 새 임시 폴더에 베낀다.
  Directory copyLedger() {
    files.sim.execute('PRAGMA wal_checkpoint(TRUNCATE)');
    final Directory dir = tempLedgerDir();
    for (final File f in Directory(
      files.directory,
    ).listSync().whereType<File>()) {
      f.copySync('${dir.path}/${f.uri.pathSegments.last}');
    }
    return dir;
  }

  /// 지금 원장을 그대로 베낀 폰 — 같은 앞날에서 갈래를 낸다(이 폰은 그대로).
  _Phone fork() {
    final _Phone p = _Phone(operations, human, clock.now, dir: copyLedger());
    p.market
      ..down = market.down
      ..shape = market.shape
      ..macro = market.macro;
    return p.._stampedThrough = _stampedThrough;
  }

  /// 폰이 [back] 까지 꺼져 있다가 켜진다.
  Future<void> offUntil(DateTime back) async {
    clock.now = back;
    await wake();
  }

  /// 온보딩의 모의 개시 — 화면이 부르는 창구 셋(운영 방식 → 가상 초기금 → 시작).
  Future<void> open(String cash) async {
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
          SelfReportSubmission(
            purpose: SelfReportPurpose.simOpening,
            input: SelfReportInput(cashKrwText: cash),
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

  /// 실패한 회차 — «KST 날 잡 세션».
  List<String> failures() => <String>[
    for (final _Ran r in ran)
      if (r.run.status == JobStatus.failed)
        '${_iso(_kstOf(r.at))} ${r.job} ${r.run.sessionDay.yyyyMmDd}',
  ];

  /// 낸 주문 — «날 계좌 전략 종목 방향 수량 상태».
  List<String> orders([String where = '1 = 1']) => <String>[
    for (final Row r in q(
      'SELECT trade_date, account, strategy_id, symbol, side, quantity, status '
      'FROM order_intents WHERE $where ORDER BY trade_date, account, strategy_id, symbol, side',
    ))
      r.values.join(' '),
  ];

  /// 브레이커 단계가 바뀐 날 — «날 단계».
  List<String> levels() {
    final List<String> out = <String>[];
    Object? level;
    for (final Row r in q(
      'SELECT trade_date, breaker_level FROM equity_snapshot ORDER BY trade_date',
    )) {
      if (r['breaker_level'] == level) continue;
      level = r['breaker_level'];
      out.add('${r['trade_date']} $level');
    }
    return out;
  }

  /// 계절 판정 — «날 결과».
  List<String> seasonal() => <String>[
    for (final Row r in q(
      "SELECT trade_date, trigger_snapshot FROM rebalance_event WHERE kind = 'SEASONAL' ORDER BY trade_date",
    ))
      '${r['trade_date']} ${(jsonDecode(r['trigger_snapshot']! as String) as Map<String, Object?>)['outcome']}',
  ];

  /// 월말 계획마다 «월말 달수 B 비중 A 비중»(소수 셋째 자리).
  List<String> weights() => <String>[
    for (final Row r in q(
      "SELECT as_of_trade_date, outputs FROM plan_snapshot WHERE plan_id NOT LIKE '%RESUME%' ORDER BY plan_id",
    ))
      if (outputs(r) case {
        'month_index': final Object? m,
        'weights_after': final List<Object?> after,
      })
        '${r['as_of_trade_date']} $m ${<String>['B', 'A'].map((String s) => '$s ${_weightOf(after, s)}').join(' ')}',
  ];

  static String _weightOf(List<Object?> after, String sleeve) {
    for (final Object? w in after) {
      if (w case {'sleeve': final String s, 'weight': final num v}
          when s == sleeve) {
        return v.toStringAsFixed(3);
      }
    }
    return '-';
  }

  /// 재개가 다시 계산한 월말 계획.
  List<String> resumed() => <String>[
    for (final Row r in q(
      "SELECT plan_id FROM plan_snapshot WHERE plan_id LIKE '%#RESUME-%' ORDER BY plan_id",
    ))
      r['plan_id']! as String,
  ];

  /// 계획된 일 — «종류 상태»(만든 차례).
  List<String> work() => <String>[
    for (final Row r in q(
      'SELECT kind, state FROM planned_work ORDER BY created_at, work_id',
    ))
      '${r['kind']} ${r['state']}',
  ];

  /// 계획 출력.
  Map<String, Object?> outputs(Row r) =>
      jsonDecode(r['outputs']! as String) as Map<String, Object?>;

  /// 알림 수 — «KST 달 코드» → 건수.
  Map<String, int> alertsByMonth() {
    final Map<String, int> out = <String, int>{};
    for (final Row r in q(
      'SELECT raised_at, code FROM alert_event ORDER BY raised_at, code',
    )) {
      final String m = _iso(_kstOf(DateTime.parse(r['raised_at']! as String)))
          .substring(0, 7);
      final String k = '$m ${r['code']}';
      out[k] = (out[k] ?? 0) + 1;
    }
    return out;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late OperationsConfig ops;
  late P0sHumanDecision human;
  setUpAll(() async {
    ops = await loadOperationsConfig(rootBundle);
    human = await loadP0sHumanDecision(rootBundle);
  });
  tearDownAll(deleteTempDirs);

  Future<_Phone> opened(
    DateTime at, {
    String cash = '10,000,000',
    void Function(_Market m)? world,
  }) async {
    final _Phone p = _Phone(ops, human, at);
    world?.call(p.market);
    await p.open(cash);
    return p;
  }

  /// 어느 갈래든 지켜야 하는 것 — [unpriced] = 종가가 없어 평가를 못 한 날 · [late] = 계획 날을 놓쳐 늦게 선 월말(→ 집행일 · R409).
  List<String> audit(
    _Phone p, {
    required String openedOn,
    Set<String> unpriced = const <String>{},
    Map<String, String> late = const <String, String>{},
  }) {
    final List<String> bad = <String>[];
    final ExchangeCalendar kr = p.cals.kr;
    final String today = _iso(_kstOf(p.clock.now));
    final List<String> sessions = <String>[
      for (final DateTime d in _days(_day(openedOn), _day(today)))
        if (kr.isSession(TradeDate(_iso(d)))) _iso(d),
    ];

    // ① 월말마다 계획 하나 · 집행일 = 다음 세션(놓친 달만 [late]).
    final Map<String, Object?> plans = <String, Object?>{
      for (final Row r in p.q(
        "SELECT plan_id, outputs FROM plan_snapshot WHERE plan_id NOT LIKE '%RESUME%'",
      ))
        r['plan_id']! as String: p.outputs(r)['execution_day'],
    };
    final Map<String, Object?> wanted = <String, Object?>{};
    for (int i = 0; i + 1 < sessions.length; i++) {
      final String d = sessions[i];
      final String next = sessions[i + 1];
      if (d.substring(0, 7) != next.substring(0, 7)) {
        wanted['REBAL-$d'] = late[d] ?? next;
      }
    }
    if (plans.toString() != wanted.toString()) {
      bad.add('① 계획 $plans ≠ $wanted');
    }

    // ② 같은 대상을 두 번 내지 않는다(논리 id · 종목 · 방향 — 계절 분할만 사흘 · 다음 날로 넘긴 줄은 낸 것이 아니다).
    const String id = "substr(decision_id, 1, instr(decision_id, '@') - 1)";
    for (final Row r in p.q(
      'SELECT $id AS id, symbol, side, COUNT(*) AS n FROM order_intents '
      "WHERE status <> 'REJECTED' AND NOT $_carriedBuy GROUP BY 1, 2, 3 HAVING COUNT(*) > 1",
    )) {
      final bool split = (r['id']! as String).startsWith('SEAS-A-');
      if (!split || (r['n']! as int) > 3) bad.add('② 두 번 낸 주문 ${r.values}');
    }
    // 넘긴 줄마다 바로 다음 거래일에 같은 계좌 · 종목 · 수량의 매수가 한 번 체결됐다(R435 · 미결 702).
    String nextOf(Row r) =>
        kr.nextSession(TradeDate(r['trade_date']! as String)).yyyyMmDd;
    int boughtNext(Row r) => p.count(
      "order_intents WHERE status = 'FILLED' AND side = 'BUY' AND trade_date = '${nextOf(r)}' "
      "AND account = '${r['account']}' AND strategy_id = '${r['strategy_id']}' AND symbol = '${r['symbol']}' "
      "AND quantity = ${r['quantity']} AND $id = '${r['id']}'",
    );
    bad.addAll(<String>[
      for (final Row r
          in p
              .q(
                'SELECT trade_date, account, strategy_id, symbol, side, quantity, $id AS id '
                'FROM order_intents WHERE $_carriedBuy',
              )
              .where((Row r) => boughtNext(r) != 1))
        '② 넘긴 매수 ${r.values} — ${nextOf(r)} 체결 ${boughtNext(r)}번',
    ]);

    // ③ 돈 — 체결만으로 다시 센 계좌별 현금 · 보유 = 마지막 평가.
    final Map<String, double> cash = <String, double>{};
    final Map<String, int> held = <String, int>{};
    for (final Row r in p.q('SELECT account_alias, amount FROM cash_flow')) {
      final String a = r['account_alias']! as String;
      cash[a] = (cash[a] ?? 0) + (r['amount']! as num);
    }
    for (final Row r in p.q(
      'SELECT i.account, i.symbol, i.side, e.quantity, e.price, e.commission, e.tax FROM executions e '
      'JOIN broker_orders b ON b.broker_order_no = e.broker_order_no '
      'JOIN order_intents i ON i.intent_id = b.intent_id ORDER BY e.executed_at, e.rowid',
    )) {
      final int sign = r['side'] == 'BUY' ? 1 : -1;
      final int n = r['quantity']! as int;
      final String a = r['account']! as String;
      final String s = r['symbol']! as String;
      cash[a] =
          (cash[a] ?? 0) -
          sign * n * (r['price']! as num) -
          (r['commission']! as num) -
          (r['tax']! as num);
      held['$a $s'] = (held['$a $s'] ?? 0) + sign * n;
      if (cash[a]! < -0.5) bad.add('③ $a 현금 음수 ${cash[a]}');
      if (held['$a $s']! < 0) bad.add('③ $a $s 보유 음수');
    }
    final Row last = p
        .q('SELECT * FROM equity_snapshot ORDER BY trade_date DESC LIMIT 1')
        .single;
    final double sumCash = cash.values.fold(0, (double a, double b) => a + b);
    final double sumHeld = held.entries.fold(
      0,
      (double a, MapEntry<String, int> e) =>
          a +
          e.value *
              p.market.closeOf(
                e.key.split(' ')[1],
                last['trade_date']! as String,
              ),
    );
    if ((sumCash - (last['cash_krw']! as num)).abs() > 1 ||
        (sumHeld - (last['positions_value']! as num)).abs() > 1) {
      bad.add('③ 다시 센 돈 $sumCash + $sumHeld ≠ ${last.values}');
    }

    // ④ 대사 전부 맞음 · 열린 차단 · 결과 모르는 주문 0.
    if (p.count('reconciliation_log WHERE matched <> 1') != 0) {
      bad.add('④ 대사 불일치');
    }
    if (p.count('trading_block WHERE cleared_at IS NULL') != 0) {
      bad.add('④ 열린 차단');
    }
    final int unknown = p.count("order_intents WHERE status = 'UNKNOWN'");
    if (unknown != 0) bad.add('④ UNKNOWN $unknown');

    // ⑤ 평가 = 세션마다 한 행.
    final List<Object?> days = p
        .q('SELECT trade_date FROM equity_snapshot ORDER BY trade_date')
        .map((Row r) => r['trade_date'])
        .toList();
    final List<String> want = sessions
        .where((String d) => !unpriced.contains(d))
        .toList();
    if (days.toString() != want.toString()) {
      bad.add(
        '⑤ 평가 없는 날 ${want.toSet().difference(days.toSet())} · 남는 날 ${days.toSet().difference(want.toSet())}',
      );
    }

    // ⑥ 해시 사슬 — 날마다 찍은 스탬프를 처음부터 다시 셈.
    final LedgerIntegrityVerdict v = ledgerChainVerdictOf(p.files.sim);
    final int stamped = _day(today).difference(_day(openedOn)).inDays;
    if (!v.ok || v.daysChecked != stamped) {
      bad.add('⑥ 사슬 ok=${v.ok} ${v.daysChecked} ≠ $stamped');
    }

    // ⑦ 월말 계획은 늦어도 셋째 세션에 끝난다(R405 · 미결 514) — 예정으로 남거나 기한을 넘긴 것 0(재개가 넘긴 달은 따로 적힌다).
    bad.addAll(<String>[
      for (final Row r in p.q(
        "SELECT decision_id, state FROM planned_work WHERE kind = 'MONTHLY_PLAN' AND state IN ('PLANNED', 'EXPIRED')",
      ))
        '⑦ 끝나지 않은 월말 계획 ${r.values}',
    ]);
    return bad;
  }

  // ── 한 해 전체가 쓰는 것(돌린 기록을 화면에 적는다) ──

  int sizeOf(_Phone p) {
    p.files.sim.execute('PRAGMA wal_checkpoint(TRUNCATE)');
    return Directory(p.files.directory)
        .listSync()
        .whereType<File>()
        .fold(0, (int s, File f) => s + f.lengthSync());
  }

  /// [end] 까지 — 달마다 걸린 시간 · 회차 · 원장 크기를 한 줄씩 적는다.
  Future<void> months(_Phone p, DateTime end) async {
    while (p.clock.now.isBefore(end)) {
      final DateTime k = _kstOf(p.clock.now);
      final DateTime month = kst(k.year, k.month + 1, 1, 0, 0);
      final int runs = p.ran.length;
      final Stopwatch w = Stopwatch()..start();
      await p.alarmsUntil(month.isAfter(end) ? end : month);
      stdout.writeln(
        '${_iso(k)} ~ ${w.elapsed.inSeconds}초 · 회차 ${p.ran.length - runs} · 원장 ${sizeOf(p)} B',
      );
    }
  }

  /// 돌린 결과 — 실패 · 판정 · 주문 · 알림 · 브레이커가 바뀐 날.
  void report(_Phone p, String name) {
    stdout.writeln(
      <String>[
        '── $name',
        '실패 ${p.failures()}',
        '비중 ${p.weights().join('\n     ')}',
        '계절 ${p.seasonal()}',
        '계획된 일 ${p.work()}',
        '다시 계산 ${p.resumed()}',
        ...p.orders(),
        ...p.alertsByMonth().entries.map(
          (MapEntry<String, int> e) => '알림 ${e.key} ${e.value}',
        ),
        '단계 ${p.levels()}',
      ].join('\n'),
    );
  }

  /// 원장 크기 · 여는 시간 · 해시 검증 시간(🔴 이 PC 에서 잰 값 — 폰은 다르다).
  void measure(_Phone p) {
    final List<String> out = <String>[];
    T timed<T>(String what, T Function() f) {
      final Stopwatch w = Stopwatch()..start();
      final T v = f();
      out.add('$what ${w.elapsedMilliseconds}ms');
      return v;
    }

    final int size = sizeOf(p);
    final Directory dir = p.copyLedger();
    final LedgerFiles copy = timed('열기', () => openFiles(dir, p.clock));
    timed('무결성', () => copy.sim.select('PRAGMA integrity_check'));
    timed('해시 사슬', () => ledgerChainVerdictOf(copy.sim));
    final File snap = File('${dir.path}/snapshot.sqlite');
    timed('스냅숏', () => copy.sim.execute('VACUUM INTO ?', <Object?>[snap.path]));
    out.add(
      '원장 $size B · 스냅숏 ${snap.lengthSync()} B · 압축하면 ${gzip.encode(snap.readAsBytesSync()).length} B',
    );
    for (final Row t in copy.sim.select(
      "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
    )) {
      final String name = t['name']! as String;
      final String bytes = copy.sim
          .select('PRAGMA table_info("$name")')
          .map((Row c) => 'COALESCE(LENGTH(CAST("${c['name']}" AS BLOB)), 0)')
          .join(' + ');
      final Row n = copy.sim
          .select('SELECT COUNT(*) AS n, SUM($bytes) AS b FROM "$name"')
          .single;
      if ((n['n']! as int) >= 200) {
        out.add('  $name ${n['n']}행 ${n['b']} B');
      }
    }
    copy.close();
    stdout.writeln(out.join('\n'));
  }

  // ── 짧은 구간(평소에도 돈다) ──

  for (final (DateTime at, DateTime end, Set<String> closed, List<String> days)
      in <(DateTime, DateTime, Set<String>, List<String>)>[
        // 월말 04-30 다음 평일이 대체공휴일 · 05-05 도 쉰다.
        (
          kst(2027, 4, 29, 8, 40),
          kst(2027, 5, 6, 21, 0),
          <String>{'2027-05-03', '2027-05-05'},
          <String>['2027-05-04'],
        ),
        // 달 가운데의 대체공휴일 — 낼 것이 없다.
        (
          kst(2027, 7, 15, 8, 40),
          kst(2027, 7, 21, 21, 0),
          <String>{'2027-07-19'},
          <String>[],
        ),
      ]) {
    test('대체공휴일(${closed.first}) — 한국 잡은 쉬고 주문은 다음 거래일에 한 번만 나간다', () async {
      final _Phone p = await opened(at);
      await p.alarmsUntil(end);
      expect(p.failures(), isEmpty);
      expect(audit(p, openedOn: _iso(_kstOf(at))), isEmpty);
      for (final String d in closed) {
        final Iterable<_Ran> kr = p.ran.where(
          (_Ran r) => _iso(_kstOf(r.at)) == d && r.job != 'us_data',
        );
        expect(kr, isNotEmpty, reason: d);
        expect(
          kr.map((_Ran r) => r.run.status),
          everyElement(JobStatus.holiday),
          reason: d,
        );
      }
      expect(
        p
            .q('SELECT DISTINCT trade_date FROM order_intents')
            .map((Row r) => r['trade_date']),
        days,
      );
    }, timeout: _long);
  }

  /// 계절 A 가 날마다 체결한 주수.
  Map<String, int> perDay(_Phone p, String side) => <String, int>{
    for (final Row r in p.q(
      'SELECT trade_date, SUM(quantity) AS n FROM order_intents '
      "WHERE strategy_id = 'P0S_A' AND side = '$side' AND status = 'FILLED' GROUP BY trade_date ORDER BY trade_date",
    ))
      r['trade_date']! as String: r['n']! as int,
  };

  /// 마지막 계절 판정의 목표 주수.
  int sharesWanted(_Phone p) =>
      (jsonDecode(
            p
                    .q(
                      "SELECT trigger_snapshot FROM rebalance_event WHERE kind = 'SEASONAL' ORDER BY trade_date DESC LIMIT 1",
                    )
                    .single['trigger_snapshot']!
                as String,
          ) as Map<String, Object?>)['target_shares']!
          as int;

  test('계절 A 판정 날 아침(08:00~09:05)에 폰이 꺼져 있던 해', () async {
    // 한 달을 먼저 돈다 — 첫 월말 계획 전에는 계절 A 목표가 0주다(초기 진입 여섯 달).
    final _Phone on = await opened(kst(2027, 9, 28, 8, 40));
    await on.alarmsUntil(kst(2027, 10, 26, 12, 0));
    final _Phone blank = on.fork();
    await on.alarmsUntil(kst(2027, 10, 26, 21, 0));
    final _Phone off = on.fork();
    // 제때 켜져 있던 짝 — 10-27 08:00 에 판정한다.
    await on.alarmsUntil(kst(2027, 10, 27, 9, 0));
    expect(on.seasonal(), <String>['2027-10-27 enter']);
    // 09:30 에 켜진 폰 — 사흘로 나눠 사는 날이 이틀 더 남아 있다 → 늦게라도 판정하고 사람에게 묻는다(R424 · 미결 513 · SPEC v2.42 ③).
    await off.offUntil(kst(2027, 10, 27, 9, 30));
    expect(off.seasonal(), <String>['2027-10-27 enter']);
    expect(off.work().last, 'SEASONAL_WINDOW BLOCKED');
    final _Phone chosen = off.fork();

    // 고르지 않으면 = 사지 않고, 기한(10-29)이 지난 다음 거래일에 닫힌다 · 놓쳤다는 말은 한 번.
    await off.alarmsUntil(kst(2027, 11, 1, 21, 0));
    expect(off.failures(), isEmpty);
    expect(off.orders("strategy_id = 'P0S_A'"), isEmpty);
    expect(off.work(), contains('SEASONAL_WINDOW EXPIRED'));
    expect(off.alertsByMonth(), containsPair('2027-10 WATCHDOG_LATE', 1));

    // 폰은 켜져 있었는데 전날 저녁 종가가 비었다가 새벽에 되살아남 — 판정 앞에 받아 제때 판정한다. 그 저녁의 평가가 없어
    // «하루 쉰 날»이라 재개가 진입을 막고 묻는다(R76 · R77).
    blank.market.down = (DateTime k, Market x) =>
        x == Market.kr &&
        !k.isBefore(DateTime.utc(2027, 10, 26, 16)) &&
        k.isBefore(DateTime.utc(2027, 10, 27, 1));
    await blank.alarmsUntil(kst(2027, 10, 27, 9, 0));
    expect(blank.seasonal(), <String>['2027-10-27 enter']);
    expect(blank.work().last, 'SEASONAL_WINDOW PLANNED');
    await blank.alarmsUntil(kst(2027, 10, 27, 9, 30));
    expect(blank.work().last, 'SEASONAL_WINDOW BLOCKED');

    // 저녁에 «그대로 진입»을 고르면 = 남은 이틀로 목표만큼 산다.
    for (final (_Phone f, List<String> failed) in <(_Phone, List<String>)>[
      (chosen, const <String>[]),
      (blank, const <String>['2027-10-26 equity_snapshot 2027-10-26']),
    ]) {
      await f.alarmsUntil(kst(2027, 10, 27, 18, 0));
      final SafetyActionResult picked = await OperatorSafetyActions(f.rt).run(
        SafetyActionId.seasonalWindowChoice,
        args: const <String, String>{
          'work_id': 'PW-SEAS-A-IN-2027-10-29',
          'choice': 'AS_IS',
        },
      );
      expect(picked.level, UiLevel.ok, reason: picked.headline);
      await f.alarmsUntil(kst(2027, 10, 29, 21, 0));
      expect(f.failures(), failed);
      expect(perDay(f, 'BUY'), <String, int>{
        '2027-10-28': (sharesWanted(f) / 2).ceil(),
        '2027-10-29': sharesWanted(f) ~/ 2,
      });
    }
  }, timeout: _long);

  test(
    '🆕 R424(미결 513) 계절 A 청산 판정 날 — 아침에만 꺼짐 · 하루 통째로 꺼짐 = 남은 날로 다 판다',
    () async {
      final _Phone p = await opened(kst(2027, 4, 26, 8, 40));
      p.files.sim.execute(
        'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
        "VALUES ('KR', ?, 'P0S_A', 30, 10000, '2026-12-28', 'x')",
        <Object?>[human.inputs.aSymbol],
      );
      await p.alarmsUntil(kst(2027, 4, 27, 21, 0));
      for (final (DateTime back, Map<String, int> sold)
          in <(DateTime, Map<String, int>)>[
            (
              kst(2027, 4, 28, 9, 30),
              <String, int>{
                '2027-04-28': 10,
                '2027-04-29': 10,
                '2027-04-30': 10,
              },
            ),
            (
              kst(2027, 4, 29, 6, 30),
              <String, int>{'2027-04-29': 15, '2027-04-30': 15},
            ),
          ]) {
        final _Phone off = p.fork();
        await off.offUntil(back);
        await off.alarmsUntil(kst(2027, 5, 4, 21, 0));
        expect(off.failures(), isEmpty);
        expect(perDay(off, 'SELL'), sold);
        expect(off.work().first, startsWith('SEASONAL_WINDOW '));
        expect(off.work().first, isNot(contains('BLOCKED')));
        expect(off.alertsByMonth(), containsPair('2027-04 WATCHDOG_LATE', 1));
      }
    },
    timeout: _long,
  );

  test('🆕 R434(미결 581) 계절 A 청산의 마지막 날에 꺼짐 = 남은 주식을 다음 주문 때 한 번만 판다', () async {
    final _Phone p = await opened(kst(2027, 4, 26, 8, 40));
    p.files.sim.execute(
      'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
      "VALUES ('KR', ?, 'P0S_A', 30, 10000, '2026-12-28', 'x')",
      <Object?>[human.inputs.aSymbol],
    );
    await p.alarmsUntil(kst(2027, 4, 28, 21, 0));
    final _Phone oneDay = p.fork();
    await p.alarmsUntil(kst(2027, 4, 29, 21, 0));
    const Map<String, int> twoDays = <String, int>{
      '2027-04-28': 10,
      '2027-04-29': 10,
    };
    for (final (_Phone from, DateTime back, Map<String, int> sold)
        in <(_Phone, DateTime, Map<String, int>)>[
          // 하루 통째로 꺼짐 · 다음 거래일(5월 3일 = 대체공휴일 → 4일) 아침에 켜짐.
          (
            p,
            kst(2027, 5, 4, 6, 30),
            <String, int>{...twoDays, '2027-05-04': 10},
          ),
          // 낮에만 꺼짐 — 저녁 평가까지 돌아 «쉬지 않은 날»이다.
          (
            p,
            kst(2027, 4, 30, 18, 0),
            <String, int>{...twoDays, '2027-05-04': 10},
          ),
          // 다음 거래일 주문 시간까지 꺼짐 = 그다음 거래일(5일 = 어린이날).
          (
            p,
            kst(2027, 5, 4, 18, 0),
            <String, int>{...twoDays, '2027-05-06': 10},
          ),
          // 뒤의 이틀을 꺼짐 = 남은 둘을 한꺼번에.
          (
            oneDay,
            kst(2027, 5, 4, 6, 30),
            <String, int>{'2027-04-28': 10, '2027-05-04': 20},
          ),
        ]) {
      final _Phone off = from.fork();
      await off.offUntil(back);
      await off.alarmsUntil(kst(2027, 5, 7, 21, 0));
      expect(off.failures(), isEmpty, reason: '$back');
      expect(perDay(off, 'SELL'), sold, reason: '$back');
      expect(
        off.count("positions WHERE strategy_id = 'P0S_A' AND quantity > 0"),
        0,
      );
      expect(off.work().first, 'SEASONAL_WINDOW REEVALUATED');
      expect(off.alertsByMonth(), containsPair('2027-05 WATCHDOG_LATE', 1));
      final Iterable<String> resumed = off.alertsByMonth().keys.where(
        (String k) => k.endsWith('RESUME_COMPLETED'),
      );
      expect(resumed, hasLength(1));
    }
    // 켜져 있던 짝 = 사흘에 나눠 다 판다.
    await p.alarmsUntil(kst(2027, 5, 7, 21, 0));
    expect(perDay(p, 'SELL'), <String, int>{...twoDays, '2027-04-30': 10});
    expect(p.work().first, 'SEASONAL_WINDOW DONE');
  }, timeout: _long);

  test(
    '🔴 R504 계절 A 진입이 어긋난 해 — 이틀 산 뒤 «축소 진입»(미결 624) · 마지막 날을 놓침(630)',
    () async {
      int missed(_Phone p) => p.count(
        "alert_event WHERE code = '${AlertCodes.plannedOrdersMissed}'",
      );
      final _Phone on = await opened(kst(2027, 9, 28, 8, 40));
      await on.alarmsUntil(kst(2027, 10, 28, 16, 0));
      final int want = sharesWanted(on);
      final Map<String, int> twoDays = perDay(on, 'BUY');
      expect(twoDays.keys, <String>['2027-10-27', '2027-10-28']);
      final int bought = twoDays.values.fold(0, (int a, int b) => a + b);
      expect(bought, greaterThan(want ~/ 2));

      // 둘째 날 저녁에 꺼져 하루 쉰 날이 됐다 → 마지막 날 아침 재개가 진입을 막고 묻는다.
      for (final (String choice, Map<String, int> last)
          in <(String, Map<String, int>)>[
            // 절반(목표)보다 이미 많이 샀다 → 더 사지 않는다.
            ('REDUCED', const <String, int>{}),
            ('AS_IS', <String, int>{'2027-10-29': want - bought}),
          ]) {
        final _Phone f = on.fork();
        await f.offUntil(kst(2027, 10, 29, 7, 30));
        expect(f.work().last, 'SEASONAL_WINDOW BLOCKED');
        final SafetyActionResult picked = await OperatorSafetyActions(f.rt).run(
          SafetyActionId.seasonalWindowChoice,
          args: <String, String>{
            'work_id': 'PW-SEAS-A-IN-2027-10-29',
            'choice': choice,
          },
        );
        expect(picked.level, UiLevel.ok, reason: picked.headline);
        await f.alarmsUntil(kst(2027, 11, 3, 21, 0));
        expect(f.failures(), isEmpty, reason: choice);
        expect(perDay(f, 'BUY'), <String, int>{
          ...twoDays,
          ...last,
        }, reason: choice);
        expect(missed(f), 0, reason: choice);
        // 그달 월말 계획의 주문은 그대로 나갔다.
        expect(f.orders("trade_date = '2027-11-01'"), isNotEmpty);
      }

      // 마지막 날에 못 샀다 — 폰이 낮에 꺼짐 · 켜져 있었는데 그 종목이 거래정지. 그해에 더 사지 않으므로 한 번 말한다.
      await on.alarmsUntil(kst(2027, 10, 28, 21, 0));
      final _Phone off = on.fork();
      await off.offUntil(kst(2027, 10, 29, 18, 0));
      final _Phone blank = on.fork();
      blank.market.halted = (DateTime k, String s) =>
          s == human.inputs.aSymbol && _iso(k) == '2027-10-29';
      for (final _Phone f in <_Phone>[off, blank]) {
        await f.alarmsUntil(kst(2027, 11, 3, 21, 0));
        expect(f.failures(), isEmpty);
        expect(perDay(f, 'BUY'), twoDays);
        expect(missed(f), 1);
      }
      // 제대로 산 짝 = 조용하다.
      await on.alarmsUntil(kst(2027, 11, 3, 21, 0));
      expect(perDay(on, 'BUY').values.fold(0, (int a, int b) => a + b), want);
      expect(missed(on), 0);
    },
    timeout: _long,
  );

  test('한 주도 못 사는 대상이 있는 달 — 다 산 뒤 하루 꺼짐 · 하루 시세가 빔', () async {
    final _Phone off = await opened(kst(2027, 7, 29, 8, 40), cash: '1,000,000');
    await off.alarmsUntil(kst(2027, 8, 3, 21, 0));
    final List<String> bought = off.orders();
    expect(bought, isNotEmpty);
    final _Phone blank = off.fork();

    // 하루(08-04) 꺼짐 — 같은 값이라 더 살 것이 없다(값이 움직인 달은 한 해 시험의 갈래가 본다).
    await off.offUntil(kst(2027, 8, 5, 6, 30));
    await off.alarmsUntil(kst(2027, 8, 5, 21, 0));
    expect(off.orders(), bought);
    // R405(미결 514) — 0주 대상은 낸 것으로 센다: 주문한 날 끝난 계획을 재개가 다시 계산하지 않는다.
    expect(off.work(), <String>['MONTHLY_PLAN DONE']);
    expect(off.resumed(), isEmpty);

    // 08-04 · 08-05 종가가 빔 — 이 달에 할 일은 이미 없다.
    blank.market.down = (DateTime k, Market x) => x == Market.kr;
    await blank.alarmsUntil(kst(2027, 8, 5, 21, 0));
    expect(blank.orders(), bought);
    expect(
      blank.alertsByMonth().keys,
      isNot(contains('2027-08 RESUME_TRADING_HALTED')),
    );
    expect(
      blank.count(
        "trading_block WHERE flag_id = 'RESUME_INCOMPLETE' AND cleared_at IS NULL",
      ),
      0,
    );
  }, timeout: _long);

  test('계좌 돈이 모자라 못 산 대상이 있는 달 — 다 산 뒤 금이 오르고 하루 꺼짐', () async {
    // 첫 달은 다 산다 → 둘째 달 C 계좌에는 남은 돈이 거의 없다(R405 · 미결 514).
    final _Phone p = await opened(kst(2027, 1, 28, 8, 40), cash: '20,000,000');
    await p.alarmsUntil(kst(2027, 3, 3, 21, 0));
    // 세 세션(03-02 ~ 03-04)까지는 늦게 들어올 돈을 기다린다(03 §5-4).
    expect(p.work(), contains('MONTHLY_PLAN PLANNED'));
    await p.alarmsUntil(kst(2027, 3, 4, 21, 0));
    final List<String> bought = p.orders("trade_date = '2027-03-02'");
    expect(bought, isNotEmpty);
    expect(bought.join('\n'), isNot(contains('P0S_C 411060')));
    p.market.shape = (String s, String d) =>
        s == '411060' && d.compareTo('2027-03-04') > 0 ? 1.25 : 1;
    await p.offUntil(kst(2027, 3, 8, 6, 30));
    await p.alarmsUntil(kst(2027, 3, 8, 21, 0));
    expect(p.failures(), isEmpty);
    expect(p.work(), <String>['MONTHLY_PLAN DONE', 'MONTHLY_PLAN DONE']);
    expect(p.resumed(), isEmpty);
    expect(p.orders("trade_date > '2027-03-02'"), isEmpty);
  }, timeout: _long);

  // ── 한 해 전체(AAQ_SIM_FULL_YEAR=1) ──

  group('한 해 전체', () {
    const String cash = '20,000,000';
    final DateTime end = kst(2027, 11, 30, 21, 0);

    /// 월간 리포트 말고 난 알림.
    Map<String, int> alerts(_Phone p) => p.alertsByMonth()
      ..removeWhere(
        (String k, int n) => n == 1 && k.endsWith(' MONTHLY_REPORT_PUBLISHED'),
      );

    test('평온한 한 해 — 갈래 다섯(연금 한도 · 하루 꺼짐 · 사흘 결측 · 사흘 꺼짐 · 진입 판정 날 꺼짐)', () async {
      final _Phone p = await opened(kst(2026, 12, 29, 8, 40), cash: cash);

      // 갈래 — 그해 연금 납입이 이미 1,750만: 12월 계획은 남은 50만까지 · 1월 계획은 다시 처음부터.
      final _Phone pension = p.fork();
      pension.files.sim.execute(
        'INSERT INTO cash_flow (flow_id, trade_date, amount, currency, kind, note, recorded_at, account_alias) '
        "VALUES ('T-PENSION', '2026-12-29', 17500000, 'KRW', 'DEPOSIT', NULL, '2026-12-29T01:00:00.000Z', 'pension')",
      );
      await pension.alarmsUntil(kst(2027, 2, 3, 21, 0));
      expect(pension.failures(), isEmpty);
      expect(audit(pension, openedOn: '2026-12-29'), isEmpty);
      final List<(num, num)> used = <(num, num)>[
        for (final Row r in pension.q(
          'SELECT inputs, outputs FROM plan_snapshot ORDER BY plan_id',
        ))
          (
            num.parse(
              '${(jsonDecode(r['inputs']! as String) as Map<String, Object?>)['pension_used_this_year']}',
            ),
            <num>[
              for (final Object? a
                  in pension.outputs(r)['actions']! as List<Object?>)
                if (a case {
                  'kind': 'rampContribution',
                  'amount': final String won,
                })
                  num.parse(won),
            ].single,
          ),
      ];
      expect(used.map(((num, num) u) => u.$1), <num>[17500000, 0]);
      expect(used.first.$2, 500000);
      expect(used.last.$2, greaterThan(500000));

      // 갈래 — 2월 계획을 다 낸 뒤 금이 25% 오르고 하루(02-11) 꺼졌다 켜짐.
      await months(p, kst(2027, 2, 10, 21, 0));
      final _Phone day = p.fork();
      day.market.shape = (String s, String d) =>
          s == '411060' && d.compareTo('2027-02-10') > 0 ? 1.25 : 1;
      await day.offUntil(kst(2027, 2, 12, 6, 30));
      await day.alarmsUntil(kst(2027, 2, 15, 21, 0));
      expect(day.failures(), isEmpty);
      // 꺼져 있던 날의 평가는 나중에도 채우지 않는다.
      expect(
        audit(
          day,
          openedOn: '2026-12-29',
          unpriced: const <String>{'2027-02-11'},
        ),
        isEmpty,
      );
      // 리밸런싱은 달에 한 번 — 끝난 달의 가운데에 새 주문이 나가지 않는다(R405 · 미결 514).
      expect(day.orders("trade_date > '2027-02-01'"), isEmpty);

      // 갈래 둘 — 2월 마지막 사흘 종가가 비었다가 휴일에 되살아남 · 같은 사흘 폰이 꺼짐.
      // 재개는 «신중하게»(세션 3~5)지만 03-02 아침 그날 가격으로 막 세운 계획이라 접지 않는다(R474 · 미결 705) = 쉬지 않은 폰과 같은 주문.
      await months(p, kst(2027, 2, 23, 21, 0));
      final _Phone steady = p.fork();
      await steady.alarmsUntil(kst(2027, 3, 4, 21, 0));
      final List<String> march = steady.orders("trade_date > '2027-02-01'");
      expect(march, isNotEmpty);
      expect(march, everyElement(startsWith('2027-03-02 ')));
      final _Phone blank = p.fork();
      blank.market.down = (DateTime k, Market x) =>
          x == Market.kr && k.isBefore(DateTime.utc(2027, 2, 28));
      final _Phone off = p.fork();
      await off.offUntil(kst(2027, 2, 28, 12, 0));
      for (final _Phone f in <_Phone>[blank, off]) {
        await f.alarmsUntil(kst(2027, 3, 4, 21, 0));
        expect(f.weights().last, startsWith('2027-02-26 3 '));
        expect(f.work().last, steady.work().last);
        expect(f.orders("trade_date > '2027-02-01'"), march);
        expect(alerts(f)['2027-03 RESUME_COMPLETED'], 1);
      }

      // 갈래 — 계절 A 진입 판정 날(10-27) 아침에 꺼짐.
      await months(p, kst(2027, 10, 26, 21, 0));
      final _Phone missed = p.fork();
      await missed.offUntil(kst(2027, 10, 27, 9, 30));
      await missed.alarmsUntil(kst(2027, 11, 2, 21, 0));
      expect(missed.failures(), isEmpty);
      // R424(미결 513) — 늦게 판정해 묻고, 고르지 않은 채 사흘이 지나 닫혔다.
      expect(missed.seasonal(), <String>['2027-10-27 enter']);
      expect(missed.work(), contains('SEASONAL_WINDOW EXPIRED'));
      expect(missed.orders("strategy_id = 'P0S_A'"), isEmpty);

      await months(p, end);
      report(p, '평온');
      measure(p);
      expect(p.failures(), isEmpty);
      expect(audit(p, openedOn: '2026-12-29'), isEmpty);
      // 초기 진입 여섯 달 — 7%p 씩 42% 까지 · 그 뒤로는 그 달의 실제 비중(밴드 안).
      expect(
        p.weights().take(6).map((String w) => w.split(' ').skip(1).join(' ')),
        <String>[
          '1 B 0.070 A 0.000',
          '2 B 0.140 A 0.000',
          '3 B 0.210 A 0.000',
          '4 B 0.280 A 0.000',
          '5 B 0.350 A 0.000',
          '6 B 0.420 A 0.000',
        ],
      );
      expect(p.weights(), hasLength(11));
      expect(p.seasonal(), <String>['2027-10-27 enter']);
      expect(
        p.orders("strategy_id = 'P0S_A'").map((String o) => o.split(' ').first),
        <String>['2027-10-27', '2027-10-28', '2027-10-29'],
      );
      expect(p.orders("status <> 'FILLED' AND NOT $_carriedBuy"), isEmpty);
      expect(alerts(p), <String, int>{
        '2026-12 DEFENSIVE_FLOOR_BREACHED': 1,
        '2027-10 KRW_LIQUIDITY_LOW': 1,
      });
      expect(p.levels(), <String>['2026-12-29 NORMAL']);
    }, timeout: Timeout.none);

    test('9월에 시작한 한 해 — 계절 A 진입(두 번 미룸 → 12월) · 4월 청산 · 10월 다시', () async {
      final _Phone p = await opened(kst(2026, 9, 28, 8, 40), cash: cash);
      await months(p, kst(2027, 4, 27, 21, 0));
      // 갈래 — 청산 판정 날(04-28) 아침에 꺼짐: 다시 판정해 그날부터 판다(R424 · 미결 513 · SPEC v2.42 ③ 방어 방향 = 자동).
      final _Phone missed = p.fork();
      await missed.offUntil(kst(2027, 4, 28, 9, 30));
      await missed.alarmsUntil(kst(2027, 5, 6, 21, 0));
      expect(missed.failures(), isEmpty);
      expect(missed.seasonal().last, '2027-04-28 exit');
      expect(perDay(missed, 'SELL').keys, <String>[
        '2027-04-28',
        '2027-04-29',
        '2027-04-30',
      ]);
      expect(
        missed.count("positions WHERE strategy_id = 'P0S_A' AND quantity > 0"),
        0,
      );
      await months(p, end);
      report(p, '9월 시작');
      measure(p);
      expect(p.failures(), isEmpty);
      expect(audit(p, openedOn: '2026-09-28'), isEmpty);
      expect(p.seasonal(), <String>[
        '2026-10-28 defer',
        '2026-11-26 defer',
        '2026-12-28 lateEnter',
        '2027-04-28 exit',
        '2027-10-27 enter',
      ]);
      // 사흘로 나눠 사고판다 · 판 돈은 임시로 옮겨 두었다가(POT) 10월에 되판다.
      expect(
        p
            .orders("strategy_id IN ('P0S_A', 'P0S_POT')")
            .map((String o) => o.split(' '))
            .map((List<String> o) => '${o[0]} ${o[2]} ${o[4]}')
            .toSet(),
        <String>{
          '2026-12-28 P0S_A BUY',
          '2026-12-29 P0S_A BUY',
          '2026-12-30 P0S_A BUY',
          '2027-04-28 P0S_A SELL',
          '2027-04-29 P0S_A SELL',
          '2027-04-30 P0S_A SELL',
          '2027-05-04 P0S_POT BUY',
          '2027-10-27 P0S_A BUY',
          '2027-10-27 P0S_POT SELL',
          '2027-10-28 P0S_A BUY',
          '2027-10-29 P0S_A BUY',
        },
      );
      expect(p.orders("status <> 'FILLED' AND NOT $_carriedBuy"), isEmpty);
      expect(alerts(p), <String, int>{
        '2026-09 DEFENSIVE_FLOOR_BREACHED': 1,
        '2027-10 KRW_LIQUIDITY_LOW': 1,
      });
    }, timeout: Timeout.none);

    test('크게 떨어졌다 돌아온 해 — 방어 단계가 걸리고 풀린다', () async {
      final _Phone p = await opened(
        kst(2026, 12, 29, 8, 40),
        cash: cash,
        world: (_Market m) {
          bool storm(String d) =>
              d.compareTo('2027-06-07') >= 0 && d.compareTo('2027-08-02') < 0;
          m.shape = (String s, String d) => _line(d, const <(String, double)>[
            ('2027-06-04', 1),
            ('2027-07-05', 0.70),
            ('2027-07-23', 0.70),
            ('2027-09-24', 1),
          ]);
          m.macro = (String id, String d) => switch (id) {
            'VIXCLS' when storm(d) => 42,
            'VXVCLS' when storm(d) => 36,
            _ => null,
          };
        },
      );
      await months(p, end);
      report(p, '급락');
      expect(p.failures(), isEmpty);
      expect(audit(p, openedOn: '2026-12-29'), isEmpty);
      // −15% · −20% 에서 걸리고, 20거래일 유지와 회복 조건을 채운 날 한 단계씩 풀린다.
      expect(p.levels(), <String>[
        '2026-12-29 NORMAL',
        '2027-06-24 ALERT',
        '2027-06-30 REDUCED',
        '2027-09-06 ALERT',
        '2027-10-08 NORMAL',
      ]);
      // 떨어질 때 추세가 꺼진 몫을 팔고, 돌아온 달에 다시 산다(월말 다음 첫 거래일에만).
      final List<String> b = p.orders(
        "strategy_id = 'P0S_B' AND trade_date BETWEEN '2027-07-01' AND '2027-10-31'",
      );
      expect(
        b.map((String o) => '${o.split(' ')[0]} ${o.split(' ')[4]}').toSet(),
        <String>{
          '2027-07-01 SELL',
          '2027-08-02 SELL',
          '2027-09-01 BUY',
          '2027-10-01 BUY',
        },
      );
      // 10월 = 연금 계좌 돈이 모자라 목표만큼은 못 사지만 금 한 주 살 돈은 남았다(R417 · 미결 535 ⓒ — 전에는 0주).
      expect(b.where((String o) => o.startsWith('2027-10')).toList(), <String>[
        '2027-10-01 pension P0S_B 411060 BUY 1 FILLED',
      ]);
      expect(p.seasonal(), <String>['2027-10-27 enter']);
      knownDefect(
        '516',
        // SPEC 04 §2 — `ALERT`(−15%)의 조치 = 알림.
        want: () => expect(
          alerts(p).keys.where((String k) => k.startsWith('2027-06')),
          isNotEmpty,
        ),
        now: () => expect(alerts(p), <String, int>{
          '2026-12 DEFENSIVE_FLOOR_BREACHED': 1,
          '2027-10 KRW_LIQUIDITY_LOW': 1,
        }),
      );
    }, timeout: Timeout.none);

    test('종가가 며칠씩 비는 해 — 달 가운데 닷새 · 월말 앞날부터 나흘 · 계절 판정 전날 저녁', () async {
      final _Phone p = await opened(kst(2027, 6, 28, 8, 40), cash: cash);
      p.market.down = (DateTime k, Market x) {
        bool within(DateTime a, DateTime b) => !k.isBefore(a) && k.isBefore(b);
        return x == Market.kr &&
            (within(DateTime.utc(2027, 8, 18), DateTime.utc(2027, 8, 25, 12)) ||
                within(
                  DateTime.utc(2027, 9, 29, 12),
                  DateTime.utc(2027, 10, 5, 12),
                ) ||
                within(
                  DateTime.utc(2027, 10, 26, 16),
                  DateTime.utc(2027, 10, 27, 1),
                ));
      };
      await months(p, end);
      report(p, '결측');
      const Set<String> blank = <String>{
        '2027-08-18',
        '2027-08-19',
        '2027-08-20',
        '2027-08-23',
        '2027-08-24',
        '2027-09-29',
        '2027-09-30',
        '2027-10-01',
        '2027-10-26',
      };
      // 종가가 없는 날의 평가 · 그 종가가 있어야 서는 판정만 실패한다.
      expect(p.failures().toSet(), <String>{
        for (final String d in blank) '$d equity_snapshot $d',
        '2027-10-01 monthly_rebalance 2027-09-30',
      });
      // 9월 말 계획은 시세가 돌아온 다음 거래일에 선다(R409 · 미결 502 — 거래일 이틀까지) · 그 밖은 평온한 해와 같다.
      expect(
        audit(
          p,
          openedOn: '2027-06-28',
          unpriced: blank,
          late: const <String, String>{'2027-09-30': '2027-10-06'},
        ),
        isEmpty,
      );
      expect(p.orders("status <> 'FILLED'"), isEmpty);
      expect(
        p.orders("trade_date BETWEEN '2027-09-02' AND '2027-10-31'"),
        <String>[
          '2027-10-06 pension P0S_B 133690 BUY 6 FILLED',
          '2027-10-06 pension P0S_B 411060 BUY 9 FILLED',
        ],
      );
      // 전날 저녁 종가 하나가 비었어도 판정 앞에 먼저 받아 제때 판정한다(R424 · 미결 513). 다만 그 저녁의 평가가 없어 «하루 쉰 날»이라
      // 재개가 진입을 막고 사람에게 묻는다(R76 · R77) — 고르지 않은 해라 사지 않고 기한 뒤 닫힌다(고르면 사는 것 = 위 «판정 날 아침» 시험).
      expect(p.seasonal(), <String>['2027-10-27 enter']);
      expect(p.work(), contains('SEASONAL_WINDOW EXPIRED'));
      // 미결 515 — 폰은 켜져 있었는데 시세가 빈 날마다 «재개» 알림이 함께 쌓인다.
      // 그 달에 살 것을 다 샀으므로 «매매 멈춤»은 없다(R405 · 미결 514).
      expect(alerts(p), <String, int>{
        '2027-06 DEFENSIVE_FLOOR_BREACHED': 1,
        '2027-08 DATA_SOURCE_DOWN': 5,
        '2027-08 RESUME_DATA_GAP': 5,
        '2027-08 RESUME_COMPLETED': 5,
        '2027-09 DATA_SOURCE_DOWN': 2,
        '2027-09 RESUME_DATA_GAP': 1,
        '2027-09 RESUME_COMPLETED': 1,
        '2027-10 RESUME_COMPLETED': 3,
        '2027-10 RESUME_DATA_GAP': 3,
        // 평가 둘 · 월말 계획 하나 · 10-05 아침의 늦은 계획 하나(그 앞 종가도 아직 비어 다음 날로 미룸).
        '2027-10 DATA_SOURCE_DOWN': 4,
        // 고르지 않은 계절 진입을 기한(10-29) 다음 거래일에 닫은 회차.
        '2027-11 RESUME_COMPLETED': 1,
      });
    }, timeout: Timeout.none);

    test('나스닥이 크게 오르고 코스닥이 떨어진 해 — 밴드를 벗어나 판다 · 계절 A 는 미룬다', () async {
      final _Phone p = await opened(
        kst(2026, 12, 29, 8, 40),
        cash: cash,
        world: (_Market m) => m.shape = (String s, String d) => switch (s) {
          '133690' => _line(d, const <(String, double)>[
            ('2027-07-05', 1),
            ('2027-08-27', 1.6),
          ]),
          'KQ11' => _line(d, const <(String, double)>[
            ('2027-08-02', 1),
            ('2027-09-30', 0.7),
          ]),
          _ => 1,
        },
      );
      await months(p, end);
      report(p, '급등');
      expect(p.failures(), isEmpty);
      expect(audit(p, openedOn: '2026-12-29'), isEmpty);
      // 밴드를 넘은 두 달은 42% 로 되돌린다 · 오른 것을 팔고 덜 오른 것을 산다.
      expect(
        p.weights().where(
          (String w) =>
              w.startsWith('2027-07-30') || w.startsWith('2027-08-31'),
        ),
        <String>[
          '2027-07-30 8 B 0.420 A 0.000',
          '2027-08-31 9 B 0.420 A 0.000',
        ],
      );
      // 8월 = 매도 대금이 들어오기 전이라 사려던 6주를 그대로 다음 거래일로 넘겨 산다(R435).
      expect(p.orders("trade_date > '2027-06-30'"), <String>[
        '2027-08-02 pension P0S_B 133690 SELL 5 FILLED',
        '2027-08-02 pension P0S_B 411060 BUY 6 SKIPPED',
        '2027-08-03 pension P0S_B 411060 BUY 6 FILLED',
        '2027-09-01 pension P0S_B 133690 SELL 5 FILLED',
        '2027-09-01 pension P0S_B 411060 BUY 6 FILLED',
      ]);
      expect(p.seasonal(), <String>['2027-10-27 defer', '2027-11-26 defer']);
      expect(alerts(p), <String, int>{'2026-12 DEFENSIVE_FLOOR_BREACHED': 1});
    }, timeout: Timeout.none);
  }, skip: _skipFull);
}
