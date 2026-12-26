// packages/ui_analytics/lib/src/widgets/analytics_notice_card.dart
//
// 본문 대신 서는 안내 카드 — 아이콘 칸 · 제목 · 설명 · (있으면) 단추. 모양만 · 글자는 부르는 쪽이 정한다.
//
// 🔴 배럴(lib/ui_analytics.dart)에 export 하지 않는다.

import 'package:flutter/material.dart';

import 'analytics_text.dart';

/// 안내 카드 하나 — 화면 전체를 대신하거나 목록 안에 선다.
class AnalyticsNoticeCard extends StatelessWidget {
  const AnalyticsNoticeCard({
    super.key,
    required this.icon,
    required this.tileColor,
    required this.iconColor,
    required this.title,
    this.body,
    this.overline,
    this.action,
  });

  final IconData icon;

  /// 아이콘 칸 바탕 · 아이콘 색(테마의 짝을 그대로 받는다).
  final Color tileColor;
  final Color iconColor;

  final String title;
  final String? body;

  /// 아이콘 위의 흐린 한 줄(마지막 성공 기준 시각).
  final String? overline;

  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final ThemeData th = Theme.of(context);
    final String? top = overline;
    final String? text = body;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 28),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (top != null) ...<Widget>[
                Text(
                  top,
                  textAlign: TextAlign.center,
                  style: analyticsQuietStyle(context),
                ),
                const SizedBox(height: 16),
              ],
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tileColor,
                  borderRadius: const BorderRadius.all(Radius.circular(18)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Icon(icon, size: 28, color: iconColor),
                ),
              ),
              const SizedBox(height: 18),
              // 두 조각으로 나뉘어도 화면 읽기는 한 번에 읽는다.
              MergeSemantics(
                child: Column(
                  children: <Widget>[
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: analyticsHeadStyle(context),
                    ),
                    if (text != null) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        text,
                        textAlign: TextAlign.center,
                        style: th.textTheme.bodyMedium?.copyWith(
                          color: th.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (action != null) ...<Widget>[
                const SizedBox(height: 22),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
