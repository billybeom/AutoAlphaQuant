// ui_safety 공용 — «아래는 마지막으로 읽은 값» 안내(설계 13 §8 R484 · 리뷰 6차 M1-N2 · 🔴 배럴에 내보내지 않는다).
//
// 🔴 읽기에 실패해도 앞 값은 남아 화면이 멀쩡해 보인다 — 이 화면들은 그 값을 보고 켜고 끄고 승인하는 자리라 옛 값임을 말한다.
// 🔴 말할 뿐이다 — 단추를 끄거나 막지 않는다(킬스위치 발동은 읽기에 실패해도 늘 눌린다).

import 'package:flutter/material.dart';

import '../../l10n/labels.dart';

/// 옛 값 안내 — 화면 목록의 맨 앞에 **늘** 둔다.
///
/// 🔵 `if (…)` 로 넣고 빼지 않고 스스로 숨는다 — 지금 입력 칸은 이름표(Key)가 있는 카드 안이라 자리가 밀려도 글과 커서가 남지만,
/// 이름표 없는 칸이 생기면 자리가 밀릴 때 새로 만들어진다.
class SafetyStaleNotice extends StatelessWidget {
  /// 만든다.
  const SafetyStaleNotice({required this.stale, super.key});

  /// 새 값을 읽지 못했나(`AsyncValue.hasError` — 다시 읽히면 거짓).
  final bool stale;

  @override
  Widget build(BuildContext context) {
    if (!stale) return const SizedBox.shrink();
    final ThemeData theme = Theme.of(context);
    final Color ink = theme.colorScheme.onTertiaryContainer;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DecoratedBox(
        key: const Key('safety-stale'),
        decoration: BoxDecoration(
          color: theme.colorScheme.tertiaryContainer,
          borderRadius: const BorderRadius.all(Radius.circular(20)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: <Widget>[
              Icon(Icons.history_rounded, size: 20, color: ink),
              Expanded(
                child: Text(
                  SafetyLabels.staleNotice,
                  style: theme.textTheme.titleSmall?.copyWith(color: ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
