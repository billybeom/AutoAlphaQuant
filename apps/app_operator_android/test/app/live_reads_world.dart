// 실전 장부 세상(설계 13 §8 R418) — `live_reads_sweep_test` 의 장부를 만드는 받침.
//
// 모의 개시 12-23 → 체험 다섯 → 승인 01-22 → 실전 확정 01-27 → 관찰 → 승격 → 02-01 첫 주문 → 03-02 월말 계획까지 앱의 진짜 엔진으로
// 돌린다. 꼴은 `test/engine/live_first_month_test.dart`(R396)에서 가져왔다 — 고장 · 셈 확인은 그 시험의 몫이고 여기는 장부만 만든다.
//
// 가짜 = 시계 · 시세(날짜로만 정해지는 연습 값) · 원격 리스 · 바깥 감시 · KIS 서버(계좌 셋). 바깥 망 0 · 진짜 키 0.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;

import 'package:app_operator_android/app/operator_archive.dart';
import 'package:app_operator_android/app/operator_command_api.dart';
import 'package:app_operator_android/app/operator_golden.dart'
    show OperatorGolden;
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
import 'package:app_operator_android/engine/operator_engine.dart';
import 'package:app_operator_android/engine/seed_loader.dart';
import 'package:app_operator_android/platform/engine_host.dart'
    show alarmPlanFor;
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
        DeviceRiskFacts,
        ExchangeCalendar,
        LeaseGate,
        LeaseVerdict,
        LiveObservationConfig,
        Market,
        OperationsConfig,
        PriceAdjust,
        QuoteBar,
        QuoteFetch,
        QuoteKind,
        SecretId,
        TrustedClock,
        frozenExchangeCalendar,
        kReconRecheckDelay,
        p0sRegimeConfigHash;
import 'package:core_engine/testing.dart'
    show FakeWatchdogRemote, MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        DailySignalJob,
        FredClient,
        GithubArchiveRemote,
        GithubArchiveRepoFile,
        OfrClient,
        P0sHumanDecision,
        ReadModelPusher,
        RecordedLeaseGate,
        SqliteCredentialRegistry,
        SqliteOnboardingProgressStore,
        SupabaseAuth,
        SupabaseDeviceLedger,
        kLeaseSyncTarget;
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart'
    show JobBody, JobCalendars, JobOccurrence, JobRun;

import '../engine/support.dart';
import 'handover_screen.dart';

const String _dev = '3f2b8c1e-9a4d-4b6f-8e2a-1c5d7f9b0a3e';

/// 기기 시계 = 서버 시각(시각 확인이 된 폰).
class _Trusted implements TrustedClock {
  _Trusted(this.clock);
  final Clock clock;
  @override
  DateTime? trustedNowUtc() => clock.nowUtc();
}

/// 운영 권한 = 유효 · 방금 확인됨(원격 리스 실물 자리).
class _Lease implements LeaseGate, RecordedLeaseGate {
  const _Lease();
  @override
  Future<LeaseVerdict> check() async => LeaseVerdict.valid;
  @override
  LeaseVerdict recorded() => LeaseVerdict.valid;
}

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);
DateTime _day(String iso) => DateTime.parse('${iso}T00:00:00Z');
DateTime _kstOf(DateTime utc) => utc.add(const Duration(hours: 9));

Iterable<DateTime> _days(DateTime from, DateTime to) =>
    Iterable<DateTime>.generate(
      to.isBefore(from) ? 0 : to.difference(from).inDays + 1,
      (int i) => from.add(Duration(days: i)),
    );

/// 시드 끝(금) — 연습 시세의 기준일.
const String _anchor = '2026-08-14';

/// 시험 장부에 남기는 가장 옛 시세 날.
const String _keepFrom = '2014-01-01';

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
        .map((DateTime d) => barOf(_iso(d)))
        .toList();
    return QuoteFetch(
      bars: bars,
      pageBodies: <String>['$symbol $from $to ${bars.length}'],
      attempts: 1,
    );
  }

  Future<KisPrice> price(String code) async {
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
  int done = 0;
}

/// 가짜 KIS 계좌 하나 — 제 앱키 · 제 번호.
class _KisAccount {
  _KisAccount(this.set, this.appKey, this.cano, this.product, this.cash);

  final KisKeySet set;
  final String appKey, cano, product;

  /// 남은 예수금(D+2 정산).
  int cash;
  final Map<String, int> holdings = <String, int>{};
  final List<_KisOrder> orders = <_KisOrder>[];
}

/// 가짜 KIS 실전 서버 — 계좌 셋 · 주문은 5분 뒤 지정가에 전량 체결.
class _Kis {
  _Kis(this.clock);

  final FakeClock clock;

  /// 실전 시작금 2천만 원 — 비율은 모의(일반 38% · 연금 42% · ISA 20%)와 같다.
  final List<_KisAccount> accounts = <_KisAccount>[
    _KisAccount(
      KisKeySet.live,
      'PSTESTAPPKEY0000000000001',
      '87654321',
      '01',
      7600000,
    ),
    _KisAccount(
      KisKeySet.pension,
      'PSTESTAPPKEY0000000000002',
      '65432109',
      '22',
      8400000,
    ),
    _KisAccount(
      KisKeySet.isa,
      'PSTESTAPPKEY0000000000003',
      '76543210',
      '01',
      4000000,
    ),
  ];

  int _odno = 0;

  void _settle() {
    for (final _KisAccount a in accounts) {
      for (final _KisOrder o in a.orders.where(
        (_KisOrder o) =>
            o.done == 0 &&
            !clock.now.isBefore(o.at.add(const Duration(minutes: 5))),
      )) {
        o.done = o.qty;
        final int n = o.buy ? o.done : -o.done;
        a.cash -= n * o.price;
        a.holdings[o.symbol] = (a.holdings[o.symbol] ?? 0) + n;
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

  late final http.Client net = MockClient((http.Request r) async {
    _settle();
    final Map<String, Object?> body = r.method == 'POST'
        ? jsonDecode(r.body) as Map<String, Object?>
        : const <String, Object?>{};
    String? field(String k) => r.url.queryParameters[k] ?? body[k] as String?;
    final String appKey = (r.headers['appkey'] ?? body['appkey'])! as String;
    if (r.url.path == '/oauth2/tokenP') {
      return _json(<String, Object>{
        'access_token': 'FAKE-$appKey',
        'token_type': 'Bearer',
        'expires_in': 86400,
      });
    }
    // 앱키 · 계좌번호가 한 계좌의 것이 아니면 거절한다(실제 서버와 같다).
    final _KisAccount? a = accounts
        .where(
          (_KisAccount a) =>
              a.appKey == appKey &&
              a.cano == field('CANO') &&
              a.product == field('ACNT_PRDT_CD'),
        )
        .firstOrNull;
    switch ((a, r.url.path, r.headers['tr_id'])) {
      case (
        final _KisAccount a,
        '/uapi/domestic-stock/v1/trading/order-cash',
        'TTTC0012U' || 'TTTC0011U',
      ):
        final _KisOrder order = _KisOrder(
          at: clock.now,
          odno: '${++_odno}'.padLeft(10, '0'),
          symbol: field('PDNO')!,
          buy: r.headers['tr_id'] == 'TTTC0012U',
          qty: int.parse(field('ORD_QTY')!),
          price: int.parse(field('ORD_UNPR')!),
        );
        a.orders.add(order);
        return _json(<String, Object>{
          'rt_cd': '0',
          'output': <String, String>{'ODNO': order.odno},
        });
      case (
        final _KisAccount a,
        '/uapi/domestic-stock/v1/trading/inquire-daily-ccld',
        'TTTC0081R',
      ):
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
      case (
        final _KisAccount a,
        '/uapi/domestic-stock/v1/trading/inquire-balance',
        'TTTC8434R',
      ):
        return _json(<String, Object>{
          'rt_cd': '0',
          'output1': <Object>[
            for (final MapEntry<String, int> h in a.holdings.entries)
              <String, String>{'pdno': h.key, 'hldg_qty': '${h.value}'},
          ],
          'output2': <Object>[
            <String, String>{
              'prvs_rcdl_excc_amt': '${a.cash}',
              'dnca_tot_amt': '${a.cash}',
            },
          ],
        });
      default:
        return _json(<String, Object>{
          'rt_cd': '1',
          'msg_cd': 'REFUSED',
          'msg1': '가짜 KIS 거절',
        });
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

/// 운영 폰 하나 — 원장 · 엔진 · 알람 · 위저드 · 승격을 앱과 같은 부품으로 잇는다.
class SweepPhone {
  /// [ledger] = 이미 있는 원장 폴더(베낀 것) · 없으면 새 폴더.
  SweepPhone(
    this.operations,
    this.human,
    DateTime start, {
    Directory? ledger,
    ReadModelPusher? pusher,
  }) : clock = FakeClock(start),
       dir = ledger ?? tempLedgerDir() {
    files = openFiles(dir, clock);
    final _Trusted trusted = _Trusted(clock);
    _market = _Market(clock);
    _kis = _Kis(clock);
    _sessions = KisSessions(
      vault: vault,
      http: _kis.net,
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
      kisHttp: _kis.net,
      watchdogRemote: FakeWatchdogRemote(),
      biometricSign: (_) async => BiometricOutcome.ok,
      deviceProbe: () async => DeviceRiskFacts(
        measuredAtUtc: clock.nowUtc(),
        storageFreeBytes: 64000000000,
      ),
      golden: OperatorGolden(
        rootBundle.loadString,
        clock: clock,
        appBuild: () async => '0.1.0+1',
        isolate: false,
      ),
      liveObservation: LiveObservationConfig(requiredTradingDays: 2),
      operations: operations,
      leaseRemote: (Database _) => _lease,
      githubArchiveRepo: GithubArchiveRepoFile(
        '${tempLedgerDir().path}/repo.json',
      ),
      readModelPusher: pusher,
      deviceLedger: SupabaseDeviceLedger(
        _kis.net,
        vault,
        SupabaseAuth(_kis.net, vault, clock: clock),
      ),
    );
    _engine = OperatorEngine(
      openFiles: () => rt.files,
      calendars: _cals,
      heartbeat: RecordingHeartbeat(),
      clock: clock,
      bootInputs: BootInputs(
        trusted: trusted,
        deviceId: _dev,
        liveKeysVerified: registryLiveKeysVerified,
        leaseRemote: (Database _) => _lease,
      ),
      operations: operations,
      runners: (JobContext c) => <String, JobRunner>{
        ...composeJobRunners(c, parts: _parts()),
        'daily_signal': (JobOccurrence o) => _signal(c, o),
      },
      seed: () => loadSeedAssets(rootBundle),
    );
    rt.attachWake(() => _pending = wake());
  }

  final OperationsConfig operations;
  final P0sHumanDecision human;
  final FakeClock clock;
  final Directory dir;
  final MemorySecretVault vault = MemorySecretVault();
  final _Lease _lease = const _Lease();
  late final LedgerFiles files;
  late final _Market _market;
  late final _Kis _kis;
  late final KisSessions _sessions;

  /// 화면이 읽는 실행 묶음.
  late final OperatorRuntime rt;
  late final OperatorEngine _engine;
  final JobCalendars _cals = calendars();
  Future<void>? _pending;
  bool _closed = false;

  /// 원장을 닫는다.
  void close() {
    if (_closed) return;
    _closed = true;
    files.close();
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

  JobParts _parts() => JobParts(
    quoteFeed: (RunMode m) async => _market,
    priceFetch: (RunMode m) async => _market.price,
    fred: FredClient(_market.net, sleep: (Duration _) async {}),
    ofr: OfrClient(_market.net, sleep: (Duration _) async {}),
    regimeConfigHash: p0sRegimeConfigHash(),
    liveAccountBroker: (String alias) async => KisOrderBroker(
      await _sessions.liveAccountClient(alias),
      now: clock.nowUtc,
    ),
  );

  /// 하루 신호의 빠른 판(R413 꼴) — 진짜는 날마다 1985년부터 다시 세어 1초가 넘는다. 첫 신호만 진짜로 세고 뒤 날은 마지막 행을 새 날짜로
  /// 잇는다(🔵 월말 계획은 제 안에서 그 달 국면을 진짜로 센다).
  Future<JobRun<Object?>> _signal(
    JobContext c,
    JobOccurrence o,
  ) => runOccurrence<Object?>(c, o, (TradeDate day) async {
    final Object? last = c.db
        .select(
          "SELECT MAX(trade_date) AS d FROM regime_score_daily WHERE status = 'OK'",
        )
        .single['d'];
    if (last == null || (last as String).compareTo('2026-12-01') < 0) {
      // 시세 41년을 다 세면 한 번에 3초가 넘는다 — 시험 장부는 최근만 남긴다.
      c.db
        ..execute("DELETE FROM daily_prices WHERE trade_date < '$_keepFrom'")
        ..execute("DELETE FROM market_series WHERE obs_date < '$_keepFrom'");
      return JobBody<Object?>(
        await DailySignalJob(c.db, configHash: p0sRegimeConfigHash()).run(day),
      );
    }
    const String cols =
        'status, direction_score, trendiness_score, direction_state, bars_in_state, exposure, cat_trend, '
        'cat_breadth, cat_volatility, cat_credit, cat_macro, excluded_categories, config_hash, source';
    c.db.execute(
      'INSERT INTO regime_score_daily (trade_date, $cols) '
      'SELECT p.trade_date, ${cols.split(', ').map((String k) => 'r.$k').join(', ')} '
      'FROM daily_prices p JOIN regime_score_daily r ON r.trade_date = ? '
      "WHERE p.market = 'US' AND p.symbol = '^GSPC' AND p.trade_date > ?",
      <Object?>[last, last],
    );
    return const JobBody<Object?>(null);
  });

  /// 깨어남 하나(엔진 → 화면 되비침) — 재대사 앞 기다림(30초)은 가짜 시계만 돌린다.
  Future<void> wake() => runZoned(
    () async => rt.onWake(await _engine.wake()),
    zoneSpecification: ZoneSpecification(
      createTimer:
          (
            Zone self,
            ZoneDelegate parent,
            Zone zone,
            Duration d,
            void Function() f,
          ) {
            if (d != kReconRecheckDelay) return parent.createTimer(zone, d, f);
            clock.now = clock.now.add(d);
            return parent.createTimer(zone, Duration.zero, f);
          },
    ),
  );

  /// 앱이 거는 알람 차례 그대로 [end] 까지.
  Future<void> alarmsUntil(DateTime end) async {
    DateTime next() =>
        alarmPlanFor(nowUtc: clock.now, calendars: _cals).items.first.atUtc;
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
    for (final _KisAccount a in _kis.accounts) {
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
    clientOf: (KisCredentials c, KisTokenStore t) => _client(_kis.net, c, t),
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
          files
                  .liveIfExists()!
                  .select('SELECT handover_session_id FROM handover_session')
                  .single['handover_session_id']!
              as String,
    });
  }

  /// 운영 권한을 받은 폰으로 만든다(원격이 없어 앱이 적는 행을 그대로 적는다).
  void claimLease() {
    final String at = clock.now.toIso8601String();
    files.liveIfExists()!.execute(
      'INSERT INTO sync_state(target, status, operator_epoch, last_ok_at, updated_at) VALUES (?, ?, ?, ?, ?)',
      <Object?>[kLeaseSyncTarget, 'OK', 1, at, at],
    );
  }

  /// 앱이 깨어남 뒤에 하는 하루 보관(바깥 저장소 연결 없음 = 이 폰 안에만).
  Future<void> archive() => OperatorArchive(rt).runDaily();

  /// S05 «실제 주문 켜기».
  Future<ActionResult> promote() async {
    final ActionResult r = await OperatorLivePromotion(
      rt,
    ).run('AR-${clock.now.microsecondsSinceEpoch}', const <String, String>{});
    await _pending;
    return r;
  }

  /// 모의 키 — 온보딩에서 넣고 검증한 상태(가짜 값).
  Future<void> registerPaperKey() async {
    await storeKisCredentials(
      vault,
      KisKeySet.paper,
      KisCredentials(
        environment: KisEnvironment.mock,
        appKey: 'PSTESTAPPKEY0000000000009',
        appSecret: 'TESTSECRETVALUEabcdefghijklmnop50000009',
        accountNo: '50000009',
        productCode: '01',
      ),
    );
  }

  /// 모의 키 검증 기록(온보딩 단계).
  void recordPaperCheck() => SqliteOnboardingProgressStore(
    files.sim,
    clock: clock,
  ).record('o_02', StepState.verified);

  /// 🆕 R423 — 온보딩의 원격 사본 · 기록 저장소 연결 확인 기록(o_07 · o_08 · 토큰 만료 = 이 시험의 끝 뒤).
  void recordOutsideChecks() =>
      SqliteOnboardingProgressStore(files.sim, clock: clock)
        ..record('o_07', StepState.verified)
        ..record(
          'o_08',
          StepState.verified,
          verifiedUntil: DateTime.utc(2027, 12, 1),
        );

  /// 🆕 R423 — 이 폰에 저장된 원격 사본 · 기록 저장소 값(가짜 · 🔴 [archive] 뒤에 부른다 — 하루 보관이 바깥으로 나가지 않게).
  Future<void> storeOutside() async {
    for (final String id in <String>[
      'supabase.project_url',
      'supabase.publishable_key',
      'supabase.refresh_token',
    ]) {
      await vault.write(SecretId(id), 'TEST-$id');
    }
    await vault.write(GithubArchiveRemote.tokenId, 'TEST-TOKEN');
    await rt.githubArchiveRepo!.write('owner/records');
  }

  /// 지금 원장을 새 폴더에 그대로 베낀다(폰은 계속 돈다 · `-wal` 까지).
  Directory copyLedger() => copyLedgerDir(dir);
}

/// 원장 폴더를 새 폴더에 베낀다(`-shm` 은 새로 만들어진다).
Directory copyLedgerDir(Directory src) {
  final Directory copy = tempLedgerDir();
  for (final File f in src.listSync().whereType<File>()) {
    if (f.path.endsWith('-shm')) continue;
    f.copySync('${copy.path}/${f.uri.pathSegments.last}');
  }
  return copy;
}
