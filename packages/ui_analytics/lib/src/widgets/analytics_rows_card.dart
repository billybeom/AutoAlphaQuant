// packages/ui_analytics/lib/src/widgets/analytics_rows_card.dart
//
// 같은 꼴의 줄 여럿을 카드 한 장에 — 줄 사이는 가는 선(배분 · 주문 초안).
//
// 🔴 배럴(lib/ui_analytics.dart)에 export 하지 않는다.

import 'package:flutter/material.dart';

/// 줄 묶음 카드(줄 없음 = 카드도 없음).
class AnalyticsRowsCard extends StatelessWidget {
  const AnalyticsRowsCard({super.key, required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => rows.isEmpty
      ? const SizedBox.shrink()
      : Card(
          margin: const EdgeInsets.symmetric(vertical: 4),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final (int i, Widget row) in rows.indexed) ...<Widget>[
                  if (i > 0) const Divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: row,
                  ),
                ],
              ],
            ),
          ),
        );
}
