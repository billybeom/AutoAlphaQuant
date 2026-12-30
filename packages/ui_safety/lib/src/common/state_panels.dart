// ui_safety 공용 — 읽지 못한 화면 · 되묻는 칸(모양만 · 🔴 배럴에 내보내지 않는다).
//
// 🔴 글자 · 키 · 동작은 화면이 준다 — 여기서 문장을 짓지 않는다. 모양 규칙 = docs/UI_STYLE.md.

import 'package:domain_contracts/domain_contracts.dart' show UiLevel;
import 'package:flutter/material.dart';

import 'level_look.dart';

/// 읽지 못함 — 화면 가운데 그림 + 글자 + 그래도 할 수 있는 동작([actions]).
class SafetyReadFailed extends StatelessWidget {
  /// 만든다.
  const SafetyReadFailed(
    this.text, {
    required this.textKey,
    this.actions = const <Widget>[],
    super.key,
  });

  /// 화면 글자.
  final String text;

  /// 글자에 붙는 키(화면 시험이 찾는 자리).
  final Key textKey;

  /// 글자 아래 — 읽지 못해도 남는 단추 · 결과 줄.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 14,
          children: <Widget>[
            Icon(
              Icons.cloud_off_rounded,
              size: 44,
              color: theme.colorScheme.outline,
            ),
            Text(
              text,
              key: textKey,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall,
            ),
            ...actions,
          ],
        ),
      ),
    );
  }
}

/// 되묻는 칸 — 카드 안에서 한 번 더 묻는 자리(누르는 면과 같은 옅은 면 · 조치 표식).
class SafetyAskPanel extends StatelessWidget {
  /// 만든다.
  const SafetyAskPanel({
    required this.text,
    required this.textKey,
    required this.actions,
    super.key,
  });

  /// 잃는 것을 말하는 글자.
  final String text;

  /// 글자에 붙는 키.
  final Key textKey;

  /// 단추 — 앞이 기본(안전한 쪽).
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final (IconData icon, Color tone) = safetyLevelLook(
      theme.colorScheme,
      UiLevel.act,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainer,
          borderRadius: const BorderRadius.all(Radius.circular(16)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: <Widget>[
                  Icon(icon, color: tone),
                  Expanded(child: Text(text, key: textKey)),
                ],
              ),
              Wrap(spacing: 8, runSpacing: 4, children: actions),
            ],
          ),
        ),
      ),
    );
  }
}
