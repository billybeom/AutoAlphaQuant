// lib/src/common/display_mode_card.dart
//
// DisplayModeCard — 화면 모드 고르기(기기 설정 · 라이트 · 다크).
//
// 🔵 고르면 바로 바뀐다 — 저장 단추 없음(05 §1 «일반» = 즉시 저장 · 마찰 없음).
// 🔵 미리보기는 실제 두 테마로 그린다(색을 여기 적지 않는다 — 테마가 바뀌면 그림도 바뀐다).
// 🔴 창구가 없으면(`settingsDisplayModeProvider` = null · 뷰어) 이 칸은 없다.

import 'package:flutter/material.dart';

import '../../l10n/labels.dart';
import '../settings_providers.dart';
import 'settings_common.dart';

/// 화면 모드 카드.
class DisplayModeCard extends StatefulWidget {
  const DisplayModeCard({super.key, required this.port});

  final SettingsDisplayMode port;

  @override
  State<DisplayModeCard> createState() => _DisplayModeCardState();
}

class _DisplayModeCardState extends State<DisplayModeCard> {
  bool _unsaved = false;

  // 뒤에 고른 것이 이긴다 — 늦게 끝난 앞 저장의 결과로 줄을 바꾸지 않는다.
  int _turn = 0;

  Future<void> _choose(ThemeMode mode) async {
    final int turn = ++_turn;
    final bool saved = await widget.port.choose(mode);
    if (!mounted || turn != _turn) return;
    setState(() => _unsaved = !saved);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData th = Theme.of(context);
    return SettingsPanel(
      child: ValueListenableBuilder<ThemeMode>(
        valueListenable: widget.port.now,
        builder: (BuildContext context, ThemeMode now, Widget? _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              SettingsLabels.displayMode,
              key: const Key('m9s01-display-title'),
              style: settingsTitleStyle(context),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: <Widget>[
                for (final ThemeMode m in ThemeMode.values)
                  Expanded(
                    child: _ModeTile(
                      key: ValueKey<String>('m9s01-display-${m.name}'),
                      mode: m,
                      selected: m == now,
                      port: widget.port,
                      onTap: () => _choose(m),
                    ),
                  ),
              ],
            ),
            if (_unsaved)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  SettingsLabels.displayModeUnsaved,
                  key: const Key('m9s01-display-unsaved'),
                  style: th.textTheme.bodySmall?.copyWith(
                    color: th.colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 모드 하나 — 작은 화면 그림 + 이름.
class _ModeTile extends StatelessWidget {
  const _ModeTile({
    super.key,
    required this.mode,
    required this.selected,
    required this.port,
    required this.onTap,
  });

  final ThemeMode mode;
  final bool selected;
  final SettingsDisplayMode port;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData th = Theme.of(context);
    final ColorScheme cs = th.colorScheme;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        child: Column(
          children: <Widget>[
            // 고른 테두리는 그림 바깥에 틈을 두고 선다(그림 색과 섞이지 않게).
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.all(Radius.circular(18)),
                border: Border.all(
                  color: selected ? cs.primary : cs.outlineVariant,
                  width: 2,
                ),
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.all(Radius.circular(12)),
                child: AspectRatio(
                  aspectRatio: 0.86,
                  child: switch (mode) {
                    ThemeMode.light => _MiniScreen(port.light),
                    ThemeMode.dark => _MiniScreen(port.dark),
                    ThemeMode.system => Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        ClipPath(
                          clipper: const _Half(lower: false),
                          child: _MiniScreen(port.light),
                        ),
                        ClipPath(
                          clipper: const _Half(lower: true),
                          child: _MiniScreen(port.dark),
                        ),
                      ],
                    ),
                  },
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 9, bottom: 4),
              child: Text(
                SettingsLabels.displayModeName(mode),
                textAlign: TextAlign.center,
                style: th.textTheme.labelMedium?.copyWith(
                  color: selected ? cs.onSurface : cs.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 홈 화면을 줄인 그림 — 상태 카드 하나 + 줄 셋(글자 0).
class _MiniScreen extends StatelessWidget {
  const _MiniScreen(this.theme);

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = theme.colorScheme;
    // 홈의 상태 카드와 같은 꼴 — 깊은 바탕 위에 살아 있는 점 하나.
    final (Color hero, Color mark) = switch (theme.brightness) {
      // style-ok: 화면 모드 고르는 카드 — 두 모드의 미리보기를 그린다
      Brightness.light => (cs.onPrimaryContainer, cs.primaryContainer),
      // style-ok: 화면 모드 고르는 카드 — 두 모드의 미리보기를 그린다
      Brightness.dark => (cs.primaryContainer, cs.primary),
    };
    Widget bar(Color color, double width) => FractionallySizedBox(
      widthFactor: width,
      alignment: Alignment.centerLeft,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          // style-ok: 미리보기 그림의 막대
          borderRadius: const BorderRadius.all(Radius.circular(3)),
        ),
        child: const SizedBox(height: 5),
      ),
    );
    return ExcludeSemantics(
      child: ColoredBox(
        color: cs.surface,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: <Widget>[
              Expanded(
                flex: 4,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: hero,
                    // style-ok: 미리보기 그림의 작은 카드
                    borderRadius: const BorderRadius.all(Radius.circular(7)),
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: mark,
                          shape: BoxShape.circle,
                        ),
                        child: const SizedBox.square(dimension: 9),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 7,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.cardTheme.color ?? cs.surfaceContainerLow,
                    // style-ok: 미리보기 그림의 작은 카드
                    borderRadius: const BorderRadius.all(Radius.circular(7)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        bar(cs.onSurface, 0.62),
                        bar(cs.outline, 1),
                        bar(cs.outline, 0.78),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 오른쪽 위 → 왼쪽 아래로 나눈 반쪽(기기 설정 = 둘 다).
///
/// 🔵 두 반쪽을 따로 자른다 — 한쪽을 통째로 깔면 둥근 모서리에 밑의 색이 실선처럼 비친다. 위쪽은 1px 넉넉히(가운데 틈 0).
class _Half extends CustomClipper<Path> {
  const _Half({required this.lower});

  final bool lower;

  @override
  Path getClip(Size size) => switch (lower) {
    true =>
      Path()
        ..moveTo(size.width, 0)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close(),
    false =>
      Path()
        ..moveTo(0, 0)
        ..lineTo(size.width + 1, 0)
        ..lineTo(0, size.height + 1)
        ..close(),
  };

  @override
  bool shouldReclip(_Half oldClipper) => oldClipper.lower != lower;
}
