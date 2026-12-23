// 🆕 R301(설계 13 §8 R301 · 01 §8 미결 290) 에뮬레이터 확인 — 실제 앱 셸 · 실제 라우트 · 실제 SQLite(기기 임시 폴더) · 실제 기기 측정 —
// **사람이 가는 길 그대로**(뒤로 = 화면의 뒤로 단추):
//   ① 더보기(S01) 맨 위 «일반» 묶음 = «런북 목록» · «핸드북» ② 런북 목록 → 런북 상세 ③ 런북 목록 → 긴급 카드
//   ④ 핸드북 목차 → 쪽 ⑤ 기기 점검(H-03 = 잰 값) ⑥ 🔴 금고를 못 여는 폰 = 키 카드만 «읽지 못했습니다» · 런북 목록은 그대로 열린다.
//
// 🔴 로컬 실측용(CI 밖 — 기기가 있어야 돈다) · 키 · 계좌 0(금고 = 메모리 가짜) · 바깥 망 0 · 이 시험의 임시 폴더만 쓴다.
// 실행: `flutter test integration_test/docs_entry_test.dart -d emulator-5554` · 표지 `IT_DOC_*` 마다 4초 멈춘다(캡처 자리).

import 'dart:io';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/system_clock.dart';
import 'package:app_operator_android/main.dart';
import 'package:app_operator_android/platform/platform.dart';
import 'package:core_engine/core_engine.dart' show EmergencyCardTexts;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart' show ModeAxis, SqliteModeStore;
import 'package:domain_contracts/domain_contracts.dart'
    show ExecPolicy, FeatureFlags, LedgerFile, OperatingMode, RunMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ui_settings/ui_settings.dart' show SettingsHome;
import 'package:ui_shell/ui_shell.dart'
    show
        DeviceRiskBoard,
        EmergencyStopCard,
        HandbookContents,
        HandbookPageView,
        RunbookDetail,
        RunbookList,
        ShellRoot;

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

  Future<void> run(
    WidgetTester tester,
    MemorySecretVault vault,
    Future<void> Function(Finder home) body,
  ) async {
    const SystemClock clock = SystemClock();
    final AndroidOps ops = AndroidOps();
    final Directory dir = Directory.systemTemp.createTempSync('aaq_it_doc_');
    final LedgerFiles files = LedgerFiles.open(dir.path, clock: clock);
    final OperatorRuntime rt = OperatorRuntime(
      files: files,
      clock: clock,
      deviceId: 'it-device',
      vault: vault,
      deviceProbe: () => ops.deviceRisk(clock.nowUtc()),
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
        decisionId: 'D-IT-DOC',
      ),
      isNull,
    );
    rt.view.value = OperatorView(
      db: files.sim,
      flags: const FeatureFlags(
        satelliteEnabled: false,
        webViewerEnabled: false,
        calendarEnabled: false,
        runMode: RunMode.simInternal,
        operatingMode: OperatingMode.autoTrade,
        configHash: 'cfg_it',
      ),
    );
    final ProviderContainer container = ProviderContainer(
      overrides: operatorShellOverrides(rt),
    );
    final Finder home = find.byType(SettingsHome);
    try {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AutoAlphaQuantOperatorApp(shell: true),
        ),
      );
      await _until(tester, find.byType(ShellRoot));
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('s01-tabs')),
          matching: find.text('더보기'),
        ),
      );
      await _until(tester, home);
      await _until(
        tester,
        find.descendant(of: home, matching: find.text('대응 절차 목록')),
      );
      await body(home);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      files.close();
      dir.deleteSync(recursive: true);
    }
  }

  Future<void> tapText(WidgetTester tester, Finder scope, String text) async {
    final Finder f = find.descendant(of: scope, matching: find.text(text));
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
  }

  Future<void> back(WidgetTester tester, Finder gone) async {
    await tester.pageBack();
    await _gone(tester, gone);
  }

  testWidgets('🔴 더보기 → 런북 목록(→ 상세 · 긴급 카드) · 핸드북(→ 쪽) · 기기 점검', (
    WidgetTester tester,
  ) async {
    await run(tester, MemorySecretVault(), (Finder home) async {
      // ① 더보기 맨 위 = 문서 두 줄(스크롤 없이 보인다).
      expect(
        find
            .descendant(of: home, matching: find.text('대응 절차 목록'))
            .hitTestable(),
        findsOneWidget,
      );
      expect(
        find.descendant(of: home, matching: find.text('핸드북')).hitTestable(),
        findsOneWidget,
      );
      await _at(tester, 'IT_DOC_HOME');

      // ② 런북 목록 → 상세.
      final Finder list = find.byType(RunbookList);
      await tapText(tester, home, '대응 절차 목록');
      await _until(tester, list);
      await _until(tester, find.byKey(const Key('d02-list-row-5')));
      await _at(tester, 'IT_DOC_RUNBOOKS');
      await tapText(tester, list, '운영 폰을 잃어버렸거나 고장 났을 때');
      await _until(tester, find.byType(RunbookDetail));
      await _until(
        tester,
        find.textContaining('증권사 앱키를 새 폰의 보안 저장소에 다시 넣습니다.'),
      );
      await _at(tester, 'IT_DOC_RUNBOOK');
      await back(tester, find.byType(RunbookDetail));

      // ③ 같은 목록 → 긴급 카드(D-03).
      await tapText(tester, list, '오래 자리를 비우거나 크게 아플 때');
      await _until(tester, find.byType(EmergencyStopCard));
      await _until(tester, find.text(EmergencyCardTexts.keepOnPaperNotice));
      await _at(tester, 'IT_DOC_CARD');
      await back(tester, find.byType(EmergencyStopCard));
      await back(tester, list);

      // ④ 핸드북 목차 → 쪽.
      final Finder contents = find.byType(HandbookContents);
      await tapText(tester, home, '핸드북');
      await _until(tester, contents);
      await _until(
        tester,
        find.descendant(of: contents, matching: find.text('① 전략 구조')),
      );
      await _at(tester, 'IT_DOC_HANDBOOK');
      await tapText(tester, contents, '슬리브 B: 해외 지수·금 ETF');
      await _until(tester, find.byType(HandbookPageView));
      await _at(tester, 'IT_DOC_PAGE');
      await back(tester, find.byType(HandbookPageView));
      await back(tester, contents);

      // ⑤ 기기 점검(H-03 — 이 기기를 잰 값).
      final Finder risk = find.descendant(
        of: home,
        matching: find.text('기기 점검'),
      );
      await tester.scrollUntilVisible(
        risk,
        200,
        scrollable: find
            .descendant(of: home, matching: find.byType(Scrollable))
            .first,
      );
      await _at(tester, 'IT_DOC_RISKCARD');
      await tapText(tester, home, '기기 점검');
      final Finder board = find.byType(DeviceRiskBoard);
      await _until(tester, board);
      await _until(
        tester,
        find.descendant(of: board, matching: find.textContaining('남은 공간')),
      );
      await _at(tester, 'IT_DOC_RISK');
      await back(tester, board);
    });
  });

  testWidgets('🔴 금고를 못 여는 폰 — 더보기가 서고(키 카드만 «읽지 못했습니다») 런북 목록이 열린다', (
    WidgetTester tester,
  ) async {
    final MemorySecretVault broken = MemorySecretVault()
      ..failReadsOf.add('kis.live.app_key');
    await run(tester, broken, (Finder home) async {
      expect(find.byKey(const Key('m9s01-fail')), findsNothing);
      await _until(
        tester,
        find.descendant(of: home, matching: find.text('증권사 키 상태를 읽지 못했습니다')),
      );
      await _at(tester, 'IT_DOC_NOVAULT');
      await tapText(tester, home, '대응 절차 목록');
      await _until(tester, find.byKey(const Key('d02-list-row-5')));
      await tapText(tester, find.byType(RunbookList), '오래 자리를 비우거나 크게 아플 때');
      await _until(tester, find.byType(EmergencyStopCard));
      await _at(tester, 'IT_DOC_NOVAULT_CARD');
    });
    _mark('IT_DONE');
  });
}
