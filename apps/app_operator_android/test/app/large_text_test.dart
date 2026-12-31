// 글자를 키운 좁은 폰(360) — 실제 테마 · 실제 글꼴(Pretendard)로 재야 뜻이 있는 두 자리(설계 13 §8 R490).
//
// 🔴 지키는 것: 앱바의 킬스위치 단추는 어떤 글자 크기에서도 «킬스위치 켜기»까지 보인다(묻지 않고 켜지는 단추라 «킬스위…»면 안 된다) ·
//    보통 글자에서는 전과 같은 크기 · 키 붙여넣기 줄의 이름(«APP Secret»)이 두세 글자씩 쪼개지지 않고 단추가 칸 밖으로 나가지 않는다.

import 'dart:convert';
import 'dart:io';

import 'package:app_operator_android/secret/secret_paste_row.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_safety/ui_safety.dart';
import 'package:ui_shell/ui_shell.dart' show AaqTheme;

const double _kWidth = 360;

class _Kill implements KillSwitchGateRepository {
  _Kill(this.vm);

  final KillSwitchScreenVm vm;

  @override
  Stream<KillSwitchScreenVm> watchKillSwitch() =>
      Stream<KillSwitchScreenVm>.value(vm);

  @override
  Stream<KillResumeGateVm> watchResumeGate() => const Stream.empty();
}

KillSwitchScreenVm _vm(String name) => KillSwitchScreenVm.fromJson(
  ((jsonDecode(
                File('../../packages/domain_contracts/fixtures/m5/$name')
                    .readAsStringSync(),
              ) as Map<String, dynamic>)['rows']
              as List<dynamic>)
          .first
      as Map<String, dynamic>,
);

Future<void> _pump(WidgetTester tester, double textScale, Widget app) async {
  tester.view.physicalSize = const Size(_kWidth, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(app);
  await tester.pump();
  await tester.pump();
  expect(tester.takeException(), isNull);
}

Future<void> _slot(WidgetTester tester, double textScale, String fixture) =>
    _pump(
      tester,
      textScale,
      ProviderScope(
        overrides: <Override>[
          safetyKillSwitchGateRepositoryProvider.overrideWithValue(
            _Kill(_vm(fixture)),
          ),
          safetyKillCommandApiProvider.overrideWithValue(
            UnimplementedCommandApi(),
          ),
        ],
        child: MaterialApp(
          theme: AaqTheme.light(),
          home: Scaffold(
            appBar: AppBar(
              title: const Text('모의투자 · 홈'),
              actions: const <Widget>[KillSwitchSlot()],
            ),
          ),
        ),
      ),
    );

/// [words] 뒤에 «…»가 붙은 글이 [label] 이 받은 폭에 다 들어가는가.
void _expectShows(WidgetTester tester, String label, String words) {
  expect(label, startsWith(words));
  final RenderParagraph p = tester.renderObject<RenderParagraph>(
    find.descendant(
      of: find.byType(KillSwitchSlot),
      matching: find.descendant(
        of: find.text(label),
        matching: find.byType(RichText),
      ),
    ),
  );
  final TextPainter need = TextPainter(
    text: TextSpan(text: '$words\u2026', style: p.text.style),
    textDirection: TextDirection.ltr,
    textScaler: p.textScaler,
  )..layout();
  expect(need.width, lessThanOrEqualTo(p.constraints.maxWidth));
  need.dispose();
}

void main() {
  setUpAll(() async {
    final FontLoader font = FontLoader('packages/ui_shell/Pretendard');
    for (final String w in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
      font.addFont(
        Future<ByteData>.value(
          ByteData.sublistView(
            File('../../packages/ui_shell/fonts/Pretendard-$w.otf')
                .readAsBytesSync(),
          ),
        ),
      );
    }
    await font.load();
  });

  for (final double scale in <double>[1, 1.15, 1.3, 1.5, 2]) {
    testWidgets('🔴 글자 $scale배 — 앱바 단추가 «킬스위치 켜기»까지 보인다 · 화면 안', (
      WidgetTester tester,
    ) async {
      await _slot(tester, scale, 'kill_switch_off.json');
      final String label = _vm('kill_switch_off.json').activateLabel!;
      _expectShows(tester, label, '킬스위치 켜기');
      final Rect at = tester.getRect(find.byKey(const Key('ks-slot-activate')));
      expect(at.right, lessThanOrEqualTo(_kWidth - 8));
      expect(at.width, lessThanOrEqualTo(176));
      expect(
        at.bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(AppBar)).bottom),
      );
    });
  }

  for (final double scale in <double>[1, 1.3, 2]) {
    testWidgets('🔴 글자 $scale배 — 키 붙여넣기 줄: 이름 한 줄 · 단추가 칸 안', (
      WidgetTester tester,
    ) async {
      int pasted = 0;
      const String name = 'APP Secret';
      await _pump(
        tester,
        scale,
        MaterialApp(
          theme: AaqTheme.light(),
          home: Scaffold(
            // «증권사 키» 카드 안에서 이 줄이 받는 폭.
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 252,
                child: SecretPasteRow(
                  id: 'row',
                  label: name,
                  shown: '비어 있음',
                  filled: false,
                  pasteLabel: '붙여넣기',
                  onPaste: () => pasted++,
                ),
              ),
            ),
          ),
        ),
      );
      final RenderParagraph p = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text(name), matching: find.byType(RichText)),
      );
      expect(
        p.size.width,
        greaterThanOrEqualTo(p.getMaxIntrinsicWidth(double.infinity) - 0.5),
      );
      final Finder button = find.byKey(const Key('row-paste'));
      final Rect at = tester.getRect(button);
      expect(at.right, lessThanOrEqualTo(252));
      final Rect n = tester.getRect(find.text(name));
      if (scale == 1) {
        expect(at.left, greaterThanOrEqualTo(n.right)); // 보통 글자 = 전처럼 옆
        expect(at.right, moreOrLessEquals(242, epsilon: 0.5));
      } else {
        expect(at.top, greaterThanOrEqualTo(n.bottom)); // 큰 글자 = 이름 아래
      }
      await tester.tap(button);
      expect(pasted, 1);
    });
  }
}
