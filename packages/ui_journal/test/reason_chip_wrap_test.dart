// R498 — 사유 표시(JournalReasonChip · JournalTag)는 칸보다 긴 글을 자르지 않고 다음 줄로 넘긴다.
//
// 왜 있나: Flutter Chip 의 글자는 기본이 한 줄이라, 폭 411 폰에서 긴 사유의 끝 한두 글자가
//   흐려지며 사라졌다. 큰 글자를 쓰는 폰에서는 더 많은 사유가 잘렸다.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_journal/src/common/journal_common.dart';

import 'golden/golden_support.dart';

const String _long = '증권사에 조회해도 없는 주문이라 나가지 않은 것으로 처리했습니다';
const String _short = '킬스위치 켜짐';

Future<void> _pump(
  WidgetTester tester, {
  required String label,
  String? link,
  double scale = 1,
}) async {
  tester.view.physicalSize = const Size(411, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(411, 900),
            textScaler: TextScaler.linear(scale),
          ),
          child: Scaffold(
            // 일지 카드와 같은 여백 — 카드 바깥 16 + 안쪽 20.
            body: Padding(
              padding: const EdgeInsets.all(36),
              child: Wrap(
                children: <Widget>[
                  JournalReasonChip(
                    chip: ReasonChip(
                      code: 'UNKNOWN_NOT_FOUND',
                      label: label,
                      tone: ChipTone.blocked,
                      detailDeepLink: link,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// 글자 하나하나의 자리가 글 상자 안에, 글 상자가 칩 안에 있는가 — 밖으로 나간 글자는 잘린다.
/// 줄 끝의 빈칸은 상자 밖에 걸쳐도 보이지 않으니 세지 않는다.
void _expectWholeTextInside(WidgetTester tester, String label) {
  final Finder text = find.descendant(
    of: find.text(label),
    matching: find.byType(RichText),
  );
  final RenderParagraph p = tester.renderObject<RenderParagraph>(text);
  expect(p.didExceedMaxLines, isFalse);
  for (int i = 0; i < label.length; i++) {
    if (label[i] == ' ') continue;
    final TextBox b = p
        .getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1))
        .single;
    expect(b.right, lessThanOrEqualTo(p.size.width + 0.5), reason: '$label $i');
    expect(
      b.bottom,
      lessThanOrEqualTo(p.size.height + 0.5),
      reason: '$label $i',
    );
  }
  final Rect chip = tester.getRect(find.byType(RawChip));
  final Rect box = tester.getRect(text);
  expect(chip.left, lessThanOrEqualTo(box.left), reason: label);
  expect(chip.top, lessThanOrEqualTo(box.top), reason: label);
  expect(chip.right, greaterThanOrEqualTo(box.right), reason: label);
  expect(chip.bottom, greaterThanOrEqualTo(box.bottom), reason: label);
  expect(tester.takeException(), isNull);
}

void main() {
  // 링크는 표본 값을 그대로 쓴다(02 §3-1 ⓕ).
  final String fixtureLink =
      listFixture(FixturePaths.m6Advice12, AdviceItem.fromJson).rows
          .expand((AdviceItem i) => i.reasons)
          .map((ReasonChip c) => c.detailDeepLink)
          .nonNulls
          .first;
  for (final String? link in <String?>[null, fixtureLink]) {
    final String kind = link == null ? '누를 수 없는 표시' : '누를 수 있는 표시';

    testWidgets('$kind — 칸보다 긴 사유는 다음 줄로 넘어가고 끝까지 보인다', (
      WidgetTester tester,
    ) async {
      await _pump(tester, label: _long, link: link);
      _expectWholeTextInside(tester, _long);
    });

    testWidgets('$kind — 글자를 두 배로 키워도 끝까지 보인다', (WidgetTester tester) async {
      await _pump(tester, label: _long, link: link, scale: 2);
      _expectWholeTextInside(tester, _long);
    });

    // Chip 은 여백을 빼지 않은 폭으로 높이를 잰다 — 글의 폭이 «칸»과 «칸 − 여백» 사이일 때만
    // 아래가 잘리므로, 그 사이를 지나도록 한 글자씩 늘려 가며 본다.
    testWidgets('$kind — 폭이 아슬아슬한 길이에서도 아래가 잘리지 않는다', (
      WidgetTester tester,
    ) async {
      for (int n = 18; n <= 34; n++) {
        final String label = '가' * n;
        await _pump(tester, label: label, link: link);
        _expectWholeTextInside(tester, label);
      }
    });

    testWidgets('$kind — 짧은 사유는 그대로 한 줄이다', (WidgetTester tester) async {
      await _pump(tester, label: _short, link: link);
      _expectWholeTextInside(tester, _short);
      final RenderParagraph p = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text(_short), matching: find.byType(RichText)),
      );
      expect(
        p.size.height,
        moreOrLessEquals(p.getMaxIntrinsicHeight(double.infinity), epsilon: 1),
      );
    });
  }
}
