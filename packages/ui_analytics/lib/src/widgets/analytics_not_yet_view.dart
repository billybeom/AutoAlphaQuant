// packages/ui_analytics/lib/src/widgets/analytics_not_yet_view.dart

import 'package:flutter/material.dart';

import 'analytics_notice_card.dart';

/// 🆕 R425(01 §8 미결 553) — 아직 값이 없을 때의 본문(문장은 받은 그대로 · 실패가 아니라 «다시 시도» 단추가 없다).
///
/// 첫 문장은 제목, 나머지는 설명으로 놓는다(글자는 더하지도 빼지도 않는다).
class AnalyticsNotYetView extends StatelessWidget {
  const AnalyticsNotYetView({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final int cut = text.indexOf('. ');
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: AnalyticsNoticeCard(
          icon: Icons.schedule,
          tileColor: cs.tertiaryContainer,
          iconColor: cs.onTertiaryContainer,
          title: cut < 0 ? text : text.substring(0, cut + 1),
          body: cut < 0 ? null : text.substring(cut + 2),
        ),
      ),
    );
  }
}
