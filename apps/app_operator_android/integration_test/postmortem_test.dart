// 🆕 R282 꼬리 에뮬레이터 확인(설계 13 §8 R282 Q8 · R243 P4 완료 조건 «열린 SEV2 → 쓰기 → 배너 사라짐» · 01 §8 미결 243 ⓐ) — 실제 앱 셸 ·
// 실제 라우트 · 실제 SQLite(기기 임시 폴더):
//   ① 열린 SEV2(대사 해제 꼴 · 기한 있음) → 셸 탭 위 D-01 «써야 할 postmortem» + 조치 ② 조치 = M5-4 ③ 빈 글 = 엔진 거부 글 · 쓰기 0
//   ④ 쓰기 = 앞뒤 빈칸만 뗀 글(엔진 R63 V2 · 줄바꿈 그대로) · 닫힘 → 목록 빔 · 결과 문장이 남는다 ⑤ 셸로 돌아오면 배너 사라짐
//   ⑥ SEV1 = 써도 열린 채 · 쓴 글 읽기 전용 · 배너 = 기존 글자(조치 0).
//
// 🔴 로컬 실측용(CI 밖 — 기기가 있어야 돈다) · 키 · 계좌 · 금고 0 · 바깥 망 0(망 창구를 하나도 넣지 않는다) · 이 시험의 임시 폴더만 쓴다.
// 실행: `flutter test integration_test/postmortem_test.dart -d emulator-5554` · 표지 `IT_PM_*` 마다 4초 멈춘다(캡처 자리).

import 'dart:io';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/system_clock.dart';
import 'package:app_operator_android/main.dart';
import 'package:core_engine/core_engine.dart'
    show
        SafetyIncident,
        IncidentBannerTexts,
        PostmortemTexts,
        manualOrderIncidentOf,
        stoppedIncidentOf;
import 'package:data_sync/data_sync.dart' show ModeAxis, SqliteModeStore;
import 'package:domain_contracts/domain_contracts.dart'
    show ExecPolicy, LedgerFile, OperatingMode, RunMode;
import 'package:flutter/material.dart' hide Row;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database, Row;
import 'package:ui_safety/ui_safety.dart' show PostmortemScreen;
import 'package:ui_shell/ui_shell.dart' show ShellRoot;

void _mark(String m) {
  // ignore: avoid_print
  print(m);
}

Future<void> _at(WidgetTester tester, String marker) async {
  _mark(marker);
  final DateTime end = DateTime.now().add(const Duration(seconds: 4));
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}

Future<void> _wait(WidgetTester tester, bool Function() ok, String what) async {
  final DateTime end = DateTime.now().add(const Duration(seconds: 20));
  while (!ok()) {
    if (DateTime.now().isAfter(end)) throw TestFailure('기다림 실패: $what');
    await tester.pump(const Duration(milliseconds: 100));
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  await tester.pump();
}

Future<void> _until(WidgetTester tester, Finder f) =>
    _wait(tester, () => f.evaluate().isNotEmpty, '나타남 $f');

Future<void> _gone(WidgetTester tester, Finder f) =>
    _wait(tester, () => f.evaluate().isEmpty, '사라짐 $f');

/// 엔진이 짓는 사건 그대로 연다(글자 · 기한 = 엔진).
void _open(Database db, SafetyIncident i) => db.execute(
  'INSERT INTO incidents(incident_id, occurred_at, severity, category, description, due_at) VALUES (?, ?, ?, ?, ?, ?)',
  <Object?>[
    i.incidentId,
    i.occurredAtUtc.toIso8601String(),
    i.severity,
    i.category,
    i.description,
    i.dueAtUtc.toIso8601String(),
  ],
);

Row _row(Database db, String id) => db.select(
  'SELECT postmortem, resolved_at FROM incidents WHERE incident_id = ?',
  <Object?>[id],
).single;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('🔴 M5-4 — 열린 SEV2 → 배너 → 쓰기 → 배너 사라짐 · SEV1 = 쓴 채 남는다', (
    WidgetTester tester,
  ) async {
    const SystemClock clock = SystemClock();
    final Directory dir = Directory.systemTemp.createTempSync('aaq_it_pm_');
    final LedgerFiles files = LedgerFiles.open(dir.path, clock: clock);
    final OperatorRuntime rt = OperatorRuntime(
      files: files,
      clock: clock,
      deviceId: 'it-device',
    );
    final String now = clock.nowUtc().toIso8601String();
    files.sim.execute(
      'INSERT INTO onboarding_choice (id, operating_mode, chosen_at, committed_at) VALUES (1, ?, ?, ?)',
      <Object?>[OperatingMode.autoTrade.wire, now, now],
    );
    expect(
      SqliteModeStore(files.sim, LedgerFile.sim, clock: clock).record(
        axis: ModeAxis.runMode,
        runMode: RunMode.simInternal,
        execPolicy: ExecPolicy.execute,
        operatingMode: OperatingMode.autoTrade,
        handoverSessionValid: false,
        decisionId: 'D-IT-PM',
      ),
      isNull,
    );
    rt.view.value = operatorViewOf(
      await bootEngine(files, clock: clock),
      files,
    );
    final ProviderContainer container = ProviderContainer(
      overrides: operatorShellOverrides(rt),
    );
    final Finder banner = find.byKey(const Key('d01-banner'));
    final Finder action = find.byKey(const Key('d01-action'));
    final Finder screen = find.byType(PostmortemScreen);
    try {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AutoAlphaQuantOperatorApp(shell: true),
        ),
      );
      await _until(tester, find.byType(ShellRoot));
      expect(banner, findsNothing);

      // ① 열린 SEV2 → 배너.
      final SafetyIncident sev2 = manualOrderIncidentOf(
        decisionId: 'JRCL-it',
        clearedAtUtc: clock.nowUtc(),
      );
      _open(files.sim, sev2);
      await _until(tester, action);
      expect(
        find.descendant(
          of: banner,
          matching: find.text(IncidentBannerTexts.postmortemDueTitle),
        ),
        findsOneWidget,
      );
      await _at(tester, 'IT_PM_BANNER');

      // ② 조치 = M5-4.
      await tester.tap(action);
      await _until(tester, screen);
      final String id = sev2.incidentId;
      await _until(tester, find.byKey(Key('m54-row-$id')));
      await _at(tester, 'IT_PM_LIST');

      // ③ 빈 글 = 엔진 거부 글 · 쓰기 0.
      final Finder submit = find.byKey(Key('m54-submit-$id'));
      await tester.ensureVisible(submit);
      await tester.pump();
      await tester.tap(submit);
      await _until(
        tester,
        find.text('${PostmortemTexts.blank} (POSTMORTEM_BLANK)'),
      );
      expect(_row(files.sim, id)['postmortem'], isNull);
      expect(_row(files.sim, id)['resolved_at'], isNull);
      await _at(tester, 'IT_PM_BLANK');

      // ④ 쓰기 = 앞뒤 빈칸만 뗀 글(엔진) · 닫힘 → 목록 빔 · 결과 문장이 남는다.
      const String text = '원인 : 수동 주문\n영향 : 없음 · 바꿀 것 : 앱에서만 주문 ';
      await tester.enterText(find.byKey(Key('m54-text-$id')), text);
      await tester.pump();
      await tester.ensureVisible(submit);
      await tester.pump();
      await tester.tap(submit);
      await _gone(tester, find.byKey(Key('m54-row-$id')));
      expect(_row(files.sim, id)['postmortem'], text.trim());
      expect(_row(files.sim, id)['resolved_at'], isNotNull);
      await _until(tester, find.text(PostmortemTexts.saved).hitTestable());
      expect(find.text(PostmortemTexts.empty), findsOneWidget);
      await _at(tester, 'IT_PM_SAVED');

      // ⑤ 셸로 돌아오면 배너 사라짐.
      void home() => container
          .read(operatorShellNavigatorKeyProvider)
          .currentState!
          .popUntil((Route<dynamic> r) => r.isFirst);
      home();
      await _gone(tester, screen);
      await _gone(tester, banner);
      await _at(tester, 'IT_PM_CLEARED');

      // ⑥ SEV1 = 써도 열린 채 · 쓴 글 읽기 전용 · 배너 = 기존 글자(조치 0 — M5-3 본문 없음).
      final SafetyIncident sev1 = stoppedIncidentOf(
        tradeDate: '2026-11-30',
        drawdown: -0.2,
        nowUtc: clock.nowUtc(),
      );
      _open(files.sim, sev1);
      await _until(tester, action);
      await tester.tap(action);
      await _until(tester, find.byKey(Key('m54-text-${sev1.incidentId}')));
      await tester.enterText(
        find.byKey(Key('m54-text-${sev1.incidentId}')),
        '정지 원인',
      );
      await tester.pump();
      final Finder submit1 = find.byKey(Key('m54-submit-${sev1.incidentId}'));
      await tester.ensureVisible(submit1);
      await tester.pump();
      await tester.tap(submit1);
      await _until(tester, find.byKey(Key('m54-written-${sev1.incidentId}')));
      expect(find.byKey(Key('m54-text-${sev1.incidentId}')), findsNothing);
      await _until(tester, find.text(PostmortemTexts.saved));
      expect(find.text(PostmortemTexts.stateWrittenStopped), findsOneWidget);
      expect(_row(files.sim, sev1.incidentId)['postmortem'], '정지 원인');
      expect(_row(files.sim, sev1.incidentId)['resolved_at'], isNull);
      await _at(tester, 'IT_PM_SEV1');
      home();
      await _gone(tester, screen);
      await _until(tester, banner);
      await _gone(tester, action);
      expect(
        find.descendant(
          of: banner,
          matching: find.text(IncidentBannerTexts.postmortemDueTitle),
        ),
        findsNothing,
      );
      await _at(tester, 'IT_PM_SEV1_BANNER');
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      files.close();
      dir.deleteSync(recursive: true);
    }
    _mark('IT_DONE');
  });
}
