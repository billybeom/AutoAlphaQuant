// 🆕 E16t3c(설계 13 §8 R244) — X1-3 비상 슬롯 칸 둘: 복구 코드(`SECRET_X1_RECOVERY_CODE`) · 재발급 값(`SECRET_X1_REISSUE`).
//
// 🔵 잡는 것: ① 옛 코드 칸 = 넘김에 붙는다 · 값 = 칸에만 · 비우기 · 내려가면 떨어진다 ② 새 카드 줄 = 엔진 · 확인 = 입력 그대로 대조 ·
//    누르면 곧바로 비운다 · 결과 = 엔진 글자 · 확인 뒤 확인 칸 0 · 카드 없음(이미 시작) = 새 카드 칸 0 ③ 🆕 R367 재발급 칸 = 안내 · 서비스 칸 ·
//    확인하고 저장 → «기록할 차례» · 잠금 · 던짐 한 줄 ④ 자동 완성 · 제안 · 키보드 학습 0 ⑤ 서 있는 동안 캡처 막기(켬 → 끔).

import 'dart:async';

import 'package:app_operator_android/app/operator_x1_scan.dart'
    show X1ScanOutcome;
import 'package:app_operator_android/app/secure_screen.dart';
import 'package:app_operator_android/safety/x1_recovery_code_field.dart';
import 'package:app_operator_android/safety/x1_reissue_field.dart';
import 'package:app_operator_android/secret/secret_handoff.dart';
import 'package:core_engine/core_engine.dart'
    show RecoveryCardTexts, ReissueItem, X1ScreenTexts;
import 'package:domain_contracts/domain_contracts.dart' show UiLevel;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const String _code = 'ABCD-EFGH-JKLM-NPQR-STUV';

void _noLearning(TextField f) {
  expect(f.autocorrect, isFalse);
  expect(f.enableSuggestions, isFalse);
  expect(f.enableIMEPersonalizedLearning, isFalse);
  expect(f.autofillHints, isNull);
}

void main() {
  testWidgets(
    '🔴 복구 코드 칸 — 옛 코드 = 넘김 · 새 카드 줄 · 확인 = 대조 · 곧바로 비움 · 결과 글자 · 캡처 막기',
    (WidgetTester t) async {
      final List<bool> sets = <bool>[];
      final SecretHandoff h = SecretHandoff();
      final List<String> typed = <String>[];
      bool confirmed = false;
      List<String> lines = <String>['복구 코드: $_code', '종이에만 적으십시오'];
      final SecureScreen screen = SecureScreen((bool on) async => sets.add(on));
      Widget field() => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: X1RecoveryCodeField(
              cardLines: () => lines,
              confirmCard: (String s) {
                typed.add(s);
                confirmed = s == _code;
                return confirmed;
              },
              confirmed: () => confirmed,
              handoff: h,
              secure: screen,
            ),
          ),
        ),
      );
      await t.pumpWidget(field());
      await t.pump();
      expect(sets, <bool>[true]);
      expect(find.text(X1ScreenTexts.oldCodeLabel), findsOneWidget);
      expect(find.text(X1ScreenTexts.newCardHeadline), findsOneWidget);
      expect(find.text('복구 코드: $_code'), findsOneWidget);
      for (final String k in <String>['x1-rc-old', 'x1-rc-typed']) {
        _noLearning(t.widget<TextField>(find.byKey(Key(k))));
      }
      // 옛 코드 = 칸에만 · 넘김이 읽는다 · 비우기.
      expect(h.x1RecoveryCodeDraft(), isNull);
      await t.enterText(find.byKey(const Key('x1-rc-old')), 'OLD1-OLD2');
      expect(h.x1RecoveryCodeDraft(), 'OLD1-OLD2');
      h.clearX1RecoveryCode();
      expect(h.x1RecoveryCodeDraft(), isNull);
      // 틀린 확인 = 엔진 글자 · 칸 비움.
      await t.enterText(find.byKey(const Key('x1-rc-typed')), 'WRONG');
      await t.tap(find.byKey(const Key('x1-rc-confirm')));
      await t.pump();
      expect(typed, <String>['WRONG']);
      expect(find.text(RecoveryCardTexts.mismatch), findsOneWidget);
      expect(
        t
            .widget<TextField>(find.byKey(const Key('x1-rc-typed')))
            .controller!
            .text,
        isEmpty,
      );
      // 맞는 확인 = 확인됨 글자 · 확인 칸 사라짐.
      await t.enterText(find.byKey(const Key('x1-rc-typed')), _code);
      await t.tap(find.byKey(const Key('x1-rc-confirm')));
      await t.pump();
      expect(find.text(X1ScreenTexts.newCardConfirmed), findsOneWidget);
      expect(find.byKey(const Key('x1-rc-typed')), findsNothing);
      // 이미 시작(카드 없음) = 새 카드 칸 0.
      lines = const <String>[];
      await t.pumpWidget(field());
      expect(find.text(X1ScreenTexts.newCardHeadline), findsNothing);
      await t.pumpWidget(const SizedBox());
      await t.pump();
      expect(sets.last, isFalse);
      expect(h.x1RecoveryCodeDraft(), isNull);
    },
  );

  group('🆕 R367 재발급 칸', () {
    Widget host(X1ReissueField f) => MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: f)),
    );

    testWidgets(
      '🔴 새 값 없음 = 안내 + 그 서비스 칸 + 저장 → 통과 = «기록할 차례» 한 줄 · 칸 0 · 결과 = 동작 글자',
      (WidgetTester t) async {
        bool held = false;
        final List<ReissueItem> saved = <ReissueItem>[];
        await t.pumpWidget(
          host(
            X1ReissueField(
              item: ReissueItem.githubPat,
              held: (ReissueItem i) async => held,
              save: (ReissueItem i) async {
                saved.add(i);
                held = true;
                return (level: UiLevel.ok, text: '연결 확인 글자');
              },
              field: const Text('서비스 칸'),
            ),
          ),
        );
        await t.pump();
        expect(
          find.text(X1ScreenTexts.reissueStoreGuide(ReissueItem.githubPat)),
          findsOneWidget,
        );
        expect(find.text('서비스 칸'), findsOneWidget);
        expect(find.text(X1ScreenTexts.reissueStored), findsNothing);
        await t.tap(find.byKey(const Key('x1-reissue-save')));
        await t.pumpAndSettle();
        expect(saved, <ReissueItem>[ReissueItem.githubPat]);
        expect(find.text('연결 확인 글자'), findsOneWidget);
        expect(find.text(X1ScreenTexts.reissueStored), findsOneWidget);
        expect(find.text('서비스 칸'), findsNothing);
        expect(find.byKey(const Key('x1-reissue-save')), findsNothing);
      },
    );

    testWidgets('🔴 처음부터 새 값이 있음 = 칸 0 · «기록할 차례»', (WidgetTester t) async {
      await t.pumpWidget(
        host(
          X1ReissueField(
            item: ReissueItem.kisAppKey,
            held: (ReissueItem i) async => true,
            save: (ReissueItem i) async => throw StateError('부르면 안 된다'),
            field: const Text('서비스 칸'),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text(X1ScreenTexts.reissueStored), findsOneWidget);
      expect(find.text('서비스 칸'), findsNothing);
    });

    testWidgets(
      '🔴 누르는 동안 잠금(겹쳐 누름 = 한 번) · 거부 = 칸 그대로 + 글자 · 던짐 = «끝내지 못했습니다» · 잠금 풂',
      (WidgetTester t) async {
        Completer<X1ScanOutcome> gate = Completer<X1ScanOutcome>();
        int calls = 0;
        await t.pumpWidget(
          host(
            X1ReissueField(
              item: ReissueItem.watchdogPingKey,
              held: (ReissueItem i) async => throw StateError('금고 못 읽음'),
              save: (ReissueItem i) {
                calls++;
                return gate.future;
              },
              field: const Text('서비스 칸'),
            ),
          ),
        );
        await t.pumpAndSettle();
        final Finder save = find.byKey(const Key('x1-reissue-save'));
        await t.tap(save);
        await t.pump();
        expect(t.widget<FilledButton>(save).onPressed, isNull);
        await t.tap(save, warnIfMissed: false);
        gate.complete((level: UiLevel.act, text: '거부 글자'));
        await t.pumpAndSettle();
        expect(calls, 1);
        expect(find.text('거부 글자'), findsOneWidget);
        expect(find.text('서비스 칸'), findsOneWidget);
        gate = Completer<X1ScanOutcome>();
        await t.tap(save);
        gate.completeError(StateError('비밀 값'));
        await t.pumpAndSettle();
        expect(calls, 2);
        expect(find.text(X1ScreenTexts.reissueUnfinished), findsOneWidget);
        expect(find.textContaining('비밀'), findsNothing);
        expect(t.widget<FilledButton>(save).onPressed, isNotNull);
      },
    );
  });
}
