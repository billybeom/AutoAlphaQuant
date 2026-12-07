// 🆕 R307 — o_10 healthchecks.io 연결 칸 · o_09 진행 중 칸(설계 13 §8 R307 · 계약 v1.48 01 §56 · 05 §4 6원칙). 값 = 이어 붙인 연습 값만.
//
// 🔵 잡는 것: ① 붙여넣기 → 엔진 마스킹 표시(«앞4…뒤4») · 전체 값은 화면 0 ② 넘김 = 지금 값(앞뒤 빈칸 뗌)
//    ③ 🔴 꼴 틀림(주소 · 빈칸 · 짧은 값) = 쥐지 않는다 + 엔진 글자 알림(앞에 쥔 값은 그대로) ④ 클립보드 비었음 알림
//    ⑤ 저장 뒤 비움 · 내려가면 넘김에서 떨어진다 · 캡처 막기 ⑥ 60초 정리 ⑦ 슬롯 빌더 = 이 칸 · o_09 칸
//    ⑧ o_09 칸 = 보낸 시각(KST) · 다시 보내기 = 보내기와 같은 동작 · 결과 글자 · 끝나면 다시 읽기 · 🔴 값 칸 0.

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart'
    show operatorRuntimeProvider, operatorShellOverrides, operatorSlotBuilder;
import 'package:app_operator_android/app/secure_screen.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/secret/healthchecks_connect_field.dart';
import 'package:app_operator_android/secret/notify_test_slot.dart';
import 'package:app_operator_android/secret/secret_handoff.dart';
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show HealthchecksOnboardingText, SqliteOnboardingProgressStore;
import 'package:domain_contracts/domain_contracts.dart'
    show
        ActionResult,
        ConnectionTargetCodes,
        HealthchecksInputResultCodes,
        OnboardingAction,
        OnboardingSlotIds,
        SettingsActionId,
        StepState,
        UiLevel;
import 'package:flutter/material.dart' hide StepState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;

import '../engine/support.dart';

final String _apiKey = 'ak${'R' * 15}${'3' * 15}';
final String _pingKey = 'pk${'Q' * 10}${'7' * 10}';

void main() {
  tearDownAll(deleteTempDirs);

  late String? board;
  late List<String> writes;
  late List<bool> secureCalls;
  late SecretHandoff handoff;
  late ClipboardJanitor janitor;

  setUp(() {
    board = null;
    writes = <String>[];
    secureCalls = <bool>[];
    handoff = SecretHandoff();
    janitor = ClipboardJanitor(
      after: const Duration(seconds: 60),
      read: () async => board,
      write: (String t) async {
        writes.add(t);
        board = t;
      },
    );
  });

  Future<void> pump(WidgetTester tester, {Widget? other}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child:
                other ??
                HealthchecksConnectField(
                  handoff: handoff,
                  janitor: janitor,
                  secure: SecureScreen((bool on) async => secureCalls.add(on)),
                  readClipboard: () async => board,
                ),
          ),
        ),
      ),
    );
  }

  Future<void> paste(
    WidgetTester tester,
    HealthchecksPasteField f,
    String? value,
  ) async {
    board = value;
    await tester.tap(find.byKey(Key('m4-healthchecks-${f.name}-paste')));
    await tester.pump();
  }

  String shown(WidgetTester tester, HealthchecksPasteField f) => tester
      .widget<Text>(find.byKey(Key('m4-healthchecks-${f.name}-shown')))
      .data!;

  String? note(WidgetTester tester, HealthchecksPasteField f) {
    final Finder n = find.byKey(Key('m4-healthchecks-${f.name}-note'));
    return n.evaluate().isEmpty ? null : tester.widget<Text>(n).data;
  }

  Future<void> drain(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 61));

  String allText(WidgetTester tester) => tester
      .widgetList<Text>(find.byType(Text))
      .map((Text t) => t.data ?? '')
      .join('\n');

  testWidgets('🔴 붙여넣기 → 마스킹 표시 · 넘김 = 지금 값(빈칸 뗌) · 전체 값은 화면 0', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    expect(
      shown(tester, HealthchecksPasteField.apiKey),
      HealthchecksFieldLabels.empty,
    );
    expect(handoff.healthchecksDraft(), (apiKey: null, pingKey: null));
    await paste(tester, HealthchecksPasteField.apiKey, '  $_apiKey ');
    await paste(tester, HealthchecksPasteField.pingKey, '$_pingKey\n');
    expect(shown(tester, HealthchecksPasteField.apiKey), 'akRR…3333');
    expect(shown(tester, HealthchecksPasteField.pingKey), 'pkQQ…7777');
    expect(handoff.healthchecksDraft(), (apiKey: _apiKey, pingKey: _pingKey));
    final String all = allText(tester);
    expect(all, contains(HealthchecksFieldLabels.guide));
    expect(all, isNot(contains(_apiKey)));
    expect(all, isNot(contains(_pingKey)));
    await drain(tester);
  });

  testWidgets('🔴 꼴 틀림 = 쥐지 않는다 · 엔진 글자 알림 · 앞 값 그대로 · 맞는 값 = 알림 사라짐', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    await paste(tester, HealthchecksPasteField.pingKey, _pingKey);
    await paste(
      tester,
      HealthchecksPasteField.pingKey,
      'https://hc-ping.com/$_pingKey/x',
    );
    expect(
      note(tester, HealthchecksPasteField.pingKey),
      HealthchecksOnboardingText.input(
        HealthchecksInputResultCodes.pingKeyInvalid,
      ),
    );
    expect(handoff.healthchecksDraft()!.pingKey, _pingKey);
    await paste(tester, HealthchecksPasteField.apiKey, 'ak R');
    expect(
      note(tester, HealthchecksPasteField.apiKey),
      HealthchecksOnboardingText.input(HealthchecksInputResultCodes.whitespace),
    );
    expect(handoff.healthchecksDraft()!.apiKey, isNull);
    await paste(tester, HealthchecksPasteField.apiKey, 'ak${'R' * 5}');
    expect(
      note(tester, HealthchecksPasteField.apiKey),
      HealthchecksOnboardingText.input(
        HealthchecksInputResultCodes.apiKeyInvalid,
      ),
    );
    await paste(tester, HealthchecksPasteField.apiKey, _apiKey);
    expect(note(tester, HealthchecksPasteField.apiKey), isNull);
    expect(handoff.healthchecksDraft()!.apiKey, _apiKey);
    await drain(tester);
  });

  testWidgets('클립보드 비었음 = 알림 · 값 0', (WidgetTester tester) async {
    await pump(tester);
    await paste(tester, HealthchecksPasteField.apiKey, null);
    expect(
      note(tester, HealthchecksPasteField.apiKey),
      HealthchecksFieldLabels.clipboardEmpty,
    );
    expect(handoff.healthchecksDraft(), (apiKey: null, pingKey: null));
  });

  testWidgets('🔴 저장 뒤 비움 · 내려가면 넘김에서 떨어진다 · 캡처 막기 켬/끔 · 60초 정리', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    expect(secureCalls, <bool>[true]);
    await paste(tester, HealthchecksPasteField.apiKey, _apiKey);
    await paste(tester, HealthchecksPasteField.pingKey, _pingKey);
    handoff.clearHealthchecksAfterSave();
    await tester.pump();
    expect(handoff.healthchecksDraft(), (apiKey: null, pingKey: null));
    expect(
      shown(tester, HealthchecksPasteField.pingKey),
      HealthchecksFieldLabels.empty,
    );
    await tester.pump(const Duration(seconds: 61));
    await tester.pump();
    expect(writes, <String>['']);
    await pump(tester, other: const SizedBox.shrink());
    expect(handoff.healthchecksDraft(), isNull);
    expect(secureCalls, <bool>[true, false]);
  });

  test('🔴 넘김 — 나중에 붙은 칸이 이긴다 · 떨어짐은 자기 자리일 때만(옛 칸이 내려가도 새 칸 그대로)', () {
    final _Draft a = _Draft('a');
    final _Draft b = _Draft('b');
    handoff.attachHealthchecks(a);
    handoff.attachHealthchecks(b);
    handoff.detachHealthchecks(a);
    expect(handoff.healthchecksDraft(), (apiKey: 'b', pingKey: 'b'));
    handoff.clearHealthchecksAfterSave();
    expect(b.cleared, 1);
    expect(a.cleared, 0);
    handoff.detachHealthchecks(b);
    expect(handoff.healthchecksDraft(), isNull);
  });

  group('o_09 진행 중 칸', () {
    testWidgets(
      '🔴 보낸 시각(KST) · 다시 보내기 = 보내기와 같은 동작 · 결과 글자 · 끝나면 다시 읽기 · 값 칸 0',
      (WidgetTester tester) async {
        final List<OnboardingAction> ran = <OnboardingAction>[];
        int settled = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NotifyTestSlot(
                sentAt: () => DateTime.utc(2026, 12, 8, 0, 5),
                run: (OnboardingAction a) async {
                  ran.add(a);
                  return ActionResult(
                    actionRunId: 'ar_1',
                    id: a.id,
                    level: UiLevel.ok,
                    headline: '시험 알림을 보냈습니다. 받았으면 받음 확인을 누르십시오.',
                    retryable: false,
                  );
                },
                onSettled: () => settled++,
              ),
            ),
          ),
        );
        expect(
          tester
              .widget<Text>(find.byKey(const Key('m4-notify-test-sent')))
              .data,
          '시험 알림을 보낸 시각: 2026-12-08 09:05',
        );
        expect(find.byType(TextField), findsNothing);
        await tester.tap(find.byKey(const Key('m4-notify-test-resend')));
        await tester.pump();
        expect(ran, hasLength(1));
        expect(ran.single.id, SettingsActionId.connectionTest);
        expect(ran.single.args, <String, String>{
          'target': ConnectionTargetCodes.notifyChannel,
        });
        expect(
          tester
              .widget<Text>(find.byKey(const Key('m4-notify-test-result')))
              .data,
          '시험 알림을 보냈습니다. 받았으면 받음 확인을 누르십시오.',
        );
        expect(settled, 1);
      },
    );

    testWidgets('시각 모름 = 시각 줄 없음 · 동작 없음 = 버튼 없음 · 실패 = 결과 줄 없음', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NotifyTestSlot(
              sentAt: () => null,
              run: null,
              onSettled: () {},
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('m4-notify-test-sent')), findsNothing);
      expect(find.byKey(const Key('m4-notify-test-resend')), findsNothing);
      int settled = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NotifyTestSlot(
              sentAt: () => throw StateError('못 읽음'),
              run: (OnboardingAction a) async => throw StateError('x'),
              onSettled: () => settled++,
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('m4-notify-test-sent')), findsNothing);
      await tester.tap(find.byKey(const Key('m4-notify-test-resend')));
      await tester.pump();
      expect(find.byKey(const Key('m4-notify-test-result')), findsNothing);
      expect(settled, 1);
    });
  });

  testWidgets(
    '슬롯 빌더 — SECRET_HEALTHCHECKS = 두 키 칸 · SECRET_NOTIFY_TEST = o_09 칸',
    (WidgetTester tester) async {
      final LedgerFiles f = openFiles(
        tempLedgerDir(),
        FakeClock(DateTime.utc(2026, 12, 8)),
      );
      addTearDown(f.close);
      final OperatorRuntime rt = OperatorRuntime(
        files: f,
        clock: FakeClock(DateTime.utc(2026, 12, 8)),
      );
      final Widget w = operatorSlotBuilder(rt)(
        OnboardingSlotIds.healthchecksConnect,
      );
      expect(w, isA<HealthchecksConnectField>());
      expect(
        identical((w as HealthchecksConnectField).handoff, rt.secrets),
        isTrue,
      );
      expect(identical(w.janitor, rt.clipboard), isTrue);
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[operatorRuntimeProvider.overrideWithValue(rt)],
          child: MaterialApp(
            home: Scaffold(
              body: operatorSlotBuilder(rt)(OnboardingSlotIds.notifyTest),
            ),
          ),
        ),
      );
      expect(find.byType(NotifyTestSlot), findsOneWidget);
      // 진척 기록 없음 = 시각 줄 없음 · 금고 · HTTP 없음 = 동작 없음 → 버튼 없음.
      expect(find.byKey(const Key('m4-notify-test-sent')), findsNothing);
      expect(find.byKey(const Key('m4-notify-test-resend')), findsNothing);

      // 🔴 진행 중 = 보낸 시각(진척 기록 시각 · KST) · 금고 · HTTP 있음 = 동작 주입 → 다시 보내기 버튼.
      final SqliteOnboardingProgressStore progress =
          SqliteOnboardingProgressStore(f.sim, clock: rt.clock);
      progress.record('o_09', StepState.inProgress);
      final OperatorRuntime wired = OperatorRuntime(
        files: f,
        clock: FakeClock(DateTime.utc(2026, 12, 8)),
        vault: MemorySecretVault(),
        kisHttp: MockClient((http.Request r) async => http.Response('', 500)),
      );
      Future<void> slot() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          ProviderScope(
            overrides: operatorShellOverrides(wired),
            child: MaterialApp(
              home: Scaffold(
                body: operatorSlotBuilder(wired)(OnboardingSlotIds.notifyTest),
              ),
            ),
          ),
        );
      }

      await slot();
      expect(
        tester.widget<Text>(find.byKey(const Key('m4-notify-test-sent'))).data,
        '시험 알림을 보낸 시각: 2026-12-08 09:00',
      );
      expect(find.byKey(const Key('m4-notify-test-resend')), findsOneWidget);
      // 🔴 확인된 뒤 = 시각 줄 없음(진행 중일 때만 «보낸 시각»).
      progress.record('o_09', StepState.verified);
      await slot();
      expect(find.byKey(const Key('m4-notify-test-sent')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

final class _Draft implements HealthchecksDraftSource {
  _Draft(this.v);

  final String v;
  int cleared = 0;

  @override
  ({String? apiKey, String? pingKey}) current() => (apiKey: v, pingKey: v);

  @override
  void clear() => cleared++;
}
