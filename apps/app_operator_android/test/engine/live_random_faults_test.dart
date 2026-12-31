// 실전 넉 달 무작위 고장(설계 13 §8 R413) — 실전 커밋 01-27 → 관찰 → 승격 → 2027-04-30 까지 한 원장에서 이어 돌리면서 고장을 섞는다.
//
// 씨앗 하나 = 고장 일정 하나([_planOf] · `Random(seed)` 만 쓴다 → 같은 씨앗은 늘 같은 결과). 고장은 한 줄 글로 적혀([_Fault]) 그대로
// 다시 돌릴 수 있고, 실패한 일정은 [_shrink] 가 하나씩 빼 보며 줄인다.
//
// 재료: 실물 SQLite 원장(임시 폴더) · 앱의 진짜 엔진 · 잡 실행기 · 알람 계획 · 위저드 · 승격 · `KisSessions` · `KisOrderBroker`.
// 가짜 = 시계 · 시세 · 원격 리스 · 바깥 감시 · KIS 서버. 바깥 망 0 · 진짜 키 0.
// [_World] = 폰이 꺼지거나 죽어도 남는 것(시계 · 시세 · 증권사 · 금고) · [_Phone] = 원장 하나를 연 앱 하나.
//
// 🔴 «잡 도중 끊김» = 폰이 시계를 읽거나 바깥을 부르는 자리마다 한 걸음으로 세고, 정한 걸음에서 원장 파일(`-wal` 포함)을 그 순간 그대로
//    베낀 뒤 앱을 버린다 → 커밋하지 못한 것은 사라지고 이미 나간 주문은 증권사에 남는다(전원이 나간 것과 같다).
// 🔵 평소(CI)에는 정해진 씨앗 몇 개와 이름 붙은 재현만 돈다. 많은 씨앗은 켤 때만 —
//    `AAQ_FAULT_SEEDS=1-40`(실전) · `AAQ_FAULT_SIM_SEEDS=1-40`(모의) · `AAQ_FAULT_LIST=파일`(한 줄에 일정 하나 · «모의 »로 시작하면
//    모의) · 한 일정만 자세히 = `AAQ_FAULT_PLAN='off 2027-02-01T08:30 2027-02-02T06:30; …'`(`|` 로 여럿 · 모의는 `AAQ_FAULT_SIM=1`) ·
//    실패를 줄이기 = `AAQ_FAULT_SHRINK=1` · 결과 줄 = `AAQ_FAULT_OUT` 파일.
// 🔵 이름 붙은 재현 열 = R413 이 찾고 R417 이 고친 결함(설계 01 §8 미결 535 ~ 539) 일곱 + 그날 다시 하기(미결 576 · 584) 둘 + 쉰 다음 날
//    접수 순간의 끊김(미결 708) 하나.
//    판정([_audit])을 결함에 맞춰 늦추지 않는다.
// 🔴 못 보는 것 — 실제 KIS · FRED 응답의 꼴과 시각, 실기기의 알람 · 절전 · 생체, Supabase · healthchecks · 파일 백업.
// 🔴 화면 · 알림의 글자는 보지 않는다 — 코드 · 상태 · 수량 · 건수만 본다.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random, exp, log, max;

import 'package:app_operator_android/app/operator_command_api.dart';
import 'package:app_operator_android/app/operator_handover.dart';
import 'package:app_operator_android/app/operator_live_promotion.dart';
import 'package:app_operator_android/app/operator_pledge.dart'
    show OperatorSafetyActions;
import 'package:app_operator_android/app/operator_rule_change.dart'
    show OperatorRuleChangeGateRepository;
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_settings_actions.dart';
import 'package:app_operator_android/engine/data_job_runners.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/job_runners.dart';
import 'package:app_operator_android/engine/kis_sessions.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operations_loader.dart';
import 'package:app_operator_android/engine/operator_engine.dart';
import 'package:app_operator_android/engine/seed_loader.dart';
import 'package:app_operator_android/platform/android_ops.dart' show AlarmItem;
import 'package:app_operator_android/platform/engine_host.dart'
    show alarmPlanFor;
import 'package:app_operator_android/platform/human_inputs_loader.dart';
import 'package:app_operator_android/platform/wake_retry.dart';
import 'package:app_operator_android/secret/secret_handoff.dart';
import 'package:broker_gateway/broker_gateway.dart'
    show
        KisCredentials,
        KisEnvironment,
        KisKeySet,
        KisOrderBroker,
        KisPrice,
        KisRateGate,
        KisRestClient,
        KisTokenStore,
        storeKisCredentials;
import 'package:core_engine/core_engine.dart'
    show
        AmountSizing,
        BiometricOutcome,
        DailyQuoteFeed,
        ExchangeCalendar,
        JobHeartbeat,
        LedgerIntegrityVerdict,
        LiveObservationConfig,
        Market,
        OperationsConfig,
        OrderTarget,
        PingStatus,
        PriceAdjust,
        QuoteBar,
        QuoteFeedDown,
        QuoteFetch,
        QuoteKind,
        TrustedClock,
        frozenExchangeCalendar,
        kP0sBuyCostRate,
        kReconRecheckDelay,
        orderTargetFromJson,
        p0sRegimeConfigHash;
import 'package:core_engine/testing.dart'
    show FakeLeaseGate, FakeWatchdogRemote, MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        DailySignalJob,
        FredClient,
        LedgerHashStamper,
        OfrClient,
        P0sHumanDecision,
        SqliteCredentialRegistry,
        ledgerChainVerdictOf;
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;
import 'package:sqlite3/sqlite3.dart' show Database, Row;
import 'package:trading_runtime/trading_runtime.dart'
    show JobBody, JobCalendars, JobOccurrence, JobRun, JobStatus;

import '../app/handover_screen.dart';
import 'support.dart';

const String _dev = '3f2b8c1e-9a4d-4b6f-8e2a-1c5d7f9b0a3e';

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);
DateTime _day(String iso) => DateTime.parse('${iso}T00:00:00Z');
DateTime _kstOf(DateTime utc) => utc.add(const Duration(hours: 9));

/// UTC 때가 속한 KST 날.
String _kstDay(DateTime utc) => _iso(_kstOf(utc));

/// KST «2027-02-01T09:10» ↔ UTC.
DateTime _at(String kst) =>
    DateTime.parse('$kst:00Z').subtract(const Duration(hours: 9));
String _text(DateTime utc) => _kstOf(utc).toIso8601String().substring(0, 16);

/// [from] ~ [to](둘 다 포함) 날마다.
Iterable<DateTime> _days(DateTime from, DateTime to) =>
    Iterable<DateTime>.generate(
      to.isBefore(from) ? 0 : to.difference(from).inDays + 1,
      (int i) => from.add(Duration(days: i)),
    );

// ── 고장 ──

/// 고장 하나 — «종류 시작 끝 이름=값 …»(KST) 한 줄로 적고 읽는다.
///
/// - `off` 폰이 꺼져 있다 · `open` 사람이 그때 앱을 연다(고장이 아니라 깨어남 하나 더)
/// - `kill` 시작 뒤 `step` 걸음째에 앱이 죽고 끝에 다시 켜진다(잡 도중 끊김) · 걸음 대신 `at` + `symbol` = 그날 그 종목 주문이 그
///   상태(RESERVED · SUBMITTING · SUBMITTED)가 된 첫 걸음 · BOOKED = 증권사는 접수했는데 앱은 아직 못 적은 때
/// - `down` 계좌 조회 · 주문이 HTTP 500 — `account`(없으면 셋 다) · `only`=fills · balance · order(없으면 다)
/// - `lost` 주문 응답을 잃는다 — `booked`=1 접수됨 · 0 접수도 안 됨 · `symbol`
/// - `fill` 그때 낸 주문의 체결 — `after` 분 뒤 `percent` % · 남은 몫은 다시 `rest` 분 뒤(없으면 그날 실효) · `symbol`
/// - `hide` 체결 조회에서 그 종목 줄이 빠진다 — `symbol`
/// - `quotes` 시세가 빈다 — `market`=KR · US · MACRO(없으면 다) · `empty`=1 이면 오류 대신 그날부터의 봉이 없다
/// - `ping` 바깥 알림(핑)이 실패한다
class _Fault {
  const _Fault(this.kind, this.from, this.to, [this.args = const {}]);

  factory _Fault.parse(String line) {
    final [String kind, String from, String to, ...List<String> rest] = line
        .trim()
        .split(RegExp(r'\s+'));
    return _Fault(kind, _at(from), _at(to), <String, String>{
      for (final String a in rest) a.split('=').first: a.split('=').last,
    });
  }

  final String kind;
  final DateTime from, to;
  final Map<String, String> args;

  int? n(String k) => args[k] == null ? null : int.parse(args[k]!);
  bool on(DateTime t) => !t.isBefore(from) && t.isBefore(to);
  bool of(String k, String v) => args[k] == null || args[k] == v;

  @override
  String toString() => <String>[
    kind,
    _text(from),
    _text(to),
    for (final MapEntry<String, String> a in args.entries)
      '${a.key}=${a.value}',
  ].join(' ');
}

List<_Fault> _faults(String text) => <_Fault>[
  for (final String l in text.split(RegExp('[;\n]')))
    if (l.trim().isNotEmpty) _Fault.parse(l),
];

/// 잡이 도는 때(KST 분) — 고장 시각의 대부분을 이 둘레에 둔다.
const List<int> _jobMinutes = <int>[
  425, 450, 480, 545, 550, 550, 550, 945, 945, 1110, 1200, 1230, //
];

/// 씨앗 → 고장 일정. [anchors] = 고장을 몰아 둘 날(월말 다음 첫 거래일 등) · 고장은 [from] ~ [to] 안에서 끝난다.
List<_Fault> _planOf(
  int seed, {
  required List<String> anchors,
  required DateTime from,
  required DateTime to,
  required bool live,
}) {
  final Random r = Random(seed);
  T pick<T>(List<T> of) => of[r.nextInt(of.length)];
  const List<String> liveKinds = <String>[
    'off', 'off', 'off', 'off', 'kill', 'kill', 'kill', 'kill', 'down', //
    'down', 'down', 'down', 'lost', 'lost', 'lost', 'fill', 'fill', 'fill', //
    'fill', 'hide', 'hide', 'quotes', 'quotes', 'quotes', 'ping', 'open', //
    'open',
  ];
  const List<String> simKinds = <String>[
    'off', 'off', 'off', 'kill', 'kill', 'kill', 'quotes', 'quotes', //
    'quotes', 'ping', 'open',
  ];
  // 하루 중 때 — 주문 응답 · 체결 고장은 대개 09:10 앞에서 시작하고, 끊김은 대개 잡이 도는 바로 그 깨어남에 걸린다.
  int minuteOf(String kind) {
    if (r.nextInt(100) < 20) return r.nextInt(1440);
    return switch (kind) {
      'lost' || 'fill' => 530 + r.nextInt(20),
      'kill' => pick(_jobMinutes) - r.nextInt(3),
      _ => pick(_jobMinutes) + r.nextInt(41) - 20,
    };
  }

  Duration span(List<int> minutes) => Duration(
    minutes: max(1, (pick(minutes) * (0.5 + r.nextDouble())).round()),
  );
  final int range = to.difference(from).inDays;
  final List<_Fault> out = <_Fault>[];
  final int clusters = 1 + r.nextInt(3);
  for (int c = 0; c < clusters; c++) {
    final DateTime day = r.nextInt(100) < 85
        ? _at('${pick(anchors)}T00:00')
              .add(Duration(days: pick(<int>[-1, 0, 0, 0, 1, 2])))
        : _at('${_kstDay(from)}T00:00').add(Duration(days: r.nextInt(range)));
    final int count = 2 + r.nextInt(3);
    for (int i = 0; i < count; i++) {
      final String kind = pick(live ? liveKinds : simKinds);
      DateTime a = day.add(
        Duration(days: pick(<int>[0, 0, 1, 2]), minutes: minuteOf(kind)),
      );
      final String? account = pick(<String?>[
        null, 'general', 'general', 'pension', 'pension', 'isa', //
      ]);
      final String? symbol = pick(<String?>[
        null, '0085P0', '411060', '133690', //
      ]);
      Duration len = switch (kind) {
        'off' => span(<int>[10, 60, 240, 720, 1440, 1440, 2880, 5760, 10080]),
        'kill' => span(<int>[1, 3, 20, 120, 900, 1440, 2880]),
        'open' => Duration.zero,
        'quotes' => span(<int>[60, 720, 1440, 2880, 5760]),
        'lost' || 'fill' => span(<int>[60, 600, 1440, 2880, 5760]),
        _ => span(<int>[5, 30, 120, 480, 1440, 2880, 4320]),
      };
      if (a.isBefore(from)) a = from.add(Duration(minutes: r.nextInt(600)));
      if (!a.isBefore(to)) a = to.subtract(const Duration(days: 1));
      if (a.add(len).isAfter(to)) len = to.difference(a);
      out.add(
        _Fault(kind, a, a.add(len), <String, String>{
          ...switch (kind) {
            'kill' => <String, String>{
              'step': '${exp(r.nextDouble() * log(120)).ceil()}',
            },
            'down' => <String, String>{
              'account': ?account,
              'only': ?pick(<String?>[null, null, 'fills', 'balance', 'order']),
            },
            'lost' => <String, String>{
              'booked': '${r.nextInt(2)}',
              'symbol': ?symbol,
            },
            'fill' => switch (r.nextInt(4)) {
              0 => <String, String>{'after': '0'},
              1 => <String, String>{'after': '${30 + r.nextInt(330)}'},
              2 => <String, String>{
                'percent': '${r.nextInt(100)}',
                'symbol': ?symbol,
              },
              _ => <String, String>{
                'after': '${r.nextInt(30)}',
                'percent': '${r.nextInt(100)}',
                'rest': '${10 + r.nextInt(300)}',
                'symbol': ?symbol,
              },
            },
            'hide' => <String, String>{'symbol': ?symbol},
            'quotes' => <String, String>{
              'market': ?pick(<String?>[null, 'KR', 'KR', 'US', 'MACRO']),
              if (r.nextBool()) 'empty': '1',
            },
            _ => const <String, String>{},
          },
        }),
      );
    }
  }
  return out..sort((_Fault a, _Fault b) => a.from.compareTo(b.from));
}

// ── 폰 밖의 세상 ──

/// 돌아간 회차 하나.
typedef _Ran = ({DateTime at, String job, JobRun<Object?> run});

/// 폰이 죽어도 남는 것 — 시계 · 시세 · 증권사 · 금고 · 고장 일정 · 지나온 기록.
class _World {
  _World(this.operations, this.human, DateTime start, this.faults)
    : clock = FakeClock(start);

  final OperationsConfig operations;
  final P0sHumanDecision human;
  final FakeClock clock;
  final List<_Fault> faults;
  final MemorySecretVault vault = MemorySecretVault();
  final FakeLeaseGate lease = FakeLeaseGate();
  final JobCalendars cals = calendars();
  late final _Market market = _Market(this);
  late final _Kis kis = _Kis(this);
  final List<_Ran> ran = <_Ran>[];
  final List<String> thrown = <String>[];

  /// 바깥 감시에 닿은 실패 핑(때 · 체크) — 앱의 알림이 아니라 «그 잡이 실패했다»는 메일이다.
  final List<(DateTime, String)> failPings = <(DateTime, String)>[];

  /// 끊김마다 지나온 걸음 · 실제로 끊긴 때.
  final Map<_Fault, int> steps = Map<_Fault, int>.identity();
  final List<String> killed = <String>[];

  /// 실주문을 켠 때.
  DateTime? promotedAt;

  DateTime get now => clock.now;

  /// 지난 열흘 안에 시세 고장이 있었나.
  bool get quotesBlankLately => faults.any(
    (_Fault f) =>
        f.kind == 'quotes' &&
        !now.isBefore(f.from) &&
        now.isBefore(f.to.add(const Duration(days: 10))),
  );

  Iterable<_Fault> active(String kind) =>
      faults.where((_Fault f) => f.kind == kind && f.on(now));

  /// [t] 에 폰이 꺼져 있으면 켜지는 때(겹친 고장은 이어서).
  DateTime onFrom(DateTime t) {
    DateTime at = t;
    for (bool moved = true; moved;) {
      moved = false;
      for (final _Fault f in faults) {
        if (f.kind == 'off' && f.on(at)) {
          at = f.to;
          moved = true;
        }
      }
    }
    return at;
  }
}

/// 시드 끝(금) — 연습 시세의 기준일.
const String _anchor = '2026-08-14';

/// 연습 시세 — 날짜만으로 정해지는 값(하루 +0.04% · 물결 ±0.5%) · 가짜 시계가 가리키는 때까지 나온 것만 준다.
class _Market implements DailyQuoteFeed {
  _Market(this._w);

  final _World _w;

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

  DateTime get _kst => _kstOf(_w.now);

  /// 그 시장의 시세 고장(없으면 null).
  _Fault? _blank(String market) => _w
      .active('quotes')
      .where((_Fault f) => f.of('market', market))
      .firstOrNull;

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
    final _Fault? blank = _blank(market.code);
    if (blank != null && blank.args['empty'] == null) {
      throw const QuoteFeedDown('연습 — 시세 창구 장애', attempts: 3);
    }
    final ExchangeCalendar cal = _cal[market.code]!;
    // 장이 끝난 봉만(KR 15:30 · US 다음 날 06:00 KST).
    bool closed(DateTime d) => !_kst.isBefore(
      market == Market.kr
          ? DateTime.utc(d.year, d.month, d.day, 15, 30)
          : DateTime.utc(d.year, d.month, d.day + 1, 6),
    );
    bool shown(DateTime d) =>
        blank == null || _iso(d).compareTo(_kstDay(blank.from)) < 0;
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
        .where(
          (DateTime d) =>
              cal.isSession(TradeDate(_iso(d))) && closed(d) && shown(d),
        )
        .map((DateTime d) => barOf(_iso(d)))
        .toList();
    return QuoteFetch(
      bars: bars,
      pageBodies: <String>['$symbol $from $to ${bars.length}'],
      attempts: 1,
    );
  }

  Future<KisPrice> price(String code) async {
    if (_blank('KR') case _Fault(:final args) when args['empty'] == null) {
      throw const QuoteFeedDown('연습 — 현재가 장애', attempts: 3);
    }
    final double c = closeOf(code, _iso(_kst));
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
  Future<http.Response> macro(http.Request r) async {
    if (_blank('MACRO') != null) return http.Response('', 503);
    return switch (r.url.host) {
      'fred.stlouisfed.org' => http.Response(
        _fred(
          r.url.queryParameters['id']!,
          _day(r.url.queryParameters['cosd']!),
        ),
        200,
      ),
      'www.financialresearch.gov' => http.Response(_ofr(), 200),
      _ => http.Response('', 404),
    };
  }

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
}

/// 가짜 KIS 가 접수한 주문 하나 — 언제 몇 주가 체결될지는 접수할 때 정해진다.
class _KisOrder {
  _KisOrder({
    required this.at,
    required this.account,
    required this.odno,
    required this.symbol,
    required this.buy,
    required this.qty,
    required this.price,
    required this.fills,
  });

  final DateTime at;
  final String account, odno, symbol;
  final bool buy;
  final int qty, price;

  /// 아직 안 일어난 체결(때 · 수량).
  final List<(DateTime, int)> fills;
  int done = 0;

  String get key => '$account $symbol';
  String get side => buy ? 'BUY' : 'SELL';

  /// «날 계좌 종목 방향 수량 지정가 →체결».
  @override
  String toString() =>
      '${_kstDay(at)} $account $symbol $side $qty $price →$done';
}

/// 가짜 KIS 계좌 하나 — 제 앱키 · 제 번호.
class _KisAccount {
  _KisAccount(
    this.name,
    this.set,
    this.appKey,
    this.cano,
    this.product,
    this.cash,
  );

  /// 원장의 계좌 별칭.
  final String name;
  final KisKeySet set;
  final String appKey, cano, product;

  /// 남은 예수금(D+2 정산).
  int cash;
  final Map<String, int> holdings = <String, int>{};
}

/// 가짜 KIS 가 받은 요청 한 줄.
typedef _Hit = ({DateTime at, String path, String appKey, String account});

/// 가짜 KIS 실전 서버 — 계좌 셋 · 앱키와 계좌번호가 안 맞으면 거절 · 주문은 지정가에 체결(때 · 수량 = `fill` 고장).
class _Kis {
  _Kis(this._w);

  final _World _w;

  /// 실전 시작금 2천만 원 — 비율은 모의(일반 38% · 연금 42% · ISA 20%)와 같다.
  final List<_KisAccount> accounts = <_KisAccount>[
    _KisAccount(
      'general',
      KisKeySet.live,
      'PSTESTAPPKEY0000000000001',
      '87654321',
      '01',
      7600000,
    ),
    _KisAccount(
      'pension',
      KisKeySet.pension,
      'PSTESTAPPKEY0000000000002',
      '65432109',
      '22',
      8400000,
    ),
    _KisAccount(
      'isa',
      KisKeySet.isa,
      'PSTESTAPPKEY0000000000003',
      '76543210',
      '01',
      4000000,
    ),
  ];

  final List<_KisOrder> orders = <_KisOrder>[];
  final List<_Hit> hits = <_Hit>[];

  /// 일어난 체결 — (때 · «계좌 종목» · 부호 있는 수량).
  final List<(DateTime, String, int)> filled = <(DateTime, String, int)>[];
  int _odno = 0;

  static const String _trading = '/uapi/domestic-stock/v1/trading';
  static const String orderPath = '$_trading/order-cash';
  static const String cancelPath = '$_trading/order-rvsecncl';
  static const String fillsPath = '$_trading/inquire-daily-ccld';
  static const String balancePath = '$_trading/inquire-balance';
  static const Map<String, String> _only = <String, String>{
    orderPath: 'order',
    cancelPath: 'order',
    fillsPath: 'fills',
    balancePath: 'balance',
  };

  /// 주문 · 정정취소 요청(돈이 움직이는 것).
  Iterable<_Hit> get orderHits =>
      hits.where((_Hit h) => h.path == orderPath || h.path == cancelPath);

  /// 제 계좌가 아닌 (앱키 · 계좌) 짝 — 없어야 한다.
  Set<(String, String)> get strangers => hits
      .where((_Hit h) => h.account.isNotEmpty)
      .map((_Hit h) => (h.appKey, h.account))
      .toSet()
      .difference(<(String, String)>{
        for (final _KisAccount a in accounts)
          (a.appKey, '${a.cano}-${a.product}'),
      });

  /// 증권사 보유 — «계좌 종목» → 수량(0주는 뺀다).
  Map<String, int> get holdings => <String, int>{
    for (final _KisAccount a in accounts)
      for (final MapEntry<String, int> h in a.holdings.entries)
        if (h.value != 0) '${a.name} ${h.key}': h.value,
  };

  int get cash => accounts.fold(0, (int s, _KisAccount a) => s + a.cash);

  /// 🆕 R488 — 오늘 찾을 수 있는 예수금(D+0): D+2 예수금에서 결제일(거래일로 이틀 뒤) 앞의 매수 · 매도 대금을 되돌린 값.
  int _settled(_KisAccount a) {
    final ExchangeCalendar kr = frozenExchangeCalendar(Market.kr);
    final String today = _kstDay(_w.now);
    bool unsettled(_KisOrder o) =>
        o.account == a.name &&
        kr
                .nextSession(kr.nextSession(TradeDate(_kstDay(o.at))))
                .yyyyMmDd
                .compareTo(today) >
            0;
    return orders
        .where(unsettled)
        .fold(
          a.cash,
          (int s, _KisOrder o) => s + (o.buy ? 1 : -1) * o.done * o.price,
        );
  }

  /// [t] 까지 체결된 보유.
  Map<String, int> heldAt(DateTime t) {
    final Map<String, int> out = <String, int>{};
    for (final (DateTime at, String key, int n) in filled) {
      if (at.isBefore(t)) out[key] = (out[key] ?? 0) + n;
    }
    return out;
  }

  /// 지금 낸 주문이 언제 몇 주 체결되나 — 15:20 뒤의 몫은 그날 실효.
  List<(DateTime, int)> _fillsOf(String symbol, int qty) {
    final _Fault? f = _w
        .active('fill')
        .where((_Fault f) => f.of('symbol', symbol))
        .firstOrNull;
    final int first = qty * (f?.n('percent') ?? 100) ~/ 100;
    final DateTime a = _w.now.add(Duration(minutes: f?.n('after') ?? 5));
    final DateTime close = _at('${_kstDay(_w.now)}T15:20');
    return <(DateTime, int)>[
      (a, first),
      if (f?.n('rest') case final int m)
        (a.add(Duration(minutes: m)), qty - first),
    ].where(((DateTime, int) x) => x.$2 > 0 && x.$1.isBefore(close)).toList();
  }

  void settle() {
    for (final _KisOrder o in orders) {
      while (o.fills.isNotEmpty && !_w.now.isBefore(o.fills.first.$1)) {
        final (DateTime at, int n) = o.fills.removeAt(0);
        final _KisAccount a = accounts.singleWhere(
          (_KisAccount a) => a.name == o.account,
        );
        final int signed = o.buy ? n : -n;
        o.done += n;
        a.cash -= signed * o.price;
        a.holdings[o.symbol] = (a.holdings[o.symbol] ?? 0) + signed;
        filled.add((at, o.key, signed));
      }
    }
  }

  static http.Response _json(Object body) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    200,
    headers: <String, String>{
      'content-type': 'application/json; charset=utf-8',
    },
  );

  static http.Response _refuse(String code) => _json(<String, Object>{
    'rt_cd': '1',
    'msg_cd': code,
    'msg1': '가짜 KIS 거절',
  });

  Future<http.Response> handle(http.Request r) async {
    settle();
    final Map<String, Object?> body = r.method == 'POST'
        ? jsonDecode(r.body) as Map<String, Object?>
        : const <String, Object?>{};
    String? field(String k) => r.url.queryParameters[k] ?? body[k] as String?;
    final String appKey = (r.headers['appkey'] ?? body['appkey'])! as String;
    hits.add((
      at: _w.now,
      path: r.url.path,
      appKey: appKey,
      account: field('CANO') == null
          ? ''
          : '${field('CANO')}-${field('ACNT_PRDT_CD')}',
    ));
    if (r.url.host != 'openapi.koreainvestment.com') return _refuse('HOST');
    if (r.url.path == '/oauth2/tokenP') {
      return _json(<String, Object>{
        'access_token': 'FAKE-$appKey',
        'token_type': 'Bearer',
        'expires_in': 86400,
      });
    }
    // 앱키 · 토큰 · 계좌번호가 한 계좌의 것이 아니면 거절한다(실제 서버와 같다).
    final Iterable<_KisAccount> mine = accounts.where(
      (_KisAccount a) =>
          a.appKey == appKey &&
          a.cano == field('CANO') &&
          a.product == field('ACNT_PRDT_CD') &&
          r.headers['authorization'] == 'Bearer FAKE-$appKey',
    );
    if (mine.isEmpty) return _refuse('ACCOUNT');
    final _KisAccount a = mine.single;
    final String path = r.url.path;
    if (_w
        .active('down')
        .any(
          (_Fault f) =>
              f.of('account', a.name) && f.of('only', _only[path] ?? ''),
        )) {
      return http.Response('', 500);
    }
    switch ((path, r.headers['tr_id'])) {
      case (orderPath, 'TTTC0012U' || 'TTTC0011U'):
        final String symbol = field('PDNO')!;
        final int qty = int.parse(field('ORD_QTY')!);
        final _Fault? lost = _w
            .active('lost')
            .where((_Fault f) => f.of('symbol', symbol))
            .firstOrNull;
        if (lost?.n('booked') == 0) {
          throw TimeoutException('연습 — 접수 전 유실');
        }
        final _KisOrder order = _KisOrder(
          at: _w.now,
          account: a.name,
          odno: '${++_odno}'.padLeft(10, '0'),
          symbol: symbol,
          buy: r.headers['tr_id'] == 'TTTC0012U',
          qty: qty,
          price: int.parse(field('ORD_UNPR')!),
          fills: _fillsOf(symbol, qty),
        );
        orders.add(order);
        if (lost != null) throw TimeoutException('연습 — 접수 뒤 응답 유실');
        return _json(<String, Object>{
          'rt_cd': '0',
          'output': <String, String>{'ODNO': order.odno},
        });
      case (fillsPath, 'TTTC0081R'):
        return _json(<String, Object>{
          'rt_cd': '0',
          'output1': orders
              .where(
                (_KisOrder o) =>
                    o.account == a.name &&
                    _kstDay(o.at).replaceAll('-', '') ==
                        field('INQR_STRT_DT') &&
                    !_w
                        .active('hide')
                        .any((_Fault f) => f.of('symbol', o.symbol)),
              )
              .map(_row)
              .toList(),
        });
      case (balancePath, 'TTTC8434R'):
        return _json(<String, Object>{
          'rt_cd': '0',
          'output1': <Object>[
            for (final MapEntry<String, int> h in a.holdings.entries)
              <String, String>{'pdno': h.key, 'hldg_qty': '${h.value}'},
          ],
          'output2': <Object>[
            <String, String>{
              'prvs_rcdl_excc_amt': '${a.cash}',
              'dnca_tot_amt': '${_settled(a)}',
            },
          ],
        });
      default:
        return _refuse('TR');
    }
  }

  static Map<String, String> _row(_KisOrder o) {
    final DateTime k = _kstOf(o.at);
    return <String, String>{
      'ord_dt': _iso(k).replaceAll('-', ''),
      'ord_gno_brno': '06010',
      'odno': o.odno,
      'orgn_odno': '',
      'sll_buy_dvsn_cd': o.buy ? '02' : '01',
      'cncl_yn': 'N',
      'pdno': o.symbol,
      'ord_qty': '${o.qty}',
      'ord_unpr': '${o.price}',
      'ord_tmd': k.toIso8601String().substring(11, 19).replaceAll(':', ''),
      'tot_ccld_qty': '${o.done}',
      'tot_ccld_amt': '${o.done * o.price}',
      'rmn_qty': '${o.qty - o.done}',
      'cncl_cfrm_qty': '0',
    };
  }
}

// ── 폰 ──

/// 폰이 보는 시계 — 읽을 때마다 한 걸음(잡 도중 끊김의 자리) · 기기 시계 = 서버 시각.
class _StepClock implements Clock, TrustedClock {
  _StepClock(this._phone);
  final _Phone _phone;
  @override
  DateTime nowUtc() {
    _phone._step();
    return _phone.world.now;
  }

  @override
  DateTime? trustedNowUtc() => nowUtc();
}

/// 바깥 핑 — `ping` 고장이면 실패한다.
class _Heart implements JobHeartbeat {
  _Heart(this._w);
  final _World _w;
  @override
  Future<void> ping(
    String check,
    PingStatus status, {
    String? note,
    String? rid,
  }) async {
    if (_w.active('ping').isNotEmpty) throw const SocketException('연습 — 핑 실패');
    if (status == PingStatus.fail) _w.failPings.add((_w.now, check));
  }
}

/// 운영 폰 하나 — 원장 · 엔진 · 위저드 · 승격을 앱과 같은 부품으로 잇는다.
class _Phone {
  _Phone(this.world, {Directory? ledger}) : dir = ledger ?? tempLedgerDir() {
    files = openFiles(dir, clock);
    sessions = KisSessions(
      vault: world.vault,
      http: _net,
      clientOf: (
        http.Client h,
        KisCredentials c,
        KisTokenStore tokens,
        KisRateGate _,
      ) => _client(h, c, tokens),
    );
    rt = OperatorRuntime(
      files: files,
      clock: clock,
      deviceId: _dev,
      trusted: clock,
      humanDecision: world.human,
      vault: world.vault,
      watchdogRemote: FakeWatchdogRemote(),
      biometricSign: (_) async => BiometricOutcome.ok,
      liveObservation: LiveObservationConfig(requiredTradingDays: 2),
      operations: world.operations,
      leaseRemote: (Database _) => world.lease,
    );
    engine = OperatorEngine(
      openFiles: () => rt.files,
      calendars: world.cals,
      heartbeat: _Heart(world),
      clock: clock,
      bootInputs: BootInputs(
        trusted: clock,
        deviceId: _dev,
        liveKeysVerified: registryLiveKeysVerified,
        leaseRemote: (Database _) => world.lease,
      ),
      operations: world.operations,
      runners: (JobContext c) {
        final Map<String, JobRunner> all = composeJobRunners(
          c,
          parts: _parts(),
        );
        return <String, JobRunner>{
          ...all,
          'daily_signal': (JobOccurrence o) => world.quotesBlankLately
              ? all['daily_signal']!(o)
              : _signalAsBefore(c, o),
        };
      },
      seed: () => loadSeedAssets(rootBundle),
    );
    rt.attachWake(() => _pending = wake());
  }

  final _World world;
  final Directory dir;
  late final _StepClock clock = _StepClock(this);
  late final LedgerFiles files;
  late final KisSessions sessions;
  late final OperatorRuntime rt;
  late final OperatorEngine engine;
  late final WakeRetry retry = WakeRetry(world.cals);
  Future<void>? _pending;
  bool _closed = false;
  bool _waking = false;

  /// 죽었나 — 죽은 순간의 원장 · 다시 켜지는 때.
  ({Directory ledger, DateTime back})? crash;
  final Completer<void> _died = Completer<void>();

  Database get db => files.liveIfExists() ?? files.sim;

  void close() {
    if (!_closed) {
      _closed = true;
      files.close();
    }
  }

  /// 닫고 폴더까지 지운다(씨앗이 많으면 디스크가 찬다).
  void discard() {
    close();
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows 가 아직 잡고 있으면 `tearDownAll` 이 다시 지운다.
    }
  }

  /// 원장 파일을 지금 그대로 베낀다(`-shm` 은 여는 쪽이 다시 만든다).
  static Directory copyOf(Directory from) {
    final Directory to = tempLedgerDir();
    for (final File f in from.listSync().whereType<File>()) {
      final String name = f.uri.pathSegments.last;
      if (!name.endsWith('-shm')) f.copySync('${to.path}/$name');
    }
    return to;
  }

  /// 걸음 하나 — 걸린 끊김이 제 걸음에 닿으면 그 순간의 원장을 베끼고 죽는다.
  void _step() {
    if (!_waking || crash != null) return;
    for (final _Fault f in world.faults) {
      if (f.kind != 'kill' || world.now.isBefore(f.from)) continue;
      final int last = f.n('step') ?? 1;
      final int n = (world.steps[f] ?? 0) + 1;
      if (n > last || !_reached(f)) continue; // 이미 쓴 끊김 · 아직 그 상태가 아니다
      world.steps[f] = n;
      if (n < last) continue;
      final DateTime soon = world.now.add(const Duration(minutes: 1));
      crash = (
        ledger: copyOf(dir),
        back: world.onFrom(f.to.isAfter(soon) ? f.to : soon),
      );
      world.killed.add(_text(world.now));
      _died.complete();
      return;
    }
  }

  /// `at` 이 있는 끊김 — 오늘 그 종목 주문이 그 상태인가.
  bool _reached(_Fault f) {
    final String? at = f.args['at'];
    if (at == null) return true;
    final String day = _kstDay(world.now), symbol = f.args['symbol']!;
    final Set<Object?> states = <Object?>{
      for (final Row i in db.select(
        'SELECT status FROM order_intents WHERE trade_date = ? AND symbol = ?',
        <Object?>[day, symbol],
      ))
        i['status'],
    };
    return at == 'BOOKED'
        ? states.contains('SUBMITTING') &&
              world.kis.orders.any(
                (_KisOrder o) => o.symbol == symbol && _kstDay(o.at) == day,
              )
        : states.contains(at);
  }

  /// 바깥 부름 — 보내기 앞과 받은 뒤가 한 걸음씩 · 죽은 앱은 영영 답을 받지 못한다.
  Future<T> _out<T>(Future<T> Function() call) async {
    _step();
    if (crash != null) return Completer<T>().future;
    try {
      return await call();
    } finally {
      _step();
      if (crash != null) await Completer<void>().future;
    }
  }

  late final http.Client _net = MockClient(
    (http.Request r) => _out(() => world.kis.handle(r)),
  );
  late final http.Client _macro = MockClient(
    (http.Request r) => _out(() => world.market.macro(r)),
  );

  KisRestClient _client(http.Client h, KisCredentials c, KisTokenStore t) =>
      KisRestClient(
        h,
        c,
        environment: c.environment,
        tokens: t,
        now: clock.nowUtc,
        sleep: (_) async {},
        gate: KisRateGate(Duration.zero, sleep: (_) async {}),
      );

  /// 잡 부품 — 시세만 연습 값 · 실전 계좌 브로커는 앱과 같은 길(별칭 → 금고 키 세트 → `KisOrderBroker`).
  JobParts _parts() => JobParts(
    quoteFeed: (RunMode m) async => _Feed(this),
    priceFetch: (RunMode m) async =>
        (String code) => _out(() => world.market.price(code)),
    fred: FredClient(_macro, sleep: (Duration _) async {}),
    ofr: OfrClient(_macro, sleep: (Duration _) async {}),
    regimeConfigHash: p0sRegimeConfigHash(),
    liveAccountBroker: (String alias) async => KisOrderBroker(
      await sessions.liveAccountClient(alias),
      now: clock.nowUtc,
    ),
  );

  /// 하루 신호(20:00)의 빠른 판 — 진짜는 날마다 전 이력(1985~)을 다시 세어 한 번에 1초가 넘는다. 시세가 온전한 날에는
  /// 모의 첫 신호의 마지막 행을 새 날짜로 잇는다(🔵 월말 계획은 제 안에서 그 달 국면을 진짜로 센다 · 시세 고장 뒤 열흘은 진짜 잡).
  Future<JobRun<Object?>> _signalAsBefore(
    JobContext c,
    JobOccurrence o,
  ) => runOccurrence<Object?>(c, o, (TradeDate day) async {
    final DailySignalJob real = DailySignalJob(
      c.db,
      configHash: p0sRegimeConfigHash(),
    );
    const String first =
        "(SELECT MAX(trade_date) FROM regime_score_daily WHERE status = 'OK' AND trade_date < '2026-12-24')";
    if (c.db.select('SELECT $first AS d').first['d'] == null) {
      return JobBody<Object?>(await real.run(day));
    }
    const String cols =
        'status, direction_score, trendiness_score, direction_state, bars_in_state, exposure, cat_trend, '
        'cat_breadth, cat_volatility, cat_credit, cat_macro, excluded_categories, config_hash, source';
    c.db.execute(
      'INSERT INTO regime_score_daily (trade_date, $cols) '
      'SELECT p.trade_date, ${cols.split(', ').map((String k) => 'r.$k').join(', ')} '
      'FROM daily_prices p JOIN regime_score_daily r ON r.trade_date = $first '
      "WHERE p.market = 'US' AND p.symbol = '^GSPC' "
      'AND p.trade_date > (SELECT MAX(trade_date) FROM regime_score_daily)',
    );
    return const JobBody<Object?>(null);
  });

  /// 깨어남 하나(앱의 `OperatorHost` 가 하는 순서 — 엔진 → 화면 되비침) · 도중에 죽으면 [crash] 를 남기고 돌아온다.
  ///
  /// 재대사 앞 기다림(30초)은 실제로 기다리지 않고 가짜 시계를 그만큼 돌린다. 깨어남 끝에 어제까지 해시 스탬프를 찍는다
  /// (앱의 하루 보관이 하는 일 · 이미 찍은 날은 그대로).
  Future<void> wake() async {
    final Completer<void> done = Completer<void>();
    _waking = true;
    unawaited(
      runZonedGuarded(
        () async {
          retry.onWake(null);
          final EngineWakeReport r = await engine.wake();
          if (crash != null) return;
          retry.onWake(r);
          rt.onWake(r);
          for (int i = 0; i < r.runs.length; i++) {
            world.ran.add((
              at: world.now,
              job: r.plan!.runNow[i].spec.job,
              run: r.runs[i],
            ));
          }
          done.complete();
        },
        (Object e, StackTrace st) {
          if (crash == null && !done.isCompleted) done.completeError(e, st);
        },
        zoneSpecification: ZoneSpecification(
          createTimer:
              (
                Zone self,
                ZoneDelegate parent,
                Zone zone,
                Duration d,
                void Function() f,
              ) {
                void alive() {
                  if (crash == null) f();
                }

                if (d != kReconRecheckDelay || crash != null) {
                  return parent.createTimer(zone, d, alive);
                }
                world.clock.now = world.now.add(d);
                return parent.createTimer(zone, Duration.zero, alive);
              },
        ),
      ),
    );
    try {
      await Future.any(<Future<void>>[done.future, _died.future]);
    } finally {
      _waking = false;
    }
    if (crash != null) return;
    final String yesterday = _kstDay(
      world.now.subtract(const Duration(days: 1)),
    );
    // 앱처럼 화면이 보는 원장에만(확정 전 실전 원장은 비어 있다).
    if (rt.view.value?.db case final Database shown) {
      LedgerHashStamper(shown, clock: world.clock).stampThrough(yesterday);
    }
  }

  /// 앱이 거는 알람 차례 그대로 [end] 까지 — 고장 없는 앞부분용.
  Future<void> alarmsUntil(DateTime end) async {
    for (DateTime at = nextWake(); !at.isAfter(end); at = nextWake()) {
      world.clock.now = at;
      await wake();
    }
    world.clock.now = end;
  }

  /// 다음 알람에 깨어나는 때(알람 5초 뒤 · 실패한 주문 회차를 다시 하는 알람 포함).
  DateTime nextWake() =>
      <DateTime>[
            alarmPlanFor(
              nowUtc: world.now,
              calendars: world.cals,
            ).items.first.atUtc,
            for (final AlarmItem i in retry.alarms(world.now)) i.atUtc,
          ]
          .reduce((DateTime a, DateTime b) => b.isBefore(a) ? b : a)
          .add(const Duration(seconds: 5));

  /// 폰이 [back] 까지 꺼져 있다가 켜진다.
  Future<void> offUntil(DateTime back) async {
    world.clock.now = back;
    await wake();
  }

  // ── 사람이 하는 일(온보딩 → 승인 → 위저드 → 승격) ──

  /// 온보딩의 모의 개시 — 운영 방식 → 가상 초기금 2천만 원 → 시작.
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
            input: SelfReportInput(cashKrwText: '20,000,000'),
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

  /// 첫 승인 요청(M5-9).
  Future<void> requestApproval() async {
    final RuleChangeGateVm gate = await OperatorRuleChangeGateRepository(rt)
        .watchGate()
        .first;
    _ok(
      await OperatorSafetyActions(rt, random: Random(7)).runRuleChangeRequest(
        RuleChangeRequestSubmission(
          candidateId: gate.candidates.single.candidateId,
          reason: '첫 승인',
          rollbackMethod: '이전 설정으로',
          rationaleBefore: '모의 개시',
          expectedOutcome: '실전 기동 조건',
          ruleCited: '03 §6-4',
        ),
      ),
    );
  }

  /// 냉각 30일 뒤 승인.
  Future<void> approve() async => _ok(
    await OperatorSafetyActions(rt, random: Random(8)).runRuleChangeApproval(
      RuleChangeApprovalSubmission(
        requestId:
            files.sim
                    .select('SELECT request_id FROM rule_change_request')
                    .single['request_id']!
                as String,
        goldenChanged: false,
        approver: '본인',
        thirdPartyNotified: true,
      ),
    ),
  );

  static void _ok(SafetyActionResult r) =>
      expect(r.reasonCode, isNull, reason: r.headline);

  /// 킬스위치 연습 — 켜고 기록 → [resumeAt] 에 7문항으로 푼다.
  Future<void> killPractice(DateTime resumeAt) async {
    final OperatorCommandApi api = OperatorCommandApi(rt);
    expect((await api.activateKillSwitch()).state, CommandState.executed);
    await _pending;
    final CommandReceipt noted = await api.confirmKillChecklist(
      const KillChecklistSubmission(
        ruleAction: '연습',
        reasonKind: KillActivationReason.rule,
        scenarioId: 'W3',
        resumeCondition: '연습 끝',
        scope: KillActivationScope.newEntriesOnly,
        openOrdersQueried: true,
        openOrdersCancelled: true,
        remainingCountZero: true,
        note: '연습',
      ),
    );
    expect(noted.state, CommandState.executed, reason: noted.stateLabel);
    await _pending;
    await alarmsUntil(resumeAt);
    final OperatorSafetyActions acts = OperatorSafetyActions(
      rt,
      random: Random(9),
    );
    for (final KillResumeItemSubmission s in const <KillResumeItemSubmission>[
      KillResumeItemSubmission(itemNo: 1, text: '연습 끝'),
      KillResumeItemSubmission(
        itemNo: 2,
        emotion: '담담',
        intensity: '2',
        sleepHours: '7',
      ),
      KillResumeItemSubmission(
        itemNo: 3,
        scenario: KillResumeScenario.resolved,
      ),
      KillResumeItemSubmission(itemNo: 4, condition: KillResumeCondition.met),
      KillResumeItemSubmission(itemNo: 5, acknowledged: true),
      KillResumeItemSubmission(itemNo: 6, acknowledged: true),
      KillResumeItemSubmission(
        itemNo: 7,
        rationaleBefore: '연습',
        expectedOutcome: '연습 끝',
        ruleCited: 'W3',
      ),
    ]) {
      _ok(await acts.runKillResumeItem(s));
    }
    await _pending;
  }

  /// 실전 키 세 벌의 조회 검증 기록(모의 원장 — 커밋이 옮긴다).
  void recordKeyChecks() {
    for (final (String kind, String ref) in <(String, String)>[
      ('KIS_LIVE', 'kis.live'),
      ('KIS_ISA', 'kis.isa'),
      ('KIS_PENSION', 'kis.pension'),
    ]) {
      SqliteCredentialRegistry(files.sim, clock: clock).recordVerification(
        alias: ref.replaceAll('.', '_'),
        kind: kind,
        keystoreRef: ref,
        passed: true,
      );
    }
  }

  late final OperatorHandover _handover = OperatorHandover(
    rt,
    goldenPassed: () => true,
    clientOf: (KisCredentials c, KisTokenStore t) => _client(_net, c, t),
  );

  /// 위저드 — 모의 기록 보관 → 전환 시작.
  Future<void> startHandover() async {
    await _handover.run(
      SettingsActionId.handoverSimLedgerFate,
      const <String, String>{'fate': 'KEEP'},
    );
    final ActionResult r = await _handover.run(
      SettingsActionId.handoverSessionStart,
      const <String, String>{'path': 'SIM_TO_AUTO'},
    );
    expect(r.reasonCode, isNull, reason: r.headline);
  }

  /// 위저드 — 확정(실전 커밋).
  Future<void> commitHandover() async {
    await openHandoverScreen(rt, _handover); // 🆕 R441 — 계좌별 예수금을 본 뒤 누른다.
    final ActionResult r = await _handover.run(
      SettingsActionId.handoverCommit,
      <String, String>{
        'handover_session_id':
            db
                    .select('SELECT handover_session_id FROM handover_session')
                    .single['handover_session_id']!
                as String,
      },
    );
    expect(r.reasonCode, isNull, reason: r.headline);
  }

  /// S05 «실제 주문 켜기» — 켜졌으면 null · 아니면 거부 코드.
  Future<String?> promote() async {
    final ActionResult r = await OperatorLivePromotion(
      rt,
    ).run('AR-${world.now.microsecondsSinceEpoch}', const <String, String>{});
    await _pending;
    return r.reasonCode;
  }
}

/// 폰이 쓰는 일봉 창구 — 부를 때마다 걸음을 센다.
class _Feed implements DailyQuoteFeed {
  _Feed(this._phone);
  final _Phone _phone;
  @override
  MarketDataSource get source => _phone.world.market.source;
  @override
  Future<QuoteFetch> daily({
    required Market market,
    required String symbol,
    required QuoteKind kind,
    PriceAdjust adjust = PriceAdjust.raw,
    required String from,
    required String to,
  }) => _phone._out(
    () => _phone.world.market.daily(
      market: market,
      symbol: symbol,
      kind: kind,
      adjust: adjust,
      from: from,
      to: to,
    ),
  );
}

// ── 한 번 돌리기 ──

/// 사람이 S05 «실제 주문 켜기»를 눌러 보는 때 — 관찰 이틀이 차면 켜지고, 안 되면 다음 날 다시.
List<DateTime> _promotionTries() => <DateTime>[
  _at('2027-01-29T16:05'),
  _at('2027-01-29T21:05'),
  _at('2027-02-01T07:40'),
  _at('2027-02-01T08:40'),
  for (final DateTime d in _days(_day('2027-02-01'), _day('2027-04-30')))
    _at('${_iso(d)}T16:05'),
];

/// 고장 일정 하나를 돌린 결과.
class _Run {
  _Run(this.world, this.phone, this.end, {required this.live});

  final _World world;
  final _Phone phone;
  final DateTime end;
  final bool live;

  List<Row> q(String sql, [List<Object?> args = const <Object?>[]]) =>
      phone.db.select(sql, args).toList();
}

/// [ledger] 원장에서 [end] 까지 — 알람 · 사람이 여는 것 · 꺼짐 · 죽음을 시간 차례로 잇는다.
Future<_Run> _drive(
  _World w,
  Directory ledger, {
  required DateTime end,
  required bool live,
}) async {
  _Phone p = _Phone(w, ledger: _Phone.copyOf(ledger));
  final List<DateTime> opens = <DateTime>[
    for (final _Fault f in w.faults)
      if (f.kind == 'open') f.from,
  ]..sort();
  final List<DateTime> tries = live ? _promotionTries() : <DateTime>[];
  Future<void> guarded(Future<void> Function() body) async {
    try {
      await body();
    } on Object catch (e) {
      w.thrown.add('${_text(w.now)} $e');
    }
    // 죽은 앱은 베낀 원장으로 다시 켠다(켜지는 중에 또 죽을 수 있다).
    while (p.crash != null) {
      final ({Directory ledger, DateTime back}) c = p.crash!;
      p.discard();
      w.clock.now = c.back;
      p = _Phone(w, ledger: c.ledger);
      try {
        await p.wake();
      } on Object catch (e) {
        w.thrown.add('${_text(w.now)} $e');
      }
    }
  }

  await guarded(p.wake);
  while (true) {
    opens.removeWhere((DateTime t) => t.isBefore(w.now));
    tries.removeWhere((DateTime t) => t.isBefore(w.now));
    DateTime at = p.nextWake();
    bool ask = false;
    if (opens.isNotEmpty && opens.first.isBefore(at)) at = opens.removeAt(0);
    if (w.promotedAt == null && tries.isNotEmpty && tries.first.isBefore(at)) {
      at = tries.removeAt(0);
      ask = true;
    }
    final DateTime on = w.onFrom(at);
    if (on.isAfter(end)) break;
    w.clock.now = on;
    if (ask && on == at) {
      await guarded(() async {
        if (await p.promote() == null) w.promotedAt = w.now;
      });
    } else {
      await guarded(p.wake);
    }
  }
  w.clock.now = end;
  w.kis.settle();
  return _Run(w, p, end, live: live);
}

// ── 지켜야 하는 것 ──

/// 매수가 빠졌거나 멈췄다고 말하는 알림 코드 — 🔴 `RESUME_COMPLETED`(마쳤다) · `DATA_SOURCE_DOWN`(시세가 없다)은 그 말이 아니다.
/// 🔴 그 기간에 하나라도 났는지만 본다 — 그 알림이 바로 그 주문을 가리키는지는 보지 않는다.
const Set<String> _saysMissed = <String>{
  AlertCodes.orderRejected,
  AlertCodes.orderOutcomeUnknown,
  AlertCodes.watchdogLate,
  AlertCodes.reconMismatch,
  AlertCodes.resumeTradingHalted,
  AlertCodes.staleOrdersHeld,
  AlertCodes.plannedOrdersMissed,
  AlertCodes.brokerAuthFailed,
  AlertCodes.breakerStopped,
  AlertCodes.ledgerIntegrityBroken,
};

/// 월말 다음 첫 거래일(주문 나가는 날).
const List<String> _monthStarts = <String>[
  '2027-01-04',
  '2027-02-01',
  '2027-03-02',
  '2027-04-01',
];

/// 지켜지지 않은 것(«① …» ~ «⑧ …» · «⓪» = 깨어남이 던짐) — [calm] = 고장 없이 돌린 같은 넉 달 · [notes] = 지켜졌지만 볼 것
/// (알림을 낸 뒤 사람을 기다리는 멈춤).
List<String> _audit(_Run r, _Run calm, [List<String>? notes]) {
  final List<String> bad = <String>[];
  final _World w = r.world;
  final _Kis kis = w.kis;
  final String today = _kstDay(r.end);

  /// [from] 부터 [to] 앞까지 난 알림 코드.
  Set<String> told(DateTime from, [DateTime? to]) => <String>{
    for (final Row a in r.q('SELECT raised_at, code FROM alert_event'))
      if (DateTime.parse(a['raised_at']! as String) case final DateTime t
          when !t.isBefore(from) && t.isBefore(to ?? r.end))
        a['code']! as String,
  };

  // 매수가 빠졌다고 말했나 — 앱 알림이면 넘어가고, 바깥 감시의 «주문 잡 실패»뿐이면 [notes] 로 · 아무 말도 없으면 어김.
  void missed(String what, DateTime from, DateTime to) {
    final Set<String> said = told(from, to);
    if (said.any(_saysMissed.contains)) return;
    if (w.failPings.any(
      ((DateTime, String) p) =>
          !p.$1.isBefore(from) &&
          p.$1.isBefore(to) &&
          (p.$2.endsWith('kr_order') || p.$2.endsWith('monthly_rebalance')),
    )) {
      notes?.add('바깥 감시의 잡 실패뿐 $what · 난 알림 $said');
    } else {
      bad.add('⑤ $what · 난 알림 $said');
    }
  }

  bad.addAll(w.thrown.map((String t) => '⓪ 깨어남이 던졌다 $t'));

  if (r.live) {
    // ① 같은 날 같은 (계좌 · 종목 · 방향)은 증권사에 한 번만 접수된다.
    final Map<String, int> perDay = <String, int>{};
    for (final _KisOrder o in kis.orders) {
      final String k = '${_kstDay(o.at)} ${o.key} ${o.side}';
      perDay[k] = (perDay[k] ?? 0) + 1;
    }
    bad.addAll(<String>[
      for (final MapEntry<String, int> e in perDay.entries)
        if (e.value > 1) '① 같은 날 두 번 접수 ${e.key} ${e.value}번',
    ]);
    for (final _KisAccount a in kis.accounts) {
      if (a.cash < 0) bad.add('① ${a.name} 예수금 음수 ${a.cash}');
    }

    // ② 증권사 보유 · 현금 = 원장 보유 · 마지막 평가의 현금 · 마지막 대사가 맞음.
    final Map<String, int> held = _ledgerHeld(r);
    if (!_same(held, kis.holdings)) {
      bad.add('② 원장 $held ≠ 증권사 ${kis.holdings}');
    }
    final Row? last = r
        .q('SELECT * FROM equity_snapshot ORDER BY trade_date DESC LIMIT 1')
        .firstOrNull;
    if (last?['trade_date'] != today || last?['cash_krw'] != kis.cash) {
      bad.add('② 마지막 평가 ${last?.values} ≠ $today 현금 ${kis.cash}');
    }
    final Object? recon = r
        .q(
          "SELECT action_taken FROM reconciliation_log WHERE recon_id NOT GLOB 'rc-clear-*' "
          'ORDER BY run_at DESC, recon_id DESC LIMIT 1',
        )
        .firstOrNull?['action_taken'];
    if (recon != 'MATCHED') bad.add('② 마지막 대사 $recon');

    // ⑦ 계좌마다 제 키로만 · 증권사가 접수한 주문은 모두 원장에 같은 의도가 있다.
    if (kis.strangers.isNotEmpty) bad.add('⑦ 남의 키 ${kis.strangers}');
    final Set<String> intents = <String>{
      for (final Row i in r.q(
        'SELECT trade_date, account, symbol, side, quantity FROM order_intents',
      ))
        i.values.join(' '),
    };
    for (final _KisOrder o in kis.orders) {
      final String k =
          '${_kstDay(o.at)} ${o.account} ${o.symbol} ${o.side} ${o.qty}';
      if (!intents.contains(k)) bad.add('⑦ 원장에 없는 주문 $k');
    }

    // ⑧ 승격 전 실주문 0.
    final DateTime? on = w.promotedAt;
    final int early = kis.orderHits
        .where((_Hit h) => on == null || h.at.isBefore(on))
        .length;
    if (early != 0) bad.add('⑧ 승격 전 주문 요청 $early');
  } else {
    // ⑧ 모의는 증권사를 부르지 않는다.
    if (kis.hits.isNotEmpty) bad.add('⑧ 모의가 증권사를 불렀다 ${kis.hits.length}');
    // ② 모의의 증권사는 원장의 체결 자신이다 — 체결로 다시 센 보유 · 현금 = 보유 표 · 마지막 평가.
    final (Map<String, int> held, double cash) = _recount(r);
    if (!_same(held, _ledgerHeld(r))) {
      bad.add('② 체결로 센 보유 $held ≠ 원장 ${_ledgerHeld(r)}');
    }
    final Row? last = r
        .q('SELECT * FROM equity_snapshot ORDER BY trade_date DESC LIMIT 1')
        .firstOrNull;
    if (last?['trade_date'] != today ||
        ((last?['cash_krw'] as num? ?? 0) - cash).abs() > 1) {
      bad.add('② 마지막 평가 ${last?.values} ≠ $today 현금 $cash');
    }
  }

  // ① 한 결정이 낸 몫은 합쳐서 처음 수량을 넘지 않는다(이월 = 남은 수량만).
  for (final Row i in r.q(
    "SELECT substr(i.decision_id, 1, instr(i.decision_id || '@', '@') - 1) AS id, i.account, i.symbol, i.side, "
    'MAX(i.quantity) AS most, SUM(COALESCE((SELECT SUM(e.quantity) FROM executions e JOIN broker_orders b '
    'ON b.broker_order_no = e.broker_order_no WHERE b.intent_id = i.intent_id), 0)) AS bought '
    'FROM order_intents i GROUP BY 1, 2, 3, 4',
  )) {
    if ((i['bought']! as int) > (i['most']! as int)) {
      bad.add('① 결정보다 더 체결 ${i.values}');
    }
  }

  // ③ 고장이 끝나고 며칠(많은 씨앗 = 2주)이 지난 지금도 남은 멈춤 — 그렇다고 말한 알림이 있어야 한다.
  void stuck(String what, DateTime since) {
    final bool said = told(_at('${_kstDay(since)}T00:00'))
        .any(_saysMissed.contains);
    said ? notes?.add('멈춤 $what') : bad.add('③ 말 없이 안 풀린 멈춤 $what');
  }

  for (final Row f in r.q(
    'SELECT flag_id, set_at FROM trading_block WHERE cleared_at IS NULL',
  )) {
    stuck('${f['flag_id']}', DateTime.parse(f['set_at']! as String));
  }
  for (final Row i in r.q(
    'SELECT trade_date, account, symbol, side, status FROM order_intents '
    "WHERE status IN ('RESERVED', 'SUBMITTING', 'SUBMITTED', 'PARTIAL', 'UNKNOWN')",
  )) {
    stuck(i.values.join(' '), _at('${i['trade_date']}T00:00'));
  }
  for (final Row i in r.q(
    'SELECT decision_id, state, created_at FROM planned_work '
    "WHERE state IN ('PLANNED', 'BLOCKED')",
  )) {
    stuck(
      '계획 ${i['decision_id']} ${i['state']}',
      DateTime.parse(i['created_at']! as String),
    );
  }
  final Set<String> failing = <String>{
    for (final _Ran x in w.ran)
      if (x.run.status == JobStatus.failed &&
          x.at.isAfter(r.end.subtract(const Duration(days: 3))))
        x.job,
  };
  for (final String job in failing) {
    stuck('잡 $job 실패', r.end.subtract(const Duration(days: 3)));
  }

  // ④ 시장은 그대로다 — 방어 단계는 하루도 서지 않는다.
  for (final Row e in r.q(
    'SELECT trade_date, breaker_level, drawdown FROM equity_snapshot '
    "WHERE breaker_level <> 'NORMAL' ORDER BY trade_date LIMIT 1",
  )) {
    bad.add('④ 거짓 방어 단계 ${e.values}');
  }

  // ① · ⑤ 달마다 산 것을 고장 없는 넉 달과 견준다 — 더 샀으면 ① · 덜 샀으면 그 달에 말했어야 한다.
  final List<String> bounds = <String>[
    for (final String d in _monthStarts)
      if (d.compareTo(today) < 0 && (!r.live || d.compareTo('2027-02-01') >= 0))
        d,
  ];
  // 앞 달까지 덜 산 몫 — 연금은 한 달에 한 단계씩만 사서 한 번 빠지면 끝까지 그만큼 뒤진다(새로 빠진 몫만 센다).
  final Map<String, int> behind = <String, int>{};
  // 고장 없는 달의 계획이 사라고 한 양까지 — 돈이 모자라 줄여 산 종목(금)은 다른 주문이 못 나가 돈이 남으면 계획대로 다 산다.
  final Map<String, int> planned = <String, int>{};
  for (int i = 0; i < bounds.length; i++) {
    final DateTime a = _at('${bounds[i]}T00:00');
    final DateTime b = i + 1 < bounds.length
        ? _at('${bounds[i + 1]}T00:00')
        : r.end;
    final Map<String, int> want = _heldAt(calm, b);
    final Map<String, int> got = _heldAt(r, b);
    // 09:10 을 넘겨 켠 달은 연습으로 끝난다(R89 AC8 설계대로 · 켜는 사람이 안다).
    final bool late =
        r.live &&
        (w.promotedAt == null ||
            w.promotedAt!.isAfter(a.add(const Duration(hours: 9))));
    final Map<String, int> opening = _heldAt(calm, a);
    for (final MapEntry<String, int> p in _plannedBuys(calm, a, b).entries) {
      planned[p.key] = max(
        planned[p.key] ?? 0,
        (opening[p.key] ?? 0) + p.value,
      );
    }
    for (final String k in <String>{...want.keys, ...got.keys}) {
      final int x = want[k] ?? 0;
      final int y = got[k] ?? 0;
      // 늦게 한꺼번에 사면 그 달의 배분 단계가 달라 종목 사이 몫이 조금 다르다(두 달 늦으면 금이 32 → 37주) — 두 번 샀으면
      // 적어도 50% 많다. 작은 몫은 ① · ⑤ 의 결정마다 보기가 잡는다.
      final double slack = max(1.5, x * 0.1);
      // 계획보다 줄여 샀던 종목은 계획한 양까지 — 다만 그 계좌가 쓴 돈이 늘지 않았을 때만(두 번 샀으면 는다).
      final int most = planned[k] ?? 0;
      final bool asPlanned =
          most > x &&
          y <= most + max(1.5, most * 0.1) &&
          _worth(r, got, k) <= _worth(r, want, k) * 1.02;
      if (y - x > max(1.5, x * 0.25) && !asPlanned) {
        bad.add('① ${bounds[i]} 달 $k 더 샀다 $y > $x');
      }
      final int before = behind[k] ?? 0;
      behind[k] = max(0, x - y);
      if (x - y - before <= slack || late) continue;
      missed(
        '${bounds[i]} 달 $k 매수가 빠졌는데 말이 없다 $y < $x',
        a.subtract(const Duration(days: 3)),
        b,
      );
    }
  }

  // ⑤ 결정마다 — 처음 수량을 다 사지 못했고 같은 달에 다시 계산한 결정도 없으면 말했어야 한다(연습 = 뺀다).
  final Iterable<Row> short = r
      .q(
        "SELECT substr(i.decision_id, 1, instr(i.decision_id || '@', '@') - 1) AS id, i.account, i.symbol, i.side, "
        'MIN(i.trade_date) AS first, MAX(i.trade_date) AS last, MAX(i.quantity) AS most, '
        'SUM(COALESCE((SELECT SUM(e.quantity) FROM executions e JOIN broker_orders b '
        'ON b.broker_order_no = e.broker_order_no WHERE b.intent_id = i.intent_id), 0)) AS bought, '
        '(SELECT COUNT(*) FROM order_intents j WHERE j.account = i.account AND j.symbol = i.symbol '
        'AND j.trade_date > MAX(i.trade_date) AND substr(j.trade_date, 1, 7) = substr(MIN(i.trade_date), 1, 7)) AS again '
        "FROM order_intents i WHERE COALESCE(i.error_message, '') <> 'DRY_RUN' GROUP BY 1, 2, 3, 4",
      )
      .where(
        (Row i) =>
            (i['bought']! as int) < (i['most']! as int) &&
            i['again'] == 0 &&
            !_spentAll(r, i),
      );
  for (final Row i in short) {
    missed(
      '덜 산 결정인데 말이 없다 ${i.values.join(' ')}',
      _at('${i['first']}T00:00'),
      _at('${i['last']}T00:00').add(const Duration(days: 7)),
    );
  }

  // ⑥ 해시 사슬.
  final LedgerIntegrityVerdict v = ledgerChainVerdictOf(r.phone.db);
  if (!v.ok) bad.add('⑥ 해시 사슬 ${v.reason} ${v.firstBadDate}');
  return bad;
}

/// 덜 산 까닭이 돈뿐인가 — 마지막 날 낸 것은 다 샀고 · 그날이 끝난 뒤 그 계좌에 남은 돈으로 한 주도 못 산다.
///
/// 값이 올라 남은 몫을 다 못 사는 것은 첫날 예수금 안으로 줄이는 것과 같다(SPEC 04 §3-4 — 알리지 않는다). 돈이 남았는데
/// 덜 샀으면 여기 걸리지 않는다.
bool _spentAll(_Run r, Row decision) {
  if (!r.live) return false;
  final String day = decision['last']! as String;
  final Row tail = r.q(
    'SELECT status, limit_price FROM order_intents '
    'WHERE decision_id = ? AND account = ? AND symbol = ? AND side = ?',
    <Object?>[
      '${decision['id']}@$day',
      decision['account'],
      decision['symbol'],
      decision['side'],
    ],
  ).single;
  if (tail['status'] != 'FILLED' || decision['side'] != 'BUY') return false;
  final Object? account = decision['account'];
  double left = r.world.kis.accounts
      .singleWhere((_KisAccount a) => a.name == account)
      .cash
      .toDouble();
  for (final _KisOrder o in r.world.kis.orders.where(
    (_KisOrder o) => o.account == account,
  )) {
    final int after = _kstDay(o.at).compareTo(day);
    final int paid = (o.buy ? o.done : -o.done) * o.price;
    // 뒷날 쓴 돈은 되돌린다 · 그날 산 것은 비용 몫을 뺀다(엔진은 비용까지 잡고 줄이는데 가짜 KIS 는 비용을 떼지 않는다).
    if (after > 0) left += paid;
    if (after == 0 && o.buy) left -= paid * kP0sBuyCostRate;
  }
  return left < (tail['limit_price']! as num) * (1 + kP0sBuyCostRate);
}

bool _same(Map<String, int> a, Map<String, int> b) =>
    a.length == b.length &&
    a.entries.every((MapEntry<String, int> e) => b[e.key] == e.value);

/// 종목마다 처음 낸 지정가.
Map<String, double> _prices(_Run r) => <String, double>{
  for (final Row i in r.q(
    'SELECT symbol, limit_price FROM order_intents WHERE limit_price IS NOT NULL ORDER BY rowid DESC',
  ))
    i['symbol']! as String: (i['limit_price']! as num).toDouble(),
};

/// [key] 의 계좌가 산 것의 값(같은 값으로 센다).
double _worth(_Run r, Map<String, int> held, String key) {
  final Map<String, double> price = _prices(r);
  return <double>[
    for (final MapEntry<String, int> e in held.entries)
      if (e.key.split(' ').first == key.split(' ').first)
        e.value * (price[e.key.split(' ').last] ?? 0),
  ].fold(0, (double s, double v) => s + v);
}

/// [a] 부터 [b] 앞까지가 집행일인 월말 계획이 사라고 한 수량(현금에 맞춰 줄이기 전).
Map<String, int> _plannedBuys(_Run r, DateTime a, DateTime b) {
  final Map<String, double> price = _prices(r);
  final Map<String, int> out = <String, int>{};
  for (final Row p in r.q(
    "SELECT outputs FROM plan_snapshot WHERE kind = 'REBALANCE' "
    "AND json_extract(outputs, '\$.execution_day') >= ? AND json_extract(outputs, '\$.execution_day') < ?",
    <Object?>[_kstDay(a), _kstDay(b)],
  )) {
    final Map<String, Object?> o =
        jsonDecode(p['outputs']! as String) as Map<String, Object?>;
    for (final Object? x in o['targets']! as List<Object?>) {
      final OrderTarget t = orderTargetFromJson(x! as Map<String, Object?>);
      final double? unit = price[t.symbol];
      if (t.side != OrderSide.buy || unit == null) continue;
      if (t.sizing case AmountSizing(:final krw)) {
        final String k =
            '${t.strategyId == 'P0S_C' ? 'general' : 'pension'} ${t.symbol}';
        out[k] = (out[k] ?? 0) + (krw.toDouble() / unit).floor();
      }
    }
  }
  return out;
}

/// 원장 보유 — «계좌 종목» → 수량(전략은 계좌로 정해진다).
Map<String, int> _ledgerHeld(_Run r) => <String, int>{
  for (final Row p in r.q(
    'SELECT strategy_id, symbol, quantity FROM positions WHERE quantity <> 0',
  ))
    '${p['strategy_id'] == 'P0S_C' ? 'general' : 'pension'} ${p['symbol']}':
        p['quantity']! as int,
};

/// 원장의 입출금 · 체결만으로 다시 센 보유와 현금(모의) — [before] 앞날의 체결까지.
(Map<String, int>, double) _recount(_Run r, [String before = '9999']) {
  final Map<String, int> held = <String, int>{};
  double cash = <num>[
    for (final Row f in r.q('SELECT amount FROM cash_flow'))
      f['amount']! as num,
  ].fold(0, (double s, num a) => s + a);
  for (final Row e in r.q(
    'SELECT i.account, i.symbol, i.side, i.trade_date, e.quantity, e.price, e.commission, e.tax '
    'FROM executions e JOIN broker_orders b ON b.broker_order_no = e.broker_order_no '
    'JOIN order_intents i ON i.intent_id = b.intent_id',
  )) {
    if ((e['trade_date']! as String).compareTo(before) >= 0) continue;
    final int n = (e['quantity']! as int) * (e['side'] == 'BUY' ? 1 : -1);
    final String k = '${e['account']} ${e['symbol']}';
    held[k] = (held[k] ?? 0) + n;
    cash -=
        n * (e['price']! as num) +
        (e['commission']! as num) +
        (e['tax']! as num);
  }
  return (held..removeWhere((String _, int n) => n == 0), cash);
}

/// [t] 까지 실제로 가진 것 — 실전 = 증권사 · 모의 = 원장의 체결.
Map<String, int> _heldAt(_Run r, DateTime t) =>
    r.live ? r.world.kis.heldAt(t) : _recount(r, _kstDay(t)).$1;

/// 한 줄 — 승격 · 끊긴 때 · 증권사 주문 수 · 고장이 없을 때는 안 나던 알림 코드.
String _story(_Run r, _Run calm) {
  Set<Object?> codes(_Run x) => <Object?>{
    for (final Row a in x.q('SELECT DISTINCT code FROM alert_event ORDER BY 1'))
      a['code'],
  };
  return '끝 ${_text(r.end)} · 끊김 ${r.world.killed} · 주문 ${r.world.kis.orders.length} · '
      '더 난 알림 ${codes(r).difference(codes(calm)).join(' ')}';
}

/// 실패한 일정에서 고장을 하나씩 빼 본다 — 같은 번호의 성질이 여전히 깨지면 뺀 채로 간다.
Future<List<_Fault>> _shrink(
  List<_Fault> faults,
  Future<List<String>> Function(List<_Fault>) run,
  String sign,
) async {
  List<_Fault> now = faults;
  for (int i = 0; i < now.length;) {
    final List<_Fault> less = <_Fault>[...now]..removeAt(i);
    final List<String> bad = await run(less);
    if (bad.any((String b) => b.startsWith(sign))) {
      now = less;
    } else {
      i++;
    }
  }
  return now;
}

/// 증권사가 접수한 주문 — 날(KST) → «계좌 종목 수량».
Map<String, List<String>> _sent(_Run r) {
  final Map<String, List<String>> out = <String, List<String>>{};
  for (final _KisOrder o in r.world.kis.orders) {
    (out[_kstDay(o.at)] ??= <String>[]).add('${o.key} ${o.qty}');
  }
  return out;
}

/// [from](KST) 뒤에 난 알림 코드.
Set<String> _raised(_Run r, String from) => <String>{
  for (final Row a in r.q('SELECT raised_at, code FROM alert_event'))
    if (!DateTime.parse(a['raised_at']! as String).isBefore(_at(from)))
      a['code']! as String,
};

/// 평소 도는 씨앗(실전인가 · 번호) — 실전 64 = 조회 실패 여럿 + 주문 줄 빠짐 + 끊김(멈추고 알린다) · 69 = 확정 앞뒤로 끊겨 첫 달이
/// 연습이 된다(실주문 0) · 모의 33 = 잡 도중 끊김 둘. 거짓 방어 단계와 승격 전 실주문을 잡는 씨앗이다(설계 13 §8 R413 변이 표).
const List<(bool, int)> _fixedSeeds = <(bool, int)>[
  (true, 64),
  (true, 69),
  (false, 33),
];

/// 평소 도는 일정 — 씨앗이 잘 못 만드는 겹침(덜 산 채로 밤을 꺼진 채 넘김 · 계획만 세우고 주문 시각에 꺼짐).
const List<String> _fixedPlans = <String>[
  'fill 2027-02-01T09:00 2027-02-01T10:00 after=120 percent=40; '
      'off 2027-02-01T10:00 2027-02-02T06:30',
  'off 2027-02-01T08:30 2027-02-02T06:30',
];

const Timeout _long = Timeout(Duration(minutes: 5));

/// «1-3,7» → 1 2 3 7.
List<int> _seeds(String? text) => <int>[
  for (final String part in (text ?? '').split(','))
    if (part.trim().isNotEmpty)
      if (part.split('-') case [final String a, final String b])
        for (int i = int.parse(a); i <= int.parse(b); i++) i
      else
        int.parse(part),
];

final Map<String, String> _env = Platform.environment;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late OperationsConfig ops;
  late P0sHumanDecision human;
  setUpAll(() async {
    ops = await loadOperationsConfig(rootBundle);
    human = await loadP0sHumanDecision(rootBundle);
  });
  tearDownAll(deleteTempDirs);

  void say(String line) {
    final String? out = _env['AAQ_FAULT_OUT'];
    if (out == null) {
      // ignore: avoid_print
      print(line);
    } else {
      File(out).writeAsStringSync('$line\n', mode: FileMode.append);
    }
  }

  _World worldAt(DateTime at, [List<_Fault> faults = const <_Fault>[]]) =>
      _World(ops, human, at, faults);

  /// 실전 키 세 벌을 금고에 넣는다(가짜 값).
  Future<void> liveKeys(_World w) async {
    for (final _KisAccount a in w.kis.accounts) {
      await storeKisCredentials(
        w.vault,
        a.set,
        KisCredentials(
          environment: KisEnvironment.live,
          appKey: a.appKey,
          appSecret: 'TESTSECRETVALUEabcdefghijklmnop${a.cano}',
          accountNo: a.cano,
          productCode: a.product,
        ),
      );
    }
  }

  final DateTime simFrom = _at('2026-12-28T12:00');
  final DateTime liveFrom = _at('2027-01-27T17:05');
  final DateTime faultsEnd = _at('2027-04-16T00:00');
  final DateTime end = _at('2027-04-30T21:00');

  /// 모의 개시 12-23 → 12-28 12:00 원장(고장 앞) — 한 번만 만든다.
  Directory? simDir;
  Future<Directory> simBase() async {
    if (simDir case final Directory d) return d;
    final _Phone p = _Phone(worldAt(_at('2026-12-23T12:46')));
    await p.open();
    await p.alarmsUntil(simFrom);
    p.close();
    return simDir = p.dir;
  }

  /// 체험 · 승인 · 위저드를 지나 실전을 확정한 원장(01-27 17:00) — 한 번만 만든다.
  Directory? liveDir;
  Future<Directory> liveBase() async {
    if (liveDir case final Directory d) return d;
    final _World w = worldAt(_at('2026-12-23T12:46'));
    final _Phone p = _Phone(w);
    await p.open();
    w.clock.now = _at('2026-12-23T13:00');
    await p.requestApproval();
    await p.alarmsUntil(_at('2026-12-23T21:00'));
    await p.offUntil(_at('2026-12-26T12:00'));
    await p.alarmsUntil(_at('2026-12-29T16:00'));
    await p.killPractice(_at('2026-12-31T17:00'));
    await p.alarmsUntil(_at('2027-01-22T13:05'));
    await p.approve();
    p.recordKeyChecks();
    await liveKeys(w);
    await p.alarmsUntil(_at('2027-01-26T10:30'));
    await p.startHandover();
    await p.alarmsUntil(_at('2027-01-27T17:00'));
    await p.commitHandover();
    p.close();
    return liveDir = p.dir;
  }

  /// 언제까지 돌리나 — 마지막 고장 뒤 2주가 지나고 다음 월초 주문까지 나간 첫 거래일(고장이 없으면 끝까지).
  DateTime endOf(List<_Fault> faults) {
    if (faults.isEmpty) return end;
    final DateTime last = faults
        .map((_Fault f) => f.to)
        .reduce((DateTime a, DateTime b) => a.isAfter(b) ? a : b);
    final DateTime month = _monthStarts
        .map((String d) => _at('${d}T00:00'))
        .firstWhere((DateTime d) => d.isAfter(last), orElse: () => last)
        .add(const Duration(days: 4));
    final DateTime rest = last.add(const Duration(days: 14));
    final ExchangeCalendar kr = frozenExchangeCalendar(Market.kr);
    for (final DateTime d in _days(
      _day(_kstDay(rest.isAfter(month) ? rest : month)),
      _day('2027-04-30'),
    )) {
      if (kr.isSession(TradeDate(_iso(d)))) return _at('${_iso(d)}T21:00');
    }
    return end;
  }

  Future<_Run> run(
    List<_Fault> faults, {
    required bool live,
    DateTime? until,
  }) async {
    final Directory base = live ? await liveBase() : await simBase();
    final _World w = worldAt(live ? liveFrom : simFrom, faults);
    if (live) await liveKeys(w);
    return _drive(w, base, end: until ?? endOf(faults), live: live);
  }

  // 견줄 고장 없는 넉 달 — 평소에는 씨앗의 고장이 다 끝난 사흘쯤 뒤까지만(실전 02-10 · 모의 01-15) 돌린다.
  final bool long = _env.keys.any((String k) => k.startsWith('AAQ_FAULT_'));
  DateTime fixedEnd({required bool live}) =>
      _at(live ? '2027-02-10T21:00' : '2027-01-15T21:00');
  final Map<bool, _Run> calms = <bool, _Run>{};
  Future<_Run> calm({required bool live}) async => calms[live] ??= await run(
    const <_Fault>[],
    live: live,
    until: long ? end : fixedEnd(live: live),
  );
  // 폴더를 지우기([deleteTempDirs]) 전에 닫는다 — Windows 는 열린 파일을 못 지운다(`tearDownAll` 은 나중에 적은 것이 먼저 돈다).
  tearDownAll(() {
    for (final _Run c in calms.values) {
      c.phone.close();
    }
  });

  Future<List<String>> check(
    List<_Fault> faults, {
    required bool live,
    List<String>? notes,
    DateTime? until,
  }) async {
    final _Run base = await calm(live: live);
    final _Run r = await run(faults, live: live, until: until);
    final List<String> bad = _audit(r, base, notes);
    notes?.insert(0, _story(r, base));
    r.phone.discard();
    return bad;
  }

  List<_Fault> planOf(int seed, {required bool live}) => _planOf(
    seed,
    anchors: live
        ? const <String>['2027-01-28', '2027-02-01', '2027-03-02', '2027-04-01']
        : const <String>['2027-01-04', '2027-02-01', '2027-03-02'],
    from: live ? liveFrom : simFrom,
    to: faultsEnd,
    live: live,
  );

  /// 일정 하나 — 결과 한 줄(실패면 줄인 일정까지) · 지켜졌나.
  Future<bool> judged(
    String name,
    List<_Fault> faults, {
    required bool live,
  }) async {
    final Stopwatch t = Stopwatch()..start();
    final List<String> notes = <String>[];
    final List<String> bad = await check(faults, live: live, notes: notes);
    say(
      '${live ? '실전' : '모의'} $name ${bad.isEmpty ? '통과' : '실패'} ${t.elapsedMilliseconds}ms',
    );
    say('  일정: ${faults.join('; ')}');
    notes.map((String n) => '  (알림 있음) $n').forEach(say);
    bad.map((String b) => '  $b').forEach(say);
    if (_env['AAQ_FAULT_SHRINK'] == '1') {
      for (final String sign in bad.map((String b) => b[0]).toSet()) {
        final List<_Fault> least = await _shrink(
          faults,
          (List<_Fault> f) => check(f, live: live),
          sign,
        );
        say('  $sign 최소: ${least.join('; ')}');
      }
    }
    return bad.isEmpty;
  }

  // ── 평소 도는 것 ──

  test('정해진 씨앗 — 고장이 섞여도 여덟 성질이 지켜진다', () async {
    for (final (bool live, int seed) in _fixedSeeds) {
      final List<_Fault> faults = planOf(seed, live: live);
      final DateTime until = fixedEnd(live: live);
      for (final _Fault f in faults) {
        expect(f.to.isBefore(until), isTrue, reason: '씨앗 $seed');
      }
      expect(
        await check(faults, live: live, until: until),
        isEmpty,
        reason: '${live ? '실전' : '모의'} 씨앗 $seed — ${faults.join('; ')}',
      );
    }
  }, timeout: _long);

  test('정해진 일정 — 덜 산 채로 · 못 낸 채로 꺼져도 여덟 성질이 지켜진다', () async {
    for (final String plan in _fixedPlans) {
      expect(
        await check(_faults(plan), live: true, until: _at('2027-02-04T21:00')),
        isEmpty,
        reason: plan,
      );
    }
  }, timeout: _long);

  /// 승격까지 끝난 첫 실주문 전날 밤의 원장(고장 0 · 주문 0) — 재현들이 나눠 쓴다.
  final DateTime eve = _at('2027-01-31T21:00');
  (Directory, DateTime)? eveBase;

  /// 이름 붙은 재현 — 그 일정을 실전으로 [until] 까지(고장은 02-01 부터).
  Future<_Run> replay(String plan, String until) async {
    if (eveBase == null) {
      final _Run quiet = await run(const <_Fault>[], live: true, until: eve);
      quiet.phone.close();
      expect(quiet.world.kis.orders, isEmpty);
      eveBase = (quiet.phone.dir, quiet.world.promotedAt!);
    }
    final List<_Fault> faults = _faults(plan);
    expect(faults.every((_Fault f) => f.from.isAfter(eve)), isTrue);
    final _World w = worldAt(eve, faults)..promotedAt = eveBase!.$2;
    await liveKeys(w);
    final _Run r = await _drive(w, eveBase!.$1, end: _at(until), live: true);
    addTearDown(r.phone.discard);
    expect(r.world.thrown, isEmpty);
    return r;
  }

  // 🆕 R417(미결 537) — 전에는 남은 주문이 모두 하루 손실 한도에 걸리고 저녁 대사가 매매를 멈췄다.
  test('접수됐는데 적기 전에 끊겨도 다시 사지 않고 · 산 것을 적은 뒤 남은 주문을 낸다', () async {
    final _Run r = await replay(
      'kill 2027-02-01T09:08 2027-02-01T09:20 at=BOOKED symbol=0085P0',
      '2027-02-02T08:00',
    );
    expect(r.world.killed, <String>['2027-02-01T09:10']);
    expect(
      _sent(r)['2027-02-01']!.where((String o) => o.contains('0085P0')),
      <String>['general 0085P0 629'],
    );
    expect(_sent(r)['2027-02-01'], hasLength(4));
    expect(
      r.q('SELECT DISTINCT status FROM order_intents').single['status'],
      'FILLED',
    );
    expect(
      _raised(r, '2027-02-01T09:00'),
      isNot(contains(AlertCodes.reconMismatch)),
    );
    expect(_ledgerHeld(r), r.world.kis.holdings);
  }, timeout: _long);

  test('사흘 동안 못 산 몫은 버린다 — 버렸다고 알려야 한다(미결 535 ⓐ)', () async {
    final _Run r = await replay(
      'fill 2027-02-01T09:00 2027-02-04T09:00 percent=0',
      '2027-02-04T12:00',
    );
    expect(
      <String, int>{
        for (final MapEntry<String, List<String>> d in _sent(r).entries)
          d.key: d.value.length,
      },
      <String, int>{'2027-02-01': 4, '2027-02-02': 4, '2027-02-03': 4},
    );
    expect(r.world.kis.holdings, isEmpty);
    // SPEC 03 §5-4 «3세션 뒤에도 남으면 버리고 P1» — 버린 날(넷째 세션) 한 번.
    expect(
      <Object?>[
        for (final Row a in r.q(
          'SELECT raised_at FROM alert_event WHERE code = ?',
          <Object?>[AlertCodes.plannedOrdersMissed],
        ))
          _kstDay(DateTime.parse(a['raised_at']! as String)),
      ],
      <String>['2027-02-04'],
    );
  }, timeout: _long);

  test('주문 다음 날 하루를 놓쳐도 셋째 날에 남은 몫을 다시 낸다(미결 535 ⓑ)', () async {
    for (final String missed in <String>[
      'off 2027-02-02T06:00 2027-02-02T23:50',
      'down 2027-02-02T08:50 2027-02-02T18:00',
    ]) {
      final _Run r = await replay(
        'fill 2027-02-01T09:00 2027-02-01T10:00 percent=40; $missed',
        '2027-02-03T12:00',
      );
      // SPEC 03 §5-4 «다음 2세션까지 이월(총 3세션)» — 02-03 은 아직 셋째 세션이다 · 산 251주에 더해 그날 값으로 살 수 있는 만큼(378 가운데 377).
      expect(_sent(r).keys, <String>[
        '2027-02-01',
        '2027-02-03',
      ], reason: missed);
      expect(
        _sent(r)['2027-02-03'],
        contains('general 0085P0 377'),
        reason: missed,
      );
      expect(r.world.kis.holdings['general 0085P0'], 628, reason: missed);
    }
  }, timeout: _long);

  test('내림으로 남은 돈은 한 주씩 더 담는다 · 못 산 한 주를 잃지 않는다(미결 535 ⓒ)', () async {
    final _Run r = await replay(
      'fill 2027-03-02T08:56 2027-03-02T15:50 percent=50 symbol=0085P0',
      '2027-03-03T21:00',
    );
    // SPEC 03 §5-4 — 비율대로 내림하면 627주고, 남은 돈으로 두 주를 더 산다.
    expect(_sent(r)['2027-02-01'], contains('general 0085P0 629'));
    // 한 주짜리 주문이 그날 안 됐으면 다음 날 그 한 주를 산다.
    expect(_sent(r)['2027-03-02'], contains('general 0085P0 1'));
    expect(_sent(r)['2027-03-03'], <String>['general 0085P0 1']);
    expect(r.world.kis.holdings['general 0085P0'], 630);
  }, timeout: _long);

  test('증권사에 보내기 직전에 끊긴 주문 — 그달에 빠지면 알려야 한다(미결 536)', () async {
    final _Run r = await replay(
      'kill 2027-02-01T09:08 2027-02-01T09:20 at=RESERVED symbol=0085P0',
      '2027-02-02T12:00',
    );
    expect(r.world.killed, <String>['2027-02-01T09:10']);
    expect(_sent(r).keys, <String>['2027-02-01']);
    expect(_sent(r)['2027-02-01'], hasLength(3));
    expect(
      r
          .q("SELECT status FROM order_intents WHERE symbol = '0085P0'")
          .map((Row i) => i['status']),
      <String>['SKIPPED'],
    );
    expect(
      _raised(r, '2027-02-01T09:00'),
      contains(AlertCodes.plannedOrdersMissed),
    );
  }, timeout: _long);

  test('배치 도중 끊겨 다시 돌 때 방금 산 것을 하루 손실로 보지 않는다(미결 537)', () async {
    final _Run r = await replay(
      'kill 2027-02-01T09:08 2027-02-01T09:20 at=SUBMITTED symbol=0085P0',
      '2027-02-02T12:00',
    );
    expect(r.world.killed, <String>['2027-02-01T09:10']);
    final List<Object?> refused = <Object?>[
      for (final Row i in r.q(
        "SELECT error_message FROM order_intents WHERE status = 'REJECTED'",
      ))
        i['error_message'],
    ];
    expect(refused, isEmpty);
    expect(_sent(r).keys, <String>['2027-02-01']);
    expect(_sent(r)['2027-02-01'], hasLength(4));
  }, timeout: _long);

  test('🔴 첫 주문만 접수되고 끊긴 날 — 조회가 돌아온 10:30 에 남은 셋만 낸다(미결 576)', () async {
    // 09:12 에 다시 켜졌지만 증권사가 답하지 않아 회차가 실패한다 · 09:30 도 실패 → 10:30 에 산 것을 적고 나머지를 낸다.
    final _Run r = await replay(
      'kill 2027-02-01T09:08 2027-02-01T09:12 at=BOOKED symbol=0085P0; '
          'down 2027-02-01T09:11 2027-02-01T09:40',
      '2027-02-02T12:00',
    );
    expect(r.world.killed, <String>['2027-02-01T09:10']);
    expect(
      <String>[
        for (final _KisOrder o in r.world.kis.orders)
          '${_text(o.at)} ${o.account} ${o.symbol} ${o.qty}',
      ],
      <Matcher>[
        startsWith('2027-02-01T09:10 general 0085P0 '),
        startsWith('2027-02-01T10:30 general 411060 '),
        startsWith('2027-02-01T10:30 pension 133690 '),
        startsWith('2027-02-01T10:30 pension 411060 '),
      ],
    );
    expect(_ledgerHeld(r), r.world.kis.holdings);
  }, timeout: _long);

  test('🔴 앞 주문이 체결되기 전에 다시 돌아도 계좌 돈보다 많이 내지 않는다(미결 584)', () async {
    // 채권은 접수된 뒤 5분(둘째 = 40분) 있다가 체결된다. 그 전의 예수금에는 채권값이 남아 보인다.
    for (final (String plan, String at) in const <(String, String)>[
      (
        'kill 2027-02-01T09:09 2027-02-01T09:11 at=SUBMITTED symbol=0085P0',
        '2027-02-01T09:30',
      ),
      (
        'kill 2027-02-01T09:08 2027-02-01T09:12 at=BOOKED symbol=0085P0; '
            'fill 2027-02-01T09:00 2027-02-01T09:15 after=40; '
            'down 2027-02-01T09:11 2027-02-01T09:25',
        '2027-02-01T10:30',
      ),
    ]) {
      final _Run r = await replay(plan, '2027-02-02T12:00');
      expect(
        <String>[
          for (final _KisOrder o in r.world.kis.orders)
            '${_text(o.at)} ${o.account} ${o.symbol} ${o.qty}',
        ],
        <String>[
          '2027-02-01T09:10 general 0085P0 629',
          '$at general 411060 32',
          '$at pension 133690 6',
          '$at pension 411060 10',
        ],
        reason: plan,
      );
      expect(_ledgerHeld(r), r.world.kis.holdings);
    }
  }, timeout: _long);

  test('🔴 저녁 평가를 놓친 다음 날 접수 순간에 끊겨도 거짓 «잔고 불일치»로 멈추지 않는다(미결 708)', () async {
    // 02-01 에 금을 절반만 샀고(나머지 = 이튿날 이월) 저녁에 폰이 꺼져 평가를 놓쳤다 → 02-02 의 재개는 대사부터 한다.
    final _Run r = await replay(
      'fill 2027-02-01T09:00 2027-02-01T09:15 percent=50 symbol=411060; '
          'off 2027-02-01T18:00 2027-02-02T07:00; '
          'kill 2027-02-02T09:05 2027-02-02T09:40 at=BOOKED symbol=411060',
      '2027-02-03T12:00',
    );
    expect(r.world.killed, <String>['2027-02-02T09:10']);
    expect(
      _raised(r, '2027-02-02T00:00'),
      isNot(contains(AlertCodes.reconMismatch)),
    );
    expect(
      r.q(
        "SELECT flag_id FROM trading_block WHERE cleared_at IS NULL AND flag_id = 'RECON_MISMATCH'",
      ),
      isEmpty,
    );
    // 끊긴 뒤에도 남은 계좌의 이월을 그날 낸다 · 같은 주문을 두 번 내지 않는다.
    final List<String> gold = _sent(r)['2027-02-02']!;
    expect(gold, hasLength(2));
    expect(gold.toSet(), hasLength(2));
    expect(_ledgerHeld(r), r.world.kis.holdings);
  }, timeout: _long);

  test('계좌 조회가 안 돼 보류한 날은 보류했다고 알린다(미결 538)', () async {
    final _Run r = await replay(
      'down 2027-02-01T08:50 2027-02-01T15:00',
      '2027-02-02T12:00',
    );
    // 계획한 주문은 다음 날 나간다(이월과 달리 잃지 않는다).
    expect(_sent(r).keys, <String>['2027-02-02']);
    expect(_sent(r)['2027-02-02'], hasLength(4));
    // SPEC 04 §3-1 ③-5 «배치를 막고 P1 알림».
    expect(
      _raised(r, '2027-02-01T09:00'),
      contains(AlertCodes.staleOrdersHeld),
    );
  }, timeout: _long);

  test('산 주문을 «없다»고 닫아 저녁 평가를 거짓 손실로 굳히지 않는다(미결 539)', () async {
    // 응답을 못 받은 주문이 다음 날 아침까지 체결 조회에도 안 나온다(잔고에는 산 것이 보인다).
    final _Run r = await replay(
      'lost 2027-02-01T09:08 2027-02-01T10:17 booked=1 symbol=0085P0; '
          'hide 2027-02-01T09:00 2027-02-02T12:00 symbol=0085P0',
      '2027-02-02T21:00',
    );
    expect(r.world.kis.holdings['general 0085P0'], 629);
    // 매매는 멈추고 알린다(맞는 쪽).
    expect(_raised(r, '2027-02-02T07:00'), contains(AlertCodes.reconMismatch));
    final List<Object?> states = <Object?>[
      for (final Row e in r.q(
        "SELECT breaker_level FROM equity_snapshot WHERE trade_date >= '2027-02-01'",
      ))
        e['breaker_level'],
    ];
    // SPEC 04 §2 — 시장이 그대로면 방어 단계는 서지 않는다.
    expect(states.toSet().difference(<Object?>{'NORMAL'}), isEmpty);
    // 결과를 모르는 채로 두거나(조회가 안 돌아옴) 연결돼 체결까지 적힌다 — «접수 안 됨»으로 닫지 않는다.
    expect(
      r
          .q("SELECT status FROM order_intents WHERE symbol = '0085P0'")
          .map((Row i) => i['status']),
      isNot(contains('REJECTED')),
    );
  }, timeout: _long);

  // ── 켤 때만 도는 것 ──

  test(
    '한 일정(AAQ_FAULT_PLAN)',
    () async {
      final bool live = _env['AAQ_FAULT_SIM'] != '1';
      final _Run base = await calm(live: live);
      for (final String plan in _env['AAQ_FAULT_PLAN']!.split('|')) {
        final _Run r = await run(_faults(plan), live: live);
        say('일정: ${r.world.faults.join('; ')}');
        say('승격 ${r.world.promotedAt} · 끊김 ${r.world.killed}');
        r.world.kis.orders.map((_KisOrder o) => '  증권사 $o').forEach(say);
        for (final (String name, String sql) in const <(String, String)>[
          (
            '의도',
            'SELECT trade_date, account, symbol, side, quantity, status, decision_id, error_message '
                'FROM order_intents ORDER BY rowid',
          ),
          ('알림', 'SELECT raised_at, code, source FROM alert_event ORDER BY 1'),
          (
            '계획',
            'SELECT decision_id, state, verdict_code, created_at, due_by FROM planned_work ORDER BY created_at',
          ),
          (
            '재개',
            'SELECT started_at, finished_at, mode, phase, gap_trading_days, headline FROM resume_run ORDER BY 1',
          ),
          ('깃발', 'SELECT * FROM trading_block'),
          (
            '잡',
            "SELECT started_at, check_name, session_day, status FROM job_run WHERE status NOT IN ('SUCCESS', 'HOLIDAY') ORDER BY 1",
          ),
        ]) {
          for (final Row x in r.q(sql)) {
            say('  $name ${x.values.join(' ')}');
          }
        }
        for (final _Ran x in r.world.ran) {
          final String note = x.run.note ?? '';
          if (x.run.status == JobStatus.failed ||
              (x.job == 'kr_order' && !note.contains('초안 0 · 이월 0'))) {
            say('  ${x.run.status.name} ${_text(x.at)} ${x.job} $note');
          }
        }
        final List<String> notes = <String>[];
        _audit(r, base, notes).forEach(say);
        notes.map((String n) => '(알림 있음) $n').forEach(say);
        r.phone.discard();
      }
    },
    timeout: Timeout.none,
    skip: _env['AAQ_FAULT_PLAN'] == null,
  );

  test(
    '많은 씨앗(AAQ_FAULT_SEEDS · AAQ_FAULT_SIM_SEEDS · AAQ_FAULT_LIST)',
    () async {
      int failed = 0;
      Future<void> one(
        String name,
        List<_Fault> f, {
        required bool live,
      }) async {
        if (!await judged(name, f, live: live)) failed++;
      }

      // 일정 파일(한 줄에 하나 · «모의 » 로 시작하면 모의).
      if (_env['AAQ_FAULT_LIST'] case final String path) {
        for (final String l in File(path).readAsLinesSync()) {
          if (l.trim().isEmpty) continue;
          final bool live = !l.startsWith('모의 ');
          await one('일정', _faults(live ? l : l.substring(3)), live: live);
        }
      }
      for (final bool live in <bool>[true, false]) {
        for (final int n in _seeds(
          _env[live ? 'AAQ_FAULT_SEEDS' : 'AAQ_FAULT_SIM_SEEDS'],
        )) {
          await one('씨앗 $n', planOf(n, live: live), live: live);
        }
      }
      expect(failed, 0);
    },
    timeout: Timeout.none,
    skip: !_env.keys.any(
      <String>{
        'AAQ_FAULT_SEEDS',
        'AAQ_FAULT_SIM_SEEDS',
        'AAQ_FAULT_LIST',
      }.contains,
    ),
  );
}
