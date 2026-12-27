// 안내 카드 · 막힘 카드 · 줄 묶음 카드 — 글자를 더하거나 빼지 않고 모양만 바꾼다.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_analytics/src/widgets/analytics_not_yet_view.dart';
import 'package:ui_analytics/src/widgets/analytics_rows_card.dart';
import 'package:ui_analytics/src/widgets/safety_block_banner.dart';

import 'golden/golden_support.dart';

Future<void> _pump(WidgetTester t, Widget child) =>
    t.pumpWidget(MaterialApp(home: Scaffold(body: child)));

List<String> _texts(WidgetTester t) => <String>[
  for (final Text w in t.widgetList<Text>(find.byType(Text))) w.data!,
];

/// 픽스처의 «증권사 기록과 어긋남» — 막힘이면서 푸는 길 링크가 있다(안내 표식은 알약으로 그려진다).
final BlockFlag _linked = fixtureEnvelope(FixturePaths.safetyStates).rows
    .expand((Map<String, dynamic> r) => SafetyState.fromJson(r).activeFlags)
    .firstWhere((BlockFlag f) => f.flagId == 'RECON_MISMATCH');

void main() {
  testWidgets('아직 값 없음 — 첫 문장 = 제목 · 나머지 = 설명 · 이으면 받은 그대로', (
    WidgetTester t,
  ) async {
    const String text =
        '아직 값이 없습니다. 오늘 20:30에 계좌 가치를 처음 계산합니다. 그 뒤에 이 화면을 다시 열면 볼 수 있습니다.';
    await _pump(t, const AnalyticsNotYetView(text: text));
    expect(_texts(t), hasLength(2));
    expect(_texts(t).join(' '), text);
  });

  testWidgets('아직 값 없음 — 문장 하나면 나누지 않는다', (WidgetTester t) async {
    await _pump(t, const AnalyticsNotYetView(text: '아직 값이 없습니다.'));
    expect(_texts(t), <String>['아직 값이 없습니다.']);
  });

  testWidgets('막힘 = 카드 한 장 · 글자 전부 · 화살표는 갈 곳이 있을 때만 · 눌리는 칸 40 이상', (
    WidgetTester t,
  ) async {
    final List<String> opened = <String>[];
    await _pump(
      t,
      SafetyBlockBanner(
        activeFlags: <BlockFlag>[
          _linked.copyWith(label: '막힘 하나'),
          _linked.copyWith(label: '막힘 둘', clearDeepLink: null),
          _linked.copyWith(label: '막힘 셋'),
        ],
        onOpenLink: opened.add,
      ),
    );
    expect(find.byType(Card), findsOneWidget);
    expect(find.text('막힘 하나'), findsOneWidget);
    expect(find.text('막힘 둘'), findsOneWidget);
    expect(find.text('막힘 셋'), findsNothing);
    expect(find.text('+1'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    expect(
      t.getSize(find.byType(IconButton)).shortestSide,
      greaterThanOrEqualTo(40),
    );
    await t.tap(find.byType(IconButton));
    expect(opened, <String>[_linked.clearDeepLink!]);
  });

  testWidgets('줄 묶음 = 카드 한 장 · 사이 선 · 줄이 없으면 카드도 없다', (WidgetTester t) async {
    await _pump(
      t,
      const AnalyticsRowsCard(rows: <Widget>[Text('a'), Text('b'), Text('c')]),
    );
    expect(find.byType(Card), findsOneWidget);
    expect(find.byType(Divider), findsNWidgets(2));
    await _pump(t, const AnalyticsRowsCard(rows: <Widget>[]));
    expect(find.byType(Card), findsNothing);
  });
}
