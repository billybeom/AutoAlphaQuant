// 🆕 R407(01 §8 미결 508 · 설계 10_리뷰 2026-12-24_기기이전_훈련_차례) — 기기 이전 훈련용 시험 장부(PC 에서만).
//
// 훈련 = 운영 폰이 아닌 폰 두 대 · 시험 앱(debug · 다른 앱 id). X1 은 실전 원장만 옮기므로, 온보딩을 마친 시험 앱의 모의 원장을
// PC 로 꺼내 실전 원장을 붙인다. 앱 안에는 이 길이 없다(운영 앱 = 폴더에 손댈 수 없다).
//
// 쓰는 법(packages/data_sync 에서): dart run tool/x1_drill_ledger.dart <원장 폴더> <기기 id>
//
// 🔴 쓰기 = 운영과 같은 저장(규칙 변경 승인 → 전환 세션 → 실전 개시 커밋 → 모의 CLOSE → 날 스탬프) — 시각만 지난날로 넣는다
//    (승인 냉각 30일 · 전환 대기 24시간 · 어제까지 스탬프).
// 🔴 실전 = 관찰(DRY_RUN) · 보유 0 · 주문 0 · 입금 = 지어낸 훈련 금액(대사는 현금을 견주지 않는다).
// 🔴 폴더에 실전 원장이 있으면 거부(덮지 않는다) · 체험 · 자가검사 · 실전 키 판정은 훈련용으로 통과시킨다 — 실제 전환에 쓰지 않는다.

import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart' show Database;

/// 계좌마다 지어낸 훈련 입금(원).
const int kDrillOpeningCashKrw = 1000000;

class _At implements Clock, TrustedClock {
  _At(this.at);
  DateTime at;
  @override
  DateTime nowUtc() => at;
  @override
  DateTime? trustedNowUtc() => at;
}

/// 만든 장부.
class X1DrillLedger {
  const X1DrillLedger._({required this.configHash, required this.committedAt});

  /// 승인 · 개시한 설정 지문(= 모의 원장의 지금 설정).
  final String configHash;

  /// 실전 개시 시각(지난날).
  final DateTime committedAt;
}

Never _refuse(String why) => throw StateError('훈련 장부: $why');

/// 🔴 [directory] 의 모의 원장 옆에 실전 원장을 만든다 — [nowUtc] = 지금 · [deviceId] = 옛 폰 역할 기기 id.
X1DrillLedger buildX1DrillLedger({
  required String directory,
  required DateTime nowUtc,
  required String deviceId,
}) {
  bool there(LedgerFile f) =>
      FileSystemEntity.typeSync(
        '$directory/${f.fileName}',
        followLinks: false,
      ) !=
      FileSystemEntityType.notFound;
  if (there(LedgerFile.live)) _refuse('실전 원장이 이미 있다(덮지 않는다)');
  if (!there(LedgerFile.sim)) _refuse('모의 원장이 없다');

  final ExchangeCalendar kr = frozenExchangeCalendar(Market.kr);
  final LiveObservationConfig observation = LiveObservationConfig(
    requiredTradingDays: 2,
  );
  // 개시 = 어제부터 거꾸로 첫 «확정할 수 있는 날» 정오(한국).
  final DateTime k = nowUtc.toUtc().add(const Duration(hours: 9));
  final DateTime commit =
      <DateTime>[
        for (int i = 1; i <= 31; i++)
          DateTime.utc(k.year, k.month, k.day - i, 3),
      ].firstWhere(
        (DateTime t) => simToAutoCommitWindow(
          commitAtUtc: t,
          kr: kr,
          config: observation,
        ).allowed,
        orElse: () => _refuse('지난 31일에 확정할 수 있는 날이 없다'),
      );
  final DateTime opened = commit.subtract(const Duration(hours: 25));
  final DateTime approved = opened.subtract(const Duration(hours: 1));
  final DateTime requested = approved.subtract(const Duration(days: 31));

  final _At at = _At(nowUtc.toUtc());
  final Database sim = openLocalLedger(
    directory,
    RunMode.simInternal,
    clock: at.nowUtc,
  );
  Database? live;
  try {
    final SqliteModeStore mode = SqliteModeStore(
      sim,
      LedgerFile.sim,
      clock: at,
    );
    if (mode.current()?.runMode != RunMode.simInternal || mode.closed()) {
      _refuse('모의 투자를 시작한(닫히지 않은) 모의 원장이 아니다');
    }
    final P0sOpsConfig config = switch (currentP0sOpsConfig(
      sim,
      RunMode.simInternal,
    )) {
      OpsConfigReady(:final config) => config,
      _ => _refuse('모의 원장의 설정을 읽지 못했다'),
    };
    _approve(sim, at, config.configHash, requested: requested, on: approved);
    final SqliteSimLedgerFateStore fate = SqliteSimLedgerFateStore(
      sim,
      clock: at,
    );
    if (fate.current() == null) {
      final String? no = fate.choose(SimLedgerFate.keep);
      if (no != null) _refuse('모의 기록 보관 고름 거부 $no');
    }

    live = openLocalLedger(directory, RunMode.live, clock: () => opened);
    at.at = opened;
    final SimToAutoFacts facts = SimToAutoFacts(
      trustedNowUtc: null,
      simRunMode: RunMode.simInternal,
      simClosed: false,
      operatingMode: mode.operatingMode(),
      trial: const SimTrialReport(
        started: true,
        items: <SimTrialItemResult>[],
        complete: true,
        needsWarning: false,
        counters: SimTrialCounters.zero,
        headline: '훈련용',
      ),
      goldenVectorPassed: true,
      liveKeysVerified: true,
      accountByStrategy: config.human.accountByStrategy,
      fate: fate.current(),
      sessionOpenedAtUtc: null,
      killSwitchActive: false,
      blockingFlags: const <String>[],
    );
    final HandoverSessionOutcome session =
        SqliteHandoverSessionStore(live, clock: at, trusted: at).openSimToAuto(
          biometricConfirmed: true,
          facts: facts,
          kr: kr,
          observation: observation,
          deviceId: deviceId,
          leaseEpoch: 0,
        );
    final String sessionId =
        session.sessionId ?? _refuse('전환 세션 거부 ${session.reasonCode}');
    at.at = commit;
    final SimToAutoCommitOutcome done =
        SqliteSimToAutoCommitStore(live, clock: at, trusted: at).commit(
          sessionId: sessionId,
          simFacts: facts,
          kr: kr,
          observation: observation,
          probes: <LiveAccountProbe>[
            for (final String alias
                in config.human.accountByStrategy.values.toSet())
              LiveAccountProbe(
                alias: alias,
                accountMark: 'drill-$alias',
                holdingsCount: 0,
                orderableCashKrw: kDrillOpeningCashKrw,
                activityToday: 0,
                fetchedAtUtc: commit,
              ),
          ],
          configHash: config.configHash,
          lease: LeaseSnapshot(
            verdict: LeaseVerdict.valid,
            epoch: 0,
            deviceId: deviceId,
          ),
          carry: readSimToAutoCarry(sim),
        );
    if (!done.ok) _refuse('실전 개시 거부 ${done.reasonCode}');
    at.at = nowUtc.toUtc();
    finishSimToAuto(liveDb: live, simDb: sim, clock: at);
    LedgerHashStamper(
      live,
      clock: at,
    ).stampThrough(kstDateText(DateTime.utc(k.year, k.month, k.day - 1, 3)));
    // 폰에는 본 파일만 넣는다 — 곁 파일(-wal)에 남기지 않는다.
    for (final Database d in <Database>[live, sim]) {
      d.select('PRAGMA wal_checkpoint(TRUNCATE)');
    }
    return X1DrillLedger._(configHash: config.configHash, committedAt: commit);
  } finally {
    live?.close();
    sim.close();
  }
}

// 설정 승인(요청 → 냉각 30일 → 승인) — 이미 그 판이면 0.
void _approve(
  Database sim,
  _At at,
  String hash, {
  required DateTime requested,
  required DateTime on,
}) {
  final DateTime now = at.at;
  final SqliteRuleChangeStore rules = SqliteRuleChangeStore(
    sim,
    clock: at,
    trusted: at,
  );
  final String before = rules.approvedConfigHash();
  if (before == hash) return;
  at.at = requested;
  final RuleChangeResult asked = rules.requestWithJournal(
    commandId: 'drill-request',
    payloadDigest: 'drill',
    changeType: RuleChangeType.strategyRule,
    hashBefore: before,
    hashAfter: hash,
    reason: '기기 이전 훈련',
    rollbackMethod: '훈련 뒤 시험 앱을 지운다',
    journalId: 'J-DRILL',
    rationaleBefore: '기기 이전 훈련용 시험 장부',
    expectedOutcome: '훈련 폰에서 실전 원장으로 뜬다',
    ruleCited: '04 §1 SAF-405',
  );
  if (!asked.executed) _refuse('설정 승인 요청 거부 ${asked.reasonCode}');
  at.at = on;
  final RuleChangeResult ok = rules.approve(
    commandId: 'drill-approve',
    payloadDigest: 'drill',
    requestId: asked.requestId!,
    goldenChanged: false,
    approver: '훈련',
    thirdPartyNotified: true,
  );
  if (!ok.executed) _refuse('설정 승인 거부 ${ok.reasonCode}');
  at.at = now;
}

void main(List<String> args) {
  if (args.length != 2) {
    stderr.writeln('쓰는 법: dart run tool/x1_drill_ledger.dart <원장 폴더> <기기 id>');
    exitCode = 64;
    return;
  }
  final X1DrillLedger r = buildX1DrillLedger(
    directory: args[0],
    nowUtc: DateTime.now().toUtc(),
    deviceId: args[1].trim(),
  );
  stdout.writeln(
    '훈련 장부를 만들었습니다: 실전 개시 ${kstMinuteText(r.committedAt)} · 설정 ${r.configHash.substring(0, 8)}',
  );
}
