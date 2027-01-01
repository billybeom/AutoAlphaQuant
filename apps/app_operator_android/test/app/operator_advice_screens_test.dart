// 🆕 R493 — 투자 안내를 앱 화면으로 끝까지: 홈 → 안내함 → 상세 → 기록 · 건너뛰기 · 지난 안내(실 원장 · 조립 셸 · 모의 안내 폰).

import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/engine/operations_loader.dart';
import 'package:app_operator_android/main.dart';
import 'package:app_operator_android/platform/human_inputs_loader.dart';
import 'package:core_engine/core_engine.dart' show OperationsConfig;
import 'package:data_sync/data_sync.dart' show P0sHumanDecision;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart' show RecordingDraftStore;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_journal/journal_draft.dart'
    show AdviceSkipForm, ManualFillForm;
import 'package:ui_journal/ui_journal.dart'
    show AdviceDetail, AdviceHistory, AdviceInbox;
import 'package:ui_shell/ui_shell.dart';

import '../engine/sim_advisory_phone.dart';
import '../engine/support.dart';

void main() {
  tearDownAll(deleteTempDirs);

  testWidgets('🔴 안내함에서 열고 화면으로 기록 · 건너뛰기까지 — 장부 · 홈 · 안내함이 따라온다', (
    WidgetTester tester,
  ) async {
    late final AdvisoryPhone p;
    await tester.runAsync(() async {
      final OperationsConfig ops = await loadOperationsConfig(rootBundle);
      final P0sHumanDecision human = await loadP0sHumanDecision(rootBundle);
      p = AdvisoryPhone(ops, human, kst(2026, 12, 29, 8, 40));
      await p.open('10,000,000', OperatingMode.advisory);
      await p.alarmsUntil(kst(2027, 1, 4, 9, 11));
      p.clock.now = kst(2027, 1, 4, 10, 0);
    });
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        ...operatorShellOverrides(p.rt),
        // 초안의 봉함은 안드로이드 키 저장소 몫이라 여기서는 기억으로만 담는다.
        operatorDraftStoreProvider.overrideWithValue(RecordingDraftStore()),
      ],
    );
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const AutoAlphaQuantOperatorApp(shell: true),
      ),
    );
    Future<void> settle() async {
      for (int i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(tester.takeException(), isNull);
    }

    Future<void> open(String route, [String? id]) async {
      container
          .read(shellLinkOpenerProvider)
          .open(id == null ? route : route.replaceFirst(':adviceId', id));
      await settle();
    }

    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pump();
      await tester.tap(f);
      await settle();
    }

    String status(String id) =>
        p
                .q("SELECT status FROM advice WHERE advice_id = '$id'")
                .single['status']!
            as String;

    await settle();
    // 홈 — 안내 블록이 있고 안내함으로 간다.
    expect(find.text('오늘 처리할 안내가 4건입니다.'), findsOneWidget);
    await tap(find.byKey(const Key('h01-advice')));
    expect(find.byType(AdviceInbox), findsOneWidget);

    final List<AdviceItem> rows = (await tester.runAsync(() => p.inbox()))!
        .rows;
    final AdviceItem bond = rows.firstWhere(
      (AdviceItem a) => a.symbol == '0085P0',
    );
    await open(AppRoutes.adviceDetail, bond.adviceId);
    expect(find.byType(AdviceDetail), findsOneWidget);

    // 기록 — 안내 수량 채우기 → 가격 적기 → 제출.
    await open(AppRoutes.adviceFill, bond.adviceId);
    expect(find.byType(ManualFillForm), findsOneWidget);
    // 고를 수 있는 날 = 안내가 나온 오늘 하나.
    expect(find.byKey(const Key('a3-date-1')), findsNothing);
    await tap(find.byKey(const Key('a3-date-0')));
    await tap(find.byKey(const Key('a3-prefill')));
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('a3-price')),
        matching: find.byType(EditableText),
      ),
      '${bond.priceBand!.high.toBigInt()}',
    );
    await settle();
    await tap(find.byKey(const Key('a3-submit')));
    expect(status(bond.adviceId), 'FILLED');
    expect(p.count('executions'), 1);
    expect(p.count('broker_orders'), 0);
    // 상세로 돌아오면 방금 적은 것이 보이고, 또 적는 버튼은 없다.
    expect(find.byType(AdviceDetail), findsOneWidget);
    expect(find.text('${bond.quantity}주를 모두 기록했습니다'), findsOneWidget);
    expect(find.text('기록하기'), findsNothing);

    // 건너뛰기 화면도 같은 안내 창구를 읽는다.
    final AdviceItem gold = rows.firstWhere(
      (AdviceItem a) => a.symbol == '411060',
    );
    await open(AppRoutes.adviceSkip, gold.adviceId);
    expect(find.byType(AdviceSkipForm), findsOneWidget);
    await open(AppRoutes.adviceHistory);
    expect(find.byType(AdviceHistory), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  }, timeout: kSimLong);
}
