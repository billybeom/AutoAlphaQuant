// R446(01 §73 · 01 §8 미결 579) — X2 안전 정지 확인 operator 판 — 실 SQLite(sim 원장) · 엔진 `SqliteResumeRelease` · 결과 = 엔진 글자.
//
// 🔴 화면의 단추 그대로(`resumeRelease{}`) · 저널 id = `RSM-<명령 id>` · 받아들였을 때만 엔진을 깨운다(다음 재개 회차가 푼다) ·
//    차단은 여기서 내리지 않는다 · 두 번 = 이미 확인.

import 'dart:async';
import 'dart:math';

import 'package:app_operator_android/app/operator_pledge.dart';
import 'package:app_operator_android/app/operator_resume.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:core_engine/core_engine.dart' show ResumeScreenTexts;
import 'package:data_sync/data_sync.dart' show SqliteResumeStore;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/support.dart';

void main() {
  tearDownAll(deleteTempDirs);
  late FakeClock clock;
  late LedgerFiles files;
  late OperatorRuntime rt;
  late int wakes;
  setUp(() {
    clock = FakeClock(kst(2026, 11, 13, 9, 0));
    files = openFiles(tempLedgerDir(), clock);
    rt = OperatorRuntime(files: files, clock: clock);
    rt.view.value = OperatorView(
      db: files.sim,
      flags: const FeatureFlags(
        satelliteEnabled: false,
        webViewerEnabled: false,
        calendarEnabled: false,
        runMode: RunMode.simInternal,
        operatingMode: OperatingMode.autoTrade,
        configHash: '',
      ),
    );
    wakes = 0;
    rt.attachWake(() async => wakes++);
  });
  tearDown(() => files.close());

  void stopped() {
    final SqliteResumeStore s = SqliteResumeStore(files.sim, clock: clock);
    final String id = s
        .startRun(
          today: const TradeDate('2026-11-13'),
          gapTradingDays: 14,
          mode: ResumeMode.recoveryFull,
        )
        .resumeRunId;
    s.finishRun(
      id,
      counts: const ResumeCounts(
        executed: 0,
        expired: 0,
        superseded: 0,
        blocked: 0,
        unrecoverable: 0,
      ),
      headline: '14거래일 미실행',
    );
  }

  test('🔴 안전 정지 확인 — 화면의 단추 → 저널 한 행(RSM-명령 id) · 엔진 깨움 1 · 차단은 그대로 · 두 번 = 이미 확인', () async {
    stopped();
    final OperatorResumeGateRepository repo = OperatorResumeGateRepository(
      rt,
      hasBody: (String _) => true,
    );
    final List<ResumeGateVm> seen = <ResumeGateVm>[];
    final StreamSubscription<ResumeGateVm> sub = repo.watchGate().listen(
      seen.add,
    );
    addTearDown(sub.cancel);
    await pumpEventQueue();
    final SafetyActionCall button = seen.last.release!;
    final OperatorSafetyActions a = OperatorSafetyActions(
      rt,
      random: Random(3),
    );

    final SafetyActionResult r = await a.run(button.id, args: button.args);
    expect(
      (r.id, r.level, r.reasonCode, r.headline, r.retryable),
      (
        SafetyActionId.resumeRelease,
        UiLevel.ok,
        null,
        ResumeScreenTexts.releaseConfirmed,
        false,
      ),
    );
    expect(
      files.sim
          .select(
            "SELECT journal_id FROM decision_journal WHERE kind = 'RESUME_RELEASE'",
          )
          .single['journal_id'],
      'RSM-${r.actionRunId}',
    );
    expect(await a.watch(r.actionRunId).toList(), <SafetyActionResult>[r]);
    await pumpEventQueue();
    expect(wakes, 1);
    expect(SqliteResumeStore(files.sim, clock: clock).flagActive(), isTrue);
    expect(
      (seen.last.release, seen.last.releaseText),
      (null, ResumeScreenTexts.releaseConfirmed),
    );

    final SafetyActionResult again = await a.run(SafetyActionId.resumeRelease);
    expect(again.reasonCode, ResumeReleaseResultCodes.already);
    await pumpEventQueue();
    expect(wakes, 1);
  });

  test('안전 정지가 아니면 = 거부 · 저널 0 · 깨움 0 · 화면 상태 없음 = 오류', () async {
    final OperatorSafetyActions a = OperatorSafetyActions(
      rt,
      random: Random(3),
    );
    final SafetyActionResult r = await a.run(SafetyActionId.resumeRelease);
    expect(
      (r.reasonCode, r.level),
      (ResumeReleaseResultCodes.notStopped, UiLevel.info),
    );
    expect(
      files.sim.select(
        "SELECT 1 FROM decision_journal WHERE kind = 'RESUME_RELEASE'",
      ),
      isEmpty,
    );
    await pumpEventQueue();
    expect(wakes, 0);
    rt.view.value = null;
    await expectLater(a.run(SafetyActionId.resumeRelease), throwsStateError);
  });
}
