// 🆕 R493 — «안내만 받기» 모의 이어 돌리기의 세상(시험 받침): 시작 → 월말 계획 → 안내 → 사람이 기록 → 다음 달 계획까지 한 원장에서 날짜를 잇는다.
//
// 재료 = `sim_full_year_test.dart` 와 같다(실물 SQLite 원장 · 앱의 진짜 엔진 · 잡 실행기 · 알람 계획 · 개시 창구 · 기록 창구 ·
// 가짜 = 시계 · 시세 · 매크로 · 바깥 망 0). 앞부분(세상 · 폰)은 그 파일을 베낀 것이고, 깨어날 때마다 사람이 하는 일(`person`)이 더 있다.
//
// 🔵 한 해 전체는 `AAQ_SIM_FULL_YEAR=1` 일 때만 돈다.
// 🔴 못 보는 것 — 실제 KIS · FRED 응답의 꼴과 시각, 실기기의 알람 · 절전, 사람이 실제로 산 값.

import 'dart:convert';
import 'dart:io';

import 'package:app_operator_android/app/operator_advice.dart';
import 'package:app_operator_android/app/operator_command_api.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_settings_actions.dart';
import 'package:app_operator_android/engine/data_job_runners.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/job_runners.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operator_engine.dart';
import 'package:app_operator_android/engine/seed_loader.dart';
import 'package:app_operator_android/platform/engine_host.dart'
    show alarmPlanFor;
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
final Object kSkipFullYear = Platform.environment[_fullEnv] == '1'
    ? false
    : '한 해 전체 — $_fullEnv=1 일 때만';

const Timeout kSimLong = Timeout(Duration(minutes: 5));

const String _dev = '3f2b8c1e-9a4d-4b6f-8e2a-1c5d7f9b0a3e';

/// 기기 시계 = 서버 시각(시각 확인이 된 폰).
class _Trusted implements TrustedClock {
  _Trusted(this.clock);
  final Clock clock;
  @override
  DateTime? trustedNowUtc() => clock.nowUtc();
}

String isoDay(DateTime d) => d.toIso8601String().substring(0, 10);
DateTime dayOf(String iso) => DateTime.parse('${iso}T00:00:00Z');
DateTime kstOf(DateTime utc) => utc.add(const Duration(hours: 9));

/// [from] ~ [to](둘 다 포함) 날마다.
Iterable<DateTime> _days(DateTime from, DateTime to) =>
    Iterable<DateTime>.generate(
      to.isBefore(from) ? 0 : to.difference(from).inDays + 1,
      (int i) => from.add(Duration(days: i)),
    );

/// 시드 끝(금) — 연습 시세의 기준일.
const String _anchor = '2026-08-14';

/// 연습 시세 — 날짜만으로 정해지는 값 · 바깥 망 0 · 가짜 시계가 가리키는 때까지 나온 것만 준다.
class PracticeMarket implements DailyQuoteFeed {
  PracticeMarket(this._clock);

  final Clock _clock;

  /// 시세 창구 장애 — 참이면 그 시장 일봉을 못 준다(KST 시각 · 시장).
  bool Function(DateTime kst, Market market) down = (_, _) => false;

  /// 그날 그 종목에 곱하는 값(1 = 평온).
  double Function(String symbol, String day) shape = (_, _) => 1;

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
    final int n = dayOf(day).difference(dayOf(_anchor)).inDays;
    final double wave = ((n * 37) % 11 - 5) / 1000;
    final double f = (1 + 0.0004 * n) * (1 + wave) * shape(symbol, day);
    final double? kr = _krBase[symbol];
    if (kr != null) return ((kr * f) / 5).roundToDouble() * 5;
    final double? b = _base[symbol];
    if (b == null) throw ArgumentError.value(symbol, 'symbol', '연습 시세 없음');
    return (b * f * 100).roundToDouble() / 100;
  }

  DateTime get _kst => kstOf(_clock.nowUtc());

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

    final List<QuoteBar> bars = _days(dayOf(from), dayOf(to))
        .where((DateTime d) => cal.isSession(TradeDate(isoDay(d))) && closed(d))
        .map((DateTime d) => barOf(isoDay(d)))
        .toList();
    return QuoteFetch(
      bars: bars,
      pageBodies: <String>['$symbol $from $to ${bars.length}'],
      attempts: 1,
    );
  }

  Future<KisPrice> price(String code) async {
    final String today = isoDay(_kst);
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
          dayOf(r.url.queryParameters['cosd']!),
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
          .map((DateTime d) => '${isoDay(d)},${macro(id, isoDay(d)) ?? v}'),
      '',
    ].join('\n');
  }

  // 이틀 늦게 나온다.
  String _ofr() => <String>[
    'date,OFR FSI,Credit',
    ..._days(
      dayOf('2026-08-01'),
      _kst.subtract(const Duration(days: 2)),
    ).where(_weekday).map((DateTime d) => '${isoDay(d)},-2.7,-1.1'),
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

/// 돌아간 회차 하나.
typedef RanJob = ({DateTime at, String job, JobRun<Object?> run});

/// 운영 폰 하나 — 원장 · 엔진 · 알람을 앱과 같은 부품으로 잇는다.
class AdvisoryPhone {
  AdvisoryPhone(this.operations, this.human, DateTime start, {Directory? dir})
    : clock = FakeClock(start) {
    files = openFiles(dir ?? tempLedgerDir(), clock);
    addTearDown(files.close);
    final _Trusted trusted = _Trusted(clock);
    market = PracticeMarket(clock);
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
    advice = OperatorAdvice(rt, hasBody: (String _) => true);
    api = OperatorCommandApi(rt, advice: advice);
  }

  final OperationsConfig operations;
  final P0sHumanDecision human;
  final FakeClock clock;
  late final LedgerFiles files;
  late final PracticeMarket market;
  late final OperatorRuntime rt;
  late final OperatorEngine engine;
  final JobCalendars cals = calendars();
  final List<(DateTime, FgsStatus)> shown = <(DateTime, FgsStatus)>[];
  final List<RanJob> ran = <RanJob>[];
  late final OperatorAdvice advice;
  late final OperatorCommandApi api;
  Future<void>? _pending;

  /// 깨어남이 끝난 뒤 사람이 하는 일(없으면 아무것도 안 한다).
  Future<void> Function(AdvisoryPhone p)? person;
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
    final String yesterday = isoDay(
      kstOf(clock.now).subtract(const Duration(days: 1)),
    );
    if (_stampedThrough != yesterday) {
      LedgerHashStamper(files.sim, clock: clock).stampThrough(yesterday);
      _stampedThrough = yesterday;
    }
    await person?.call(this);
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
  AdvisoryPhone fork() {
    final AdvisoryPhone p = AdvisoryPhone(
      operations,
      human,
      clock.now,
      dir: copyLedger(),
    );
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
  Future<void> open(String cash, OperatingMode mode) async {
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
      args: <String, String>{'operating_mode': mode.wire},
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
    for (final RanJob r in ran.where(
      (RanJob x) => x.run.status == JobStatus.failed,
    ))
      '${isoDay(kstOf(r.at))} ${r.job} ${r.run.sessionDay.yyyyMmDd}',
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
      ?_weightLine(r),
  ];

  String? _weightLine(Row r) => switch (outputs(r)) {
    {
      'month_index': final Object? m,
      'weights_after': final List<Object?> after,
    } =>
      '${r['as_of_trade_date']} $m ${<String>['B', 'A'].map((String s) => '$s ${_weightOf(after, s)}').join(' ')}',
    _ => null,
  };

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
      final String m = isoDay(kstOf(DateTime.parse(r['raised_at']! as String)))
          .substring(0, 7);
      final String k = '$m ${r['code']}';
      out[k] = (out[k] ?? 0) + 1;
    }
    return out;
  }
}

/// 안내 [a] 를 [quantity] 주만큼 [day] 의 연습 시세로 적는다.
Future<CommandReceipt> recordAdvice(
  AdvisoryPhone p,
  AdviceItem a, {
  int? quantity,
  String? day,
  double? price,
  List<String> retry = const <String>[],
}) => p.api.recordManualFill(
  ManualFillSubmission(
    adviceId: a.adviceId,
    retryCodes: retry,
    input: ManualFillInput(
      tradeDate: TradeDate(day ?? isoDay(kstOf(p.clock.now))),
      symbol: a.symbol,
      side: a.side,
      quantityText: '${quantity ?? int.parse(a.prefillQuantityText!)}',
      priceText:
          '${(price ?? p.market.closeOf(a.symbol!, day ?? isoDay(kstOf(p.clock.now)))).round()}',
      accountAlias: a.accountAlias,
    ),
  ),
);

/// 안내가 나오면 그 자리에서 다 따르는 사람.
Future<void> followsAll(AdvisoryPhone p) async {
  final DateTime k = kstOf(p.clock.now);
  if (k.hour < 9 || !p.cals.kr.isSession(TradeDate(isoDay(k)))) return;
  for (final AdviceItem a in (await p.inbox()).rows) {
    if (a.effectiveStatus != AdviceStatus.open) continue;
    final CommandReceipt r = await recordAdvice(p, a);
    expect(
      r.state,
      CommandState.executed,
      reason: '${a.adviceId} ${r.stateLabel}',
    );
  }
}

/// 안내함 · 안내 · 보유 읽기.
extension AdvisoryReads on AdvisoryPhone {
  Future<ListResult<AdviceItem>> inbox() => advice.watchInbox().first;

  /// 안내 — «날 전략 종목 방향 수량 상태».
  List<String> advices([String where = '1 = 1']) => <String>[
    for (final Row r in q(
      'SELECT a.trade_date, i.strategy_id, a.symbol, a.side, a.quantity, a.status FROM advice a '
      'JOIN order_intents i ON i.intent_id = a.intent_id WHERE $where '
      'ORDER BY a.trade_date, i.strategy_id, a.symbol, a.side',
    ))
      r.values.join(' '),
  ];

  /// 보유 — «전략 종목» → 수량.
  Map<String, int> held() => <String, int>{
    for (final Row r in q(
      'SELECT strategy_id, symbol, quantity FROM positions ORDER BY strategy_id, symbol',
    ))
      '${r['strategy_id']} ${r['symbol']}': r['quantity']! as int,
  };
}

/// 어느 사람이든 지켜야 하는 것 — 돈 · 보유를 기록만으로 다시 센 값 = 마지막 평가 · 대사 맞음 · 열린 차단 0 · 해시 사슬 성함.
List<String> auditAdvisory(AdvisoryPhone p, {required String openedOn}) {
  final List<String> bad = <String>[];
  final Map<String, double> cash = <String, double>{};
  final Map<String, int> held = <String, int>{};
  for (final Row r in p.q('SELECT account_alias, amount FROM cash_flow')) {
    final String a = r['account_alias']! as String;
    cash[a] = (cash[a] ?? 0) + (r['amount']! as num);
  }
  for (final Row r in p.q(
    'SELECT account_alias, symbol, side, quantity, price, commission, tax FROM executions '
    "WHERE fill_origin = 'MANUAL' ORDER BY rowid",
  )) {
    final int sign = r['side'] == 'BUY' ? 1 : -1;
    final int n = r['quantity']! as int;
    final String a = r['account_alias']! as String;
    final String s = r['symbol']! as String;
    cash[a] =
        (cash[a] ?? 0) -
        sign * n * (r['price']! as num) -
        (r['commission']! as num) -
        (r['tax']! as num);
    held['$a $s'] = (held['$a $s'] ?? 0) + sign * n;
    if (cash[a]! < -0.5) bad.add('$a 현금 음수 ${cash[a]}');
    if (held['$a $s']! < 0) bad.add('$a $s 보유 음수');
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
    bad.add('다시 센 돈 $sumCash + $sumHeld ≠ ${last.values}');
  }
  if (p.count('reconciliation_log WHERE matched <> 1') != 0) {
    bad.add('대사 불일치');
  }
  bad.addAll(<String>[
    for (final Row r in p.q(
      'SELECT flag_id FROM trading_block WHERE cleared_at IS NULL',
    ))
      '열린 차단 ${r['flag_id']}',
  ]);
  if (p.count('broker_orders') != 0) bad.add('증권사 주문이 있다');
  if (p.failures().isNotEmpty) bad.add('실패 ${p.failures()}');
  final LedgerIntegrityVerdict v = ledgerChainVerdictOf(p.files.sim);
  final int stamped = dayOf(isoDay(kstOf(p.clock.now)))
      .difference(dayOf(openedOn))
      .inDays;
  if (!v.ok || v.daysChecked != stamped) {
    bad.add('사슬 ok=${v.ok} ${v.daysChecked} ≠ $stamped');
  }
  return bad;
}

/// 월간 리포트 말고 난 알림.
Map<String, int> alertsOf(AdvisoryPhone p) => p.alertsByMonth()
  ..removeWhere((String k, int n) => k.endsWith(' MONTHLY_REPORT_PUBLISHED'));
