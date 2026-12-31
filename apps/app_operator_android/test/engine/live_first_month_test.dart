// 실전 첫 달 이어 돌리기(설계 13 §8 R396) — 모의 개시 12-23 → 체험 5항목 → 승인 01-22 → 실전 커밋 01-27 → 관찰 01-28 · 01-29 →
// 승격(실주문 켜기) → 첫 계획 · 첫 실주문 02-01 → 다음 날 대사 02-02 를 **한 원장에서 날짜를 이어** 돌린다.
//
// 재료: 실물 SQLite 원장(임시 폴더) · 앱의 진짜 엔진 · 잡 실행기 · 알람 계획 · 위저드 · 승격 · `KisSessions` · `KisOrderBroker`.
// 가짜 = 시계 · 시세(날짜로만 정해지는 연습 값) · 원격 리스 · 바깥 감시 · KIS 서버([_Kis] — 계좌 셋 · 바깥 망 0 · 진짜 키 0).
//
// 🔴 못 보는 것 — 실제 KIS · FRED 응답의 꼴과 시각, 실기기의 알람 · 절전 · 생체, Supabase · healthchecks · 파일 백업.
// 🔴 화면 · 알림의 글자는 보지 않는다 — 코드 · 상태 · 수량 · 금액만 본다.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random, min, pow;

import 'package:app_operator_android/app/operator_command_api.dart';
import 'package:app_operator_android/app/operator_handover.dart';
import 'package:app_operator_android/app/operator_live_promotion.dart';
import 'package:app_operator_android/app/operator_ops_summary.dart'
    show OperatorHoldingsRepository, OperatorWhatIfApi;
import 'package:app_operator_android/app/operator_pledge.dart'
    show OperatorSafetyActions;
import 'package:app_operator_android/app/operator_rule_change.dart'
    show OperatorRuleChangeGateRepository;
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_settings_actions.dart';
import 'package:app_operator_android/engine/command_wiring.dart'
    show commandConsumeHookOf;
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
        BiometricOutcome,
        DailyQuoteFeed,
        DepositAccountAmount,
        DepositPlanSnapshot,
        ExchangeCalendar,
        JobHeartbeat,
        LeaseVerdict,
        LiveObservationConfig,
        Market,
        OperationsConfig,
        PingStatus,
        PlanInputs,
        PriceAdjust,
        QuoteBar,
        QuoteFetch,
        QuoteKind,
        SimToAutoCodes,
        TrustedClock,
        WatchdogCheckSpec,
        depositAccountSplit,
        frozenExchangeCalendar,
        kReconRecheckDelay,
        kSellWaitInterval,
        p0sRegimeConfigHash;
import 'package:core_engine/testing.dart'
    show FakeLeaseGate, FakeWatchdogRemote, MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        CommandConsumeReport,
        CommandConsumeStop,
        CommandOpenReader,
        CommandOpenResult,
        FredClient,
        OfrClient,
        OpsPushResult,
        OpsPusher,
        P0sHumanDecision,
        SqliteCredentialRegistry,
        SqlitePlanSnapshotStore;
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;
import 'package:sqlite3/sqlite3.dart' show Database, Row;
import 'package:trading_runtime/trading_runtime.dart'
    show JobCalendars, JobRun, JobStatus, firstPingNote, watchdogCheckSpecsFor;

import '../app/handover_screen.dart';
import 'support.dart';

const String _dev = '3f2b8c1e-9a4d-4b6f-8e2a-1c5d7f9b0a3e';

/// 기기 시계 = 서버 시각(시각 확인이 된 폰).
class _Trusted implements TrustedClock {
  _Trusted(this.clock);
  final Clock clock;
  @override
  DateTime? trustedNowUtc() => clock.nowUtc();
}

/// 🆕 R457(미결 663 ㉮) — 바깥 감시가 받은 신호 하나(받은 때 = 가짜 시계).
typedef _Signal = ({
  DateTime at,
  String check,
  PingStatus status,
  String? note,
});

/// 🆕 R457(미결 663 ㉮) — 받은 때를 함께 적는 핑 기록기(엔진의 잡 핑 · 확정 직후 첫 핑이 같은 곳으로 온다 — 앱과 같다).
class _Beat implements JobHeartbeat {
  _Beat(this._clock);
  final FakeClock _clock;
  final List<_Signal> got = <_Signal>[];

  @override
  Future<void> ping(
    String check,
    PingStatus status, {
    String? note,
    String? rid,
  }) async =>
      got.add((at: _clock.now, check: check, status: status, note: note));
}

/// 🆕 R457(미결 663 ㉮) — 바깥 감시가 세는 cron(`분 시 * * 요일-요일` · KST)의 [afterUtc] 뒤 첫 시각.
/// 🔴 잡 표의 발화 계산을 쓰지 않고 cron 글자만으로 따로 센다(엔진이 도는 날과 바깥이 기다리는 날이 같은지를 보려는 것이라서).
DateTime _cronNext(String cron, DateTime afterUtc) {
  final List<String> f = cron.split(' ');
  if (f.length != 5 || f[2] != '*' || f[3] != '*') {
    throw ArgumentError.value(cron, 'cron');
  }
  final List<int> days = f[4].split('-').map(int.parse).toList();
  // KST 벽시계를 UTC 칸에 담아 센다.
  final DateTime k = afterUtc.toUtc().add(const Duration(hours: 9));
  for (int i = 0; i < 8; i++) {
    final DateTime d = DateTime.utc(
      k.year,
      k.month,
      k.day + i,
      int.parse(f[1]),
      int.parse(f[0]),
    );
    // cron 요일 = 일 0 · 월 1 … 토 6.
    final int w = d.weekday % 7;
    if (w >= days.first && w <= days.last && d.isAfter(k)) {
      return d.subtract(const Duration(hours: 9));
    }
  }
  throw StateError('cron $cron: 8일 안에 예정이 없다');
}

/// 🆕 R458 — 서버의 명령함(뷰어가 보낸 명령 — [rows] 그대로 · 당김마다 센다).
class _Inbox implements CommandOpenReader {
  List<Map<String, Object?>> rows = <Map<String, Object?>>[];
  int calls = 0;
  @override
  Future<CommandOpenResult> open({
    int limit = CommandReadLimits.openMax,
  }) async {
    calls++;
    return CommandOpenResult.rows(rows);
  }
}

/// 🆕 R458 — 다 받아들이는 ack 창구.
class _Acks implements OpsPusher {
  @override
  Future<OpsPushResult> push({
    required String deviceId,
    required int epoch,
    required String table,
    required List<Map<String, Object?>> rows,
  }) async => OpsPushResult.answered(
    code: null,
    epoch: epoch,
    accepted: rows.length,
    skipped: 0,
  );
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

/// 시드 끝(금) — 연습 시세의 기준일.
const String _anchor = '2026-08-14';

/// 연습 시세 — 모의 첫 달 시험(`sim_first_month_test`)과 같은 값 · 가짜 시계가 가리키는 때까지 나온 것만 준다.
class _Market implements DailyQuoteFeed {
  _Market(this._clock);

  final Clock _clock;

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

  /// 🆕 R435 — 이 날부터 **열 거래일에 나눠** 이 종목 값이 몇 배까지 오르나(한 계좌에 매도와 매수가 겹치는 달을 만든다).
  ///
  /// 🔴 하루에 다 올리면 안 된다 — 하루 가격제한폭(±30%)을 넘는 뜀은 R436 이 «눈금 끊김»으로 보고 계획을 멈춘다(맞는 일).
  final Map<String, (String, double)> jump = <String, (String, double)>{};

  /// 🆕 R452(미결 583 ⓑ) — 주문 직전 현재가의 호가 단위 칸이 비는 종목(종목 → [시작, 끝) KST 날짜). 시세 · 종가는 그대로다.
  final Map<String, (String, String)> hole = <String, (String, String)>{};

  /// 🆕 R451 — 이 날부터의 미국 종가가 이때 뒤에야 나온다(월말 국면을 셈하지 못해 계획이 서지 않는다).
  (String, DateTime)? usLate;

  bool _notYet(Market market, String day) => switch (usLate) {
    (final String from, final DateTime at) when market == Market.us =>
      day.compareTo(from) >= 0 && _clock.nowUtc().isBefore(at),
    _ => false,
  };

  static int _weekdays(String from, String to) => _days(
    _day(from),
    _day(to),
  ).where((DateTime d) => d.weekday <= DateTime.friday).length;

  double closeOf(String symbol, String day) {
    final int n = _day(day).difference(_day(_anchor)).inDays;
    final double wave = ((n * 37) % 11 - 5) / 1000;
    final double f = (1 + 0.0004 * n) * (1 + wave);
    final double? kr = _krBase[symbol];
    if (kr != null) {
      final double times = switch (jump[symbol]) {
        (final String from, final double t) when day.compareTo(from) >= 0 =>
          pow(t, min(1, _weekdays(from, day) / 10)).toDouble(),
        _ => 1,
      };
      return ((kr * f * times) / 5).roundToDouble() * 5;
    }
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
        .map(_iso)
        .where((String day) => !_notYet(market, day))
        .map(barOf)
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
    final bool empty = switch (hole[code]) {
      (final String from, final String to) =>
        today.compareTo(from) >= 0 && today.compareTo(to) < 0,
      _ => false,
    };
    return KisPrice(
      price: c,
      basePrice: won(c),
      tickSize: empty ? null : Decimal.fromInt(5),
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
}

/// 가짜 KIS 가 받은 주문 하나.
class _KisOrder {
  _KisOrder({
    required this.at,
    required this.odno,
    required this.symbol,
    required this.buy,
    required this.qty,
    required this.price,
  });

  final DateTime at;
  final String odno, symbol;
  final bool buy;
  final int qty, price;
  bool filled = false;
  int done = 0;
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
  final List<_KisOrder> orders = <_KisOrder>[];

  /// 🆕 R478 — 팔렸는데 예수금에 아직 안 보이는 돈(보이는 때 · 원).
  final List<(DateTime, int)> late = <(DateTime, int)>[];

  /// 🆕 R488 — 오늘 찾을 수 있는 예수금(D+0): [cash] 에 든 사고판 돈 가운데 결제일(거래일로 이틀 뒤) 앞의 것을 되돌린 값.
  int settledOn(String today) {
    final ExchangeCalendar kr = frozenExchangeCalendar(Market.kr);
    bool unsettled(_KisOrder o) =>
        kr
            .nextSession(kr.nextSession(TradeDate(_iso(_kstOf(o.at)))))
            .yyyyMmDd
            .compareTo(today) >
        0;
    return orders
        .where(unsettled)
        .fold(
          late.fold(cash, (int s, (DateTime, int) x) => s + x.$2),
          (int s, _KisOrder o) => s + (o.buy ? 1 : -1) * o.done * o.price,
        );
  }
}

/// 가짜 KIS 가 받은 요청 한 줄.
typedef _Hit = ({
  DateTime at,
  String path,
  String tr,
  String appKey,
  String account,
});

/// 가짜 KIS 실전 서버 — 계좌 셋 · 앱키와 계좌번호가 안 맞으면 거절 · 주문은 [fillAfter] 뒤 지정가에 전량 체결.
class _Kis {
  _Kis(this.clock);

  final FakeClock clock;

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

  /// 주문이 체결되기까지(기본 = 5분 — 주문 직후 대사 뒤).
  Duration fillAfter = const Duration(minutes: 5);

  /// 🆕 R478 — 판 돈이 예수금에 보이기까지(체결부터).
  Duration payAfter = Duration.zero;

  /// 🆕 R478 — 요청을 받을 때마다 먼저 부른다(폰이 이 순간 죽는 연습).
  Future<void> Function(_KisAccount a, String path)? onRequest;

  /// 🆕 R478 — 다른 폰이 쓰던 증권사 계좌를 그대로 잇는다(폰만 다시 켰다).
  void adopt(_Kis from) {
    for (final (int i, _KisAccount a) in accounts.indexed) {
      final _KisAccount b = from.accounts[i];
      a
        ..cash = b.cash
        ..holdings.addAll(b.holdings)
        ..orders.addAll(b.orders)
        ..late.addAll(b.late);
    }
    _odno = from._odno;
    fillAfter = from.fillAfter;
    payAfter = from.payAfter;
  }

  /// 이 요청에 장애를 낸다(HTTP 500 빈 본문 · 재시도해도 같다).
  bool Function(_KisAccount a, String path) down = (_, _) => false;

  /// 주문을 받는 순간 토큰이 죽었다고 답하고, 새 토큰도 주지 않는다(주문은 받지 않는다).
  bool Function() tokenDead = () => false;

  /// 🆕 R471(미결 640 ⓙ) — 주문을 받지 않고 이 코드로 되돌려 보낸다(유량 초과 · 토큰 무효 · null = 평소).
  String? Function(_KisAccount a, String symbol) turnAway = (_, _) => null;

  /// 이 주문의 응답을 잃는다 — `true` = 접수하고 잃음 · `false` = 접수도 안 됨 · `null` = 평소.
  bool? Function(_KisAccount a, String symbol) lost = (_, _) => null;

  /// 이 주문이 그날 체결되는 수량(기본 = 전량 · 나머지는 장 마감에 실효).
  int Function(_KisOrder o) cap = (_KisOrder o) => o.qty;

  final List<_Hit> hits = <_Hit>[];
  int _odno = 0;

  static const String orderPath = '/uapi/domestic-stock/v1/trading/order-cash';
  static const String cancelPath =
      '/uapi/domestic-stock/v1/trading/order-rvsecncl';
  static const String fillsPath =
      '/uapi/domestic-stock/v1/trading/inquire-daily-ccld';
  static const String balancePath =
      '/uapi/domestic-stock/v1/trading/inquire-balance';

  /// 주문 · 정정취소 요청(돈이 움직이는 것).
  List<_Hit> get orderHits => hits
      .where((_Hit h) => h.path == orderPath || h.path == cancelPath)
      .toList();

  /// 접수된 주문 — «날 계좌 종목 방향 수량 지정가».
  List<String> get booked => <String>[
    for (final _KisAccount a in accounts)
      for (final _KisOrder o in a.orders)
        '${_iso(_kstOf(o.at))} ${a.name} ${o.symbol} ${o.buy ? 'BUY' : 'SELL'} ${o.qty} ${o.price}',
  ]..sort();

  /// 받은 (앱키 · 계좌) 짝 — 저마다 제 것만이면 [ownPairs] 와 같다.
  Set<(String, String)> get keyPairs => hits
      .where((_Hit h) => h.account.isNotEmpty)
      .map((_Hit h) => (h.appKey, h.account))
      .toSet();

  Set<(String, String)> get ownPairs => <(String, String)>{
    for (final _KisAccount a in accounts) (a.appKey, '${a.cano}-${a.product}'),
  };

  /// (앱키 · KST 날) → 토큰을 받은 횟수.
  Map<(String, String), int> get tokensPerDay {
    final Map<(String, String), int> out = <(String, String), int>{};
    for (final _Hit h in hits.where((_Hit h) => h.path == '/oauth2/tokenP')) {
      final (String, String) k = (h.appKey, _iso(_kstOf(h.at)));
      out[k] = (out[k] ?? 0) + 1;
    }
    return out;
  }

  /// 증권사 보유 — «계좌 종목» → 수량.
  Map<String, int> get holdings => <String, int>{
    for (final _KisAccount a in accounts)
      for (final MapEntry<String, int> h in a.holdings.entries)
        '${a.name} ${h.key}': h.value,
  };

  void _settle() {
    for (final _KisAccount a in accounts) {
      for (final _KisOrder o in a.orders.where(
        (_KisOrder o) => !o.filled && !clock.now.isBefore(o.at.add(fillAfter)),
      )) {
        o.filled = true;
        o.done = cap(o);
        final int n = o.buy ? o.done : -o.done;
        a.holdings[o.symbol] = (a.holdings[o.symbol] ?? 0) + n;
        if (o.buy) {
          a.cash -= n * o.price;
        } else {
          a.late.add((o.at.add(fillAfter + payAfter), o.done * o.price));
        }
      }
      a.late.removeWhere(((DateTime, int) x) {
        if (clock.now.isBefore(x.$1)) return false;
        a.cash += x.$2;
        return true;
      });
    }
  }

  static http.Response _json(Object body, [int status = 200]) =>
      http.Response.bytes(
        utf8.encode(jsonEncode(body)),
        status,
        headers: <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );

  static http.Response _refuse(String code) => _json(<String, Object>{
    'rt_cd': '1',
    'msg_cd': code,
    'msg1': '가짜 KIS 거절',
  });

  late final http.Client net = MockClient((http.Request r) async {
    _settle();
    final Map<String, Object?> body = r.method == 'POST'
        ? jsonDecode(r.body) as Map<String, Object?>
        : const <String, Object?>{};
    String? field(String k) => r.url.queryParameters[k] ?? body[k] as String?;
    final String appKey = (r.headers['appkey'] ?? body['appkey'])! as String;
    hits.add((
      at: clock.now,
      path: r.url.path,
      tr: r.headers['tr_id'] ?? '',
      appKey: appKey,
      account: field('CANO') == null
          ? ''
          : '${field('CANO')}-${field('ACNT_PRDT_CD')}',
    ));
    if (r.url.host != 'openapi.koreainvestment.com') return _refuse('HOST');
    if (r.url.path == '/oauth2/tokenP') {
      if (tokenDead()) {
        return _json(<String, Object>{
          'error_code': 'EGW00133',
          'error_description': '가짜 KIS — 1분 1회',
        }, 403);
      }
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
    await onRequest?.call(a, r.url.path);
    if (down(a, r.url.path)) return http.Response('', 500);
    if (r.url.path == orderPath && tokenDead()) {
      return _json(<String, Object>{'rt_cd': '1', 'msg_cd': 'EGW00123'}, 401);
    }
    switch ((r.url.path, r.headers['tr_id'])) {
      case (orderPath, 'TTTC0012U' || 'TTTC0011U'):
        final String symbol = field('PDNO')!;
        if (turnAway(a, symbol) case final String code) {
          return _json(<String, Object>{'rt_cd': '1', 'msg_cd': code}, 500);
        }
        final _KisOrder order = _KisOrder(
          at: clock.now,
          odno: '${++_odno}'.padLeft(10, '0'),
          symbol: symbol,
          buy: r.headers['tr_id'] == 'TTTC0012U',
          qty: int.parse(field('ORD_QTY')!),
          price: int.parse(field('ORD_UNPR')!),
        );
        switch (lost(a, symbol)) {
          case false:
            throw TimeoutException('연습 — 접수 전 유실');
          case true:
            a.orders.add(order);
            throw TimeoutException('연습 — 접수 뒤 응답 유실');
          case null:
            a.orders.add(order);
            return _json(<String, Object>{
              'rt_cd': '0',
              'output': <String, String>{'ODNO': order.odno},
            });
        }
      case (fillsPath, 'TTTC0081R'):
        return _json(<String, Object>{
          'rt_cd': '0',
          'output1': a.orders
              .where(
                (_KisOrder o) =>
                    _iso(_kstOf(o.at)).replaceAll('-', '') ==
                    field('INQR_STRT_DT'),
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
              'dnca_tot_amt': '${a.settledOn(_iso(_kstOf(clock.now)))}',
            },
          ],
        });
      default:
        return _refuse('TR');
    }
  });

  static Map<String, String> _row(_KisOrder o) {
    final DateTime k = _kstOf(o.at);
    final int done = o.done;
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
      'tot_ccld_qty': '$done',
      'tot_ccld_amt': '${done * o.price}',
      'rmn_qty': '${o.qty - done}',
      'cncl_cfrm_qty': '0',
    };
  }
}

/// 돌아간 회차 하나.
typedef _Ran = ({DateTime at, String job, JobRun<Object?> run});

/// 운영 폰 하나 — 원장 · 엔진 · 알람 · 위저드 · 승격을 앱과 같은 부품으로 잇는다.
class _Phone {
  _Phone(this.operations, this.human, DateTime start, {Directory? ledger})
    : clock = FakeClock(start),
      dir = ledger ?? tempLedgerDir() {
    files = openFiles(dir, clock);
    addTearDown(_close);
    final _Trusted trusted = _Trusted(clock);
    market = _Market(clock);
    kis = _Kis(clock);
    sessions = KisSessions(
      vault: vault,
      http: kis.net,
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
      trusted: trusted,
      humanDecision: human,
      vault: vault,
      watchdogRemote: FakeWatchdogRemote(),
      watchdogHeartbeat: heart, // 🆕 R457(미결 663 ㉮) — 앱과 같다(엔진의 잡 핑과 같은 바깥 감시).
      biometricSign: (_) async => BiometricOutcome.ok,
      liveObservation: LiveObservationConfig(requiredTradingDays: 2),
      operations: operations,
      leaseRemote: (Database _) => lease,
    );
    engine = OperatorEngine(
      openFiles: () => rt.files,
      calendars: cals,
      heartbeat: heart,
      clock: clock,
      bootInputs: BootInputs(
        trusted: trusted,
        deviceId: _dev,
        liveKeysVerified: registryLiveKeysVerified,
        leaseRemote: (Database _) => lease,
      ),
      operations: operations,
      runners: (JobContext c) => composeJobRunners(c, parts: _parts()),
      seed: () => loadSeedAssets(rootBundle),
      onBoot: rt.onBoot, // 🆕 R465 — 앱과 같은 자리(화면 상태를 회차 앞에 세운다).
      commands: (EngineReady r) async => viewer != null
          ? _consume(r)
          : commandsDown(clock.now)
          ? const CommandConsumeReport(stop: CommandConsumeStop.pullFailed)
          : const CommandConsumeReport(),
    );
    rt.attachWake(() => _pending = wake());
  }

  final OperationsConfig operations;
  final P0sHumanDecision human;
  final FakeClock clock;
  final Directory dir;
  final MemorySecretVault vault = MemorySecretVault();
  final FakeLeaseGate lease = FakeLeaseGate();

  /// 그때 서버의 명령함을 읽지 못하나(리스는 쥐고 있다 — 주문 잡이 막힌다).
  bool Function(DateTime now) commandsDown = (_) => false;

  /// 🆕 R458 — 앱의 진짜 명령 소비를 끼운 폰의 서버 명령함([attachViewer] · 없으면 위의 가짜 보고).
  _Inbox? viewer;
  late final CommandConsumeHook _consume = commandConsumeHookOf(
    reader: viewer,
    pusher: _Acks(),
    leaseRemote: (Database _) => lease,
    deviceId: _dev,
    trusted: _Trusted(clock),
    clock: clock,
    calendars: cals,
  )!;

  /// 🆕 R458 — 진짜 명령 소비를 끼운다(원격 리스 세대 = 첫 클레임이 적는 줄).
  void attachViewer() {
    viewer = _Inbox();
    live.execute(
      'INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) '
      "VALUES ('SUPABASE', NULL, 'OK', 1, 'u0')",
    );
  }

  /// 🆕 R458 — 지금 뷰어가 킬스위치를 누른다(서버 명령함에 한 건).
  void pressKillSwitch() => viewer!.rows = <Map<String, Object?>>[
    <String, Object?>{
      'command_id': '00000000-0000-4000-8000-000000000643',
      'kind': 'KILL_SWITCH_ACTIVATE',
      'payload': const <String, Object?>{},
      'issued_by_device': 'viewer-ios-1',
      'nonce': 'n' * 32,
      'requested_at': clock.now.toIso8601String(),
      'expires_at': clock.now.add(const Duration(days: 14)).toIso8601String(),
      'owner_uid': 'uid-owner',
      'run_mode': 'LIVE',
      'operating_mode': 'AUTO_TRADE',
      'lease_epoch': 1,
    },
  ];
  late final LedgerFiles files;
  late final _Market market;
  late final _Kis kis;
  late final KisSessions sessions;
  late final OperatorRuntime rt;
  late final OperatorEngine engine;
  final JobCalendars cals = calendars();
  late final WakeRetry retry = WakeRetry(cals);
  late final _Beat heart = _Beat(clock);
  final List<_Ran> ran = <_Ran>[];
  Future<void>? _pending;
  bool _closed = false;

  /// 🆕 R478 — 폰이 회차 도중에 죽은 그 순간의 원장([dieWhen]).
  Directory? ledgerAtDeath;
  final Completer<void> _died = Completer<void>();

  /// 🆕 R478 — 증권사에 물으려는 순간 [when] 이면 죽는다: 그때까지 적은 원장만 남고, 그 뒤로는 아무것도 하지 않는다.
  void dieWhen(bool Function(_KisAccount a, String path) when) =>
      kis.onRequest = (_KisAccount a, String path) =>
          when(a, path) ? _die() : Future<void>.value();

  Future<void> _die() {
    final Directory left = tempLedgerDir();
    for (final File f in dir.listSync().whereType<File>()) {
      final String name = f.uri.pathSegments.last;
      if (!name.endsWith('-shm')) f.copySync('${left.path}/$name');
    }
    ledgerAtDeath = left;
    _died.complete();
    return Completer<void>().future;
  }

  void _close() {
    if (!_closed) {
      _closed = true;
      files.close();
    }
  }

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
    quoteFeed: (RunMode m) async => market,
    priceFetch: (RunMode m) async => market.price,
    fred: FredClient(market.net, sleep: (Duration _) async {}),
    ofr: OfrClient(market.net, sleep: (Duration _) async {}),
    regimeConfigHash: p0sRegimeConfigHash(),
    liveAccountBroker: (String alias) async => KisOrderBroker(
      await sessions.liveAccountClient(alias),
      now: clock.nowUtc,
    ),
  );

  /// 깨어남 하나(앱의 `OperatorHost` 가 하는 순서 — 엔진 → 화면 되비침).
  ///
  /// 재대사 앞 기다림(30초) · 매도 체결 기다림(5초씩 · R435)은 실제로 기다리지 않고 가짜 시계를 그만큼 돌린다.
  Future<void> wake() => Future.any(<Future<void>>[_wake(), _died.future]);

  Future<void> _wake() => runZoned(
    () async {
      retry.onWake(null);
      final EngineWakeReport r = await engine.wake();
      retry.onWake(r);
      rt.onWake(r);
      for (int i = 0; i < r.runs.length; i++) {
        ran.add((
          at: clock.now,
          job: r.plan!.runNow[i].spec.job,
          run: r.runs[i],
        ));
      }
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
            if (d != kReconRecheckDelay && d != kSellWaitInterval) {
              return parent.createTimer(zone, d, f);
            }
            clock.now = clock.now.add(d);
            return parent.createTimer(zone, Duration.zero, f);
          },
    ),
  );

  /// 앱이 거는 알람 차례 그대로 [end] 까지 — 알람 5초 뒤에 깨어난다(실패한 주문 회차를 다시 하는 알람 포함).
  Future<void> alarmsUntil(DateTime end) async {
    DateTime next() => <DateTime>[
      alarmPlanFor(nowUtc: clock.now, calendars: cals).items.first.atUtc,
      for (final AlarmItem i in retry.alarms(clock.now)) i.atUtc,
    ].reduce((DateTime a, DateTime b) => b.isBefore(a) ? b : a);
    for (
      DateTime at = next();
      !at.isAfter(end) && ledgerAtDeath == null;
      at = next()
    ) {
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

  /// 온보딩의 모의 개시 — 화면이 부르는 창구 셋(운영 방식 → 가상 초기금 2천만 원 → 시작).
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
    final SafetyActionResult r =
        await OperatorSafetyActions(rt, random: Random(7)).runRuleChangeRequest(
          RuleChangeRequestSubmission(
            candidateId: gate.candidates.single.candidateId,
            reason: '첫 승인',
            rollbackMethod: '이전 설정으로',
            rationaleBefore: '모의 개시',
            expectedOutcome: '실전 기동 조건',
            ruleCited: '03 §6-4',
          ),
        );
    expect(r.reasonCode, isNull, reason: r.headline);
  }

  /// 냉각 30일 뒤 승인.
  Future<void> approve() async {
    final SafetyActionResult r =
        await OperatorSafetyActions(
          rt,
          random: Random(8),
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
    expect(r.reasonCode, isNull, reason: r.headline);
  }

  /// 킬스위치 연습 — 켜고 기록 → 48시간 뒤 7문항으로 푼다.
  Future<void> killPractice(DateTime resumeAt) async {
    final OperatorCommandApi api = OperatorCommandApi(rt);
    final CommandReceipt on = await api.activateKillSwitch();
    expect(on.state, CommandState.executed, reason: on.stateLabel);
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
      final SafetyActionResult r = await acts.runKillResumeItem(s);
      expect(r.reasonCode, isNull, reason: '${s.itemNo} ${r.headline}');
    }
    await _pending;
  }

  /// 실전 키 세 벌을 금고에 넣는다(가짜 값).
  Future<void> registerLiveKeys() async {
    for (final _KisAccount a in kis.accounts) {
      await storeKisCredentials(
        vault,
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

  late final OperatorHandover handover = OperatorHandover(
    rt,
    goldenPassed: () => true,
    clientOf: (KisCredentials c, KisTokenStore t) => _client(kis.net, c, t),
  );

  /// 위저드 — 모의 기록 보관 → 전환 시작(결과 그대로 돌려준다).
  Future<ActionResult> startHandover() async {
    await handover.run(
      SettingsActionId.handoverSimLedgerFate,
      const <String, String>{'fate': 'KEEP'},
    );
    return handover.run(
      SettingsActionId.handoverSessionStart,
      const <String, String>{'path': 'SIM_TO_AUTO'},
    );
  }

  /// 위저드 — 확정(실전 커밋).
  Future<ActionResult> commitHandover() async {
    await openHandoverScreen(rt, handover); // 🆕 R441 — 계좌별 예수금을 본 뒤 누른다.
    return handover.run(SettingsActionId.handoverCommit, <String, String>{
      'handover_session_id':
          live
                  .select('SELECT handover_session_id FROM handover_session')
                  .single['handover_session_id']!
              as String,
    });
  }

  /// S05 «실제 주문 켜기».
  Future<ActionResult> promote() async {
    final ActionResult r = await OperatorLivePromotion(
      rt,
    ).run('AR-${clock.now.microsecondsSinceEpoch}', const <String, String>{});
    await _pending;
    return r;
  }

  /// `S7-4` 화면이 쓰는 미리보기 창구.
  late final OperatorWhatIfApi whatIf = OperatorWhatIfApi(
    rt,
    hasBody: (String _) => true,
  );

  /// `S7-4` 미리보기 — 실전 원장에 입금 계획을 세운다.
  Future<DepositPlan> previewDeposit(int krw) async =>
      (await whatIf.simulateDeposit(amountInput: '$krw')).plan!;

  /// 지금 증권사 계좌에 [plan] 대로 돈이 들어온다(계좌 몫 = 입금 계획 그대로).
  void payIn(DepositPlan plan) {
    for (final DepositAccountAmount s in depositAccountSplit(
      SqlitePlanSnapshotStore(live).readSnapshot(plan.planId)!,
    )) {
      kis.accounts
          .firstWhere((_KisAccount a) => a.name == s.accountAlias)
          .cash += s.amount
          .toBigInt()
          .toInt();
    }
  }

  /// `S7-4` «이 계획으로 입금 등록».
  Future<CommandReceipt> registerDeposit(DepositPlan plan) =>
      OperatorCommandApi(
        rt,
        random: Random(1),
      ).registerDeposit(DepositRegistration(planId: plan.planId));

  /// 계좌 현금을 쓰는 화면 창구를 모두 불러 본다 — «화면 → `ok` 또는 던진 오류»([plan] = 이미 받아 둔 입금 계획).
  ///
  /// 뷰어의 배분 표(`rm_sleeve_allocation`)는 H6-3 과 같은 창구 `watchAllocation` 이다.
  Future<Map<String, String>> cashScreens({DepositPlan? plan}) async {
    final OperatorHoldingsRepository holdings = OperatorHoldingsRepository(
      rt,
      hasBody: (String _) => true,
    );
    final Map<String, Future<Object?> Function()> calls =
        <String, Future<Object?> Function()>{
          'H-01 홈 비중 · H6-3 배분': () => holdings.watchAllocation().first,
          'H6-1 보유 현황': () => holdings.watchHoldingsOverview().first,
          'H6-2 종목 상세': () async {
            final List<HoldingsSleeveCard> cards =
                (await holdings.watchHoldingsOverview().first).cards;
            final List<HoldingRow> rows = <HoldingRow>[
              for (final HoldingsSleeveCard c in cards) ...c.rows,
            ];
            return rows.isEmpty
                ? null
                : holdings.watchHoldingDetail(rows.first.holdingId).first;
          },
          'S7-4 입금 미리보기': () => whatIf.simulateDeposit(amountInput: '5000000'),
          'S7-4 계획 다시 찾기': () async =>
              plan == null ? null : (await whatIf.findPlan(plan.planId))!,
          'S7-4 실입금 등록': () => OperatorCommandApi(rt).registerDeposit(
            DepositRegistration(planId: plan?.planId ?? 'pv_none'),
          ),
          'S7-6c 리밸런싱 초안': whatIf.previewRebalance,
        };
    final Map<String, String> out = <String, String>{};
    for (final MapEntry<String, Future<Object?> Function()> e
        in calls.entries) {
      try {
        await e.value();
        out[e.key] = 'ok';
      } on Object catch (error) {
        out[e.key] = '$error';
      }
    }
    return out;
  }

  /// 미리보기가 쓴 총평가에서 보유 평가를 뺀 값 = 화면이 본 계좌 현금.
  Decimal cashSeenBy(DepositPlan plan) {
    final PlanInputs i = SqlitePlanSnapshotStore(live)
        .readSnapshot(plan.planId)!
        .inputs;
    Decimal cash = i.sleeveValues.values.fold(
      Decimal.zero,
      (Decimal a, Decimal b) => a + b,
    );
    for (final Row r in q(
      'SELECT symbol, quantity FROM positions WHERE quantity <> 0',
    )) {
      cash -= i.prices[r['symbol']]! * Decimal.fromInt(r['quantity']! as int);
    }
    return cash;
  }

  /// [plan] 대로 돈을 넣은 뒤 증권사 계좌마다의 평가액(예수금 + 보유 × 계획이 쓴 종가 + 그 계좌에 넣으라는 돈).
  Map<String, Decimal> accountsAfter(DepositPlan plan) {
    final DepositPlanSnapshot saved = SqlitePlanSnapshotStore(live)
        .readSnapshot(plan.planId)!;
    final Map<String?, Decimal> paid = <String?, Decimal>{
      for (final DepositAccountAmount s in depositAccountSplit(saved))
        s.accountAlias: s.amount,
    };
    return <String, Decimal>{
      for (final _KisAccount a in kis.accounts)
        a.name: <Decimal>[
          paid[a.name] ?? Decimal.zero,
          for (final MapEntry<String, int> h in a.holdings.entries)
            saved.inputs.prices[h.key]! * Decimal.fromInt(h.value),
        ].fold(Decimal.fromInt(a.cash), (Decimal x, Decimal y) => x + y),
    };
  }

  /// 증권사 계좌들의 예수금 합.
  Decimal get brokerCash => Decimal.fromInt(
    kis.accounts.fold(0, (int a, _KisAccount b) => a + b.cash),
  );

  Database get live => files.liveIfExists()!;

  List<Row> q(String sql) => live.select(sql).toList();

  int count(String table) =>
      q('SELECT COUNT(*) AS n FROM $table').single['n']! as int;

  /// 날(KST)마다 돌아간 잡 — `+` 성공 · `-` 휴장이라 본체 0 · `!` 실패.
  Map<String, String> journal({String from = ''}) {
    final Map<String, List<String>> out = <String, List<String>>{};
    for (final _Ran r in ran.where(
      (_Ran r) => _iso(_kstOf(r.at)).compareTo(from) >= 0,
    )) {
      final String day = _iso(_kstOf(r.at));
      final String mark = switch (r.run.status) {
        JobStatus.success => '+',
        JobStatus.holiday => '-',
        JobStatus.failed => '!',
      };
      (out[day.substring(5)] ??= <String>[]).add('${r.job}$mark');
    }
    return <String, String>{
      for (final MapEntry<String, List<String>> e in out.entries)
        e.key: e.value.join(' '),
    };
  }

  /// 원장의 주문 의도 — «날 계좌 전략 종목 방향 수량 상태».
  List<String> orders() => <String>[
    for (final Row r in q(
      'SELECT trade_date, account, strategy_id, symbol, side, quantity, status '
      'FROM order_intents ORDER BY trade_date, account, strategy_id, symbol',
    ))
      r.values.join(' '),
  ];

  /// 🆕 R458 — 킬스위치가 눌려 있나.
  bool get killed => q(
    'SELECT 1 FROM kill_switch_state WHERE activated_at IS NOT NULL AND cleared_at IS NULL',
  ).isNotEmpty;

  /// 서 있는 거래 멈춤 깃발.
  List<String> flags() => <String>[
    for (final Row r in q(
      'SELECT flag_id FROM trading_block WHERE cleared_at IS NULL ORDER BY flag_id',
    ))
      r['flag_id']! as String,
  ];

  /// 알림함 — «KST 날 코드»([from] 부터 · 실전 원장).
  List<String> alerts({String from = ''}) => <String>[
    for (final Row r in q(
      'SELECT raised_at, code FROM alert_event ORDER BY raised_at',
    ))
      '${_iso(_kstOf(DateTime.parse(r['raised_at']! as String)))} ${r['code']}',
  ].where((String a) => a.compareTo(from) >= 0).toList();

  /// 대사 결론(사람 해제 줄은 뺀다).
  List<String> recons() => <String>[
    for (final Row r in q(
      "SELECT action_taken FROM reconciliation_log WHERE recon_id NOT GLOB 'rc-clear-*' "
      'ORDER BY run_at, recon_id',
    ))
      r['action_taken']! as String,
  ];

  /// 모드 전이 — «축 집행정책».
  List<String> modes() => <String>[
    for (final Row r in q(
      'SELECT axis, exec_policy FROM mode_transition ORDER BY committed_at',
    ))
      r.values.join(' '),
  ];

  /// 원장 보유 — «계좌 종목» → 수량.
  Map<String, int> holdings() => <String, int>{
    for (final Row r in q(
      'SELECT strategy_id, symbol, quantity FROM positions WHERE quantity <> 0',
    ))
      '${r['strategy_id'] == 'P0S_C' ? 'general' : 'pension'} ${r['symbol']}':
          r['quantity']! as int,
  };

  /// 지금 원장 폴더를 닫는다(베껴 쓰기 앞).
  Directory seal() {
    _close();
    return dir;
  }
}

/// 02-01 에 나가야 하는 주문 넷 — «날 계좌 종목 방향 수량 지정가».
///
/// 손셈: 그날 연습 가격 0085P0 10,650 · 411060 26,630 · 133690 159,780(지정가 = +0.5%). 일반 629 × 10,700 + 32 × 26,760 =
/// 7,586,620 ≤ 7,600,000(비례로 줄이면 627 · 32 → 남은 돈으로 채권 두 주 더 · R417) · 연금 6 × 160,575 + 10 × 26,760 = 1,231,050(총액 2천만의 7% 안).
const List<String> _firstBooked = <String>[
  '2027-02-01 general 0085P0 BUY 629 10700',
  '2027-02-01 general 411060 BUY 32 26760',
  '2027-02-01 pension 133690 BUY 6 160575',
  '2027-02-01 pension 411060 BUY 10 26760',
];

/// 하루 늦어 02-02 에 그날 가격으로 다시 계산한 주문 넷.
const List<String> _nextDayBooked = <String>[
  '2027-02-02 general 0085P0 BUY 626 10750',
  '2027-02-02 general 411060 BUY 32 26875',
  '2027-02-02 pension 133690 BUY 6 161280',
  '2027-02-02 pension 411060 BUY 10 26875',
];

/// 이틀 늦어 02-03 에 그날 가격으로 계산한 주문 넷.
const List<String> _thirdDayBooked = <String>[
  '2027-02-03 general 0085P0 BUY 623 10795',
  '2027-02-03 general 411060 BUY 32 26995',
  '2027-02-03 pension 133690 BUY 6 161985',
  '2027-02-03 pension 411060 BUY 10 26995',
];

/// 하루치 잡 — 월말 다음 첫 거래일에만 `monthly_rebalance` 가 더 돈다.
const String _tradingDay =
    'daily_reconcile+ us_data+ seasonal_a+ kr_order+ kr_order_close+ '
    'daily_data+ daily_signal+ equity_snapshot+';

/// 증권사 접수 줄을 원장 의도 줄로 — «날 계좌 전략 종목 방향 수량 상태»(전략은 계좌로 정해진다).
List<String> _ordersOf(Iterable<String> booked, String status) =>
    booked.map((String b) {
      final [
        String day,
        String account,
        String symbol,
        String side,
        String qty,
        _,
      ] = b.split(
        ' ',
      );
      final String strategy = account == 'general' ? 'P0S_C' : 'P0S_B';
      return '$day $account $strategy $symbol $side $qty $status';
    }).toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late OperationsConfig ops;
  late P0sHumanDecision human;
  setUpAll(() async {
    ops = await loadOperationsConfig(rootBundle);
    human = await loadP0sHumanDecision(rootBundle);
  });
  tearDownAll(deleteTempDirs);

  /// [src] 원장을 베껴 [at] 에 새로 켠 폰.
  Future<_Phone> from(Directory src, DateTime at) async {
    final Directory copy = tempLedgerDir();
    for (final File f in src.listSync().whereType<File>()) {
      f.copySync('${copy.path}/${f.uri.pathSegments.last}');
    }
    final _Phone p = _Phone(ops, human, at, ledger: copy);
    await p.registerLiveKeys();
    await p.wake();
    return p;
  }

  /// 체험을 마치고 승인까지 끝낸 모의 원장(12-23 개시 → 01-26 10:00) — 한 번만 돌리고 시험마다 베껴 쓴다.
  Directory? trialDir;
  Future<Directory> trial() async {
    if (trialDir case final Directory d) return d;
    final _Phone p = _Phone(ops, human, kst(2026, 12, 23, 12, 46));
    await p.open();
    p.clock.now = kst(2026, 12, 23, 13, 0);
    await p.requestApproval();
    // 체험 ④ — 12-24 하루 꺼 두었다가 켠다(재개 회차).
    await p.alarmsUntil(kst(2026, 12, 23, 21, 0));
    await p.offUntil(kst(2026, 12, 26, 12, 0));
    // 체험 ⑤ — 킬스위치 연습.
    await p.alarmsUntil(kst(2026, 12, 29, 16, 0));
    await p.killPractice(kst(2026, 12, 31, 17, 0));
    // 냉각 30일 뒤 승인 · 실전 키 확인.
    await p.alarmsUntil(kst(2027, 1, 22, 13, 5));
    await p.approve();
    p.recordKeyChecks();
    await p.alarmsUntil(kst(2027, 1, 26, 10, 0));
    return trialDir = p.seal();
  }

  /// 위저드를 [start] 에 시작한 폰(체험 ④ 의 풀린 재개 행이 남아 있는 원장 그대로).
  Future<_Phone> wizard(DateTime start) async {
    final _Phone p = await from(await trial(), kst(2027, 1, 26, 10, 0));
    await p.alarmsUntil(start);
    final ActionResult r = await p.startHandover();
    expect(r.reasonCode, isNull, reason: r.headline);
    return p;
  }

  /// 커밋 01-27 17:00 → 관찰 이틀을 마친 원장(01-29 16:00 · 승격 앞) — 한 번만 돌린다.
  ({_Phone phone, ActionResult commit, ActionResult early})? observedRun;
  Future<({_Phone phone, ActionResult commit, ActionResult early})>
  observed() async {
    if (observedRun case final r?) return r;
    final _Phone p = await wizard(kst(2027, 1, 26, 10, 30));
    await p.alarmsUntil(kst(2027, 1, 27, 17, 0));
    final ActionResult commit = await p.commitHandover();
    // 하루만 지켜본 뒤에는 켤 수 없다.
    await p.alarmsUntil(kst(2027, 1, 28, 16, 0));
    final ActionResult early = await p.promote();
    await p.alarmsUntil(kst(2027, 1, 29, 16, 0));
    return observedRun = (phone: p, commit: commit, early: early);
  }

  /// 관찰을 마친 원장에서 새로 켠 폰(01-29 16:05).
  Future<_Phone> ready() async =>
      from((await observed()).phone.seal(), kst(2027, 1, 29, 16, 5));

  /// 실주문을 켠 폰(01-29 16:05 승격).
  Future<_Phone> launched() async {
    final _Phone p = await ready();
    final ActionResult r = await p.promote();
    expect(r.reasonCode, isNull, reason: r.headline);
    return p;
  }

  test('날짜 — 1월 마지막 거래일 01-29(금) · 첫 주문 02-01(월) · 대사 02-02(화)', () {
    final ExchangeCalendar kr = frozenExchangeCalendar(Market.kr);
    expect(
      kr.nextSession(const TradeDate('2027-01-28')).yyyyMmDd,
      '2027-01-29',
    );
    expect(
      kr.nextSession(const TradeDate('2027-01-29')).yyyyMmDd,
      '2027-02-01',
    );
    expect(
      kr.nextSession(const TradeDate('2027-02-01')).yyyyMmDd,
      '2027-02-02',
    );
  });

  test(
    '🔴 재개를 한 번 겪어 풀린 멈춤 행이 남은 모의 원장도 체험을 다 채우면 실전 전환을 시작한다(미결 500 ⓐ)',
    () async {
      final _Phone p = await from(await trial(), kst(2027, 1, 26, 10, 0));
      // 체험 다섯은 다 찼고, 서 있는 거래 멈춤도 없다 — 풀린 재개 행 하나만 남아 있다.
      expect(p.handover.source(canAct: true).trial().complete, isTrue);
      expect(
        p.files.sim
            .select('SELECT flag_id, cleared_by FROM trading_block')
            .map((Row r) => r.values),
        <Object>[
          <Object?>['RESUME_INCOMPLETE', 'auto:RESUME'],
        ],
      );
      // 같은 행이 다시 서 있으면 시작하지 못한다.
      p.files.sim.execute('UPDATE trading_block SET cleared_at = NULL');
      expect((await p.startHandover()).reasonCode, SimToAutoCodes.safetyBlock);
      expect(p.files.liveIfExists(), isNull);
      p.files.sim.execute("UPDATE trading_block SET cleared_at = '2026-12-26'");
      expect((await p.startHandover()).reasonCode, isNull);
    },
    timeout: Timeout.none,
  );

  test('커밋 01-27 → 관찰 이틀: 잡은 다 돌고 실주문은 0건 · 하루만으로는 켤 수 없다', () async {
    final (:_Phone phone, :ActionResult commit, :ActionResult early) =
        await observed();
    expect(commit.reasonCode, isNull, reason: commit.headline);
    expect(early.reasonCode, 'LIVE_OBSERVATION_NOT_ENOUGH_DAYS');
    expect(phone.journal(from: '2027-01-28'), <String, String>{
      '01-28': _tradingDay,
      '01-29':
          'daily_reconcile+ us_data+ seasonal_a+ kr_order+ kr_order_close+',
    });
    expect(phone.kis.orderHits, isEmpty);
    // 계좌 셋을 저마다 제 키로 조회했다.
    expect(phone.kis.keyPairs, phone.kis.ownPairs);

    final _Phone p = await ready();
    expect(p.modes(), <String>['RUN_MODE DRY_RUN']);
    expect(p.orders(), isEmpty);
    expect(p.flags(), isEmpty);
    expect(p.recons(), everyElement('MATCHED'));
    // 실주문을 켜는 것은 S05 승격 하나다.
    expect((await p.promote()).reasonCode, isNull);
    expect(p.modes(), <String>['RUN_MODE DRY_RUN', 'EXEC_POLICY EXECUTE']);
    expect(p.kis.orderHits, isEmpty);
  }, timeout: Timeout.none);

  test('🔴 🆕 R457(미결 663 ㉮) — 확정 직후 첫 핑으로 켠 체크 여덟: 관찰 이틀 내내 예정 + 유예 안에 엔진의 신호가 빠짐없이 온다(거짓 경보 0)', () async {
    final (:_Phone phone, :ActionResult commit, early: _) = await observed();
    expect(commit.reasonCode, isNull, reason: commit.headline);
    final DateTime committed = kst(2027, 1, 27, 17, 0);
    final DateTime end = kst(2027, 1, 29, 16, 0);
    final List<WatchdogCheckSpec> specs = watchdogCheckSpecsFor(
      RunMode.live,
      OperatingMode.autoTrade,
    );
    expect(specs, hasLength(8));
    for (final WatchdogCheckSpec spec in specs) {
      // 바깥이 «왔다»로 세는 신호 = 시작 신호를 뺀 것.
      final List<_Signal> got = phone.heart.got
          .where(
            (_Signal p) => p.check == spec.slug && p.status != PingStatus.start,
          )
          .toList();
      // 첫 신호 = 확정 직후의 첫 핑 — 정확히 한 번 · 성공.
      final String note = firstPingNote(committed);
      expect(
        (got.first.at, got.first.status, got.first.note),
        (committed, PingStatus.success, note),
        reason: spec.slug,
      );
      expect(
        got.where((_Signal p) => p.note == note),
        hasLength(1),
        reason: spec.slug,
      );
      // 그 뒤로 엔진의 신호가 왔고(첫 핑만 받고 끝난 체크 0) 실패 신호는 없다.
      expect(got.length, greaterThan(1), reason: spec.slug);
      expect(
        got.where((_Signal p) => p.status == PingStatus.fail),
        isEmpty,
        reason: spec.slug,
      );
      // 🔴 바깥의 판정 그대로 — 마지막 신호 뒤 첫 예정 시각 + 유예가 지나도록 다음 신호가 없으면 down.
      for (int i = 0; i < got.length; i++) {
        final DateTime due = _cronNext(spec.cron!, got[i].at).add(spec.grace);
        final DateTime next = i + 1 < got.length ? got[i + 1].at : end;
        expect(
          next.isAfter(due),
          isFalse,
          reason:
              '${spec.slug}: ${got[i].at.toIso8601String()} 신호 뒤 '
              '${due.toIso8601String()} 까지 다음 신호가 없다',
        );
      }
    }
    // 옛(모의) 체크에는 첫 핑이 가지 않았다.
    expect(
      phone.heart.got.where(
        (_Signal p) =>
            p.note == firstPingNote(committed) &&
            !p.check.startsWith('live-auto-'),
      ),
      isEmpty,
    );
  }, timeout: Timeout.none);

  test(
    '🔴 승격 → 02-01 첫 실주문 넷 → 15:45 체결 → 02-02 대사: 계좌마다 제 키 · 두 번 나가지 않는다',
    () async {
      final _Phone p = await launched();
      await p.alarmsUntil(kst(2027, 2, 1, 9, 9));
      expect(p.kis.orderHits, isEmpty);
      expect(p.count('plan_snapshot'), 1);

      await p.alarmsUntil(kst(2027, 2, 1, 9, 11));
      expect(p.kis.booked, _firstBooked);
      expect(p.orders(), _ordersOf(_firstBooked, 'SUBMITTED'));
      expect(p.flags(), isEmpty);
      // 그날 앱을 다시 열어도 더 나가지 않는다.
      await p.wake();
      await p.alarmsUntil(kst(2027, 2, 1, 14, 0));
      await p.wake();
      expect(p.kis.orderHits, hasLength(4));

      await p.alarmsUntil(kst(2027, 2, 2, 21, 0));
      expect(p.kis.booked, _firstBooked);
      expect(
        p.kis.orderHits.map((_Hit h) => (h.tr, h.account)),
        unorderedEquals(<(String, String)>[
          ('TTTC0012U', '87654321-01'),
          ('TTTC0012U', '87654321-01'),
          ('TTTC0012U', '65432109-22'),
          ('TTTC0012U', '65432109-22'),
        ]),
      );
      expect(p.kis.keyPairs, p.kis.ownPairs);
      // 토큰은 앱키마다 하루에 한 번까지만 받는다.
      expect(p.kis.tokensPerDay.values, everyElement(1));

      expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
      expect(p.count('executions'), 4);
      expect(p.holdings(), p.kis.holdings);
      expect(p.recons(), everyElement('MATCHED'));
      expect(p.flags(), isEmpty);
      // 마감 평가의 현금 = 세 계좌 예수금 합(20,000,000 − 7,586,620 − 1,231,050).
      final Row e = p
          .q('SELECT * FROM equity_snapshot ORDER BY trade_date')
          .last;
      expect(e['trade_date'], '2027-02-02');
      expect(
        (e['total_equity']! as double) - (e['positions_value']! as double),
        11182330,
      );
      expect(p.journal(from: '2027-02-01'), <String, String>{
        '02-01': _tradingDay.replaceFirst('us_data+', 'monthly_rebalance+'),
        '02-02': _tradingDay,
      });
      expect(p.alerts(from: '2027-02-01'), <String>[
        '2027-02-01 ${AlertCodes.monthlyReportPublished}',
      ]);
    },
    timeout: Timeout.none,
  );

  test(
    '🔴 화면으로 미리보고 01-29(금) 낮에 넣은 돈을 주말에 등록해도 02-01 첫 실주문이 나간다(미결 234 · 540)',
    () async {
      final _Phone p = await launched();
      final DepositPlan before = await p.previewDeposit(5000000);
      p.payIn(before);
      await p.alarmsUntil(kst(2027, 1, 30, 11, 0));
      final Row fri = p
          .q('SELECT * FROM equity_snapshot ORDER BY trade_date')
          .last;
      expect((fri['trade_date'], fri['total_equity']), ('2027-01-29', 25e6));
      // 금요일 평가가 이미 담은 돈이다 — 다시 미리봐도 평가액과 입금액으로 두 번 세지 않는다(돈을 넣기 전 계획과 같은 배분).
      final DepositPlan plan = await p.previewDeposit(5000000);
      expect(plan.asOfTradeDate.yyyyMmDd, '2027-01-29');
      expect(plan.allocations, before.allocations);
      expect(plan.residualKrwCash, before.residualKrwCash);
      expect(p.cashSeenBy(plan), Decimal.fromInt(20000000));
      final CommandReceipt r = await p.registerDeposit(plan);
      expect(r.state, CommandState.executed, reason: r.stateLabel);
      await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
      // 하루 손실 한도가 넣은 돈을 «잃은 것»으로 보면 02-01 매수가 전부 거부된다.
      expect(p.orders(), hasLength(4));
      expect(
        p.orders(),
        everyElement(allOf(startsWith('2027-02-01 '), endsWith(' FILLED'))),
      );
      expect(p.holdings(), p.kis.holdings);
      expect(p.flags(), isEmpty);
      expect(
        p
            .q(
              "SELECT DISTINCT trade_date FROM cash_flow WHERE note <> 'OPENING_BALANCE'",
            )
            .single['trade_date'],
        '2027-01-29',
      );
    },
    timeout: Timeout.none,
  );

  test(
    '🔴 실전 장부 — 계좌 현금을 쓰는 화면이 모두 서고, 산 돈 · 넣은 돈을 두 번 세지 않는다(미결 540)',
    () async {
      final _Phone p = await launched();
      final Matcher allStand = everyElement('ok');
      // 첫 주문 전 — 보유 0.
      expect((await p.cashScreens()).values, allStand);
      // 02-01 첫 매수 뒤 · 저녁 평가 전 — 마지막 평가는 산 돈이 빠지기 전(01-29)이다.
      await p.alarmsUntil(kst(2027, 2, 1, 16, 0));
      expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
      final DepositPlan plan = await p.previewDeposit(5000000);
      expect(plan.asOfTradeDate.yyyyMmDd, '2027-01-29');
      expect(p.brokerCash, Decimal.fromInt(11182330));
      // 저녁 평가 전에는 원장이 적은 수수료(0.015%)까지 뺀다 — 가짜 증권사는 수수료를 떼지 않는다.
      final Decimal fee = <Decimal>[
        for (final Row r in p.q('SELECT commission + tax AS f FROM executions'))
          Decimal.parse('${r['f']}'),
      ].fold(Decimal.zero, (Decimal a, Decimal b) => a + b);
      expect(fee, Decimal.parse('1322.6505'));
      expect(p.cashSeenBy(plan), p.brokerCash - fee);
      // 그날 넣고 그날 등록 = 그날 평가가 처음 담는다.
      p.payIn(plan);
      expect((await p.cashScreens(plan: plan)).values, allStand);
      expect(
        p
            .q(
              "SELECT DISTINCT trade_date FROM cash_flow WHERE note <> 'OPENING_BALANCE'",
            )
            .single['trade_date'],
        '2027-02-01',
      );
      final DepositPlan next = await p.previewDeposit(5000000);
      expect(p.cashSeenBy(next), p.brokerCash - fee);
      // 저녁 평가 뒤 — 현금도 종가도 그날 것이다.
      await p.alarmsUntil(kst(2027, 2, 1, 21, 0));
      final DepositPlan night = await p.previewDeposit(5000000);
      expect(night.asOfTradeDate.yyyyMmDd, '2027-02-01');
      expect(p.cashSeenBy(night), p.brokerCash);
      expect((await p.cashScreens(plan: night)).values, allStand);
    },
    timeout: Timeout.none,
  );

  test('🔴 첫 매수 뒤 추가 입금 — 계좌마다 이미 있는 돈까지 세어, 넣고 나면 세 계좌가 목표 비중이 된다(미결 577)', () async {
    final _Phone p = await launched();
    await p.alarmsUntil(kst(2027, 2, 1, 21, 0));
    expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
    // 계좌 하나 = 슬리브 하나(ISA = A · 연금저축 = B · 일반 = C) — 원장이 적은 수수료 몇백 원까지는 다를 수 있다.
    void balanced(DepositPlan plan) {
      final Map<String, Decimal> after = p.accountsAfter(plan);
      final Decimal total = after.values.reduce(
        (Decimal a, Decimal b) => a + b,
      );
      for (final (String alias, String weight) in <(String, String)>[
        ('isa', '0.20'),
        ('pension', '0.42'),
        ('general', '0.38'),
      ]) {
        expect(
          (after[alias]! - total * Decimal.parse(weight)).abs() <
              Decimal.fromInt(2000),
          isTrue,
          reason: '${plan.depositAmount} $alias: $after',
        );
      }
    }

    for (final int krw in <int>[90000, 5000000, 10000000]) {
      balanced(await p.previewDeposit(krw));
    }
    // 넣고 등록한 돈도 그 계좌 몫으로 센다 — 이어서 넣어도 한 계좌로 몰리지 않는다.
    final DepositPlan first = await p.previewDeposit(5000000);
    p.payIn(first);
    expect((await p.registerDeposit(first)).state, CommandState.executed);
    balanced(await p.previewDeposit(5000000));
  }, timeout: Timeout.none);

  test('🔴 주문이 바로 체결돼도 그 자리의 대사가 거래를 멈추지 않는다(미결 501 ⓐ)', () async {
    final _Phone p = await launched();
    p.kis.fillAfter = Duration.zero;
    await p.alarmsUntil(kst(2027, 2, 1, 9, 11));
    // 주문 넷이 나갔고, 대사가 체결을 먼저 적고 견준다.
    expect(p.kis.booked, _firstBooked);
    expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
    expect(p.recons().last, 'MATCHED');
    expect(p.flags(), isEmpty);
    // 15:45 마감 · 다음 날 대사까지 — 돈도 체결도 한 벌이다.
    await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
    expect(p.kis.booked, _firstBooked);
    expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
    expect(p.holdings(), p.kis.holdings);
    expect(p.recons().last, 'MATCHED');
    expect(p.flags(), isEmpty);
    expect(
      p.alerts(),
      isNot(contains('2027-02-01 ${AlertCodes.reconMismatch}')),
    );
  }, timeout: Timeout.none);

  test('장부 밖에서 산 것이 있으면 대사가 멈춘다 — 15:45 뒤 M5-5 에서 사람이 푼다', () async {
    final _Phone p = await launched();
    p.kis.fillAfter = Duration.zero;
    await p.alarmsUntil(kst(2027, 2, 1, 9, 0));
    p.kis.accounts
            .singleWhere((_KisAccount a) => a.name == 'general')
            .holdings['0085P0'] =
        1;
    await p.alarmsUntil(kst(2027, 2, 1, 16, 0));
    expect(p.flags(), <String>[FlagIds.reconMismatch]);
    expect(p.alerts(), contains('2027-02-01 ${AlertCodes.reconMismatch}'));
    final SafetyActionResult r =
        await OperatorSafetyActions(p.rt, random: Random(11)).runReconClear(
          const ReconClearSubmission(
            originCode: OriginCodes.manualOrder,
            rationaleBefore: '증권사 앱에서 채권 1주를 손으로 샀다',
            expectedOutcome: '장부를 정정하면 다음 대사에서 맞는다',
            ruleCited: '04 §3-5 ②',
          ),
        );
    expect(r.reasonCode, isNull, reason: r.headline);
    expect(p.flags(), isEmpty);
  }, timeout: Timeout.none);

  test(
    '02-01 09:10 을 넘겨 켜면 그 달 계획은 연습으로 끝난다 — 실주문 0 · 다음 날도 0(R89 AC8 설계대로)',
    () async {
      final _Phone p = await ready();
      await p.alarmsUntil(kst(2027, 2, 1, 9, 30));
      expect(p.orders(), _ordersOf(_firstBooked, 'SKIPPED'));
      expect((await p.promote()).reasonCode, isNull);
      await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
      expect(p.kis.orderHits, isEmpty);
      expect(p.orders(), _ordersOf(_firstBooked, 'SKIPPED'));
    },
    timeout: Timeout.none,
  );

  group('02-01 에 폰이 꺼졌다가 02-02 06:30 에 켜졌다', () {
    test('🔴 계획 뒤 · 주문 앞(08:30)에 꺼지면 02-02 에 그날 금액으로 한 벌이 나간다', () async {
      final _Phone p = await launched();
      await p.alarmsUntil(kst(2027, 2, 1, 8, 30));
      await p.offUntil(kst(2027, 2, 2, 6, 30));
      await p.alarmsUntil(kst(2027, 2, 2, 14, 0));
      await p.wake();
      expect(p.kis.booked, _nextDayBooked);
      expect(p.flags(), isEmpty);
      // 🔴 재개 날은 15:45 회차가 재개 대사부터 돈다 — 오늘 체결을 먼저 적으므로 멈추지 않는다(미결 501 ⓑ).
      await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
      expect(p.flags(), isEmpty);
      expect(p.kis.booked, _nextDayBooked);
      expect(p.orders(), _ordersOf(_nextDayBooked, 'FILLED'));
      expect(p.holdings(), p.kis.holdings);
    }, timeout: Timeout.none);

    test('🔴 주문 뒤(09:30)에 꺼지면 02-02 에 어제 체결부터 적고 다시 사지 않는다', () async {
      final _Phone p = await launched();
      await p.alarmsUntil(kst(2027, 2, 1, 9, 30));
      await p.offUntil(kst(2027, 2, 2, 6, 30));
      await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
      expect(p.kis.booked, _firstBooked);
      expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
      expect(p.holdings(), p.kis.holdings);
      expect(p.flags(), isEmpty);
    }, timeout: Timeout.none);

    test(
      '🔴 하루를 통째로(계획 앞부터) 꺼 두면 02-02 에 그날 금액으로 한 벌이 나간다(미결 502 ⓐ)',
      () async {
        final _Phone p = await launched();
        await p.alarmsUntil(kst(2027, 1, 29, 21, 0));
        await p.offUntil(kst(2027, 2, 2, 6, 30));
        await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
        expect(p.kis.booked, _nextDayBooked);
        expect(p.orders(), _ordersOf(_nextDayBooked, 'FILLED'));
        expect(p.holdings(), p.kis.holdings);
        expect(p.flags(), isEmpty);
        // 07:05 회차가 세운 계획 하나뿐 — 09:10 · 15:45 회차가 또 갈음하지 않고 다음 날도 더 내지 않는다.
        await p.alarmsUntil(kst(2027, 2, 3, 16, 0));
        expect(p.count('plan_snapshot'), 1);
        expect(p.kis.booked, _nextDayBooked);
        expect(
          p.alerts(from: '2027-02-01'),
          isNot(contains(endsWith(AlertCodes.watchdogLate))),
        );
      },
      timeout: Timeout.none,
    );

    test(
      '🔴 나흘을 꺼 두면(02-05 아침에 켬) 그 달은 사지 않고 «제때 실행되지 않았다»를 한 번 말한다',
      () async {
        final _Phone p = await launched();
        await p.alarmsUntil(kst(2027, 1, 29, 21, 0));
        await p.offUntil(kst(2027, 2, 5, 6, 30));
        await p.alarmsUntil(kst(2027, 2, 10, 16, 0));
        expect(p.count('plan_snapshot'), 0);
        expect(p.kis.orderHits, isEmpty);
        expect(
          p
              .alerts(from: '2027-02-01')
              .where((String a) => a.endsWith(AlertCodes.watchdogLate)),
          <String>['2027-02-05 ${AlertCodes.watchdogLate}'],
        );
      },
      timeout: Timeout.none,
    );

    // 🔎 R472(미결 640 ⓐ · 705) — 1월 끝에 폰을 꺼 두었을 때의 경계(지금 동작 · 고치기로 하면 기대를 같이 바꾼다).
    for (final (String back, int day, List<String> want, List<String> late)
        in <(String, int, List<String>, List<String>)>[
          ('02-03 아침 = 그날 금액으로 한 벌이 나간다', 3, _thirdDayBooked, <String>[]),
          (
            '02-04 아침 = 그 달은 사지 않고 한 번 말한다',
            4,
            <String>[],
            <String>['2027-02-04 ${AlertCodes.watchdogLate}'],
          ),
        ]) {
      test('미결 640 ⓐ — 01-29 낮에 꺼서 $back', () async {
        final _Phone p = await launched();
        await p.offUntil(kst(2027, 2, day, 6, 30));
        await p.alarmsUntil(kst(2027, 2, 5, 16, 0));
        expect(p.kis.booked, want);
        expect(
          p
              .alerts(from: '2027-02-01')
              .where((String a) => a.endsWith(AlertCodes.watchdogLate)),
          late,
        );
        expect(p.flags(), isEmpty);
      }, timeout: Timeout.none);
    }
  });

  // 🆕 R474(미결 705 ㉮ · 634 · 발주자 2026-12-30 «주문하게 바꿔») — 고치기 전에는 (킬스위치 말고) 모두 0건이었다(09:10 점검이 08:00 에 막 세운 계획을 접었다).
  group('🆕 R474(미결 705 ㉮) — 저녁 평가를 사흘(01-27 · 28 · 29) 놓치고 02-01 을 맞아도 그날 산다', () {
    /// 저녁 평가의 마지막 성공 = 01-26 인 폰 — 01-29 저녁은 증권사가 답하지 않는다.
    Future<_Phone> missed() async {
      final _Phone p = await launched();
      p.live.execute(
        "DELETE FROM job_run WHERE check_name LIKE '%equity_snapshot' AND session_day > '2027-01-27'",
      );
      p.live.execute(
        "UPDATE job_run SET session_day = '2027-01-26' WHERE check_name LIKE '%equity_snapshot'",
      );
      expect(
        p
            .q(
              "SELECT MAX(session_day) AS d FROM job_run WHERE check_name LIKE '%equity_snapshot'",
            )
            .single['d'],
        '2027-01-26',
      );
      p.kis.down = (_, _) =>
          !p.clock.now.isBefore(kst(2027, 1, 29, 20, 0)) &&
          p.clock.now.isBefore(kst(2027, 1, 30, 0, 0));
      return p;
    }

    /// 02-01 을 세 거래일 쉰 «보수»로 맞았고, 그날 한 벌만 나갔고, 그 뒤 사흘 동안 더 내지도 · 빠졌다고 말하지도 않는다.
    Future<void> oneSet(_Phone p) async {
      expect(p.kis.booked, _firstBooked);
      await p.alarmsUntil(kst(2027, 2, 4, 21, 0));
      expect(
        p
            .q(
              "SELECT DISTINCT mode, gap_trading_days FROM resume_run WHERE resume_run_id LIKE 'RR-2027-02-01%'",
            )
            .map((Row r) => r.values),
        <Object>[
          <Object?>[ResumeMode.conservative.wire, 3],
        ],
      );
      expect(p.kis.booked, _firstBooked);
      expect(p.kis.orderHits, hasLength(4));
      expect(p.count('plan_snapshot'), 1);
      expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
      expect(p.holdings(), p.kis.holdings);
      expect(p.recons().last, 'MATCHED');
      expect(p.flags(), isEmpty);
      expect(
        p.alerts(from: '2027-02-01'),
        isNot(contains(endsWith(AlertCodes.plannedOrdersMissed))),
      );
    }

    test('🔴 폰은 켜져 있었는데 평가만 세 번 실패했다(634) → 09:10 에 한 벌', () async {
      final _Phone p = await missed();
      await p.alarmsUntil(kst(2027, 2, 1, 9, 11));
      await oneSet(p);
    }, timeout: Timeout.none);

    for (final (int hour, int minute) in <(int, int)>[(6, 30), (12, 0)]) {
      final String at = '$hour:${'$minute'.padLeft(2, '0')}';
      test('🔴 꺼져 있던 폰을 02-01 $at 에 켰다 → 그날 한 벌', () async {
        final _Phone p = await missed();
        await p.offUntil(kst(2027, 2, 1, hour, minute));
        await p.alarmsUntil(kst(2027, 2, 1, 14, 59));
        await oneSet(p);
      }, timeout: Timeout.none);
    }

    test('🔴 주문 뒤(09:30) 꺼졌다가 그날 13:00 에 다시 켜도 두 번 사지 않는다', () async {
      final _Phone p = await missed();
      await p.alarmsUntil(kst(2027, 2, 1, 9, 30));
      await p.offUntil(kst(2027, 2, 1, 13, 0));
      await p.wake();
      await oneSet(p);
    }, timeout: Timeout.none);

    test('🔴 09시대에 끊겨 10:30 에 다시 하는 회차도 한 벌이다', () async {
      final _Phone p = await missed();
      final bool Function(_KisAccount, String) evening = p.kis.down;
      p.kis.down = (_KisAccount a, String path) =>
          evening(a, path) ||
          !p.clock.now.isBefore(kst(2027, 2, 1, 9, 0)) &&
              p.clock.now.isBefore(kst(2027, 2, 1, 10, 0));
      await p.alarmsUntil(kst(2027, 2, 1, 10, 0));
      expect(p.kis.orderHits, isEmpty);
      await p.alarmsUntil(kst(2027, 2, 1, 10, 31));
      await oneSet(p);
    }, timeout: Timeout.none);

    test('🔴 그날 한 종목이 안 사지고 저녁 평가까지 또 실패해도 다음 날 그 몫만 산다(두 번 사지 않는다)', () async {
      final _Phone p = await missed();
      p.kis.down = (_, _) =>
          p.clock.now.isAfter(kst(2027, 1, 29, 20, 0)) &&
          _kstOf(p.clock.now).hour >= 20 &&
          p.clock.now.isBefore(kst(2027, 2, 2, 0, 0));
      p.kis.cap = (_KisOrder o) =>
          o.symbol == '133690' && p.clock.now.isBefore(kst(2027, 2, 2, 0, 0))
          ? 0
          : o.qty;
      await p.alarmsUntil(kst(2027, 2, 4, 21, 0));
      expect(p.kis.booked, <String>[
        ..._firstBooked,
        '2027-02-02 pension 133690 BUY 6 161280',
      ]);
      expect(p.holdings(), <String, int>{
        'general 0085P0': 629,
        'general 411060': 32,
        'pension 133690': 6,
        'pension 411060': 10,
      });
      expect(p.holdings(), p.kis.holdings);
      expect(p.flags(), isEmpty);
      expect(
        p.alerts(from: '2027-02-01'),
        isNot(contains(endsWith(AlertCodes.plannedOrdersMissed))),
      );
    }, timeout: Timeout.none);

    test('🔴 킬스위치가 눌려 있으면 그날도 0건이다', () async {
      final _Phone p = await missed();
      await p.alarmsUntil(kst(2027, 2, 1, 8, 30));
      final CommandReceipt on = await OperatorCommandApi(p.rt)
          .activateKillSwitch();
      expect(on.state, CommandState.executed, reason: on.stateLabel);
      await p._pending;
      await p.alarmsUntil(kst(2027, 2, 3, 16, 0));
      expect(p.kis.orderHits, isEmpty);
    }, timeout: Timeout.none);
  });

  group('한 계좌만 KIS 오류', () {
    bool within(_Phone p, DateTime a, DateTime b) =>
        !p.clock.now.isBefore(a) && p.clock.now.isBefore(b);

    test(
      '🔴 🆕 R433 — 일반 계좌가 09시대에 통째로 죽으면 10:30 에 그날 금액 그대로 한 벌이 나간다',
      () async {
        final _Phone p = await launched();
        p.kis.down = (_KisAccount a, String _) =>
            a.name == 'general' &&
            within(p, kst(2027, 2, 1, 9, 0), kst(2027, 2, 1, 10, 0));
        await p.alarmsUntil(kst(2027, 2, 1, 10, 0));
        // 총평가액을 모르면 한도를 볼 수 없다 — 멀쩡한 연금 주문도 내지 않되, 거부로 적지 않는다(그 달 계획에 남는다).
        expect(p.kis.orderHits, isEmpty);
        expect(p.orders(), isEmpty);
        expect(
          p.alerts(),
          contains('2027-02-01 ${AlertCodes.staleOrdersHeld}'),
        );
        await p.alarmsUntil(kst(2027, 2, 1, 10, 31));
        expect(p.kis.booked, _firstBooked);
        await p.alarmsUntil(kst(2027, 2, 3, 21, 0));
        expect(p.kis.booked, _firstBooked);
        expect(p.kis.orderHits, hasLength(4));
        expect(p.holdings(), p.kis.holdings);
        expect(p.flags(), isEmpty);
      },
      timeout: Timeout.none,
    );

    test('🔴 일반 계좌가 발주 시간 내내 죽으면 그날은 아무 계좌도 내지 않고 02-02 에 한 벌이 나간다', () async {
      final _Phone p = await launched();
      p.kis.down = (_KisAccount a, String _) =>
          a.name == 'general' &&
          within(p, kst(2027, 2, 1, 9, 0), kst(2027, 2, 1, 15, 0));
      await p.alarmsUntil(kst(2027, 2, 1, 21, 0));
      expect(p.kis.orderHits, isEmpty);
      expect(p.orders(), isEmpty);
      await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
      expect(p.kis.booked, _nextDayBooked);
      expect(p.holdings(), p.kis.holdings);
      expect(p.flags(), isEmpty);
    }, timeout: Timeout.none);

    test('🔴 일반 계좌의 체결 조회만 죽으면 연금은 그날 · 일반은 다음 날 — 합쳐 한 벌', () async {
      final _Phone p = await launched();
      p.kis.down = (_KisAccount a, String path) =>
          a.name == 'general' &&
          path == _Kis.fillsPath &&
          within(p, kst(2027, 2, 1, 9, 0), kst(2027, 2, 1, 10, 0));
      await p.alarmsUntil(kst(2027, 2, 1, 21, 0));
      expect(p.kis.booked, _firstBooked.skip(2));
      await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
      expect(p.kis.booked, <String>[
        ..._firstBooked.skip(2),
        ..._nextDayBooked.take(2),
      ]);
      expect(p.holdings(), p.kis.holdings);
      expect(p.flags(), isEmpty);
    }, timeout: Timeout.none);

    test(
      '🔴 주문이 없는 ISA 가 02-01 하루 내내 죽어 있어도 02-02 에 한 벌이 나간다(미결 502 ⓑ)',
      () async {
        final _Phone p = await launched();
        p.kis.down = (_KisAccount a, String _) =>
            a.name == 'isa' &&
            within(p, kst(2027, 2, 1, 0, 0), kst(2027, 2, 2, 0, 0));
        await p.alarmsUntil(kst(2027, 2, 1, 21, 0));
        // 세 계좌 현금을 다 알아야 계획이 선다 — 그날은 서지 않고, 서지 않았다고 말한다.
        expect(
          p.journal(from: '2027-02-01')['02-01'],
          contains('monthly_rebalance!'),
        );
        expect(p.kis.orderHits, isEmpty);
        expect(p.alerts(), contains('2027-02-01 ${AlertCodes.watchdogLate}'));
        await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
        expect(p.kis.booked, _nextDayBooked);
        expect(p.orders(), _ordersOf(_nextDayBooked, 'FILLED'));
        expect(p.holdings(), p.kis.holdings);
        expect(p.flags(), isEmpty);
      },
      timeout: Timeout.none,
    );
  });

  group('주문 응답을 받지 못했다(결과 불명 → 해소)', () {
    bool? Function(_KisAccount, String) losing(bool booked) =>
        (_KisAccount a, String symbol) =>
            a.name == 'general' && symbol == '0085P0' ? booked : null;

    test('🔴 증권사가 접수했으면 그 주문에 잇는다 — 다시 내지 않는다', () async {
      final _Phone p = await launched();
      p.kis.lost = losing(true);
      await p.alarmsUntil(kst(2027, 2, 1, 9, 11));
      expect(p.kis.orderHits, hasLength(4));
      expect(
        p.alerts(),
        contains('2027-02-01 ${AlertCodes.orderOutcomeUnknown}'),
      );
      await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
      expect(p.kis.booked, _firstBooked);
      expect(p.kis.orderHits, hasLength(4));
      expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
      expect(p.holdings(), p.kis.holdings);
      expect(p.flags(), isEmpty);
    }, timeout: Timeout.none);

    test('접수되지 않았으면 «안 나감»으로 닫는다 — 그 종목은 그 달에 다시 내지 않는다', () async {
      final _Phone p = await launched();
      p.kis.lost = losing(false);
      await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
      expect(p.kis.booked, _firstBooked.skip(1));
      expect(p.kis.orderHits, hasLength(4));
      expect(p.orders(), <String>[
        ..._ordersOf(_firstBooked.take(1), 'REJECTED'),
        ..._ordersOf(_firstBooked.skip(1), 'FILLED'),
      ]);
      expect(p.holdings(), p.kis.holdings);
      expect(p.flags(), isEmpty);
    }, timeout: Timeout.none);
  });

  test('🔴 일부만 체결되면 남은 수량만 · 남은 돈 안에서 다음 날 나간다(629 → 400 + 228)', () async {
    final _Phone p = await launched();
    p.kis.cap = (_KisOrder o) => o.qty == 629 ? 400 : o.qty;
    await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
    expect(p.kis.booked, <String>[
      ..._firstBooked,
      // 남은 229주 — 값이 올라(10,700 → 10,750) 남은 2,463,680원으로는 228주까지다.
      '2027-02-02 general 0085P0 BUY 228 10750',
    ]);
    expect(p.holdings()['general 0085P0'], 628);
    expect(p.holdings(), p.kis.holdings);
    expect(p.flags(), isEmpty);
  }, timeout: Timeout.none);

  group('🆕 R435(미결 578) — 3월 첫 거래일: 일반 계좌에서 금을 팔아 채권을 산다', () {
    // 금값이 02-15 부터 열 거래일 동안 네 배로 오른 폰(02-26 월말 계획 → 03-02 집행).
    Future<_Phone> march() async {
      final _Phone p = await launched();
      p.market.jump['411060'] = ('2027-02-15', 4);
      await p.alarmsUntil(kst(2027, 3, 1, 21, 0));
      expect(p.kis.booked, _firstBooked);
      return p;
    }

    List<String> marchBooked(_Phone p) =>
        p.kis.booked.where((String b) => b.compareTo('2027-03') >= 0).toList();

    const List<String> others = <String>[
      '2027-03-02 general 411060 SELL 14 107785',
      '2027-03-02 pension 133690 BUY 10 163295',
      '2027-03-02 pension 411060 SELL 3 107785',
    ];

    test('🔴 5분 뒤에야 팔리면 그날은 가진 돈만큼(1주)만 사고, 못 산 138주는 다음 날 산다', () async {
      final _Phone p = await march();
      await p.alarmsUntil(kst(2027, 3, 4, 21, 0));
      expect(marchBooked(p), <String>[
        '2027-03-02 general 0085P0 BUY 1 10880',
        ...others,
        '2027-03-03 general 0085P0 BUY 138 10810',
      ]);
      expect(p.holdings()['general 0085P0'], 629 + 1 + 138);
      expect(p.holdings(), p.kis.holdings);
      expect(p.recons().last, 'MATCHED');
      expect(p.flags(), isEmpty);
      expect(
        p.alerts(from: '2027-03'),
        isNot(contains(endsWith(AlertCodes.plannedOrdersMissed))),
      );
    }, timeout: Timeout.none);

    test('🔴 몇 초 만에 팔리면 확인하고 그날 139주를 다 산다', () async {
      final _Phone p = await march();
      p.kis.fillAfter = const Duration(seconds: 12);
      await p.alarmsUntil(kst(2027, 3, 4, 21, 0));
      expect(marchBooked(p), <String>[
        '2027-03-02 general 0085P0 BUY 139 10880',
        ...others,
      ]);
      expect(p.holdings(), p.kis.holdings);
      expect(p.recons().last, 'MATCHED');
      expect(p.flags(), isEmpty);
    }, timeout: Timeout.none);

    test('🔴 사흘 동안 안 팔리면 넷째 거래일 아침에 «계획한 주문이 빠졌다»고 한 번 말하고 그친다', () async {
      final _Phone p = await march();
      p.kis.cap = (_KisOrder o) => o.buy ? o.qty : 0;
      await p.alarmsUntil(kst(2027, 3, 8, 21, 0));
      expect(
        marchBooked(p)
            .where((String b) => b.contains('general'))
            .map((String b) => b.substring(0, 34)),
        <String>[
          '2027-03-02 general 0085P0 BUY 1 10',
          '2027-03-02 general 411060 SELL 14 ',
          '2027-03-03 general 411060 SELL 14 ',
          '2027-03-04 general 411060 SELL 14 ',
        ],
      );
      expect(
        p
            .alerts(from: '2027-03')
            .where((String a) => a.endsWith(AlertCodes.plannedOrdersMissed)),
        <String>['2027-03-05 ${AlertCodes.plannedOrdersMissed}'],
      );
      expect(p.holdings(), p.kis.holdings);
      expect(p.flags(), isEmpty);
    }, timeout: Timeout.none);

    test('🔴 그날 주문 뒤 이틀 꺼져 있어도 한 번만 산다', () async {
      final _Phone p = await march();
      await p.alarmsUntil(kst(2027, 3, 2, 9, 40));
      await p.offUntil(kst(2027, 3, 4, 6, 30));
      await p.alarmsUntil(kst(2027, 3, 5, 21, 0));
      expect(marchBooked(p), <String>[
        '2027-03-02 general 0085P0 BUY 1 10880',
        ...others,
        '2027-03-04 general 0085P0 BUY 138 10860',
      ]);
      expect(
        p.alerts(from: '2027-03'),
        isNot(contains(endsWith(AlertCodes.plannedOrdersMissed))),
      );
      expect(p.holdings(), p.kis.holdings);
      expect(p.recons().last, 'MATCHED');
      expect(p.flags(), isEmpty);
    }, timeout: Timeout.none);

    Iterable<String> missed(_Phone p) => p
        .alerts(from: '2027-03')
        .where((String a) => a.endsWith(AlertCodes.plannedOrdersMissed));

    test('🔴 R452 — 팔 금의 시세가 하루 비면(미결 583 ⓑ) 못 산 138주를 넘긴다: 이튿날 팔고, 돈이 들어온 03-04 에 산다', () async {
      final _Phone p = await march();
      p.market.hole['411060'] = ('2027-03-02', '2027-03-03');
      await p.alarmsUntil(kst(2027, 3, 5, 21, 0));
      expect(marchBooked(p), <String>[
        '2027-03-02 general 0085P0 BUY 1 10880',
        '2027-03-02 pension 133690 BUY 10 163295',
        '2027-03-03 general 411060 SELL 14 107075',
        '2027-03-03 pension 411060 SELL 3 107075',
        '2027-03-04 general 0085P0 BUY 138 10860',
      ]);
      expect(p.holdings()['general 0085P0'], 629 + 1 + 138);
      expect(p.holdings(), p.kis.holdings);
      expect(p.recons().last, 'MATCHED');
      expect(p.flags(), isEmpty);
      expect(missed(p), isEmpty);
    }, timeout: Timeout.none);

    test('🔴 R452 — 살 채권의 시세가 달 내내 비면 그 달 마지막 날 마감 뒤 한 번 말한다', () async {
      final _Phone p = await march();
      p.market.hole['0085P0'] = ('2027-03-02', '2027-04-01');
      await p.alarmsUntil(kst(2027, 4, 2, 21, 0));
      expect(missed(p), <String>[
        '2027-03-31 ${AlertCodes.plannedOrdersMissed}',
      ]);
      expect(p.holdings(), p.kis.holdings);
      expect(p.flags(), isEmpty);
    }, timeout: Timeout.none);

    test(
      '🔴 R452 — 팔 금의 시세가 달 내내 비면 못 산 채권은 사흘 뒤 · 못 판 금은 달 끝에 한 번씩 말한다',
      () async {
        final _Phone p = await march();
        p.market.hole['411060'] = ('2027-03-02', '2027-04-01');
        await p.alarmsUntil(kst(2027, 4, 2, 21, 0));
        expect(missed(p), <String>[
          '2027-03-05 ${AlertCodes.plannedOrdersMissed}',
          '2027-03-31 ${AlertCodes.plannedOrdersMissed}',
        ]);
        expect(p.holdings(), p.kis.holdings);
        expect(p.flags(), isEmpty);
      },
      timeout: Timeout.none,
    );

    group('🆕 R478(미결 619) — 판 돈이 예수금에 늦게 보여도 못 산 몫이 그달에서 빠지지 않는다', () {
      // 03-01 밤까지 온 폰 하나를 시험마다 베껴 쓴다.
      ({Directory dir, _Phone phone})? eve;
      Future<_Phone> revive(_Phone old, Directory src, DateTime at) async {
        final Directory copy = tempLedgerDir();
        for (final File f in src.listSync().whereType<File>()) {
          f.copySync('${copy.path}/${f.uri.pathSegments.last}');
        }
        final _Phone p = _Phone(ops, human, at, ledger: copy);
        p.market.jump.addAll(old.market.jump);
        p.kis.adopt(old.kis);
        await p.registerLiveKeys();
        await p.wake();
        return p;
      }

      /// 매도는 1초 만에 팔리고, 판 돈은 [pay] 뒤에 보인다.
      Future<_Phone> ready(Duration pay) async {
        if (eve == null) {
          final _Phone p = await march();
          eve = (dir: p.seal(), phone: p);
        }
        final _Phone p = await revive(
          eve!.phone,
          eve!.dir,
          kst(2027, 3, 1, 21, 0),
        );
        p.kis
          ..fillAfter = const Duration(seconds: 1)
          ..payAfter = pay;
        return p;
      }

      /// 일반 계좌의 매도만 내고 죽는다 → 09:14 에 다시 켠다.
      Future<_Phone> killed(Duration pay) async {
        final _Phone p = await ready(pay);
        p.dieWhen(
          (_KisAccount a, String path) =>
              a.name == 'general' &&
              path == _Kis.fillsPath &&
              a.orders.any((_KisOrder o) => _iso(_kstOf(o.at)) == '2027-03-02'),
        );
        await p.alarmsUntil(kst(2027, 3, 2, 9, 13));
        expect(marchBooked(p), <String>[
          '2027-03-02 general 411060 SELL 14 107785',
        ]);
        return revive(p, p.ledgerAtDeath!, kst(2027, 3, 2, 9, 14));
      }

      /// 03-[day] 의 주문 회차 — 일반 계좌의 첫 주문 바로 앞(체결 조회 다음)에 읽는 예수금만 재시도까지 모두 실패한다.
      Future<void> orderWithoutCashBefore(_Phone p, int day) async {
        await p.alarmsUntil(kst(2027, 3, day, 9, 9));
        int failed = 0;
        String last = '';
        p.kis.down = (_KisAccount a, String path) {
          if (a.name != 'general') return false;
          final bool miss =
              path == _Kis.balancePath && last == _Kis.fillsPath && failed < 4;
          if (miss) {
            failed++;
          } else {
            last = path;
          }
          return miss;
        };
        await p.alarmsUntil(kst(2027, 3, day, 9, 12));
        expect(failed, 4);
      }

      /// 나간 것 · 장부 = 증권사 · 멈춤 0 · «주문이 빠졌다» 0 — 이월이 끝나는 사흘 뒤까지 본다.
      Future<void> settled(_Phone p, List<String> booked) async {
        await p.alarmsUntil(kst(2027, 3, 8, 21, 0));
        expect(marchBooked(p), booked);
        expect(p.holdings(), p.kis.holdings);
        expect(p.recons().last, 'MATCHED');
        expect(p.flags(), isEmpty);
        expect(missed(p), isEmpty);
      }

      const List<String> sameDay = <String>[
        '2027-03-02 general 0085P0 BUY 139 10880',
        ...others,
      ];
      const Duration allDay = Duration(hours: 8);

      test(
        '🔴 ⓐ 매도 앞 예수금 조회가 한 번 실패 — 돈이 늦으면 못 산 138주는 다음 날 · 제때 보이면 그날 다 산다',
        () async {
          for (final (Duration pay, List<String> booked)
              in <(Duration, List<String>)>[
                (
                  allDay,
                  <String>[
                    '2027-03-02 general 0085P0 BUY 1 10880',
                    ...others,
                    '2027-03-03 general 0085P0 BUY 138 10810',
                  ],
                ),
                (Duration.zero, sameDay),
              ]) {
            final _Phone p = await ready(pay);
            await orderWithoutCashBefore(p, 2);
            expect(
              marchBooked(p),
              contains('2027-03-02 general 411060 SELL 14 107785'),
            );
            await settled(p, booked);
          }
        },
        timeout: Timeout.none,
      );

      for (final (String name, Duration pay, List<String> bonds)
          in <(String, Duration, List<String>)>[
            (
              '돈도 늦으면 못 산 몫은 03-04',
              allDay,
              <String>[
                '2027-03-03 general 0085P0 BUY 69 10810',
                '2027-03-03 general 411060 SELL 7 107075',
                '2027-03-04 general 0085P0 BUY 69 10860',
              ],
            ),
            (
              '돈이 제때 오면 그날 다 산다',
              Duration.zero,
              <String>[
                '2027-03-03 general 0085P0 BUY 138 10810',
                '2027-03-03 general 411060 SELL 7 107075',
              ],
            ),
          ]) {
        test(
          '🔴 🆕 R488(미결 726) — 어제 판 돈이 결제되기 앞인 03-03 에 또 팔고 사는데 매도 앞 조회가 실패: $name',
          () async {
            // 03-02 에는 금 14주 가운데 7주만 팔리고, 그 돈은 저녁에야 보인다 → 03-03 에 나머지 7주를 팔아 채권을 마저 산다.
            final _Phone p = await ready(allDay);
            p.kis.cap = (_KisOrder o) => !o.buy && o.qty == 14 ? 7 : o.qty;
            await p.alarmsUntil(kst(2027, 3, 2, 21, 0));
            // 이튿날 아침의 두 예수금은 어제 오간 돈만큼 다르다.
            final _KisAccount a = p.kis.accounts.first;
            expect(a.cash - a.settledOn('2027-03-03'), 7 * 107785 - 10880);
            p.kis.payAfter = pay;
            await orderWithoutCashBefore(p, 3);
            await settled(p, <String>[
              '2027-03-02 general 0085P0 BUY 1 10880',
              ...others,
              ...bonds,
            ]);
          },
          timeout: Timeout.none,
        );
      }

      test('🔴 ⓑ 매도만 내고 꺼짐 · 돈이 한 시간 늦음 — 거부되지 않고 미뤘다가 10:30 에 다 산다', () async {
        final _Phone p = await killed(const Duration(hours: 1));
        expect(marchBooked(p), hasLength(1));
        expect(
          p.alerts(from: '2027-03-02'),
          contains('2027-03-02 ${AlertCodes.staleOrdersHeld}'),
        );
        await settled(p, sameDay);
      }, timeout: Timeout.none);

      test(
        '🔴 ⓑ 매도만 내고 꺼짐 · 돈이 그날 안 보임 — 남은 주문이 모두 다음 날 나간다(연금 몫도 잃지 않는다)',
        () async {
          final _Phone p = await killed(allDay);
          // 손셈: 남은 13,380 + 판 돈 1,508,990 = 1,522,370원 → 그날 값 10,810원으로 140주.
          await settled(p, <String>[
            '2027-03-02 general 411060 SELL 14 107785',
            '2027-03-03 general 0085P0 BUY 140 10810',
            '2027-03-03 pension 133690 BUY 10 162215',
            '2027-03-03 pension 411060 SELL 3 107075',
          ]);
        },
        timeout: Timeout.none,
      );

      test('🔴 ⓑ 매도만 내고 꺼졌어도 돈이 와 있으면 켜자마자 다 산다 · 산 몫을 또 넘기지 않는다', () async {
        final _Phone p = await killed(Duration.zero);
        expect(marchBooked(p), sameDay);
        await settled(p, sameDay);
      }, timeout: Timeout.none);
    });
  });

  test(
    '마지막 날 커밋(01-28 09:05)도 관찰 이틀을 채워 02-01 앞에 켤 수 있다 · 09:10 을 넘기면 커밋을 막는다',
    () async {
      final _Phone late = await wizard(kst(2027, 1, 27, 9, 30));
      await late.alarmsUntil(kst(2027, 1, 28, 9, 31));
      expect(
        (await late.commitHandover()).reasonCode,
        SimToAutoCodes.commitWindow,
      );

      final _Phone p = await wizard(kst(2027, 1, 27, 9, 0));
      await p.alarmsUntil(kst(2027, 1, 28, 9, 5));
      expect((await p.commitHandover()).reasonCode, isNull);
      await p.alarmsUntil(kst(2027, 1, 29, 16, 0));
      expect(p.kis.orderHits, isEmpty);
      expect((await p.promote()).reasonCode, isNull);
    },
    timeout: Timeout.none,
  );

  test('🔴 관찰 중 하루 꺼져도 무결일 이틀을 다시 채우면 실주문을 켤 수 있다(미결 500 ⓑ)', () async {
    final _Phone p = await wizard(kst(2027, 1, 26, 10, 30));
    await p.alarmsUntil(kst(2027, 1, 27, 17, 0));
    expect((await p.commitHandover()).reasonCode, isNull);
    await p.alarmsUntil(kst(2027, 1, 27, 21, 0));
    await p.offUntil(kst(2027, 1, 29, 6, 30));
    await p.alarmsUntil(kst(2027, 2, 1, 16, 0));
    // 서 있는 멈춤은 없고 풀린 재개 행만 남아 있다.
    expect(p.flags(), isEmpty);
    expect(p.count('trading_block'), 1);
    expect((await p.promote()).reasonCode, isNull);
  }, timeout: Timeout.none);

  group('🆕 R433 — 잠깐 끊겨도 그 달 주문이 말없이 빠지지 않고, 두 번 나가지도 않는다', () {
    bool within(_Phone p, DateTime a, DateTime b) =>
        !p.clock.now.isBefore(a) && p.clock.now.isBefore(b);
    Iterable<String> missed(_Phone p) => p
        .alerts(from: '2027-02-01')
        .where((String a) => a.endsWith(AlertCodes.plannedOrdersMissed));

    test('🔴 574 — 접수 직전 «주문 권한» 답을 한 번 못 받아도 넷이 다 나간다', () async {
      final _Phone p = await launched();
      await p.alarmsUntil(kst(2027, 2, 1, 9, 9));
      p.lease.script.addAll(<LeaseVerdict>[
        LeaseVerdict.valid, // 🆕 R471 회차 앞 확인
        LeaseVerdict.valid,
        LeaseVerdict.unknown,
      ]);
      await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
      expect(p.kis.booked, _firstBooked);
      expect(p.kis.orderHits, hasLength(4));
      expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
      expect(p.holdings(), p.kis.holdings);
      expect(missed(p), isEmpty);
    }, timeout: Timeout.none);

    test('🔴 574 — 두 번 다 못 받으면 그 주문은 빠지고, 빠졌다고 그날 한 번 말한다', () async {
      final _Phone p = await launched();
      await p.alarmsUntil(kst(2027, 2, 1, 9, 9));
      p.lease.script.addAll(<LeaseVerdict>[
        LeaseVerdict.valid, // 🆕 R471 회차 앞 확인
        LeaseVerdict.valid,
        LeaseVerdict.unknown,
        LeaseVerdict.unknown,
      ]);
      await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
      expect(p.kis.booked, _firstBooked.skip(1));
      expect(p.orders(), <String>[
        ..._ordersOf(_firstBooked.take(1), 'SKIPPED'),
        ..._ordersOf(_firstBooked.skip(1), 'FILLED'),
      ]);
      expect(missed(p), <String>[
        '2027-02-01 ${AlertCodes.plannedOrdersMissed}',
      ]);
    }, timeout: Timeout.none);

    test('🔴 574 — 하나도 못 나간 날은 «빠졌다»가 아니다: 다음 날 그날 금액으로 한 벌이 나간다', () async {
      final _Phone p = await launched();
      await p.alarmsUntil(kst(2027, 2, 1, 9, 9));
      p.lease
        ..script.addAll(<LeaseVerdict>[
          LeaseVerdict.valid, // 🆕 R471 회차 앞 확인
          LeaseVerdict.valid,
        ])
        ..verdict = LeaseVerdict.unknown;
      await p.alarmsUntil(kst(2027, 2, 1, 9, 11));
      p.lease.verdict = LeaseVerdict.valid;
      await p.alarmsUntil(kst(2027, 2, 1, 21, 0));
      expect(p.orders(), <String>[
        ..._ordersOf(_firstBooked.take(1), 'SKIPPED'),
        ..._ordersOf(_firstBooked.skip(1), 'REJECTED'),
      ]);
      await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
      expect(p.kis.booked, _nextDayBooked);
      expect(p.holdings(), p.kis.holdings);
      expect(missed(p), isEmpty);
    }, timeout: Timeout.none);

    test(
      '🔴 575 ⓐ — 주문이 없는 ISA 잔고를 한 번 못 읽으면 아무것도 내지 않고 09:30 에 넷이 다 나간다',
      () async {
        final _Phone p = await launched();
        await p.alarmsUntil(kst(2027, 2, 1, 9, 9));
        // 재시도까지 모두 실패하는 한 번(처음 + 다시 셋) — 그 뒤는 멀쩡하다.
        int left = 4;
        p.kis.down = (_KisAccount a, String path) =>
            a.name == 'isa' && path == _Kis.balancePath && left-- > 0;
        await p.alarmsUntil(kst(2027, 2, 1, 9, 11));
        expect(p.kis.orderHits, isEmpty);
        expect(p.orders(), isEmpty);
        expect(
          p.alerts(),
          contains('2027-02-01 ${AlertCodes.staleOrdersHeld}'),
        );
        await p.alarmsUntil(kst(2027, 2, 1, 9, 31));
        expect(p.kis.booked, _firstBooked);
        await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
        expect(p.kis.booked, _firstBooked);
        expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
        expect(p.holdings(), p.kis.holdings);
        expect(p.flags(), isEmpty);
      },
      timeout: Timeout.none,
    );

    group('575 ⓑ — 이월하는 날이 막혀도 셋째 세션에 남은 몫이 나간다', () {
      /// 02-01 에 절반만 체결된 폰(02-02 09:09).
      Future<_Phone> half() async {
        final _Phone p = await launched();
        p.kis.cap = (_KisOrder o) => o.qty ~/ 2;
        await p.alarmsUntil(kst(2027, 2, 2, 9, 9));
        p.kis.cap = (_KisOrder o) => o.qty;
        return p;
      }

      List<String> on(_Phone p, String day) =>
          p.kis.booked.where((String b) => b.startsWith(day)).toList();

      void third(_Phone p) {
        expect(on(p, '2027-02-02'), isEmpty);
        expect(on(p, '2027-02-03'), hasLength(4));
        expect(p.kis.orderHits, hasLength(8));
        expect(p.holdings(), p.kis.holdings);
        expect(p.flags(), isEmpty);
        expect(missed(p), isEmpty);
      }

      test('🔴 «주문 권한»을 못 물어 전부 막힌 날', () async {
        final _Phone p = await half();
        p.lease
          ..script.add(LeaseVerdict.valid) // 🆕 R471 회차 앞 확인
          ..verdict = LeaseVerdict.unknown;
        await p.alarmsUntil(kst(2027, 2, 2, 9, 11));
        p.lease.verdict = LeaseVerdict.valid;
        await p.wake();
        await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
        third(p);
      }, timeout: Timeout.none);

      test('🔴 R471 — 첫 주문 앞에서 «주문 권한»을 못 물었으면 그날 안에 남은 몫이 한 번 나간다', () async {
        final _Phone p = await half();
        p.lease.verdict = LeaseVerdict.unknown;
        await p.alarmsUntil(kst(2027, 2, 2, 9, 11));
        expect(on(p, '2027-02-02'), isEmpty);
        p.lease.verdict = LeaseVerdict.valid;
        await p.wake();
        await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
        expect(on(p, '2027-02-02'), hasLength(4));
        expect(on(p, '2027-02-03'), isEmpty);
        expect(p.kis.orderHits, hasLength(8));
        expect(p.holdings(), p.kis.holdings);
        expect(p.flags(), isEmpty);
        expect(missed(p), isEmpty);
      }, timeout: Timeout.none);

      test('🔴 R471 — 이월하는 날 종일 «주문 권한»을 못 물어도 셋째 세션에 남은 몫이 나간다', () async {
        final _Phone p = await half();
        p.lease.verdict = LeaseVerdict.unknown;
        await p.alarmsUntil(kst(2027, 2, 2, 21, 0));
        p.lease.verdict = LeaseVerdict.valid;
        await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
        third(p);
      }, timeout: Timeout.none);

      test('🔴 다른 계좌(일반)를 아침 내내 못 읽은 날', () async {
        final _Phone p = await half();
        p.kis.down = (_KisAccount a, String _) =>
            a.name == 'general' &&
            within(p, kst(2027, 2, 2, 9, 0), kst(2027, 2, 2, 14, 0));
        await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
        third(p);
      }, timeout: Timeout.none);
    });

    test('🔴 582 ⓐ — 응답을 잃은 주문이 바로 체결돼도 그 자리의 대사가 거래를 멈추지 않는다', () async {
      final _Phone p = await launched();
      p.kis
        ..fillAfter = Duration.zero
        ..lost = (_KisAccount a, String symbol) =>
            a.name == 'general' && symbol == '0085P0' ? true : null;
      await p.alarmsUntil(kst(2027, 2, 1, 9, 11));
      expect(p.flags(), isEmpty);
      expect(p.recons().last, 'MATCHED');
      expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
      await p.alarmsUntil(kst(2027, 2, 3, 21, 0));
      expect(p.kis.orderHits, hasLength(4));
      expect(p.kis.booked, _firstBooked);
      expect(p.holdings(), p.kis.holdings);
      expect(
        p.alerts(),
        isNot(contains('2027-02-01 ${AlertCodes.reconMismatch}')),
      );
    }, timeout: Timeout.none);

    test('🔴 583 ⓐ — 토큰이 죽어 보내지 못한 날은 «증권사 거절»이 아니다: 다음 날 한 벌이 나간다', () async {
      final _Phone p = await launched();
      p.kis.tokenDead = () =>
          within(p, kst(2027, 2, 1, 9, 10), kst(2027, 2, 1, 9, 20));
      await p.alarmsUntil(kst(2027, 2, 1, 21, 0));
      expect(p.kis.booked, isEmpty);
      expect(p.orders(), _ordersOf(_firstBooked, 'REJECTED'));
      await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
      expect(p.kis.booked, _nextDayBooked);
      expect(p.holdings(), p.kis.holdings);
      expect(p.flags(), isEmpty);
    }, timeout: Timeout.none);

    group('🆕 R471(미결 640 ⓙ) — 증권사가 주문을 받지 않고 되돌려 보냈다', () {
      final DateTime from = kst(2027, 2, 1, 9, 10);
      final DateTime to = kst(2027, 2, 1, 9, 20);

      for (final (String what, String code, int sends)
          in <(String, String, int)>[
            ('유량 초과를 네 번 이어 받았다', 'EGW00215', 4),
            ('새 토큰도 무효라고 한다', 'EGW00123', 2),
          ]) {
        test('🔴 $what → 그날은 알리고, 다음 거래일에 그날 금액으로 딱 한 벌이 나간다', () async {
          final _Phone p = await launched();
          p.kis.turnAway = (_, _) => within(p, from, to) ? code : null;
          await p.alarmsUntil(kst(2027, 2, 1, 21, 0));
          expect(p.kis.booked, isEmpty);
          expect(p.kis.orderHits, hasLength(4 * sends));
          expect(p.orders(), _ordersOf(_firstBooked, 'REJECTED'));
          expect(
            p.alerts(),
            contains('2027-02-01 ${AlertCodes.orderRejected}'),
          );
          await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
          expect(p.kis.booked, _nextDayBooked);
          expect(p.kis.orderHits, hasLength(4 * sends + 4));
          expect(p.holdings(), p.kis.holdings);
          expect(p.recons(), everyElement('MATCHED'));
          expect(p.flags(), isEmpty);
          expect(missed(p), isEmpty);
        }, timeout: Timeout.none);
      }

      test('🔴 절반만 체결된 다음 날이 유량 초과로 막혀도 셋째 세션에 남은 몫이 나간다', () async {
        final _Phone p = await launched();
        p.kis.cap = (_KisOrder o) => o.qty ~/ 2;
        await p.alarmsUntil(kst(2027, 2, 2, 9, 9));
        p.kis
          ..cap = ((_KisOrder o) => o.qty)
          ..turnAway = (_, _) =>
              within(p, kst(2027, 2, 2, 9, 10), kst(2027, 2, 2, 9, 20))
              ? 'EGW00215'
              : null;
        await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
        List<String> on(String day) =>
            p.kis.booked.where((String b) => b.startsWith(day)).toList();
        expect(on('2027-02-02'), isEmpty);
        expect(on('2027-02-03'), hasLength(4));
        expect(p.kis.booked, hasLength(8));
        expect(p.holdings(), p.kis.holdings);
        expect(p.flags(), isEmpty);
        expect(missed(p), isEmpty);
      }, timeout: Timeout.none);

      test('🔴 유량 초과 뒤에 답을 잃으면 «모름»이다 — 접수됐으면 잇고, 그달에 다시 내지 않는다', () async {
        final _Phone p = await launched();
        await p.alarmsUntil(kst(2027, 2, 1, 9, 9));
        // 첫 주문: 유량 초과 두 번 → 셋째에 접수됐는데 답을 잃는다.
        int asked = 0;
        String? first;
        p.kis
          ..turnAway = (_KisAccount a, String symbol) {
            first ??= symbol;
            return symbol == first && ++asked <= 2 ? 'EGW00215' : null;
          }
          ..lost = (_KisAccount a, String symbol) =>
              symbol == first && asked == 3 ? true : null;
        await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
        expect(p.kis.booked, _firstBooked);
        expect(p.kis.orderHits, hasLength(6));
        expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
        expect(p.holdings(), p.kis.holdings);
      }, timeout: Timeout.none);

      // 둘째 문 — 우리 기록(설계 04 §3-3)이 틀려 증권사가 «유량 초과»라고 답하고도 주문을 받았다면: 다음 날 아침 대사가 먼저 멈춘다.
      test('🔴 «유량 초과»라고 답하고도 실제로는 받았다면 — 대사가 먼저 멈춰 두 번 사지 않는다', () async {
        final _Phone p = await launched();
        final Set<String> taken = <String>{};
        p.kis.turnAway = (_KisAccount a, String symbol) {
          if (!within(p, from, to)) return null;
          if (!taken.add('${a.cano} $symbol')) return 'EGW00215';
          a.orders.add(
            _KisOrder(
              at: p.clock.now,
              odno: '9${a.cano}${a.orders.length}',
              symbol: symbol,
              buy: true,
              qty: 1,
              price: 10000,
            ),
          );
          return 'EGW00215';
        };
        await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
        expect(p.kis.booked, hasLength(4), reason: '몰래 받은 넷뿐');
        expect(p.kis.booked, everyElement(startsWith('2027-02-01')));
        expect(p.recons(), contains('BLOCKED'));
        expect(p.flags(), isNotEmpty);
      }, timeout: Timeout.none);
    });
  });

  test(
    '🔴 R465(L1-01) — 앱이 새로 뜬 첫 깨어남이 첫 주문 회차여도, 도중에 누른 킬스위치가 나머지 주문을 막는다',
    () async {
      final _Phone before = await launched();
      await before.alarmsUntil(kst(2027, 2, 1, 9, 9));
      // 새 프로세스 — 화면 상태가 아직 없다 · 첫 깨어남 = 09:10 주문 회차.
      final _Phone p = _Phone(
        ops,
        human,
        kst(2027, 2, 1, 9, 10),
        ledger: before.seal(),
      );
      await p.registerLiveKeys();
      expect(p.rt.view.value, isNull);

      late final Future<void> first;
      // 앱의 호스트처럼 깨어남을 한 줄로 세운다(누른 뒤의 깨어남 = 이 회차가 끝난 뒤).
      p.rt.attachWake(() => p._pending = first.then((_) => p.wake()));
      Object? pressed;
      p.kis.lost = (_KisAccount a, String symbol) {
        if (pressed != null) return null;
        pressed = '누르는 중';
        unawaited(() async {
          try {
            pressed = (await OperatorCommandApi(
              p.rt,
            ).activateKillSwitch()).state;
          } on Object catch (e) {
            pressed = e;
          }
        }());
        return null;
      };
      first = p.wake();
      await first;
      await p._pending;

      expect(pressed, CommandState.executed);
      expect(p.killed, isTrue);
      expect(p.kis.orderHits, hasLength(1));
      await p.alarmsUntil(kst(2027, 2, 3, 16, 0));
      expect(p.kis.orderHits, hasLength(1), reason: '다음 날도 내지 않는다');
      expect(p.holdings(), p.kis.holdings);
    },
    timeout: Timeout.none,
  );

  group('🆕 R458 — 주문 앞 명령 확인에서 «주문 권한»을 모를 때(미결 643 · 644 ⓑ)', () {
    /// 진짜 명령 소비를 끼운 첫 주문날 09:09 의 폰.
    Future<_Phone> morning() async {
      final _Phone p = await launched();
      p.attachViewer();
      await p.alarmsUntil(kst(2027, 2, 1, 9, 9));
      return p;
    }

    /// 지금부터 [until] 까지 서버가 답하지 않는다.
    Future<void> silent(_Phone p, DateTime until) async {
      p.lease.verdict = LeaseVerdict.unknown;
      await p.alarmsUntil(until);
      p.lease.verdict = LeaseVerdict.valid;
    }

    test('🔴 643 — 09:10 첫 답 하나를 놓쳐도 뷰어 킬스위치가 주문보다 먼저 닿는다', () async {
      final _Phone p = await morning();
      p.pressKillSwitch();
      p.lease.script.add(LeaseVerdict.unknown);
      await p.alarmsUntil(kst(2027, 2, 1, 21, 0));
      expect(p.kis.orderHits, isEmpty);
      expect(p.killed, isTrue);
    }, timeout: Timeout.none);

    test('🔴 644 ⓑ — 09:10 에 2분 끊겨도 09:30 에 넷이 다 나간다 · 다음 날까지 한 벌', () async {
      final _Phone p = await morning();
      await silent(p, kst(2027, 2, 1, 9, 12));
      expect(p.kis.orderHits, isEmpty);
      expect(p.orders(), isEmpty);
      await p.alarmsUntil(kst(2027, 2, 1, 9, 31));
      expect(p.kis.booked, _firstBooked);
      await p.alarmsUntil(kst(2027, 2, 3, 16, 0));
      expect(p.kis.orderHits, hasLength(4));
      expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
      expect(p.holdings(), p.kis.holdings);
      expect(p.recons(), everyElement('MATCHED'));
      expect(p.flags(), isEmpty);
      expect(
        p.journal(from: '2027-02-01')['02-01'],
        _tradingDay
            .replaceFirst('us_data+', 'monthly_rebalance+')
            .replaceFirst('kr_order+', 'kr_order! kr_order+'),
      );
    }, timeout: Timeout.none);

    test('🔴 644 ⓑ — 끊긴 사이에 누른 킬스위치는 다시 하는 09:30 주문보다 먼저 닿는다', () async {
      final _Phone p = await morning();
      await silent(p, kst(2027, 2, 1, 9, 12));
      p.pressKillSwitch();
      await p.alarmsUntil(kst(2027, 2, 1, 21, 0));
      expect(p.kis.orderHits, isEmpty);
      expect(p.killed, isTrue);
    }, timeout: Timeout.none);

    test('종일 끊긴 날 = 의도 0 · 다음 날 그날 금액으로 한 벌이 나간다', () async {
      final _Phone p = await morning();
      await silent(p, kst(2027, 2, 1, 21, 0));
      expect(p.kis.orderHits, isEmpty);
      expect(p.orders(), isEmpty);
      await p.alarmsUntil(kst(2027, 2, 3, 21, 0));
      expect(p.kis.booked, _nextDayBooked);
      expect(p.orders(), _ordersOf(_nextDayBooked, 'FILLED'));
      expect(p.holdings(), p.kis.holdings);
    }, timeout: Timeout.none);

    test('🔴 주문을 낸 뒤 오후에 끊겨도 마감 체결 확인 · 저녁 평가는 그대로 돈다', () async {
      final _Phone p = await morning();
      await p.alarmsUntil(kst(2027, 2, 1, 15, 30));
      expect(p.kis.booked, _firstBooked);
      await silent(p, kst(2027, 2, 1, 21, 0));
      expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
      expect(p.holdings(), p.kis.holdings);
      expect(p.journal(from: '2027-02-01')['02-01'], isNot(contains('!')));
    }, timeout: Timeout.none);

    // 🆕 R471(미결 651 ①) — 명령 확인은 됐는데 그 뒤 몇 초 사이에 끊긴 아침: 거부로 적지 않고 그날 다시 한다.
    test('🔴 651 ① — 명령 확인 뒤 첫 주문 앞에서 끊겨도 09:30 에 넷이 다 나간다 · 딱 한 벌', () async {
      final _Phone p = await morning();
      p.lease.script.add(LeaseVerdict.valid); // 명령 확인
      await silent(p, kst(2027, 2, 1, 9, 12));
      expect(p.kis.orderHits, isEmpty);
      expect(p.orders(), isEmpty);
      await p.alarmsUntil(kst(2027, 2, 1, 9, 31));
      expect(p.kis.booked, _firstBooked);
      await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
      expect(p.kis.booked, _firstBooked);
      expect(p.kis.orderHits, hasLength(4));
      expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
      expect(p.holdings(), p.kis.holdings);
      expect(p.recons(), everyElement('MATCHED'));
      expect(p.flags(), isEmpty);
      expect(
        p.journal(from: '2027-02-01')['02-01'],
        contains('kr_order! kr_order+'),
      );
      expect(
        p.alerts(from: '2027-02-01'),
        isNot(contains(endsWith(AlertCodes.plannedOrdersMissed))),
      );
    }, timeout: Timeout.none);

    test(
      '🔴 651 ① — 서버가 종일 끊기면 그날은 행을 남기지 않고, 다음 날 그날 금액으로 한 벌이 나간다',
      () async {
        final _Phone p = await morning();
        p.lease.script.add(LeaseVerdict.valid); // 명령 확인
        await silent(p, kst(2027, 2, 1, 21, 0));
        expect(p.kis.orderHits, isEmpty);
        expect(p.orders(), isEmpty);
        await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
        expect(p.kis.booked, _nextDayBooked);
        expect(p.holdings(), p.kis.holdings);
        expect(
          p.alerts(),
          isNot(contains(endsWith(AlertCodes.plannedOrdersMissed))),
        );
        expect(p.flags(), isEmpty);
      },
      timeout: Timeout.none,
    );

    // 남은 틈 — 회차 앞 확인과 첫 주문 사이(증권사 조회 몇 초)에 끊기면 그날은 막히고 다음 날이 맡는다.
    test('🔴 651 — 회차 앞 확인 뒤에 끊기면 넷이 다 막히고, 다음 날 그날 금액으로 한 벌이 나간다', () async {
      final _Phone p = await morning();
      p.lease.script.addAll(<LeaseVerdict>[
        LeaseVerdict.valid, // 명령 확인
        LeaseVerdict.valid, // 회차 앞 확인
      ]);
      await silent(p, kst(2027, 2, 1, 9, 12));
      expect(p.kis.orderHits, isEmpty);
      expect(p.orders(), _ordersOf(_firstBooked, 'REJECTED'));
      await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
      expect(p.kis.booked, _nextDayBooked);
      expect(p.holdings(), p.kis.holdings);
      expect(
        p.alerts(),
        isNot(contains(endsWith(AlertCodes.plannedOrdersMissed))),
      );
      expect(p.flags(), isEmpty);
    }, timeout: Timeout.none);

    test('🔴 651 ② — 첫 주문을 낸 뒤 끊기면 나머지 셋은 그날 «주문 거부»로 알리고 그달에서 빠진다', () async {
      final _Phone p = await morning();
      p.lease.script.addAll(<LeaseVerdict>[
        LeaseVerdict.valid, // 명령 확인
        LeaseVerdict.valid, // 🆕 R471 회차 앞 확인
        LeaseVerdict.valid, // 첫 주문 0단계
        LeaseVerdict.valid, // 첫 주문 접수 직전
      ]);
      await silent(p, kst(2027, 2, 1, 9, 12));
      expect(p.kis.booked, _firstBooked.take(1));
      await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
      expect(p.kis.booked, _firstBooked.take(1));
      expect(p.orders(), <String>[
        ..._ordersOf(_firstBooked.take(1), 'FILLED'),
        ..._ordersOf(_firstBooked.skip(1), 'REJECTED'),
      ]);
      expect(
        p.alerts(from: '2027-02-01'),
        allOf(
          contains('2027-02-01 ${AlertCodes.orderRejected}'),
          isNot(contains(endsWith(AlertCodes.plannedOrdersMissed))),
        ),
      );
    }, timeout: Timeout.none);

    test('🔴 «무효»(다른 기기가 쥠)는 서버의 답이다 — 다시 하지 않고 그날 거부로 남는다', () async {
      final _Phone p = await morning();
      p.lease.verdict = LeaseVerdict.invalid;
      await p.alarmsUntil(kst(2027, 2, 1, 15, 0));
      expect(p.kis.orderHits, isEmpty);
      expect(p.orders(), _ordersOf(_firstBooked, 'REJECTED'));
      expect(
        p.journal(from: '2027-02-01')['02-01'],
        isNot(contains('kr_order!')),
      );
    }, timeout: Timeout.none);
  });

  group('🔴 09:10 주문 회차가 실패하면 그날 안에 다시 한다(미결 576)', () {
    /// [day] 의 [from] ~ [to](KST 시 · 분) 사이에만 명령함을 읽지 못한다.
    bool Function(DateTime) downOn(
      (int, int) day,
      (int, int) from,
      (int, int) to,
    ) {
      final DateTime a = kst(2027, day.$1, day.$2, from.$1, from.$2);
      final DateTime b = kst(2027, day.$1, day.$2, to.$1, to.$2);
      return (DateTime t) => !t.isBefore(a) && t.isBefore(b);
    }

    test('첫 주문날 한 번 실패 → 09:30 에 넷이 다 나간다 · 다음 날까지 한 벌', () async {
      final _Phone p = await launched();
      p.commandsDown = downOn((2, 1), (9, 10), (9, 12));
      await p.alarmsUntil(kst(2027, 2, 1, 9, 29));
      expect(p.kis.orderHits, isEmpty);
      await p.alarmsUntil(kst(2027, 2, 1, 9, 31));
      expect(p.kis.booked, _firstBooked);
      expect(p.orders(), _ordersOf(_firstBooked, 'SUBMITTED'));

      await p.alarmsUntil(kst(2027, 2, 3, 16, 0));
      expect(p.kis.orderHits, hasLength(4));
      expect(p.kis.booked, _firstBooked);
      expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
      expect(p.holdings(), p.kis.holdings);
      expect(p.recons(), everyElement('MATCHED'));
      expect(p.flags(), isEmpty);
      expect(
        p.journal(from: '2027-02-01')['02-01'],
        _tradingDay
            .replaceFirst('us_data+', 'monthly_rebalance+')
            .replaceFirst('kr_order+', 'kr_order! kr_order+'),
      );
    }, timeout: Timeout.none);

    test('09:30 도 실패 → 10:30 에 나간다', () async {
      final _Phone p = await launched();
      p.commandsDown = downOn((2, 1), (9, 10), (9, 45));
      await p.alarmsUntil(kst(2027, 2, 1, 10, 29));
      expect(p.kis.orderHits, isEmpty);
      await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
      expect(p.kis.booked, _firstBooked);
      expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
    }, timeout: Timeout.none);

    test('종일 실패 = 두 번만 더 해 보고 그친다 → 다음 날 그날 금액으로 나간다', () async {
      final _Phone p = await launched();
      p.commandsDown = downOn((2, 1), (9, 10), (18, 0));
      await p.alarmsUntil(kst(2027, 2, 1, 15, 0));
      expect(
        p.journal(from: '2027-02-01')['02-01'],
        endsWith(' kr_order! kr_order! kr_order!'),
      );
      expect(p.orders(), isEmpty);
      await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
      expect(p.kis.booked, _nextDayBooked);
      expect(p.orders(), _ordersOf(_nextDayBooked, 'FILLED'));
    }, timeout: Timeout.none);

    test('🔴 다 내고 나서 «실패»로 남은 회차(실행 기록을 못 적음) — 다시 돌아도 두 번 내지 않는다', () async {
      final _Phone p = await launched();
      await p.alarmsUntil(kst(2027, 2, 1, 9, 9));
      p.live.execute(
        'CREATE TRIGGER no_success BEFORE INSERT ON job_run '
        "WHEN NEW.status <> 'FAILED' "
        "BEGIN SELECT RAISE(ABORT, 'disk'); END",
      );
      await p.alarmsUntil(kst(2027, 2, 1, 9, 11));
      expect(p.ran.last.run.status, JobStatus.failed);
      expect(p.kis.booked, _firstBooked);
      p.live.execute('DROP TRIGGER no_success');

      await p.alarmsUntil(kst(2027, 2, 1, 9, 31));
      expect(p.ran.last.job, 'kr_order');
      expect(p.ran.last.run.status, JobStatus.success);
      expect(p.kis.orderHits, hasLength(4));
      await p.alarmsUntil(kst(2027, 2, 3, 16, 0));
      expect(p.kis.orderHits, hasLength(4));
      expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
      expect(p.holdings(), p.kis.holdings);
      expect(p.flags(), isEmpty);
    }, timeout: Timeout.none);

    test('지켜보는 마지막 날 한 번 실패 → 그날도 센다(승격이 막히지 않는다)', () async {
      final _Phone p = await wizard(kst(2027, 1, 26, 10, 30));
      await p.alarmsUntil(kst(2027, 1, 27, 17, 0));
      expect((await p.commitHandover()).reasonCode, isNull);
      p.commandsDown = downOn((1, 29), (9, 10), (9, 12));
      await p.alarmsUntil(kst(2027, 1, 29, 21, 0));
      expect(p.kis.orderHits, isEmpty);
      expect((await p.promote()).reasonCode, isNull);
    }, timeout: Timeout.none);
  });

  group('🔴 09:10 에 계획을 못 세웠어도 그날 안에 다시 한다(미결 620)', () {
    /// 02-01 의 [from] ~ [to](KST 시 · 분) 사이에 세 계좌가 다 답하지 않는다 — 계획은 세 계좌 현금을 다 알아야 선다.
    void outage(_Phone p, (int, int) from, (int, int) to) {
      final DateTime a = kst(2027, 2, 1, from.$1, from.$2);
      final DateTime b = kst(2027, 2, 1, to.$1, to.$2);
      p.kis.down = (_, _) =>
          !p.clock.now.isBefore(a) && p.clock.now.isBefore(b);
    }

    /// 02-01 의 09:10 앞까지 — 계획은 08:00 에 한 번 실패한다.
    const String before =
        'daily_reconcile+ monthly_rebalance! seasonal_a+ '
        'monthly_rebalance! kr_order+';
    const String after =
        ' kr_order_close+ daily_data+ daily_signal+ equity_snapshot+';

    test('🔴 07:50 ~ 09:15 끊김 → 09:30 에 넷이 다 나간다 · 그 뒤로도 한 벌', () async {
      final _Phone p = await launched();
      outage(p, (7, 50), (9, 15));
      await p.alarmsUntil(kst(2027, 2, 1, 9, 29));
      expect(p.kis.orderHits, isEmpty);
      await p.alarmsUntil(kst(2027, 2, 1, 9, 31));
      expect(p.kis.booked, _firstBooked);
      expect(p.orders(), _ordersOf(_firstBooked, 'SUBMITTED'));
      expect(p.retry.alarms(p.clock.now), isEmpty);

      await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
      expect(p.kis.orderHits, hasLength(4));
      expect(p.kis.booked, _firstBooked);
      expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
      expect(p.holdings(), p.kis.holdings);
      expect(p.recons().last, 'MATCHED');
      expect(p.flags(), isEmpty);
      final Map<String, String> days = p.journal(from: '2027-02-01');
      expect(days['02-01'], '$before monthly_rebalance+ kr_order+$after');
      expect(days['02-02'], _tradingDay);
    }, timeout: Timeout.none);

    test('09:45 까지 끊김 → 10:30 에 나간다', () async {
      final _Phone p = await launched();
      outage(p, (7, 50), (9, 45));
      await p.alarmsUntil(kst(2027, 2, 1, 10, 29));
      expect(p.kis.orderHits, isEmpty);
      await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
      expect(p.kis.booked, _firstBooked);
      expect(p.kis.orderHits, hasLength(4));
      expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
    }, timeout: Timeout.none);

    test(
      '🔴 종일 끊김 = 계획만 두 번 더 해 보고 그친다(주문 회차는 다시 돌지 않는다) → 다음 날 한 벌',
      () async {
        final _Phone p = await launched();
        outage(p, (7, 50), (15, 0));
        await p.alarmsUntil(kst(2027, 2, 1, 21, 0));
        expect(p.kis.orderHits, isEmpty);
        expect(
          p.journal(from: '2027-02-01')['02-01'],
          '$before monthly_rebalance! monthly_rebalance!$after',
        );
        await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
        expect(p.kis.booked, _nextDayBooked);
        expect(p.orders(), _ordersOf(_nextDayBooked, 'FILLED'));
      },
      timeout: Timeout.none,
    );

    test('🔴 09:30 에 계획은 섰는데 주문 회차가 실패 → 10:30 에 나간다', () async {
      final _Phone p = await launched();
      outage(p, (7, 50), (9, 15));
      p.commandsDown = (DateTime t) =>
          !t.isBefore(kst(2027, 2, 1, 9, 30)) &&
          t.isBefore(kst(2027, 2, 1, 9, 40));
      await p.alarmsUntil(kst(2027, 2, 1, 10, 29));
      expect(
        p.journal(from: '2027-02-01')['02-01'],
        '$before monthly_rebalance+ kr_order!',
      );
      expect(p.kis.orderHits, isEmpty);
      await p.alarmsUntil(kst(2027, 2, 2, 16, 0));
      expect(p.kis.booked, _firstBooked);
      expect(p.kis.orderHits, hasLength(4));
      expect(p.orders(), _ordersOf(_firstBooked, 'FILLED'));
    }, timeout: Timeout.none);

    test('🔴 그 사이 킬스위치를 누르면 다시 도는 회차도 내지 않는다', () async {
      final _Phone p = await launched();
      outage(p, (7, 50), (9, 15));
      await p.alarmsUntil(kst(2027, 2, 1, 9, 20));
      final CommandReceipt on = await OperatorCommandApi(p.rt)
          .activateKillSwitch();
      expect(on.state, CommandState.executed, reason: on.stateLabel);
      await p._pending;
      await p.alarmsUntil(kst(2027, 2, 3, 16, 0));
      expect(p.kis.orderHits, isEmpty);
    }, timeout: Timeout.none);

    /// 2월 내내 시세가 비어 02-26 에야 낸 연금 주식 6주가 실효된 폰(03-02 의 이월 몫) — 3월 계획은 그날 09:20 뒤에야 설 수 있다.
    Future<_Phone> carrying() async {
      final _Phone p = await launched();
      p.market.hole['133690'] = ('2027-02-01', '2027-02-26');
      p.kis.cap = (_KisOrder o) => o.symbol == '133690' ? 0 : o.qty;
      await p.alarmsUntil(kst(2027, 2, 26, 21, 0));
      p.kis.cap = (_KisOrder o) => o.qty;
      p.market.usLate = ('2027-02-26', kst(2027, 3, 2, 9, 20));
      return p;
    }

    List<String> marchOf(_Phone p) =>
        p.kis.booked.where((String b) => b.compareTo('2027-03') >= 0).toList();

    void thirteen(_Phone p) {
      expect(p.holdings(), <String, int>{
        'general 0085P0': 630,
        'general 411060': 32,
        'pension 411060': 20,
        'pension 133690': 13, // 계획이 08:00 에 섰을 때와 같다(이월 몫 6 + 나머지 7)
      });
      expect(p.holdings(), p.kis.holdings);
      expect(p.recons().last, 'MATCHED');
      expect(p.flags(), isEmpty);
    }

    test(
      '🔴 09:10 에 이월 주문이 나간 날에는 뒤늦게 계획을 세우지 않는다(그 몫을 또 산다) → 다음 날 세운다',
      () async {
        final _Phone p = await carrying();
        await p.alarmsUntil(kst(2027, 3, 2, 21, 0));
        expect(marchOf(p), <String>['2027-03-02 pension 133690 BUY 6 163295']);
        await p.alarmsUntil(kst(2027, 3, 5, 21, 0));
        expect(marchOf(p), <String>[
          '2027-03-02 pension 133690 BUY 6 163295',
          '2027-03-03 general 0085P0 BUY 1 10810',
          '2027-03-03 pension 133690 BUY 7 162215',
          '2027-03-03 pension 411060 BUY 10 27030',
        ]);
        thirteen(p);
      },
      timeout: Timeout.none,
    );

    test('이월 주문이 그새 다 체결돼 장부에 적혔으면 09:30 에 나머지만 산다', () async {
      final _Phone p = await carrying();
      p.kis.fillAfter = Duration.zero;
      await p.alarmsUntil(kst(2027, 3, 5, 21, 0));
      expect(marchOf(p), <String>[
        '2027-03-02 general 0085P0 BUY 1 10880',
        '2027-03-02 pension 133690 BUY 6 163295',
        '2027-03-02 pension 133690 BUY 7 163295',
        '2027-03-02 pension 411060 BUY 10 27215',
      ]);
      thirteen(p);
    }, timeout: Timeout.none);

    test('🔴 계획이 08:00 에 선 날 · 낼 것이 없는 날 = 깨어남이 하나도 늘지 않는다', () async {
      final _Phone p = await launched();
      final List<AlarmItem> extra = <AlarmItem>[];
      for (int day = 1; day <= 3; day++) {
        for (final (int, int) at in <(int, int)>[(8, 1), (9, 11), (15, 46)]) {
          await p.alarmsUntil(kst(2027, 2, day, at.$1, at.$2));
          extra.addAll(p.retry.alarms(p.clock.now));
        }
      }
      expect(extra, isEmpty);
      final Map<String, String> days = p.journal(from: '2027-02-01');
      expect(
        days['02-01'],
        _tradingDay.replaceFirst('us_data+', 'monthly_rebalance+'),
      );
      expect(days['02-02'], _tradingDay);
    }, timeout: Timeout.none);
  });
}
