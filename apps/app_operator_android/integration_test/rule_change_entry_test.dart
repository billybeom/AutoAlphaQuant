// 🆕 R295(설계 13 §8 R295 · 01 §8 미결 283) 에뮬레이터 확인 — 실제 앱 셸 · 실제 라우트 · 실제 SQLite(기기 임시 폴더) — **사람이 가는 길 그대로**:
//   ① 더보기(S01) «규칙» 묶음 끝 «규칙 변경 게이트» 카드(첫 승인 차례 = 배지 1) ② 누르면 M5-9 ③ 폼을 채워 첫 승인 요청 → 결과 문장이 남는다(R283)
//   ④ 셸로 돌아오면 카드 = «냉각 중» · 배지 0(원장 알림으로 그 자리에서 다시 낸다).
//
// 🔴 로컬 실측용(CI 밖 — 기기가 있어야 돈다) · 키 · 계좌 · 금고 0 · 바깥 망 0(망 창구를 하나도 넣지 않는다) · 이 시험의 임시 폴더만 쓴다.
// 실행: `flutter test integration_test/rule_change_entry_test.dart -d emulator-5554` · 표지 `IT_RC_*` 마다 4초 멈춘다(캡처 자리).

import 'dart:io';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/system_clock.dart';
import 'package:app_operator_android/main.dart';
import 'package:core_engine/core_engine.dart'
    show RuleChangeGateTexts, TrustedClock;
import 'package:data_sync/data_sync.dart'
    show ModeAxis, SqliteConfigVersionStore, SqliteModeStore;
import 'package:domain_contracts/domain_contracts.dart'
    show ExecPolicy, FeatureFlags, LedgerFile, OperatingMode, RunMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ui_safety/ui_safety.dart' show RuleChangeGateScreen;
import 'package:ui_settings/ui_settings.dart' show SettingsHome;
import 'package:ui_shell/ui_shell.dart' show ShellRoot;

/// 신뢰 시각 = 기기 시각(이 시험은 망을 쓰지 않는다).
class _Trusted implements TrustedClock {
  const _Trusted();
  @override
  DateTime? trustedNowUtc() => DateTime.now().toUtc();
}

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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('🔴 더보기 → 규칙 변경 게이트 → 첫 승인 요청 → 돌아오면 냉각 중', (
    WidgetTester tester,
  ) async {
    const SystemClock clock = SystemClock();
    final Directory dir = Directory.systemTemp.createTempSync('aaq_it_rc_');
    final LedgerFiles files = LedgerFiles.open(dir.path, clock: clock);
    final OperatorRuntime rt = OperatorRuntime(
      files: files,
      clock: clock,
      deviceId: 'it-device',
      trusted: const _Trusted(),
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
        decisionId: 'D-IT-RC',
      ),
      isNull,
    );
    final String hash = SqliteConfigVersionStore(
      files.sim,
      clock: clock,
    ).register(<String, Object?>{'p0s': true, 'it': 1});
    rt.view.value = OperatorView(
      db: files.sim,
      flags: FeatureFlags(
        satelliteEnabled: false,
        webViewerEnabled: false,
        calendarEnabled: false,
        runMode: RunMode.simInternal,
        operatingMode: OperatingMode.autoTrade,
        configHash: hash,
      ),
    );
    final ProviderContainer container = ProviderContainer(
      overrides: operatorShellOverrides(rt),
    );
    final Finder home = find.byType(SettingsHome);
    final Finder screen = find.byType(RuleChangeGateScreen);
    Finder inHome(String t) =>
        find.descendant(of: home, matching: find.text(t));
    int count(String table) =>
        files.sim.select('SELECT COUNT(*) AS n FROM $table').first['n']! as int;
    try {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AutoAlphaQuantOperatorApp(shell: true),
        ),
      );
      await _until(tester, find.byType(ShellRoot));

      // ① 더보기 → «규칙» 묶음 끝 카드(첫 승인 차례 · 배지 1).
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('s01-tabs')),
          matching: find.text('더보기'),
        ),
      );
      await _until(tester, home);
      final Finder card = inHome('규칙 변경 게이트');
      await tester.scrollUntilVisible(
        card,
        200,
        scrollable: find
            .descendant(of: home, matching: find.byType(Scrollable))
            .first,
      );
      await tester.ensureVisible(card);
      await tester.pump();
      expect(inHome(RuleChangeGateTexts.headlineFirst), findsOneWidget);
      await _at(tester, 'IT_RC_CARD');

      // ② 누르면 M5-9.
      await tester.tap(card);
      await _until(tester, screen);
      await _until(tester, find.byKey(Key('m59-req-open-$hash')));
      await _at(tester, 'IT_RC_GATE');

      // ③ 폼 → 첫 승인 요청 → 후보가 빠지고 냉각 행 · 결과 문장이 남는다.
      final Finder open = find.byKey(Key('m59-req-open-$hash'));
      await tester.ensureVisible(open);
      await tester.pump();
      await tester.tap(open);
      await tester.pump();
      for (final (String key, String text) in <(String, String)>[
        ('m59-reason', '첫 승인'),
        ('m59-rollback', '이전 설정으로'),
        ('m59-rationale', '모의 체험 결과'),
        ('m59-expected', '실전 기동 조건'),
        ('m59-rule', '03 §6-4'),
      ]) {
        final Finder f = find.byKey(Key(key));
        await tester.ensureVisible(f);
        await tester.pump();
        await tester.enterText(f, text);
        await tester.pump();
      }
      final Finder submit = find.byKey(const Key('m59-req-submit'));
      await tester.ensureVisible(submit);
      await tester.pump();
      await tester.tap(submit);
      await _gone(tester, find.byKey(Key('m59-cand-$hash')));
      expect((count('decision_journal'), count('rule_change_request')), (1, 1));
      await _until(
        tester,
        find.text('첫 승인을 요청했습니다 — 30일 냉각 뒤 승인할 수 있습니다.').hitTestable(),
      );
      expect(find.text(RuleChangeGateTexts.stateCooling), findsOneWidget);
      await _at(tester, 'IT_RC_REQUESTED');

      // ④ 셸로 돌아오면 카드 = 냉각 중.
      container
          .read(operatorShellNavigatorKeyProvider)
          .currentState!
          .popUntil((Route<dynamic> r) => r.isFirst);
      await _gone(tester, screen);
      await _until(tester, inHome(RuleChangeGateTexts.headlineCooling));
      expect(inHome(RuleChangeGateTexts.headlineFirst), findsNothing);
      await _at(tester, 'IT_RC_COOLING');
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      files.close();
      dir.deleteSync(recursive: true);
    }
    _mark('IT_DONE');
  });
}
