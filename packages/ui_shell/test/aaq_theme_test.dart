// test/aaq_theme_test.dart — 공용 테마의 색: 두 모드 모두 읽힌다(대비) · 상태 카드 색 한 벌.
//
// 🔵 대비 = WCAG 2.2(본문 7:1 · 보조 글자 · 상태 색 글자 4.5:1 · 아이콘 · 선 3:1).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart';

double _contrast(Color a, Color b) {
  final double x = a.computeLuminance();
  final double y = b.computeLuminance();
  return x > y ? (x + 0.05) / (y + 0.05) : (y + 0.05) / (x + 0.05);
}

void main() {
  final Map<String, ThemeData> modes = <String, ThemeData>{
    '라이트': AaqTheme.light(),
    '다크': AaqTheme.dark(),
  };

  for (final MapEntry<String, ThemeData> e in modes.entries) {
    final ThemeData th = e.value;
    final ColorScheme cs = th.colorScheme;
    final Color card = th.cardTheme.color!;
    Color field(Color under) =>
        Color.alphaBlend(th.inputDecorationTheme.fillColor!, under);
    final Map<String, Color> grounds = <String, Color>{
      '바탕': cs.surface,
      '카드': card,
      '입력칸 / 카드': field(card),
      '입력칸 / 강조 카드': field(cs.secondaryContainer),
      '가장 짙은 면': cs.surfaceContainerHighest,
    };

    test('${e.key} — 글자가 모든 면 위에서 읽힌다', () {
      for (final MapEntry<String, Color> g in grounds.entries) {
        expect(
          _contrast(cs.onSurface, g.value),
          greaterThanOrEqualTo(7),
          reason: '본문 / ${g.key}',
        );
        expect(
          _contrast(cs.onSurfaceVariant, g.value),
          greaterThanOrEqualTo(4.5),
          reason: '보조 / ${g.key}',
        );
      }
      expect(_contrast(cs.outline, card), greaterThanOrEqualTo(3));
      expect(_contrast(cs.outline, cs.surface), greaterThanOrEqualTo(3));
    });

    test('${e.key} — 입력칸이 뒤의 카드와 구별된다', () {
      for (final Color under in <Color>[card, cs.secondaryContainer]) {
        expect(_contrast(field(under), under), greaterThanOrEqualTo(1.1));
      }
    });

    test('${e.key} — 상태 색 넷이 바탕 · 카드 · 제 색 면 위에서 읽힌다', () {
      final Map<String, (Color, Color, Color, Color)> roles =
          <String, (Color, Color, Color, Color)>{
            '정상': (
              cs.primary,
              cs.onPrimary,
              cs.primaryContainer,
              cs.onPrimaryContainer,
            ),
            '조치': (
              cs.secondary,
              cs.onSecondary,
              cs.secondaryContainer,
              cs.onSecondaryContainer,
            ),
            '지켜보기': (
              cs.tertiary,
              cs.onTertiary,
              cs.tertiaryContainer,
              cs.onTertiaryContainer,
            ),
            '막힘': (
              cs.error,
              cs.onError,
              cs.errorContainer,
              cs.onErrorContainer,
            ),
          };
      for (final MapEntry<String, (Color, Color, Color, Color)> r
          in roles.entries) {
        final (Color c, Color onC, Color tone, Color onTone) = r.value;
        expect(_contrast(c, card), greaterThanOrEqualTo(4.5), reason: r.key);
        expect(
          _contrast(c, cs.surface),
          greaterThanOrEqualTo(4.5),
          reason: r.key,
        );
        expect(_contrast(onC, c), greaterThanOrEqualTo(4.5), reason: r.key);
        expect(_contrast(onTone, tone), greaterThanOrEqualTo(7), reason: r.key);
      }
    });

    test('${e.key} — 상태 카드 셋: 글자 7:1 · 아이콘 3:1', () {
      final AaqHeroTones tones = th.extension<AaqHeroTones>()!;
      for (final AaqHeroTone t in <AaqHeroTone>[
        tones.normal,
        tones.watch,
        tones.stop,
      ]) {
        expect(_contrast(t.ink, t.tone), greaterThanOrEqualTo(7));
        expect(_contrast(t.mark, t.tone), greaterThanOrEqualTo(3));
      }
    });
  }

  test('상태 카드 색 — 모드가 바뀌는 동안 두 벌 사이를 잇는다', () {
    const AaqHeroTones a = AaqHeroTones.light;
    const AaqHeroTones b = AaqHeroTones.dark;
    expect(a.lerp(b, 0).normal.tone, a.normal.tone);
    expect(a.lerp(b, 1).stop.ink, b.stop.ink);
    expect(a.lerp(null, 0.5), same(a));
    expect(a.copyWith(watch: b.watch).watch, same(b.watch));
    expect(a.copyWith(watch: b.watch).normal, same(a.normal));
  });
}
