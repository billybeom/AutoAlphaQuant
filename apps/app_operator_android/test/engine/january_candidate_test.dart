// 새 판을 폰에 깔기 전 예행연습(설계 13 §8 R443 · R482) — 🔵 평소와 CI 에서는 건너뛴다(`AAQ_JAN_*` 를 줄 때만 돈다).
//
// 부르는 곳 = `tool/rehearse_release.py`(명령 하나로 옛 장부 → 이어받기 → 갈래 · 씨앗) · 주 1회 긴 시험(`weekly.yml`).
// 판 688 이 만든 모의 장부(12-23 개시 → 킬스위치 → 재개 → 01-04 주문 → 01-16)를 새 판으로 이어받아 승인 01-22 → 전환 01-24 → 확정 01-25 →
// 관찰 → 실주문 켜기 01-27 → 02-01 → 03-02(처음으로 매도와 매수가 겹치는 달) → 04-01 까지 돌린다.
// 앞부분(세상 · 폰 · 판정)은 `live_random_faults_test.dart` 를 베낀 것이다. 다른 점 —
//   · 시세 사건: 값 오르내림([_ramps]) · 분배락 · 분할(`ex` — 증권사가 옛 수정 종가를 언제 고쳐 주나까지) · 수정 종가와 원 종가를 가른다.
//   · 매도 기다림(5초 × 6)도 가짜 시계로 돌린다 · 깨어나 있는 동안 지나간 알람은 앱처럼 줄을 서 바로 이어 돈다.
//   · 사람이 하는 일: 킬스위치(`killsw`) · 추가 입금(`deposit`) · 매도를 기다리는 도중 누르기(`mid`).
//   · 판정: 매도 대금을 못 받아 넘긴 몫(`SELL_UNFILLED`)까지 한 결정으로 센다 · ⑨ 킬스위치 동안 매수 0 · ⑩ 이월은 세 세션까지 ·
//     ⑪ 저장된 수정 종가가 증권사의 지금 값과 같다.
//   · 🆕 R488 — 가짜 증권사의 두 예수금(D+0 · D+2)이 결제일대로 다르다.
// 켜는 법 = 맨 아래 `main` 의 머리말.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random, exp, log, max;

import 'package:app_operator_android/app/operator_command_api.dart';
import 'package:app_operator_android/app/operator_handover.dart';
import 'package:app_operator_android/app/operator_live_promotion.dart';
import 'package:app_operator_android/app/operator_ops_summary.dart'
    show OperatorOpsSummaryRepository, OperatorWhatIfApi;
import 'package:app_operator_android/app/operator_pledge.dart'
    show OperatorSafetyActions;
import 'package:app_operator_android/app/operator_rule_change.dart'
    show OperatorRuleChangeGateRepository;
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_settings_actions.dart';
import 'package:app_operator_android/engine/data_job_runners.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/job_runners.dart';
import 'package:app_operator_android/engine/kill_cancel.dart'
    show killBrokersFor, killFollowUpOf, withKillFollowUp;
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
        OrderBroker,
        SimTrialItemResult,
        SimTrialReport,
        TrustedClock,
        depositAccountSplit,
        frozenExchangeCalendar,
        judgeSimTrial,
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
        SqlitePlanSnapshotStore,
        SqliteSimTrialFacts,
        ledgerChainVerdictOf,
        openLocalLedger;
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;
import 'package:sqlite3/sqlite3.dart' show Database, OpenMode, Row, sqlite3;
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
/// 🆕 R443 — `fill` 에 `sec`(초) · `side`=SELL · BUY · `quotes` 에 `symbol` · `long`=1(긴 이력을 다시 받을 때만 실패) ·
/// - `ex` 시작 날부터 값이 × `k`(분배락 · 분할) — 증권사는 끝 때부터 옛 수정 종가를 고쳐 준다 · `symbol`
/// - `lag` 매도 대금이 예수금에 `min` 분 늦게 보인다
/// - `killsw` 시작에 킬스위치를 켜고 끝에 7문항으로 푼다(`cancel`=1 = 그때 열린 주문을 증권사에서 취소)
/// - `deposit` 시작에 미리보고 돈을 넣고 끝에 등록한다 — `krw`
/// - `mid` 그 사이 매도를 기다리는 `tick` 번째 5초에 사람이 `do`=kill · open · deposit 을 한다(킬스위치는 48시간 뒤 푼다)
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
  double d(String k) => double.parse(args[k]!);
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

// ── 폰 밖의 세상 ──

/// 돌아간 회차 하나.
typedef _Ran = ({DateTime at, String job, JobRun<Object?> run});

/// 폰이 죽어도 남는 것 — 시계 · 시세 · 증권사 · 금고 · 고장 일정 · 지나온 기록.
class _World {
  _World(
    this.operations,
    this.human,
    DateTime start,
    this.faults, {
    this.variant = 'flat',
  }) : clock = FakeClock(start);

  /// 값이 크게 움직이는 꼴([_ramps]).
  final String variant;

  /// 매도 기다림(5초)마다 부른다 — 지금 돌고 있는 폰이 건다.
  Future<void> Function()? onTick;

  /// 사람이 한 일과 그 답 · 킬스위치가 켜져 있던 동안.
  final List<String> deeds = <String>[];
  final List<(DateTime, DateTime?)> killedSpans = <(DateTime, DateTime?)>[];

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

  /// 매도를 기다린 5초의 수 · 줄을 서 이어 돈 깨어남의 수 · 도중에 새로 생긴 할 일.
  int sellWaits = 0;
  int queued = 0;
  final List<_Fault> extra = <_Fault>[];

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

  late final List<_Fault> _moves = _faults(_ramps[_w.variant]!);
  late final List<_Fault> _exes = <_Fault>[
    ..._faults(_dividends),
    ..._w.faults.where((_Fault f) => f.kind == 'ex'),
  ];

  final Map<String, double> _ramped = <String, double>{};

  /// [day] 까지 오르내린 배수 — 시작 날 뒤 끝 날까지의 거래일에 고르게 나눈다(하루 ±30% 안).
  double _ramp(String symbol, String day) => _ramped['$symbol $day'] ??= _moves
      .where((_Fault f) => f.args['symbol'] == symbol)
      .fold(1, (double x, _Fault f) {
        int count(String to) =>
            _days(_day(_kstDay(f.from)).add(const Duration(days: 1)), _day(to))
                .where(
                  (DateTime d) => _cal['KR']!.isSession(TradeDate(_iso(d))),
                )
                .length;
        final String last = _kstDay(f.to);
        final int all = count(last);
        final int n = day.compareTo(last) >= 0 ? all : count(day);
        return x * exp(log(f.d('times')) * n / all);
      });

  /// 지금 증권사가 말하는 [day] 의 수정 종가 — 뒷날의 분배락 · 분할을 이미 고쳤으면 그 배율까지(원 단위 반올림).
  double adjustedOf(String symbol, String day) {
    double c = closeOf(symbol, day);
    if (!_krBase.containsKey(symbol)) return c;
    for (final _Fault e in _exes) {
      if (e.args['symbol'] == symbol &&
          _kstDay(e.from).compareTo(day) > 0 &&
          !_w.now.isBefore(e.to)) {
        c *= e.d('k');
      }
    }
    return c.roundToDouble();
  }

  double closeOf(String symbol, String day) {
    final int n = _day(day).difference(_day(_anchor)).inDays;
    final double wave = ((n * 37) % 11 - 5) / 1000;
    double f = (1 + 0.0004 * n) * (1 + wave);
    final double? kr = _krBase[symbol];
    if (kr != null) {
      f *= _ramp(symbol, day);
      for (final _Fault e in _exes) {
        if (e.args['symbol'] == symbol && _kstDay(e.from).compareTo(day) <= 0) {
          f *= e.d('k');
        }
      }
    }
    if (kr != null) return ((kr * f) / 5).roundToDouble() * 5;
    final double? b = _base[symbol];
    if (b == null) throw ArgumentError.value(symbol, 'symbol', '연습 시세 없음');
    return (b * f * 100).roundToDouble() / 100;
  }

  DateTime get _kst => _kstOf(_w.now);

  /// 그 시장의 시세 고장(없으면 null).
  _Fault? _blank(String market, {String? symbol, int days = 0}) => _w
      .active('quotes')
      .where(
        (_Fault f) =>
            f.of('market', market) &&
            (f.args['symbol'] == null || f.args['symbol'] == symbol) &&
            (f.args['long'] == null || days > 60),
      )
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
    final _Fault? blank = _blank(
      market.code,
      symbol: symbol,
      days: _day(to).difference(_day(from)).inDays,
    );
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
      final double c = adjust == PriceAdjust.adjusted
          ? adjustedOf(symbol, day)
          : closeOf(symbol, day);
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
    if (_blank('KR', symbol: code) case _Fault(:final args)
        when args['empty'] == null) {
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
  int cancelled = 0;

  /// 취소 확인 수량 칸을 다르게 적어 주는 증권사(null = 제대로).
  String? cell;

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

  /// 팔렸지만 예수금에 아직 안 보이는 돈(보이는 때 · 원).
  final List<(DateTime, int)> late = <(DateTime, int)>[];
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

  /// 🆕 R488 — 오늘 찾을 수 있는 예수금(D+0): 결제일(거래일로 이틀 뒤) 앞의 매수 · 매도 대금을 되돌린 값(아직 안 보이는 판 돈은 어느 쪽에도 없다).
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
          a.late.fold(a.cash, (int s, (DateTime, int) x) => s + x.$2),
          (int s, _KisOrder o) => s + (o.buy ? 1 : -1) * o.done * o.price,
        );
  }

  /// 다른 세상의 증권사를 그대로 이어받는다(원장을 베껴 이어 돌릴 때 · 열린 주문이 없는 때만).
  void restore(_Kis from) {
    orders.addAll(from.orders);
    hits.addAll(from.hits);
    filled.addAll(from.filled);
    cancelRows.addAll(from.cancelRows);
    _odno = from._odno;
    for (int i = 0; i < accounts.length; i++) {
      accounts[i]
        ..cash = from.accounts[i].cash
        ..holdings.addAll(from.accounts[i].holdings);
    }
  }

  /// 앱이 보낸 취소가 남긴 «매수취소 · 매도취소» 행.
  final List<({String account, String day, Map<String, String> row})>
  cancelRows = <({String account, String day, Map<String, String> row})>[];

  /// 사람이 증권사 앱에서 열린 주문을 모두 취소한다.
  void cancelOpen() {
    settle();
    for (final _KisOrder o in orders) {
      if (_kstDay(o.at) != _kstDay(_w.now)) continue;
      o.cancelled = o.qty - o.done;
      o.fills.clear();
    }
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
  List<(DateTime, int)> _fillsOf(String symbol, int qty, {required bool buy}) {
    final _Fault? f = _w
        .active('fill')
        .where(
          (_Fault f) =>
              f.of('symbol', symbol) && f.of('side', buy ? 'BUY' : 'SELL'),
        )
        .firstOrNull;
    final int first = qty * (f?.n('percent') ?? 100) ~/ 100;
    final int? sec = f?.n('sec');
    final DateTime a = _w.now.add(
      Duration(
        minutes: f?.n('after') ?? (sec == null ? 5 : 0),
        seconds: sec ?? 0,
      ),
    );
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
        final _Fault? lag = o.buy ? null : _w.active('lag').firstOrNull;
        if (lag == null) {
          a.cash -= signed * o.price;
        } else {
          a.late.add((at.add(Duration(minutes: lag.n('min')!)), n * o.price));
        }
        a.holdings[o.symbol] = (a.holdings[o.symbol] ?? 0) + signed;
        filled.add((at, o.key, signed));
      }
    }
    for (final _KisAccount a in accounts) {
      a.late.removeWhere(((DateTime, int) x) {
        if (_w.now.isBefore(x.$1)) return false;
        a.cash += x.$2;
        return true;
      });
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
          fills: _fillsOf(symbol, qty, buy: r.headers['tr_id'] == 'TTTC0012U'),
        );
        orders.add(order);
        if (lost != null) throw TimeoutException('연습 — 접수 뒤 응답 유실');
        return _json(<String, Object>{
          'rt_cd': '0',
          'output': <String, String>{
            'ODNO': _w.active('nozero').isEmpty
                ? order.odno
                : '${int.parse(order.odno)}',
          },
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
              .followedBy(
                cancelRows
                    .where(
                      (
                        ({String account, String day, Map<String, String> row})
                        c,
                      ) =>
                          c.account == a.name &&
                          c.day.replaceAll('-', '') == field('INQR_STRT_DT'),
                    )
                    .map(
                      (
                        ({String account, String day, Map<String, String> row})
                        c,
                      ) => c.row,
                    ),
              )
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
      case (cancelPath, 'TTTC0013U'):
        final String? how = _w.active('cx').firstOrNull?.args['as'];
        final _KisOrder? o = orders
            .where(
              (_KisOrder o) =>
                  o.account == a.name &&
                  o.odno == field('ORGN_ODNO') &&
                  _kstDay(o.at) == _kstDay(_w.now),
            )
            .firstOrNull;
        if (how == 'refuse' ||
            o == null ||
            field('QTY_ALL_ORD_YN') != 'Y' ||
            field('RVSE_CNCL_DVSN_CD') != '02' ||
            o.qty - o.done - o.cancelled <= 0) {
          return _refuse('CANCEL');
        }
        o.cancelled = o.qty - o.done;
        o.fills.clear();
        o.cell = switch (how) {
          'blank' => '',
          'zero' => '0',
          _ => null,
        };
        final String no = '${++_odno}'.padLeft(10, '0');
        cancelRows.add((
          account: a.name,
          day: _kstDay(_w.now),
          row: <String, String>{
            ..._row(o),
            'odno': no,
            'orgn_odno': o.odno,
            'cncl_yn': 'Y',
            'ord_qty': '${o.cancelled}',
            'ord_unpr': '0',
            'ord_tmd': _kstOf(_w.now)
                .toIso8601String()
                .substring(11, 19)
                .replaceAll(':', ''),
            'tot_ccld_qty': '0',
            'tot_ccld_amt': '0',
            'rmn_qty': '0',
            'cncl_cfrm_qty': '0',
          },
        ));
        return _json(<String, Object>{
          'rt_cd': '0',
          'output': <String, String>{'ODNO': no},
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
      'rmn_qty': '${o.qty - o.done - o.cancelled}',
      'cncl_cfrm_qty': o.cell ?? '${o.cancelled}',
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
      killBrokers: _killBrokers,
    );
    engine = OperatorEngine(
      commands: withKillFollowUp(
        null,
        killFollowUpOf(
          brokersOf: _killBrokers,
          clock: clock,
          trusted: clock,
          calendars: world.cals,
        ),
      ),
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
    world.onTick = _tick;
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
  Map<String, OrderBroker> _killBrokers(RunMode mode) =>
      killBrokersFor(mode, _parts());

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
  Future<void> wake() {
    final Future<void> next = _tail.then(
      (_) => _wakeOnce(),
      onError: (Object _) => _wakeOnce(),
    );
    return _tail = next;
  }

  /// 깨어남은 앱(`EngineHost._chain`)처럼 한 줄로 선다.
  Future<void> _tail = Future<void>.value();

  /// 알람 깨어남 — 깨어나 있는 동안(매도 기다림 · 재대사) 지나간 알람은 줄을 서 있다가 바로 이어 돈다.
  Future<void> alarmWake() async {
    List<DateTime> next() => <DateTime>[
      for (final AlarmItem i in alarmPlanFor(
        nowUtc: world.now,
        calendars: world.cals,
      ).items)
        i.atUtc,
      for (final AlarmItem i in retry.alarms(world.now)) i.atUtc,
    ];
    List<DateTime> due = next();
    await wake();
    while (crash == null) {
      final List<DateTime> passed = <DateTime>[
        for (final DateTime t in due)
          if (!t.isAfter(world.now)) t,
      ];
      if (passed.isEmpty) break;
      world.queued++;
      due = next();
      await wake();
    }
    // 사람이 누른 일이 부른 깨어남 · 그 일의 끝까지 — 다음 알람은 몇 분 · 몇 시간 뒤다.
    while (crash == null && (_acts.isNotEmpty || !identical(_drained, _tail))) {
      final Future<void> tail = _tail;
      await tail;
      _drained = tail;
      if (_acts.isNotEmpty) await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void>? _drained;
  final Set<Object> _acts = <Object>{};

  final Map<_Fault, int> _ticks = Map<_Fault, int>.identity();

  /// 매도를 기다리는 5초가 지났다 — 그 사이 사람이 하는 일(`mid`).
  Future<void> _tick() async {
    for (final _Fault f in world.active('mid').toList()) {
      final int n = _ticks[f] = (_ticks[f] ?? 0) + 1;
      if (n != (f.n('tick') ?? 1)) continue;
      switch (f.args['do']) {
        case 'kill':
          await _beside('킬스위치', killOn(waitWake: false));
          world.extra.add(
            _Fault(
              'killoff',
              world.now.add(const Duration(hours: 49)),
              world.now.add(const Duration(hours: 49)),
            ),
          );
        case 'deposit':
          await _beside('입금', depositNow(5000000, register: true));
        default:
          unawaited(wake());
      }
    }
  }

  /// 사람이 누른 일은 깨어남과 따로 흐른다(앱도 그렇다) — 잠깐만 기다려 주고 깨어남을 잇는다 · 끝난 때를 적는다.
  Future<void> _beside(String what, Future<void> act) async {
    bool over = false;
    final Object key = Object();
    _acts.add(key);
    unawaited(
      act.whenComplete(() => _acts.remove(key)).then((_) {
        over = true;
        world.deeds.add('${_text(world.now)} $what 끝남(기다림 ${world.sellWaits})');
      }),
    );
    for (int i = 0; i < 200 && !over; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    if (!over) {
      world.deeds.add(
        '${_text(world.now)} $what 은 깨어남이 이어진 뒤에 끝난다(기다림 ${world.sellWaits})',
      );
    }
  }

  Future<void> _wakeOnce() async {
    if (crash != null) return;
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

                if (d != kReconRecheckDelay && d != _sellWaitStep ||
                    crash != null) {
                  return parent.createTimer(zone, d, alive);
                }
                world.clock.now = world.now.add(d);
                if (d == _sellWaitStep) {
                  world.sellWaits++;
                  return parent.createTimer(
                    zone,
                    Duration.zero,
                    () => unawaited(_tick().whenComplete(alive)),
                  );
                }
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
      await alarmWake();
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
  Future<SafetyActionResult> tryApprove() =>
      OperatorSafetyActions(
        rt,
        random: Random(world.now.microsecondsSinceEpoch),
      ).runRuleChangeApproval(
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
      );

  static void _ok(SafetyActionResult r) =>
      expect(r.reasonCode, isNull, reason: r.headline);

  /// 킬스위치를 누른다 — [record] = 이어서 기록 단계까지(운영 폰의 12-24 는 6분 뒤에 적었다).
  Future<void> killOn({
    bool waitWake = true,
    bool cancel = false,
    bool record = true,
  }) async {
    final CommandReceipt r = await OperatorCommandApi(rt).activateKillSwitch();
    world.deeds.add('${_text(world.now)} 킬스위치 ${r.state.name}');
    world.killedSpans.add((world.now, null));
    if (cancel) world.kis.cancelOpen();
    if (record) await killRecord(waitWake: waitWake);
    if (waitWake) await _pending;
  }

  Future<void> killRecord({bool waitWake = true}) async {
    final CommandReceipt noted = await OperatorCommandApi(rt)
        .confirmKillChecklist(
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
    world.deeds.add('${_text(world.now)} 킬스위치 기록 ${noted.stateLabel}');
    // 거절되면(열린 주문이 원장에 남았다) 사람은 네 시간 뒤 다시 적는다.
    if (noted.state != CommandState.executed) _again('killrec', 4);
    if (waitWake) await _pending;
  }

  /// 재개 7문항.
  Future<void> killOff() async {
    final OperatorSafetyActions acts = OperatorSafetyActions(
      rt,
      random: Random(world.now.microsecondsSinceEpoch),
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
      final SafetyActionResult r = await acts.runKillResumeItem(s);
      if (r.reasonCode != null) {
        world.deeds.add(
          '${_text(world.now)} 재개 ${s.itemNo}번 거절 ${r.reasonCode} ${r.headline}',
        );
        // 48시간은 기록한 때부터 센다 — 여섯 시간 뒤 다시 해 본다.
        if (world.deeds.length < 60) _again('killoff', 6);
        return;
      }
    }
    await _pending;
    world.deeds.add('${_text(world.now)} 재개 7문항 끝');
    final (DateTime on, DateTime? _) = world.killedSpans.removeLast();
    world.killedSpans.add((on, world.now));
  }

  void _again(String kind, int hours) {
    final DateTime at = world.now.add(Duration(hours: hours));
    world.extra.add(_Fault(kind, at, at));
  }

  DepositPlan? _plan;

  /// 추가 입금 — 미리보고 증권사 계좌에 넣는다([register] = 바로 등록까지).
  Future<void> depositNow(int krw, {bool register = false}) async {
    final DepositPreviewResult r = await OperatorWhatIfApi(
      rt,
      hasBody: (String _) => true,
    ).simulateDeposit(amountInput: '$krw');
    _plan = r.plan;
    if (_plan == null) {
      world.deeds.add('${_text(world.now)} 입금 미리보기 거절 $r');
      return;
    }
    final List<String> split = <String>[];
    for (final s in depositAccountSplit(
      SqlitePlanSnapshotStore(db).readSnapshot(_plan!.planId)!,
    )) {
      final int won = s.amount.toBigInt().toInt();
      split.add('${s.accountAlias} $won');
      world.kis.accounts
              .firstWhere((_KisAccount a) => a.name == s.accountAlias)
              .cash +=
          won;
    }
    world.deeds.add('${_text(world.now)} 입금 ${split.join(' · ')}');
    if (register) await depositRegister();
  }

  Future<void> depositRegister() async {
    final DepositPlan? plan = _plan;
    if (plan == null) return;
    final CommandReceipt r = await OperatorCommandApi(
      rt,
      random: Random(world.now.microsecondsSinceEpoch),
    ).registerDeposit(DepositRegistration(planId: plan.planId));
    world.deeds.add(
      '${_text(world.now)} 입금 등록 ${r.state.name} ${r.stateLabel}',
    );
    if (r.state == CommandState.executed) _plan = null;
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
    final HandoverWizardVm seen =
        await OperatorHandoverRepository(rt, _handover, canAct: true)
            .watchWizard()
            .firstWhere(
              (HandoverWizardVm vm) =>
                  vm.reasonCode != null ||
                  vm.doneLabel != null ||
                  vm.rows.any(
                    (HandoverWizardStepRow r) => r.actions.any(
                      (SettingsActionCall a) =>
                          a.id == SettingsActionId.handoverCommit,
                    ),
                  ),
            )
            .timeout(const Duration(seconds: 20));
    world.deeds.add(
      '${_text(world.now)} 확정 화면 ${<String>[for (final HandoverWizardStepRow r in seen.rows)
        if (r.actions.any((SettingsActionCall a) => a.id == SettingsActionId.handoverCommit)) jsonEncode(r.toJson())].join()}',
    );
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

/// 사람이 S05 «실제 주문 켜기»를 눌러 보는 때 — 절차서 18 = 01-27 저녁 · 안 되면 다음 날 다시.
List<DateTime> _promotionTries() => <DateTime>[
  _at('2027-01-26T21:05'),
  _at('2027-01-27T21:05'),
  _at('2027-01-28T21:05'),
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
  final List<DateTime> tries = live && w.promotedAt == null
      ? _promotionTries()
      : <DateTime>[];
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

  // 사람이 하는 일(때 차례) — 폰이 꺼져 있으면 켜진 뒤에 한다.
  final List<(DateTime, String, Future<void> Function())>
  todo = <(DateTime, String, Future<void> Function())>[
    for (final _Fault f
        in w.faults) ...<(DateTime, String, Future<void> Function())>[
      if (f.kind == 'killsw') ...<(DateTime, String, Future<void> Function())>[
        (f.from, '킬스위치', () => p.killOn(cancel: f.args['cancel'] == '1')),
        (f.to, '재개', () => p.killOff()),
      ],
      if (f.kind == 'deposit') ...<(DateTime, String, Future<void> Function())>[
        (f.from, '입금', () => p.depositNow(f.n('krw') ?? 5000000)),
        (f.to, '입금 등록', () => p.depositRegister()),
      ],
    ],
  ];
  await guarded(p.wake);
  while (true) {
    for (final _Fault f in w.extra) {
      todo.add((
        f.from,
        f.kind,
        () => f.kind == 'killrec' ? p.killRecord() : p.killOff(),
      ));
    }
    w.extra.clear();
    todo.sort(
      (
        (DateTime, String, Future<void> Function()) a,
        (DateTime, String, Future<void> Function()) b,
      ) => a.$1.compareTo(b.$1),
    );
    opens.removeWhere((DateTime t) => t.isBefore(w.now));
    tries.removeWhere((DateTime t) => t.isBefore(w.now));
    DateTime at = p.nextWake();
    bool ask = false;
    if (opens.isNotEmpty && opens.first.isBefore(at)) at = opens.removeAt(0);
    if (w.promotedAt == null && tries.isNotEmpty && tries.first.isBefore(at)) {
      at = tries.removeAt(0);
      ask = true;
    }
    if (todo.isNotEmpty && !todo.first.$1.isAfter(at)) {
      final (DateTime due, String _, Future<void> Function() act) = todo
          .removeAt(0);
      final DateTime on = w.onFrom(due.isBefore(w.now) ? w.now : due);
      if (on.isAfter(end)) break;
      final bool wasOff = on != due && on != w.now;
      w.clock.now = on;
      if (wasOff) await guarded(p.wake);
      await guarded(act);
      continue;
    }
    final DateTime on = w.onFrom(at);
    if (on.isAfter(end)) break;
    w.clock.now = on;
    if (ask && on == at) {
      await guarded(() async {
        final String? code = await p.promote();
        w.deeds.add('${_text(w.now)} 실제 주문 켜기 ${code ?? '됨'}');
        if (code == null) w.promotedAt = w.now;
      });
    } else {
      await guarded(p.alarmWake);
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

  // ① 한 결정이 낸 몫은 합쳐서 처음 수량을 넘지 않는다(이월 = 남은 수량만 · R435 넘긴 몫은 «N주 가운데»의 N).
  final List<_Decision> decided = _decisions(r);
  for (final _Decision i in decided) {
    if (i.bought > i.most) bad.add('① 결정보다 더 체결 $i');
    // ⑩ 이월은 첫 집행일부터 세 세션까지.
    final int sessions = _days(_day(i.first), _day(i.last))
        .where((DateTime d) => r.world.cals.kr.isSession(TradeDate(_iso(d))))
        .length;
    if (sessions > 3) bad.add('⑩ 세 세션을 넘겨 냈다 $i');
  }

  // ⑨ 킬스위치가 켜져 있는 동안 증권사가 접수한 매수는 없다.
  for (final (DateTime on, DateTime? off) in w.killedSpans) {
    for (final _KisOrder o in kis.orders) {
      if (o.buy && o.at.isAfter(on) && (off == null || o.at.isBefore(off))) {
        bad.add('⑨ 킬스위치가 켜졌는데 샀다 ${_text(o.at)} $o');
      }
    }
  }

  // ⑪ 저장된 수정 종가 = 증권사의 지금 값(끝날의 시세가 온전할 때 · 이어받은 날부터의 사건만).
  if (!w.quotesBlankLately) {
    final Map<String, int> off = <String, int>{};
    for (final Row x in r.q(
      "SELECT symbol, trade_date, close FROM daily_prices WHERE market = 'KR' AND trade_date > ? ORDER BY 2",
      <Object?>[_iso(_day(today).subtract(const Duration(days: 380)))],
    )) {
      final String s = x['symbol']! as String, d = x['trade_date']! as String;
      if (!_Market._krBase.containsKey(s)) continue;
      if ((x['close']! as num) != w.market.adjustedOf(s, d)) {
        off[s] = (off[s] ?? 0) + 1;
      }
    }
    for (final MapEntry<String, int> e in off.entries) {
      bad.add('⑪ 옛 눈금이 남았다 ${e.key} ${e.value}날');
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
  // 앞 달까지 더 가진 몫(못 판 것) — 새로 는 몫만 센다.
  final Map<String, int> over = <String, int>{};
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
      // 🆕 R443 — 고장 없는 판이 이 달에 줄인 종목: 덜 팔았으면 말했어야 하고, 더 팔았으면 어김.
      if (x < (opening[k] ?? 0)) {
        final double room = max(1.5, x * 0.1);
        if (x - y > room) bad.add('① ${bounds[i]} 달 $k 더 팔았다 $y < $x');
        if (y - x - (over[k] ?? 0) > room && !late) {
          missed(
            '${bounds[i]} 달 $k 매도가 빠졌는데 말이 없다 $y > $x',
            a.subtract(const Duration(days: 3)),
            b,
          );
        }
        over[k] = max(0, y - x);
        continue;
      }
      // 늦게 한꺼번에 사면 그 달의 배분 단계가 달라 종목 사이 몫이 조금 다르다(두 달 늦으면 금이 32 → 37주) — 두 번 샀으면
      // 적어도 50% 많다. 작은 몫은 ① · ⑤ 의 결정마다 보기가 잡는다.
      final double slack = max(1.5, x * 0.1);
      // 계획보다 줄여 샀던 종목은 계획한 양까지 — 다만 그 계좌가 쓴 돈이 늘지 않았을 때만(두 번 샀으면 는다).
      final int most = planned[k] ?? 0;
      final bool asPlanned =
          most > x &&
          y <= most + max(1.5, most * 0.1) &&
          _worth(r, got, k) <= _worth(r, want, k) * 1.02;
      // 🆕 R443 — 입금을 등록한 뒤 다시 계산한 주문은 커진 총액으로 목표를 잡는다: 고장 없는 보유 × (총액 + 입금) ÷ 총액 까지.
      final double grown = x * _grownBy(r, calm, k, bounds[i], b);
      final bool asGrown = grown > x && y <= grown + max(1.5, grown * 0.1);
      if (y - x - (over[k] ?? 0) > max(1.5, x * 0.25) &&
          !asPlanned &&
          !asGrown) {
        bad.add('① ${bounds[i]} 달 $k 더 샀다 $y > $x');
      }
      over[k] = max(0, y - x);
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

  // 🆕 R443 ① 결정마다 — 계획이 정한 금액보다 더 사지 않는다. 앱이 적은 이월 글이 아니라 계획 표의 금액에서 셈한다.
  final Map<String, double> aimed = _aimedKrw(r);
  for (final _Decision i in _decisions(r, real: true)) {
    if (i.side != 'BUY' || i.bought == 0) continue;
    final double unit = i.unit!;
    final List<double?> parts = <double?>[
      for (final String p in i.id.split('+')) aimed['$p ${i.symbol}'],
    ];
    if (parts.contains(null)) {
      bad.add('① 계획 표에 없는 결정을 샀다 $i');
      continue;
    }
    final double most =
        parts.fold<double>(0, (double t, double? x) => t + x!) / unit;
    if (i.bought > most * 1.03 + 2) {
      bad.add('① 계획 금액보다 더 샀다 $i · 계획 ${most.toStringAsFixed(1)}주');
    }
  }

  // ⑤ 결정마다 — 처음 수량을 다 사지(팔지) 못했고 같은 달에 다시 계산한 결정도 없으면 말했어야 한다(연습 = 뺀다).
  for (final _Decision i in _decisions(r, real: true)) {
    if (i.bought >= i.most || i.again || _spentAll(r, i)) continue;
    missed(
      '덜 산 결정인데 말이 없다 $i',
      _at('${i.first}T00:00'),
      _heardBy(w, _at('${i.last}T00:00').add(const Duration(days: 7))),
    );
  }

  // ⑥ 해시 사슬.
  final LedgerIntegrityVerdict v = ledgerChainVerdictOf(r.phone.db);
  if (!v.ok) bad.add('⑥ 해시 사슬 ${v.reason} ${v.firstBadDate}');
  return bad;
}

/// 그 달에 입금을 등록한 **뒤** [key](계좌 종목)를 새로 계산해 낸 주문이 있으면 총액이 커진 배수 · 없으면 1.
double _grownBy(_Run r, _Run calm, String key, String from, DateTime to) {
  final List<Row> paid = r.q(
    "SELECT trade_date, amount FROM cash_flow WHERE kind = 'DEPOSIT' AND trade_date >= '$from' "
    "AND trade_date < '${_kstDay(to)}' ORDER BY trade_date",
  );
  if (paid.isEmpty) return 1;
  final String first = paid.first['trade_date']! as String;
  final bool again = r
      .q(
        "SELECT account, symbol FROM order_intents WHERE side = 'BUY' AND decision_id LIKE '%#R%' "
        "AND trade_date >= '$first' AND trade_date < '${_kstDay(to)}'",
      )
      .any((Row i) => '${i['account']} ${i['symbol']}' == key);
  if (!again) return 1;
  final List<Row> before = calm.q(
    "SELECT total_equity FROM equity_snapshot WHERE trade_date < '$from' ORDER BY trade_date DESC LIMIT 1",
  );
  if (before.isEmpty) return 1;
  final double total = (before.single['total_equity']! as num).toDouble();
  final double added = paid.fold(
    0,
    (double t, Row p) => t + (p['amount']! as num).toDouble(),
  );
  return (total + added) / total;
}

/// [due] 에 폰이 꺼져 있었으면 켜진 뒤 하루 · 아니면 [due] 그대로.
DateTime _heardBy(_World w, DateTime due) => <DateTime>[
  due,
  for (final _Fault f in w.faults)
    if (f.kind == 'off' && f.from.isBefore(due))
      f.to.add(const Duration(days: 1)),
].reduce((DateTime a, DateTime b) => a.isAfter(b) ? a : b);

/// 계획 표가 사라고 한 금액 — «논리 결정 id 종목» → 원(같은 계획이 두 번 적히면 큰 쪽).
Map<String, double> _aimedKrw(_Run r) {
  final Map<String, double> out = <String, double>{};
  for (final Row p in r.q('SELECT outputs FROM plan_snapshot')) {
    final Object? o = jsonDecode(p['outputs']! as String);
    if (o case <String, Object?>{'targets': final List<Object?> targets}) {
      for (final Object? x in targets) {
        final OrderTarget t = orderTargetFromJson(x! as Map<String, Object?>);
        if (t.sizing case AmountSizing(:final krw)
            when t.side == OrderSide.buy) {
          final String k = '${t.logicalDecisionId} ${t.symbol}';
          out[k] = max(out[k] ?? 0, krw.toDouble());
        }
      }
    }
  }
  return out;
}

/// 덜 산 까닭이 돈뿐인가 — 마지막 날 낸 것은 다 샀고 · 그날이 끝난 뒤 그 계좌에 남은 돈으로 한 주도 못 산다.
///
/// 값이 올라 남은 몫을 다 못 사는 것은 첫날 예수금 안으로 줄이는 것과 같다(SPEC 04 §3-4 — 알리지 않는다). 돈이 남았는데
/// 덜 샀으면 여기 걸리지 않는다.
bool _spentAll(_Run r, _Decision decision) {
  if (!r.live) return false;
  final String day = decision.last;
  final Row? tail = r.q(
    'SELECT status, limit_price FROM order_intents '
    'WHERE decision_id = ? AND account = ? AND symbol = ? AND side = ?',
    <Object?>[
      '${decision.id}@$day',
      decision.account,
      decision.symbol,
      decision.side,
    ],
  ).firstOrNull;
  if (tail == null) return false;
  if (tail['status'] != 'FILLED' || decision.side != 'BUY') return false;
  final String account = decision.account;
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

/// 결정 하나(계좌 · 종목 · 방향까지) — 처음 수량 · 산(판) 수량 · 첫날과 끝날.
class _Decision {
  _Decision(this.id, this.account, this.symbol, this.side, this.first);
  final String id, account, symbol, side, first;
  late String last;

  /// 처음 낸 지정가.
  double? unit;
  int most = 0;
  int bought = 0;

  /// 그 달에 같은 계좌 · 종목을 다시 계산한 결정이 있나.
  bool again = false;

  @override
  String toString() =>
      '$id $account $symbol $side $first~$last 처음 $most → $bought';
}

final RegExp _carriedOf = RegExp(r'^SELL_UNFILLED: (\d+)주 가운데 ');

/// 원장의 결정들 — [real] = 연습(DRY_RUN)을 뺀다.
List<_Decision> _decisions(_Run r, {bool real = false}) {
  final Map<String, _Decision> out = <String, _Decision>{};
  final List<Row> rows = <Row>[
    for (final Row i in r.q(
      'SELECT i.*, COALESCE((SELECT SUM(e.quantity) FROM executions e JOIN broker_orders b '
      'ON b.broker_order_no = e.broker_order_no WHERE b.intent_id = i.intent_id), 0) AS done '
      'FROM order_intents i ORDER BY i.trade_date, i.rowid',
    ))
      if (!real || i['error_message'] != 'DRY_RUN') i,
  ];
  for (final Row i in rows) {
    final String id = (i['decision_id']! as String).split('@').first;
    final String day = i['trade_date']! as String;
    final RegExpMatch? carried = _carriedOf.firstMatch(
      i['error_message'] as String? ?? '',
    );
    final _Decision d =
        out['$id ${i['account']} ${i['symbol']} ${i['side']}'] ??= _Decision(
          id,
          i['account']! as String,
          i['symbol']! as String,
          i['side']! as String,
          day,
        );
    d
      ..last = day
      ..unit ??= (i['limit_price'] as num?)?.toDouble()
      ..most = max(
        d.most,
        carried == null ? i['quantity']! as int : int.parse(carried[1]!),
      )
      ..bought += i['done']! as int;
  }
  for (final _Decision d in out.values) {
    d.again = rows.any(
      (Row j) =>
          j['account'] == d.account &&
          j['symbol'] == d.symbol &&
          (j['trade_date']! as String).compareTo(d.last) > 0 &&
          (j['trade_date']! as String).startsWith(d.first.substring(0, 7)),
    );
  }
  return out.values.toList();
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

/// [from](KST) 뒤에 난 알림 코드.
Set<String> _raised(_Run r, String from) => <String>{
  for (final Row a in r.q('SELECT raised_at, code FROM alert_event'))
    if (!DateTime.parse(a['raised_at']! as String).isBefore(_at(from)))
      a['code']! as String,
};

/// 매도 기다림 한 번(core `kSellWaitInterval` — 판 688 에는 없는 이름이라 값으로 적는다).
const Duration _sellWaitStep = Duration(seconds: 5);

/// 다달이 오는 분배락(증권사가 그날 아침 8시에 옛 수정 종가를 고쳐 준다).
const String _dividends =
    'ex 2026-12-29T00:00 2026-12-29T08:00 symbol=0085P0 k=0.9965; '
    'ex 2027-01-28T00:00 2027-01-28T08:00 symbol=0085P0 k=0.9965; '
    'ex 2027-01-28T00:00 2027-01-28T08:00 symbol=133690 k=0.9985; '
    'ex 2027-02-25T00:00 2027-02-25T08:00 symbol=0085P0 k=0.9965; '
    'ex 2027-03-30T00:00 2027-03-30T08:00 symbol=0085P0 k=0.9965';

/// 값이 크게 움직이는 꼴 — 02-10 ~ 02-24 열 거래일에 나눠 움직인다(하루 ±30% 안 · R436 이 끊김으로 보지 않는다).
const Map<String, String> _ramps = <String, String>{
  'flat': '',
  // 금이 네 배 — 일반 계좌 = 금을 팔아 채권 · 연금 = 금을 팔아 나스닥.
  'gold4': 'ramp 2027-02-10T00:00 2027-02-24T00:00 symbol=411060 times=4',
  'gold2': 'ramp 2027-02-10T00:00 2027-02-24T00:00 symbol=411060 times=2.2',
  // 나스닥이 30% 내려 추세가 꺾인다 — 연금에서 통째로 판다.
  'drop': 'ramp 2027-02-10T00:00 2027-02-24T00:00 symbol=133690 times=0.7',
  'both':
      'ramp 2027-02-10T00:00 2027-02-24T00:00 symbol=411060 times=4; '
      'ramp 2027-02-10T00:00 2027-02-24T00:00 symbol=133690 times=0.7',
};

/// 이름 붙은 갈래 — «값 꼴: 일정». 03-02(화) = 첫 매도 + 매수 날.
const Map<String, String> _cases = <String, String>{
  // S0 평소.
  'S0a-즉시': 'gold4: fill 2027-03-02T09:00 2027-03-02T16:00 sec=0',
  'S0b-12초': 'gold4: fill 2027-03-02T09:00 2027-03-02T16:00 sec=12',
  'S0c-29초': 'gold4: fill 2027-03-02T09:00 2027-03-02T16:00 sec=29',
  'S0d-5분': 'gold4:',
  'S0e-나스닥하락': 'drop:',
  'S0f-둘다': 'both:',
  'S0g-둘다12초': 'both: fill 2027-03-02T09:00 2027-03-05T16:00 sec=12',
  'S0h-값그대로': 'flat:',
  // S1 늦은 매도 × 그날 다시 하기(09:30 · 10:30).
  'S1a-연금조회실패0930':
      'gold4: down 2027-03-02T09:05 2027-03-02T09:20 account=pension',
  'S1b-연금조회실패1030':
      'gold4: down 2027-03-02T09:05 2027-03-02T09:40 account=pension',
  'S1c-매도15분뒤+0930':
      'gold4: fill 2027-03-02T09:00 2027-03-02T16:00 side=SELL after=15; '
      'down 2027-03-02T09:10 2027-03-02T09:20 account=pension only=order',
  'S1d-일반잔고실패0930': 'gold4: down 2027-03-02T09:05 2027-03-02T09:20 account=general only=balance',
  'S1e-매도접수뒤끊김':
      'gold4: kill 2027-03-02T09:08 2027-03-02T09:14 at=BOOKED symbol=411060',
  'S1f-매도기록뒤끊김': 'gold4: kill 2027-03-02T09:08 2027-03-02T09:14 at=SUBMITTED symbol=411060',
  'S1g-넘긴몫기록뒤끊김':
      'gold4: kill 2027-03-02T09:08 2027-03-02T09:14 at=SKIPPED symbol=0085P0',
  'S1h-넘긴몫기록뒤끊김1030':
      'gold4: kill 2027-03-02T09:08 2027-03-02T09:14 at=SKIPPED symbol=0085P0; '
      'down 2027-03-02T09:13 2027-03-02T09:40',
  'S1i-매도응답유실접수':
      'gold4: lost 2027-03-02T09:05 2027-03-02T12:00 booked=1 symbol=411060',
  'S1j-매도응답유실미접수':
      'gold4: lost 2027-03-02T09:05 2027-03-02T12:00 booked=0 symbol=411060',
  'S1k-매도줄빠짐': 'gold4: hide 2027-03-02T09:05 2027-03-02T18:00 symbol=411060',
  'S1l-대금1시간늦음':
      'gold4: fill 2027-03-02T09:00 2027-03-02T16:00 sec=3; '
      'lag 2027-03-02T09:00 2027-03-02T16:00 min=60',
  'S1m-대금다음날':
      'gold4: fill 2027-03-02T09:00 2027-03-02T16:00 sec=3; '
      'lag 2027-03-02T09:00 2027-03-02T16:00 min=1500',
  'S1n-매도반만':
      'gold4: fill 2027-03-02T09:00 2027-03-03T16:00 side=SELL percent=50',
  'S1o-매수응답유실':
      'gold4: lost 2027-03-02T09:05 2027-03-02T12:00 booked=1 symbol=0085P0',
  'S1p-매도실패3일':
      'gold4: fill 2027-03-02T09:00 2027-03-05T09:00 side=SELL percent=0',
  'S1q-반만빨리팔림': 'gold4: fill 2027-03-02T09:00 2027-03-02T16:00 side=SELL sec=4 percent=50 rest=300',
  // S2 못 산 몫을 넘긴 날의 분배락 · 이력 다시 받기.
  'S2a-다음날분배락채권':
      'gold4: ex 2027-03-03T00:00 2027-03-03T08:00 symbol=0085P0 k=0.99',
  'S2b-다음날분배락금늦게고침':
      'gold4: ex 2027-03-03T00:00 2027-03-04T19:00 symbol=411060 k=0.99',
  'S2c-당일분배락':
      'gold4: ex 2027-03-02T00:00 2027-03-02T08:00 symbol=0085P0 k=0.99',
  'S2d-당일분배락+이력실패하루':
      'gold4: ex 2027-03-02T00:00 2027-03-02T08:00 symbol=0085P0 k=0.99; '
      'quotes 2027-03-02T15:00 2027-03-03T15:00 symbol=0085P0 long=1',
  'S2e-당일분배락+이력실패사흘':
      'gold4: ex 2027-03-02T00:00 2027-03-02T08:00 symbol=0085P0 k=0.99; '
      'quotes 2027-03-02T15:00 2027-03-05T15:00 symbol=0085P0 long=1',
  'S2f-분배락둘+이력실패이틀':
      'gold4: ex 2027-03-02T00:00 2027-03-02T08:00 symbol=0085P0 k=0.99; '
      'ex 2027-03-02T00:00 2027-03-02T08:00 symbol=411060 k=0.99; '
      'quotes 2027-03-02T15:00 2027-03-04T15:00 long=1 market=KR',
  'S2g-끝내안고침':
      'gold4: ex 2027-03-03T00:00 2099-01-01T00:00 symbol=0085P0 k=0.99',
  // S3 눈금 끊김으로 계획이 멈춘다(계획이 늘 보는 파킹 종목 214980 — 갖고 있지 않아 수량은 안 바뀐다).
  'S3a-판정일분할그날고침':
      'gold4: ex 2027-02-26T00:00 2027-02-26T08:00 symbol=214980 k=0.2',
  'S3b-판정일분할주말고침':
      'gold4: ex 2027-02-26T00:00 2027-02-27T09:00 symbol=214980 k=0.2',
  'S3c-판정일분할첫날아침고침':
      'gold4: ex 2027-02-26T00:00 2027-03-02T07:00 symbol=214980 k=0.2',
  'S3d-판정일분할첫날낮고침':
      'gold4: ex 2027-02-26T00:00 2027-03-02T12:00 symbol=214980 k=0.2',
  'S3e-판정일분할나흘뒤고침':
      'gold4: ex 2027-02-26T00:00 2027-03-04T19:00 symbol=214980 k=0.2',
  'S3f-판정일분할끝내안고침':
      'gold4: ex 2027-02-26T00:00 2099-01-01T00:00 symbol=214980 k=0.2',
  'S3g-전날반토막늦게고침':
      'gold4: ex 2027-02-25T22:00 2027-03-02T12:00 symbol=214980 k=0.5',
  'S3h-넘긴날분할':
      'gold4: ex 2027-03-03T00:00 2027-03-05T19:00 symbol=214980 k=0.2',
  'S3i-판정일반토막그날고침':
      'gold4: ex 2027-02-26T00:00 2027-02-26T08:00 symbol=214980 k=0.5',
  'S3j-판정일반토막첫날낮고침':
      'gold4: ex 2027-02-26T00:00 2027-03-02T12:00 symbol=214980 k=0.5',
  'S3k-사흘앞반토막늦게고침':
      'gold4: ex 2027-02-24T00:00 2027-03-02T12:00 symbol=214980 k=0.5',
  'S3l-전날반토막판정일고침':
      'gold4: ex 2027-02-26T00:00 2027-02-27T09:00 symbol=214980 k=0.5; '
      'quotes 2027-02-27T06:00 2027-03-02T07:30 symbol=214980 long=1',
  'S3m-넘긴날반토막+꺼짐':
      'gold4: ex 2027-03-03T00:00 2027-03-04T19:00 symbol=214980 k=0.5; '
      'off 2027-03-03T12:00 2027-03-05T06:30',
  'S3n-안든달계절종목분할':
      'gold4: ex 2027-02-26T00:00 2027-03-04T19:00 symbol=229200 k=0.2',
  // S4 넘긴 주문이 있는 채 꺼짐.
  'S4a-1일': 'gold4: off 2027-03-02T09:40 2027-03-03T23:50',
  'S4b-2일': 'gold4: off 2027-03-02T09:40 2027-03-04T06:30',
  'S4c-3일': 'gold4: off 2027-03-02T09:40 2027-03-05T06:30',
  'S4d-6일': 'gold4: off 2027-03-02T09:40 2027-03-08T06:30',
  'S4e-저녁부터하루': 'gold4: off 2027-03-02T21:00 2027-03-03T21:00',
  'S4f-낮에켜짐': 'gold4: off 2027-03-02T09:40 2027-03-03T11:20',
  'S4g-15시뒤켜짐': 'gold4: off 2027-03-02T09:40 2027-03-03T15:10',
  // S5 넘긴 주문이 있는 채 킬스위치.
  'S5a-낮에누름': 'gold4: killsw 2027-03-02T12:00 2027-03-04T13:00',
  'S5b-저녁에누름': 'gold4: killsw 2027-03-02T21:00 2027-03-04T21:30',
  'S5c-다음날아침': 'gold4: killsw 2027-03-03T08:00 2027-03-05T08:30',
  'S5d-취소하고누름':
      'gold4: fill 2027-03-02T09:00 2027-03-02T16:00 side=SELL after=300; '
      'killsw 2027-03-02T10:00 2027-03-04T11:00 cancel=1',
  'S5e-산뒤누름': 'gold4: killsw 2027-03-03T12:00 2027-03-05T13:00',
  // S6 넘긴 주문이 있는 채 추가 입금.
  'S6a-낮': 'gold4: deposit 2027-03-02T12:00 2027-03-02T12:30',
  'S6b-저녁': 'gold4: deposit 2027-03-02T21:00 2027-03-02T21:30',
  'S6c-다음날아침': 'gold4: deposit 2027-03-03T08:00 2027-03-03T08:30',
  'S6d-다음날낮': 'gold4: deposit 2027-03-03T12:00 2027-03-03T12:30',
  'S6e-넣고밤넘겨등록': 'gold4: deposit 2027-03-02T12:00 2027-03-03T08:30',
  'S6f-넘긴사흘째':
      'gold4: fill 2027-03-02T09:00 2027-03-04T09:00 side=SELL percent=0; '
      'deposit 2027-03-03T20:50 2027-03-03T21:10',
  'S6z-반만팔린저녁입금':
      'gold4: fill 2027-03-02T09:00 2027-03-02T16:00 side=SELL sec=4 percent=50 rest=300; '
      'deposit 2027-03-02T21:00 2027-03-02T21:30 krw=10000000',
  // S7 같은 때 둘.
  'S7a-0929에켜짐': 'gold4: off 2027-03-02T07:30 2027-03-02T09:29',
  'S7b-0929에켜짐+실패':
      'gold4: off 2027-03-02T07:30 2027-03-02T09:29; '
      'down 2027-03-02T09:28 2027-03-02T09:31 account=pension only=order',
  'S7c-기다리다앱열기': 'gold4: mid 2027-03-02T09:00 2027-03-02T10:00 tick=2 do=open',
  'S7d-기다리다킬스위치': 'gold4: mid 2027-03-02T09:00 2027-03-02T10:00 tick=1 do=kill',
  'S7e-기다리다킬스위치3':
      'gold4: mid 2027-03-02T09:00 2027-03-02T10:00 tick=3 do=kill',
  'S7f-연금기다리다킬스위치':
      'gold4: mid 2027-03-02T09:00 2027-03-02T10:00 tick=8 do=kill',
  'S7g-기다리다입금':
      'gold4: mid 2027-03-02T09:00 2027-03-02T10:00 tick=2 do=deposit',
  'S7h-팔리며킬스위치':
      'gold4: fill 2027-03-02T09:00 2027-03-02T16:00 sec=12; '
      'mid 2027-03-02T09:00 2027-03-02T10:00 tick=2 do=kill',
  'S7i-기다리다킬+취소칸빈답':
      'gold4: cx 2027-03-02T00:00 2027-03-06T00:00 as=blank; '
      'mid 2027-03-02T09:00 2027-03-02T10:00 tick=1 do=kill',
  'S7j-기다리다킬+취소칸0':
      'gold4: cx 2027-03-02T00:00 2027-03-06T00:00 as=zero; '
      'mid 2027-03-02T09:00 2027-03-02T10:00 tick=2 do=kill',
  'S7k-기다리다킬+취소거절':
      'gold4: cx 2027-03-02T00:00 2027-03-06T00:00 as=refuse; '
      'mid 2027-03-02T09:00 2027-03-02T10:00 tick=2 do=kill',
  'S7l-일부팔리고킬':
      'gold4: fill 2027-03-02T09:00 2027-03-02T16:00 side=SELL sec=4 percent=40 rest=240; '
      'mid 2027-03-02T09:00 2027-03-02T10:00 tick=3 do=kill',
  'S7m-앞자리0빠진번호':
      'gold4: nozero 2027-03-02T00:00 2027-03-06T00:00; '
      'fill 2027-03-02T09:00 2027-03-02T16:00 sec=12',
  'S7n-앞자리0빠진번호+응답유실':
      'gold4: nozero 2027-03-02T00:00 2027-03-06T00:00; '
      'lost 2027-03-02T09:05 2027-03-02T12:00 booked=1 symbol=411060',
  // S8 판정일의 분배락.
  'S8a-판정일분배락그날':
      'gold4: ex 2027-02-26T00:00 2027-02-26T08:00 symbol=411060 k=0.99',
  'S8b-판정일분배락다음날':
      'gold4: ex 2027-02-26T00:00 2027-02-27T08:00 symbol=411060 k=0.99',
  'S8c-판정일분배락첫날아침':
      'gold4: ex 2027-02-26T00:00 2027-03-02T07:30 symbol=411060 k=0.99',
  'S8d-판정일분배락+이력실패':
      'gold4: ex 2027-02-26T00:00 2027-02-26T08:00 symbol=411060 k=0.99; '
      'quotes 2027-02-26T15:00 2027-03-02T12:00 long=1 market=KR',
  // S9 겹침.
  'S9a-늦은매도+분배락+하루꺼짐':
      'gold4: ex 2027-03-02T00:00 2027-03-02T08:00 symbol=0085P0 k=0.99; '
      'off 2027-03-02T09:40 2027-03-03T23:50',
  'S9b-늦은매도+이력실패+연금실패':
      'gold4: ex 2027-03-02T00:00 2027-03-02T08:00 symbol=0085P0 k=0.99; '
      'quotes 2027-03-02T15:00 2027-03-03T12:00 long=1 market=KR; '
      'down 2027-03-02T09:05 2027-03-02T09:20 account=pension',
  'S9c-킬스위치+분배락':
      'gold4: ex 2027-03-03T00:00 2027-03-03T08:00 symbol=0085P0 k=0.99; '
      'killsw 2027-03-02T12:00 2027-03-04T13:00',
  'S9d-사흘안팔림+입금':
      'gold4: fill 2027-03-02T09:00 2027-03-05T09:00 side=SELL percent=0; '
      'deposit 2027-03-03T21:00 2027-03-03T21:30',
  // S10 달을 넘김.
  'S10a-사흘안팔림뒤4월':
      'gold4: fill 2027-03-02T09:00 2027-03-05T09:00 side=SELL percent=0; '
      'open 2027-03-26T12:00 2027-03-26T12:00',
  'S10b-평소4월': 'both: open 2027-03-26T12:00 2027-03-26T12:00',
};

/// 새 씨앗 — 02-26 ~ 03-08 에 몰아 매도 지연 · 분배락 · 재시도 · 꺼짐 · 사람의 일을 섞는다.
(String, List<_Fault>) _janPlan(int seed) {
  final Random r = Random(seed);
  T pick<T>(List<T> of) => of[r.nextInt(of.length)];
  final String variant = pick(<String>[
    'gold4', 'gold4', 'gold4', 'both', 'both', 'drop', 'gold2', 'flat', //
  ]);
  final DateTime from = _at('2027-02-26T07:00');
  final DateTime to = _at('2027-03-18T00:00');
  const List<String> days = <String>[
    '2027-02-26', '2027-03-02', '2027-03-02', '2027-03-02', '2027-03-02', //
    '2027-03-03', '2027-03-03', '2027-03-04', '2027-03-05',
  ];
  DateTime about(List<int> minutes, {int spread = 20}) => _at(
    '${pick(days)}T00:00',
  ).add(Duration(minutes: pick(minutes) + r.nextInt(2 * spread + 1) - spread));
  Duration span(List<int> minutes) => Duration(
    minutes: max(1, (pick(minutes) * (0.5 + r.nextDouble())).round()),
  );
  final List<_Fault> out = <_Fault>[];
  void add(String kind, DateTime a, Duration len, Map<String, String> args) {
    DateTime s = a.isBefore(from) ? from : a;
    if (!s.isBefore(to)) s = to.subtract(const Duration(days: 1));
    DateTime e = s.add(len);
    if (e.isAfter(to)) e = to;
    out.add(_Fault(kind, s, e, args));
  }

  final String? symbol = pick(<String?>[null, '0085P0', '411060', '133690']);
  // 열에 일곱은 매도가 늦게 · 덜 팔린다.
  if (r.nextInt(10) < 7) {
    add(
      'fill',
      _at('2027-03-02T09:00'),
      Duration(hours: pick(<int>[1, 7, 31, 55, 79])),
      <String, String>{
        if (r.nextInt(4) > 0) 'side': 'SELL',
        ...switch (r.nextInt(5)) {
          0 => <String, String>{'sec': '${r.nextInt(40)}'},
          1 => <String, String>{'after': '${1 + r.nextInt(90)}'},
          2 => <String, String>{'after': '${60 + r.nextInt(300)}'},
          3 => <String, String>{'percent': '${r.nextInt(100)}'},
          _ => <String, String>{
            'sec': '${r.nextInt(40)}',
            'percent': '${r.nextInt(100)}',
            'rest': '${1 + r.nextInt(200)}',
          },
        },
      },
    );
  }
  const List<String> kinds = <String>[
    'off', 'off', 'off', 'kill', 'kill', 'kill', 'down', 'down', 'down', //
    'lost', 'hide', 'quotes', 'quotes', 'ex', 'ex', 'ex', 'lag', //
    'killsw',
    'deposit',
    'deposit',
    'mid',
    'mid',
    'cx',
    'nozero',
    'open',
    'ping',
  ];
  final int count = 1 + r.nextInt(4);
  bool switched = false, paid = false;
  for (int i = 0; i < count; i++) {
    final String kind = pick(kinds);
    switch (kind) {
      case 'off':
        add(
          kind,
          about(_jobMinutes),
          span(<int>[10, 60, 240, 720, 1440, 1440, 2880, 2880, 5760, 8640]),
          const <String, String>{},
        );
      case 'kill':
        final String? at = pick(<String?>[
          null, null, 'BOOKED', 'SUBMITTED', 'RESERVED', 'SKIPPED', //
        ]);
        add(
          kind,
          about(<int>[549, 549, 549, 569, 629, 944, 1199, 1229], spread: 1),
          span(<int>[2, 5, 15, 60, 900, 1440]),
          at == null
              ? <String, String>{
                  'step': '${exp(r.nextDouble() * log(160)).ceil()}',
                }
              : <String, String>{
                  'at': at,
                  'symbol': symbol ?? pick(<String>['0085P0', '411060']),
                },
        );
      case 'down':
        final String? account = pick(<String?>[null, 'general', 'pension']);
        add(
          kind,
          about(<int>[545, 550, 550, 550, 570, 630, 945, 1230]),
          span(<int>[5, 20, 30, 60, 120, 480, 1440]),
          <String, String>{
            'account': ?account,
            'only': ?pick(<String?>[null, null, 'fills', 'balance', 'order']),
          },
        );
      case 'lost':
        add(
          kind,
          about(<int>[548], spread: 8),
          span(<int>[60, 600, 1440]),
          <String, String>{'booked': '${r.nextInt(2)}', 'symbol': ?symbol},
        );
      case 'hide':
        add(
          kind,
          about(_jobMinutes),
          span(<int>[60, 480, 1440]),
          <String, String>{'symbol': ?symbol},
        );
      case 'quotes':
        add(
          kind,
          about(<int>[425, 550, 945, 1110, 1200, 1230]),
          span(<int>[60, 720, 1440, 2880]),
          <String, String>{
            'market': 'KR',
            'symbol': ?symbol,
            if (r.nextBool()) 'long': '1' else if (r.nextBool()) 'empty': '1',
          },
        );
      case 'ex':
        final String day = pick(<String>[
          '2027-02-26', '2027-03-02', '2027-03-02', '2027-03-03', //
          '2027-03-04',
        ]);
        final bool split = r.nextInt(3) == 0;
        out.add(
          _Fault(
            kind,
            _at('${day}T00:00'),
            _at('${day}T08:00').add(
              Duration(minutes: pick(<int>[0, 0, 0, 720, 1440, 2880, 5760])),
            ),
            <String, String>{
              'symbol': split
                  ? '214980'
                  : pick(<String>['0085P0', '411060', '133690']),
              'k': split
                  ? pick(<String>['0.2', '0.5'])
                  : pick(<String>['0.99', '0.995', '0.98']),
            },
          ),
        );
      case 'cx':
        add(
          kind,
          _at('2027-03-02T00:00'),
          const Duration(days: 10),
          <String, String>{
            'as': pick(<String>['blank', 'zero', 'refuse']),
          },
        );
      case 'nozero':
        add(
          kind,
          _at('2027-03-02T00:00'),
          const Duration(days: 10),
          const <String, String>{},
        );
      case 'lag':
        add(
          kind,
          _at('2027-03-02T09:00'),
          const Duration(hours: 60),
          <String, String>{
            'min': '${pick(<int>[1, 10, 60, 400, 1500])}',
          },
        );
      case 'killsw' when !switched:
        switched = true;
        add(
          kind,
          about(<int>[480, 560, 700, 960, 1260], spread: 30),
          Duration(minutes: 2885 + r.nextInt(900)),
          <String, String>{if (r.nextBool()) 'cancel': '1'},
        );
      case 'mid' when !switched:
        switched = true;
        out.add(
          _Fault(
            kind,
            _at('2027-03-02T09:00'),
            _at('2027-03-05T16:00'),
            <String, String>{
              'tick': '${1 + r.nextInt(12)}',
              'do': pick(<String>['kill', 'kill', 'open']),
            },
          ),
        );
      case 'deposit' when !paid:
        paid = true;
        final DateTime a = about(<int>[480, 700, 960, 1260], spread: 30);
        add(kind, a, span(<int>[10, 30, 60, 720]), <String, String>{
          'krw': '${pick(<int>[1000000, 5000000, 10000000])}',
        });
      case 'open':
        add(kind, about(_jobMinutes), Duration.zero, const <String, String>{});
      case 'ping':
        add(
          kind,
          about(_jobMinutes),
          span(<int>[60, 1440]),
          const <String, String>{},
        );
    }
  }
  out.sort((_Fault a, _Fault b) => a.from.compareTo(b.from));
  return (variant, out);
}

/// 이어 돌릴 자리 — 원장 폴더 · 그때 · 증권사 · 실주문을 켠 때.
class _Stop {
  _Stop(this.dir, this.at, this.kis, this.promotedAt, this.deeds);
  final Directory dir;
  final DateTime at;
  final _Kis kis;
  final DateTime? promotedAt;
  final List<String> deeds;
}

/// «1-3,7» → 1 2 3 7.
List<int> _seeds(String? text) => <int>[
  for (final String part in (text ?? '').split(','))
    if (part.trim().isNotEmpty)
      if (part.split('-') case [final String a, final String b])
        for (int i = int.parse(a); i <= int.parse(b); i++) i
      else
        int.parse(part),
];

/// 원장의 표 모양(이주가 있었나) · 판 번호.
String _shape(Directory dir) {
  final List<String> out = <String>[];
  for (final File f in dir.listSync().whereType<File>()) {
    final String n = f.uri.pathSegments.last;
    if (n.endsWith('-wal') || n.endsWith('-shm')) continue;
    final Database db = sqlite3.open(f.path, mode: OpenMode.readOnly);
    try {
      final Object? v = db.select('PRAGMA user_version').single.values.first;
      final String s = db
          .select(
            "SELECT name || COALESCE(sql, '') AS s FROM sqlite_master ORDER BY name",
          )
          .map((Row r) => r['s'])
          .join('\n');
      out.add('$n 판 $v · 표 정의 ${s.hashCode} · 항목 ${'\n'.allMatches(s).length}');
    } finally {
      db.close();
    }
  }
  return (out..sort()).join(' / ');
}

final Map<String, String> _env = Platform.environment;

/// 켜는 법(운영 앱 폴더에서 `flutter test --no-pub test/engine/january_candidate_test.dart`) —
/// `AAQ_JAN_OUT=폴더`(꼭) 에 원장과 글이 쌓인다.
/// 1. 판 688 worktree 에서 `AAQ_JAN_ROLE=old` → `ledger-0116` · `old.json`.
/// 2. 새 판에서 `AAQ_JAN_ROLE=road` → 이어받기 · 승인 · 전환 · 확정 · 켜기 · 03-02 · 04-01(`new.json` · `road.txt` · `ledger-0225-*`).
/// 3. `AAQ_JAN_CASES=S1,S4a`(앞글자 · `all`) · `AAQ_JAN_SEEDS=1-40` · `AAQ_JAN_PLAN='gold4: …'`(자세히) · `AAQ_JAN_SHRINK=1` ·
///    `AAQ_JAN_NAME=결과 파일 이름`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late OperationsConfig ops;
  late P0sHumanDecision human;
  setUpAll(() async {
    ops = await loadOperationsConfig(rootBundle);
    human = await loadP0sHumanDecision(rootBundle);
  });
  tearDownAll(deleteTempDirs);

  final String? outDir = _env['AAQ_JAN_OUT'];
  final String role = _env['AAQ_JAN_ROLE'] ?? '';
  void say(String line, [String? file]) =>
      File('$outDir/${file ?? _env['AAQ_JAN_NAME'] ?? role}.txt')
          .writeAsStringSync('$line\n', mode: FileMode.append);

  _World worldAt(
    DateTime at, [
    List<_Fault> faults = const <_Fault>[],
    String variant = 'flat',
  ]) => _World(ops, human, at, faults, variant: variant);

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

  void copyTo(Directory from, String name) {
    final Directory to = Directory('$outDir/$name');
    if (to.existsSync()) to.deleteSync(recursive: true);
    to.createSync(recursive: true);
    for (final File f in from.listSync().whereType<File>()) {
      final String n = f.uri.pathSegments.last;
      if (!n.endsWith('-shm')) f.copySync('${to.path}/$n');
    }
  }

  /// 발주자가 보는 것 · 원장의 줄 — 두 판을 견준다.
  Future<Map<String, Object?>> sheet(_Phone p) async {
    final SimTrialReport trial = judgeSimTrial(
      SqliteSimTrialFacts(p.files.sim, clock: p.world.clock).read(),
      kr: p.world.cals.kr,
    );
    final Map<String, Object?> home = (jsonDecode(
      jsonEncode(
        (await OperatorOpsSummaryRepository(p.rt).watchToday().first).toJson(),
      ),
    ) as Map<String, Object?>)..remove('as_of');
    List<String> rows(String sql) => <String>[
      for (final Row r in p.files.sim.select(sql)) r.values.join(' '),
    ];
    return <String, Object?>{
      '설정 지문': p.rt.view.value?.flags.configHash,
      '승인 화면': (await OperatorRuleChangeGateRepository(
        p.rt,
      ).watchGate().first).toJson(),
      '체험': '${trial.headline} | ${trial.counters.text}',
      '체험 다섯': <String>[
        for (final SimTrialItemResult i in trial.items)
          '${i.item.label}: ${i.state.wire} · ${i.detail}',
      ],
      '운영 홈': home,
      '승인 요청': rows('SELECT * FROM rule_change_request'),
      '주문': rows(
        'SELECT trade_date, account, symbol, side, quantity, status FROM order_intents ORDER BY rowid',
      ),
      '평가': rows(
        'SELECT trade_date, total_equity, cash_krw, breaker_level FROM equity_snapshot ORDER BY trade_date',
      ),
      '알림': rows(
        'SELECT raised_at, code FROM alert_event ORDER BY raised_at, code',
      ),
      '킬스위치': rows(
        'SELECT kind, occurred_at FROM kill_switch_event ORDER BY occurred_at',
      ),
      '차단': rows('SELECT * FROM trading_block'),
      '빈 자료': rows(
        'SELECT dataset, from_date, to_date, reason_code FROM data_gap',
      ),
    };
  }

  /// 저장된 수정 종가가 증권사의 지금 값과 다른 날 — 종목마다 몇 날 · 가장 큰 차이.
  Map<String, String> stale(_Phone p) {
    final Map<String, (int, double)> off = <String, (int, double)>{};
    for (final Row x in p.db.select(
      "SELECT symbol, trade_date, close FROM daily_prices WHERE market = 'KR' ORDER BY 2",
    )) {
      final String s = x['symbol']! as String;
      if (!_Market._krBase.containsKey(s)) continue;
      final double now = p.world.market.adjustedOf(
        s,
        x['trade_date']! as String,
      );
      final double gap = ((x['close']! as num) / now - 1).abs();
      if (gap == 0) continue;
      final (int n, double g) = off[s] ?? (0, 0);
      off[s] = (n + 1, max(g, gap));
    }
    return <String, String>{
      for (final MapEntry<String, (int, double)> e in off.entries)
        e.key: '${e.value.$1}날 · 많아야 ${(e.value.$2 * 100).toStringAsFixed(2)}%',
    };
  }

  /// 운영 폰과 같은 차례(시각은 둥글린 값) — 12-23 개시 · 첫 승인 요청 → 12-24 킬스위치 · 밤새 꺼짐 → 12-27 재개 7문항 → 01-16 14:00.
  Future<_Phone> simPhone() async {
    final _World w = worldAt(_at('2026-12-23T12:45'));
    _Phone p = _Phone(w);
    await p.open();
    w.clock.now = _at('2026-12-23T13:00');
    await p.requestApproval();
    await p.alarmsUntil(_at('2026-12-24T18:40'));
    await p.killOn(record: false);
    w.clock.now = _at('2026-12-24T18:50');
    await p.killRecord();
    await p.alarmsUntil(_at('2026-12-24T19:50'));
    await p.offUntil(_at('2026-12-25T00:30'));
    await p.alarmsUntil(_at('2026-12-27T01:40'));
    await p.killOff();
    // 12-27 판 갈아 끼움 = 앱을 새로 켠다(원장 그대로).
    p.close();
    w.clock.now = _at('2026-12-27T01:50');
    p = _Phone(w, ledger: _Phone.copyOf(p.dir));
    await p.wake();
    await p.alarmsUntil(_at('2027-01-16T14:00'));
    return p;
  }

  if (role == 'old') {
    test('판 688 — 01-16 장부를 만들고, 그대로 01-22 까지 이어 돈다', () async {
      final _Phone p = await simPhone();
      final Map<String, Object?> out = <String, Object?>{
        '01-16': await sheet(p),
        '옛 눈금 01-16': stale(p),
      };
      p.files.sim.execute('PRAGMA wal_checkpoint(TRUNCATE)');
      copyTo(p.dir, 'ledger-0116');
      await p.wake();
      out['01-16 켠 뒤'] = await sheet(p);
      await p.alarmsUntil(_at('2027-01-22T12:59'));
      out['01-22 12:59'] = await sheet(p);
      out['12:59 승인'] = (await p.tryApprove()).reasonCode;
      p.world.clock.now = _at('2027-01-22T13:01');
      out['13:01 승인'] = (await p.tryApprove()).reasonCode;
      out['01-22 13:01'] = await sheet(p);
      out['옛 눈금 01-22'] = stale(p);
      out['한 일'] = p.world.deeds;
      File('$outDir/old.json')
          .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
    }, timeout: Timeout.none);
    test('옛 판 — 빈 원장 파일 둘(모의 · 실전)을 만든다(미결 648 ⓑ)', () {
      final Directory d = Directory('$outDir/ledger-both');
      if (d.existsSync()) d.deleteSync(recursive: true);
      for (final RunMode m in <RunMode>[RunMode.simInternal, RunMode.live]) {
        openLocalLedger((d..createSync(recursive: true)).path, m).close();
      }
      expect(d.listSync().whereType<File>(), hasLength(2));
    });
    return;
  }

  /// 새 판이 이어받은 폰 — 01-16 14:00 첫 시작.
  Future<_Phone> inherited() async {
    final Directory saved = Directory('$outDir/ledger-0116');
    if (!saved.existsSync()) {
      say('⚠️ ledger-0116 이 없어 이 판으로 새로 만든다');
      final _Phone p = await simPhone();
      p.files.sim.execute('PRAGMA wal_checkpoint(TRUNCATE)');
      p.close();
      return _Phone(p.world, ledger: _Phone.copyOf(p.dir));
    }
    return _Phone(
      worldAt(_at('2027-01-16T14:00')),
      ledger: _Phone.copyOf(saved),
    );
  }

  _Stop stopOf(_Phone p) {
    p.close();
    final _World w = p.world;
    return _Stop(p.dir, w.now, w.kis, w.promotedAt, w.deeds);
  }

  Future<(_World, Directory)> resume(
    _Stop s,
    List<_Fault> faults,
    String variant,
  ) async {
    final _World w = worldAt(s.at, faults, variant)..promotedAt = s.promotedAt;
    await liveKeys(w);
    w.kis.restore(s.kis);
    return (w, s.dir);
  }

  /// 01-16 이어받기 → 01-22 승인 → 01-24 전환 → 01-25 확정 → 01-27 켜기 → 01-31 밤. [out] = 견줄 글을 적는다.
  _Stop? eveStop;
  Future<_Stop> eve([Map<String, Object?>? out]) async {
    if (eveStop case final _Stop s) return s;
    final Directory saved = Directory('$outDir/ledger-0116');
    final String before = saved.existsSync() ? _shape(saved) : '-';
    final _Phone p = await inherited();
    final _World w = p.world;
    await p.wake();
    out?['표 모양 앞'] = before;
    out?['표 모양 뒤'] = _shape(p.dir);
    out?['01-16 켠 뒤'] = await sheet(p);
    await p.alarmsUntil(_at('2027-01-22T12:59'));
    out?['01-22 12:59'] = await sheet(p);
    final String? early = (await p.tryApprove()).reasonCode;
    out?['12:59 승인'] = early;
    expect(early, isNotNull);
    w.clock.now = _at('2027-01-22T13:01');
    final String? ok = (await p.tryApprove()).reasonCode;
    out?['13:01 승인'] = ok;
    expect(ok, isNull);
    out?['01-22 13:01'] = await sheet(p);
    out?['옛 눈금 01-22'] = stale(p);
    p.recordKeyChecks();
    await liveKeys(w);
    await p.alarmsUntil(_at('2027-01-24T12:00'));
    await p.startHandover();
    await p.alarmsUntil(_at('2027-01-25T14:00'));
    await p.commitHandover();
    await p.alarmsUntil(_at('2027-01-26T21:00'));
    final String? soon = await p.promote();
    w.deeds.add('${_text(w.now)} 실제 주문 켜기 ${soon ?? '됨'}');
    expect(soon, isNotNull, reason: '하루 관찰로 켜졌다');
    await p.alarmsUntil(_at('2027-01-27T21:00'));
    final String? on = await p.promote();
    w.deeds.add('${_text(w.now)} 실제 주문 켜기 ${on ?? '됨'}');
    expect(on, isNull);
    w.promotedAt = w.now;
    await p.alarmsUntil(_at('2027-01-31T21:00'));
    expect(w.kis.orderHits, isEmpty);
    out?['옛 눈금 01-31'] = stale(p);
    out?['한 일'] = w.deeds;
    return eveStop = stopOf(p);
  }

  /// 02-25 밤 — 첫 주문(02-01)이 끝나고 값이 움직인 뒤(값 꼴마다 한 번).
  final Map<String, _Stop> febs = <String, _Stop>{};
  Future<_Stop> feb(String variant) async {
    if (febs[variant] case final _Stop s) return s;
    final (_World w, Directory d) = await resume(
      await eve(),
      const <_Fault>[],
      variant,
    );
    final _Run r = await _drive(w, d, end: _at('2027-02-25T21:00'), live: true);
    expect(w.thrown, isEmpty);
    r.phone.close();
    return febs[variant] = _Stop(
      r.phone.dir,
      w.now,
      w.kis,
      w.promotedAt,
      w.deeds,
    );
  }

  final DateTime far = _at('2027-04-05T21:00');
  DateTime endOf(List<_Fault> faults) {
    DateTime last = _at('2027-03-02T00:00');
    for (final _Fault f in faults) {
      final DateTime t = f.to.isAfter(far) ? f.from : f.to;
      if (t.isAfter(last)) last = t;
    }
    final DateTime rest = last.add(const Duration(days: 10));
    if (rest.isBefore(_at('2027-03-12T00:00'))) return _at('2027-03-12T21:00');
    if (rest.isAfter(_at('2027-03-24T00:00'))) return far;
    final ExchangeCalendar kr = frozenExchangeCalendar(Market.kr);
    for (final DateTime d in _days(_day(_kstDay(rest)), _day('2027-03-31'))) {
      if (kr.isSession(TradeDate(_iso(d)))) return _at('${_iso(d)}T21:00');
    }
    return far;
  }

  Future<_Run> run(String variant, List<_Fault> faults, DateTime end) async {
    final (_World w, Directory d) = await resume(
      await feb(variant),
      faults,
      variant,
    );
    return _drive(w, d, end: end, live: true);
  }

  // 견줄 고장 없는 판 — 같은 값 꼴 · 같은 분배락(증권사가 그날 아침 고침) · 같은 입금.
  final Map<String, _Run> calms = <String, _Run>{};
  Future<_Run> calmOf(String variant, List<_Fault> faults) async {
    final List<_Fault> same = <_Fault>[
      for (final _Fault f in faults)
        if (f.kind == 'ex')
          _Fault(f.kind, f.from, f.from.add(const Duration(hours: 8)), f.args)
        else if (f.kind == 'deposit')
          f,
    ];
    return calms['$variant ${same.join(';')}'] ??= await run(
      variant,
      same,
      far,
    );
  }

  tearDownAll(() {
    for (final _Run c in calms.values) {
      c.phone.close();
    }
  });

  void details(_Run r, String file, {String from = '2027-02-26'}) {
    void line(String s) => say('      $s', file);
    r.world.deeds.forEach(line);
    for (final (String name, String sql) in <(String, String)>[
      (
        '의도',
        'SELECT trade_date, account, symbol, side, quantity, status, decision_id, error_message '
            "FROM order_intents WHERE trade_date >= '$from' ORDER BY rowid",
      ),
      (
        '알림',
        "SELECT raised_at, code, source FROM alert_event WHERE raised_at >= '$from' ORDER BY 1",
      ),
      (
        '계획',
        "SELECT decision_id, state, verdict_code, created_at, due_by FROM planned_work WHERE created_at >= '$from' ORDER BY created_at",
      ),
      (
        '재개',
        "SELECT started_at, finished_at, mode, phase, gap_trading_days, headline FROM resume_run WHERE started_at >= '$from' ORDER BY 1",
      ),
      ('깃발', 'SELECT * FROM trading_block'),
      (
        '빈 자료',
        "SELECT dataset, from_date, to_date, reason_code, detected_at FROM data_gap WHERE detected_at >= '$from'",
      ),
      (
        '평가',
        "SELECT trade_date, total_equity, cash_krw, breaker_level FROM equity_snapshot WHERE trade_date >= '$from' ORDER BY 1",
      ),
    ]) {
      for (final Row x in r.q(sql)) {
        line('$name ${x.values.join(' ')}');
      }
    }
    for (final _Ran x in r.world.ran) {
      final String note = x.run.note ?? '';
      if (x.run.status == JobStatus.failed ||
          x.job == 'kr_order' && !note.contains('초안 0 · 이월 0')) {
        line('${x.run.status.name} ${_text(x.at)} ${x.job} $note');
      }
    }
    r.world.kis.orders
        .where((_KisOrder o) => _kstDay(o.at).compareTo(from) >= 0)
        .map((_KisOrder o) => '증권사 ${_text(o.at)} $o')
        .forEach(line);
  }

  (String, List<_Fault>) parse(String plan) {
    final int cut = plan.indexOf(':');
    return (plan.substring(0, cut).trim(), _faults(plan.substring(cut + 1)));
  }

  int failed = 0;
  Future<void> judged(
    String name,
    String variant,
    List<_Fault> faults, {
    bool full = false,
  }) async {
    final Stopwatch t = Stopwatch()..start();
    final _Run base = await calmOf(variant, faults);
    final _Run r = await run(variant, faults, endOf(faults));
    final List<String> notes = <String>[];
    final List<String> bad = _audit(r, base, notes);
    final _World w = r.world;
    say(
      '${bad.isEmpty ? '통과' : '실패'} $name ${t.elapsedMilliseconds}ms · 끝 ${_text(r.end)} · 끊김 ${w.killed} · '
      '기다림 ${w.sellWaits} · 줄 선 깨어남 ${w.queued}',
    );
    say('    일정 $variant: ${faults.join('; ')}');
    w.deeds
        .where((String d) => d.compareTo('2027-02-26') > 0)
        .map((String d) => '    사람 $d')
        .forEach(say);
    for (final _KisOrder o in w.kis.orders) {
      if (_kstDay(o.at).compareTo('2027-02-26') < 0) continue;
      say('    ${_text(o.at).substring(5)} ${o.toString().substring(11)}');
    }
    say(
      '    알림 ${_raised(r, '2027-02-26T00:00').difference(_raised(base, '2027-02-26T00:00')).join(' ')}',
    );
    notes.map((String n) => '    (알림 있음) $n').forEach(say);
    bad.map((String b) => '    ❌ $b').forEach(say);
    if (full || bad.isNotEmpty) {
      details(r, '${_env['AAQ_JAN_NAME'] ?? role}-자세히');
      say('↑ $name', '${_env['AAQ_JAN_NAME'] ?? role}-자세히');
    }
    r.phone.discard();
    if (bad.isNotEmpty) failed++;
    if (_env['AAQ_JAN_SHRINK'] == '1') {
      for (final String sign in bad.map((String b) => b[0]).toSet()) {
        final List<_Fault> least = await _shrink(faults, (
          List<_Fault> f,
        ) async {
          final _Run x = await run(variant, f, endOf(f));
          final List<String> out = _audit(x, await calmOf(variant, f));
          x.phone.discard();
          return out;
        }, sign);
        say('    $sign 최소 $variant: ${least.join('; ')}');
      }
    }
  }

  if (role == 'road') {
    // 폰에는 아직 모의 파일만 있다. 실전 파일은 확정 때 새 판이 만들지만, 다음 업데이트부터는 옛 판이 만든 실전 파일도 이어받는다.
    test('옛 판이 만든 원장 파일 둘을 새 판이 그대로 연다(미결 648 ⓑ)', () {
      final Directory d = _Phone.copyOf(Directory('$outDir/ledger-both'));
      final String before = _shape(d);
      for (final RunMode m in <RunMode>[RunMode.simInternal, RunMode.live]) {
        final Database db = openLocalLedger(d.path, m);
        expect(db.select('PRAGMA quick_check').single.values.single, 'ok');
        db.close();
      }
      expect(_shape(d), before);
      expect(' / '.allMatches(before), hasLength(1));
    });

    test('이어받기 → 승인 → 전환 → 확정 → 켜기 → 02-01 → 03-02 → 04-01(고장 없음)', () async {
      final Map<String, Object?> out = <String, Object?>{};
      await eve(out);
      File('$outDir/new.json')
          .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
      for (final String v in <String>[
        'flat',
        'gold4',
        'gold2',
        'drop',
        'both',
      ]) {
        final _Run r = await run(v, const <_Fault>[], far);
        final List<String> notes = <String>[];
        final List<String> bad = _audit(r, r, notes);
        say(
          '== $v ${bad.isEmpty ? '통과' : '실패'} · 기다림 ${r.world.sellWaits} · 줄 선 깨어남 ${r.world.queued}',
        );
        r.world.deeds.map((String d) => '    $d').forEach(say);
        r.world.kis.orders
            .map(
              (_KisOrder o) =>
                  '    ${_text(o.at).substring(5)} ${o.toString().substring(11)}',
            )
            .forEach(say);
        say('    옛 눈금 ${stale(r.phone)}');
        say('    알림 ${_raised(r, '2027-01-25T00:00')}');
        notes.map((String n) => '    (알림 있음) $n').forEach(say);
        bad.map((String b) => '    ❌ $b').forEach(say);
        details(r, 'road-자세히', from: '2027-01-25');
        say('↑ $v', 'road-자세히');
        r.phone.discard();
        if (bad.isNotEmpty) failed++;
      }
      expect(failed, 0);
    }, timeout: Timeout.none);
  }

  test(
    '갈래 · 씨앗 · 한 일정',
    () async {
      if (_env['AAQ_JAN_PLAN'] case final String plans) {
        for (final String p in plans.split('|')) {
          final (String v, List<_Fault> f) = parse(p);
          await judged('일정', v, f, full: true);
        }
      }
      if (_env['AAQ_JAN_CASES'] case final String names) {
        for (final MapEntry<String, String> c in _cases.entries) {
          if (names != 'all' && !names.split(',').any(c.key.startsWith)) {
            continue;
          }
          final (String v, List<_Fault> f) = parse(c.value);
          await judged(c.key, v, f);
        }
      }
      for (final int n in _seeds(_env['AAQ_JAN_SEEDS'])) {
        final (String v, List<_Fault> f) = _janPlan(n);
        await judged('씨앗 $n', v, f);
      }
      say('끝 · 실패 $failed');
      expect(failed, 0);
    },
    timeout: Timeout.none,
    skip: !_env.keys.any(
      <String>{'AAQ_JAN_CASES', 'AAQ_JAN_SEEDS', 'AAQ_JAN_PLAN'}.contains,
    ),
  );
}
