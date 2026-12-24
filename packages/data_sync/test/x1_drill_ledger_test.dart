// 🆕 R407(01 §8 미결 508) — 기기 이전 훈련용 시험 장부(PC 도구 `tool/x1_drill_ledger.dart`): 실 SQLite · 실 저장 · 실 진행기.
//
// 🔵 잡는 것: ① 온보딩만 끝낸 모의 원장 → 실전 원장(관찰 · 승인 판 = 모의 설정 · 보유 0 · 어제까지 스탬프) + 모의 CLOSE
//    ② 🔴 그 원장으로 X1 계획 이전이 끝까지 — 옛 폰 1~9 → 새 폰 받기 → 갭 재구성(보유 0 = 0) → 골든 → 게이트 = 관찰 중
//    ③ 거부 = 실전 파일 있음 · 모의 개시 없음(쓰기 0 · 실전 파일 0).
import 'dart:io';
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart'
    show FakeOrderBroker, MemorySecretVault;
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import '../tool/x1_drill_ledger.dart';

class _Clock implements Clock, TrustedClock {
  _Clock(this.at);
  DateTime at;
  @override
  DateTime nowUtc() => at;
  @override
  DateTime? trustedNowUtc() => at;
}

class _Remote implements ArchiveRemote {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  @override
  Future<Uint8List?> read(String path) async => files[path];
  @override
  Future<List<String>> list(String dir) async => <String>[
    for (final String p in files.keys)
      if (p.startsWith('$dir/') && !p.substring(dir.length + 1).contains('/'))
        p.substring(dir.length + 1),
  ];
  @override
  Future<void> commit(
    Map<String, Uint8List> add, {
    required String message,
  }) async => files.addAll(add);
}

class _Golden implements GoldenSelfTest {
  @override
  Future<bool> run() async => true;
}

const String _old = 'dev-old';
const String _new = 'dev-new';

/// 계좌 셋(위탁 · ISA · 연금저축).
const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: 'general',
  P0sStrategyIds.sleeveB: 'pension',
  P0sStrategyIds.sleeveC: 'general',
  P0sStrategyIds.pot: 'isa',
};

/// 한국 시각 → UTC.
DateTime _k(int y, int mo, int d, int h, [int m = 0]) =>
    DateTime.utc(y, mo, d, h, m).subtract(const Duration(hours: 9));

void main() {
  late Directory root;
  late Directory a;
  late _Clock clock;
  final ExchangeCalendar kr = frozenExchangeCalendar(Market.kr);

  setUp(() {
    root = Directory.systemTemp.createTempSync('aaq_drill_');
    a = Directory('${root.path}/a')..createSync();
    // 훈련 날(화) 09:50 — 같은 날 아침에 시험 앱 온보딩을 끝냈다.
    clock = _Clock(_k(2027, 1, 12, 9, 50));
  });
  tearDown(() => root.deleteSync(recursive: true));

  /// 폰에서 꺼낸 모의 원장 흉내(온보딩만 · 거래 0) → 설정 지문.
  String simLedger({bool open = true}) {
    final Database sim = openLocalLedger(a.path, RunMode.simInternal);
    try {
      final String hash = SqliteConfigVersionStore(sim, clock: clock).register(
        P0sOpsConfig.of(
          P0sHumanInputs(aSymbol: '229200', accountByStrategy: _accounts),
        ).content(),
      );
      final SqliteOnboardingStore s = SqliteOnboardingStore(sim, clock: clock);
      expect(s.selectOperatingMode(OperatingMode.autoTrade).ok, isTrue);
      if (!open) return hash;
      final r = s.declareSimOpening(
        SelfReportBalance(
          asOfTradeDate: const TradeDate('2027-01-12'),
          purpose: SelfReportPurpose.simOpening,
          sessionStartedAt: clock.nowUtc(),
          lines: const <SelfReportLine>[],
          cashKrw: Decimal.parse('10000000'),
          accountAlias: 'general',
          declaredComplete: true,
          context: const CommandContext(
            runMode: RunMode.simInternal,
            operatingMode: OperatingMode.autoTrade,
            leaseEpoch: 0,
            deviceId: _old,
          ),
        ),
        accountByStrategy: _accounts,
        configHash: hash,
      );
      expect(r.ok, isTrue);
      expect(
        s
            .dryRunStart(
              card: const TierBCard(
                b1R12mFloor: -0.15,
                b2DdFloor: -0.34,
                b3TuwMonths: 31,
              ),
            )
            .ok,
        isTrue,
      );
      return hash;
    } finally {
      sim.close();
    }
  }

  int count(Database db, String table) =>
      db.select('SELECT COUNT(*) AS n FROM $table').single['n'] as int;

  test('🔴 온보딩만 끝낸 모의 원장 → 실전 원장(관찰 · 승인 판 · 보유 0 · 어제까지 스탬프) + 모의 CLOSE', () {
    final String hash = simLedger();
    final X1DrillLedger r = buildX1DrillLedger(
      directory: a.path,
      nowUtc: clock.nowUtc(),
      deviceId: _old,
    );
    expect(r.configHash, hash);

    final Database live = openLocalLedger(a.path, RunMode.live);
    final Database sim = openLocalLedger(a.path, RunMode.simInternal);
    addTearDown(live.close);
    addTearDown(sim.close);
    final ModeRowFacts m = SqliteModeStore(
      live,
      LedgerFile.live,
      clock: clock,
    ).current()!;
    expect((m.runMode, m.execPolicy), (RunMode.live, ExecPolicy.dryRun));
    final OpsConfigRead cfg = currentP0sOpsConfig(live, RunMode.live);
    expect((cfg as OpsConfigReady).configHash, hash);
    expect(
      live.select(
        'SELECT approved FROM config_versions WHERE config_hash = ?',
        [hash],
      ).single['approved'],
      1,
    );
    expect((count(live, 'positions'), count(live, 'order_intents')), (0, 0));
    expect(
      live
          .select('SELECT MAX(authored_date) AS d FROM ledger_daily_hash')
          .single['d'],
      '2027-01-11',
    );
    expect(SqliteModeStore(sim, LedgerFile.sim, clock: clock).closed(), isTrue);
  });

  test(
    '🔴 그 원장으로 계획 이전이 끝까지 — 옛 폰 1~9 → 새 폰 받기 → 다시 계산 → 자가검사 → 관찰 중',
    () async {
      simLedger();
      buildX1DrillLedger(
        directory: a.path,
        nowUtc: clock.nowUtc(),
        deviceId: _old,
      );
      final Database live = openLocalLedger(a.path, RunMode.live);
      addTearDown(live.close);
      // 폰에서 실전 원장으로 처음 뜰 때 원격 리스가 적는 행(o_07 로그인 뒤 · 세대 1).
      live.execute(
        'INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) '
        "VALUES ('SUPABASE', NULL, 'OK', 1, 'u0')",
      );
      final Directory repo = Directory('${root.path}/repo')..createSync();
      LedgerArchiveWriter(
        live,
        root: repo.path,
        mode: RunMode.live,
        clock: clock,
        writerDeviceId: _old,
        operatorEpoch: 1,
      ).archiveStamped();
      final _Remote remote = _Remote();
      final MemorySecretVault vault = MemorySecretVault(const <String, String>{
        'github.archive_token': 'archive-token-not-in-ledger-89ab',
      });
      final SqliteX1PlanStepper old = SqliteX1PlanStepper(
        live,
        deviceId: _old,
        runMode: RunMode.live,
        trusted: clock,
        clock: clock,
        ports: X1PlanPorts(
          backupNow: () =>
              ArchiveRemoteSyncJob(
                live,
                clock: clock,
                root: repo.path,
                mode: RunMode.live,
                remote: remote,
                vault: vault,
                derivedResyncDailyCap: 1,
              ).backupNow(
                deviceId: _old,
                epoch: 1,
                lease: () async => LeaseVerdict.valid,
                backupUpload: true,
                dir: Directory('${root.path}/backup'),
                staging: Directory('${root.path}/staging'),
                scratch: Directory('${root.path}/scratch'),
              ),
          remote: remote,
          vault: vault,
          retire:
              ({
                required String deviceId,
                required int epoch,
                required String ticketNonceHash,
                required int ticketTtlMinutes,
              }) async => LeaseRpcResult.answered(
                code: null,
                epoch: 1,
                expiresAtUtc: _k(2027, 1, 12, 10, 30),
              ),
          stopService: () async {},
          ticketTtlMinutes: 30,
          random: Random(7),
        ),
        openThrough: PlanStep.ticketIssued,
      );
      clock.at = _k(2027, 1, 12, 10);
      final ({String? runId, String? code}) st = old.start(
        operatingMode: OperatingMode.autoTrade,
        decisionId: 'D03-drill',
      );
      expect(st.code, isNull);
      for (final PlanStep p in PlanStep.values) {
        expect(
          await old.step(st.runId!, p, operatingMode: OperatingMode.autoTrade),
          isNull,
          reason: p.wire,
        );
      }

      // 새 폰.
      clock.at = _k(2027, 1, 12, 10, 10);
      final Directory b = Directory('${root.path}/b')..createSync();
      final X1PlanReceiveResult got =
          await SqliteX1PlanReceiver(
            deviceId: _new,
            ledgerDir: b.path,
            inbox: Directory('${root.path}/inbox'),
            scratch: Directory('${root.path}/rscratch')..createSync(),
            trusted: clock,
            clock: clock,
            ports: X1PlanReceivePorts(
              remote: remote,
              registerDevice: ({required String deviceId}) async => null,
              claim:
                  ({
                    required String deviceId,
                    required String ticketNonce,
                  }) async => LeaseRpcResult.answered(
                    code: null,
                    epoch: 2,
                    expiresAtUtc: _k(2027, 1, 12, 10, 50),
                  ),
            ),
            beforeClaim: () {},
          ).receive(
            old.ticket!.toPayload(),
            operatingMode: OperatingMode.autoTrade,
          );
      expect(got.code, isNull);

      final Database moved = openLocalLedger(b.path, RunMode.live);
      addTearDown(moved.close);
      final OpsConfigReady cfg =
          currentP0sOpsConfig(moved, RunMode.live) as OpsConfigReady;
      final Map<String, FakeOrderBroker> brokers = <String, FakeOrderBroker>{
        for (final String alias in _accounts.values.toSet())
          alias: FakeOrderBroker(),
      };
      final GapRebuildReport gap =
          await SqliteGapRebuild(
            moved,
            deviceId: _new,
            trusted: clock,
            kr: kr,
            ledger: SqliteOrderLedger(
              moved,
              mode: RunMode.live,
              clock: clock,
              kr: kr,
            ),
          ).run(
            brokers: brokers,
            accountByStrategy: _accounts,
            configHash: cfg.configHash,
            operatingMode: SqliteModeStore(
              moved,
              LedgerFile.live,
              clock: clock,
            ).operatingMode()!,
            costs: cfg.config.fillCosts,
          );
      expect((gap.done, gap.rejectCode, gap.blocked), (true, null, false));
      final SqliteRecoveryGate gate = SqliteRecoveryGate(
        moved,
        deviceId: _new,
        trusted: clock,
        clock: clock,
        kr: kr,
      );
      expect((await gate.runGoldenSelfTest(_Golden())).passed, isTrue);
      final RecoveryGateView v = gate.view(
        config: MigrationObservationConfig(
          planTradingDays: 2,
          emergencyTradingDays: 5,
        ),
      );
      expect(v.holdCode, isNull);
      expect(v.gate!.code, MigrationGateCodes.observing);
    },
  );

  test('🔴 거부 = 모의 투자를 시작하지 않음(실전 파일 0) · 실전 파일 있음(두 파일 다 그대로)', () {
    void build() => buildX1DrillLedger(
      directory: a.path,
      nowUtc: clock.nowUtc(),
      deviceId: _old,
    );
    Matcher refused(String why) => throwsA(
      isA<StateError>().having(
        (StateError e) => e.message,
        '까닭',
        contains(why),
      ),
    );
    final File live = File('${a.path}/${LedgerFile.live.fileName}');
    simLedger(open: false);
    expect(build, refused('모의 투자를 시작한'));
    expect(live.existsSync(), isFalse);

    File('${a.path}/${LedgerFile.sim.fileName}').deleteSync();
    simLedger();
    live.writeAsStringSync('있던 원장');
    expect(build, refused('실전 원장이 이미 있다'));
    expect(live.readAsStringSync(), '있던 원장');
    final Database sim = openLocalLedger(a.path, RunMode.simInternal);
    addTearDown(sim.close);
    expect(count(sim, 'rule_change_request'), 0);
    expect(
      SqliteModeStore(sim, LedgerFile.sim, clock: clock).closed(),
      isFalse,
    );
  });
}
