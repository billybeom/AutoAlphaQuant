// packages/ui_analytics/lib/src/widgets/analytics_text.dart
//
// 글자 역할 — 화면마다 크기 · 회색을 따로 적지 않는다(모양만 · 글자는 화면이 정한다).
//
// 🔴 배럴(lib/ui_analytics.dart)에 export 하지 않는다.

import 'package:flutter/material.dart';

/// 묶음 제목 · 이 화면의 답.
TextStyle? analyticsHeadStyle(BuildContext context) =>
    Theme.of(context).textTheme.titleMedium;

/// 줄 제목 · 줄의 값.
TextStyle? analyticsTitleStyle(BuildContext context) =>
    Theme.of(context).textTheme.titleSmall;

/// 보조 줄 — 기준 시각 · 근거 · 고지.
TextStyle? analyticsQuietStyle(BuildContext context) {
  final ThemeData th = Theme.of(context);
  return th.textTheme.bodySmall?.copyWith(
    color: th.colorScheme.onSurfaceVariant,
  );
}
