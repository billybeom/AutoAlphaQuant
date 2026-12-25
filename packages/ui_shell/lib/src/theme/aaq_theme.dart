// lib/src/theme/aaq_theme.dart — 공용 테마 «상태가 곧 색» (운영 앱 · 뷰어 iOS 가 같이 쓴다)
//
// 🔵 셸 몫(Scaffold · AppBar · SafeArea 와 같은 자리) — 화면 본문은 색 · 글자를 Theme 에서만 꺼낸다.
//    이 파일만 바꾸면 전 화면의 색 · 글자 · 카드 · 버튼 · 칩 · 입력칸 · 앱바 · 탭바가 함께 바뀐다.
// 🔵 선이 아니라 «면»으로 나눈다 — 카드 · 버튼 · 입력칸에 테두리를 긋지 않는다(누를 수 있는 칩만 예외 — 표식과 갈리게).
// 🔵 모서리 = 크기에 맞춰 네 단계(카드 24 · 버튼 · 입력칸 16 · 작은 면 12 · 칩 = 알약).
// 🔴 주 색 = 솔잎색. 한국식 손익 색(오름 = 빨강 · 내림 = 파랑)과 겹치지 않게 빨강 · 파랑을 주 색으로 쓰지 않는다.
// 🔴 위젯 골든은 이 테마를 쓰지 않는다(각 패키지 golden_support = 기본 테마 · 시험 글꼴) — 골든 = 배치 계약.
//
// 글꼴 = Pretendard(SIL OFL 1.1 · ui_shell/fonts) · 숫자는 전부 고정폭(tnum) — 금액 · 비율 열이 흔들리지 않게.

import 'package:flutter/material.dart';

/// 공용 테마. `MaterialApp(theme: AaqTheme.light(), darkTheme: AaqTheme.dark())`.
abstract final class AaqTheme {
  /// 글꼴 가족 이름(ui_shell pubspec `flutter.fonts`).
  static const String fontFamily = 'Pretendard';

  /// 글꼴을 담은 패키지.
  static const String fontPackage = 'ui_shell';

  /// 밝은 테마.
  static ThemeData light() => _build(_lightScheme(), Brightness.light);

  /// 어두운 테마.
  static ThemeData dark() => _build(_darkScheme(), Brightness.dark);

  // ── 색 ──────────────────────────────────────────────────────────────────────

  /// 솔잎 — 주 색의 씨앗.
  static const Color _pine = Color(0xFF007253);

  static ColorScheme _lightScheme() =>
      ColorScheme.fromSeed(
        seedColor: _pine,
        dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
      ).copyWith(
        // 솔잎 — 정상 · 주 버튼.
        primary: _pine,
        onPrimary: const Color(0xFFFFFFFF),
        primaryContainer: const Color(0xFFD7F5E7),
        onPrimaryContainer: const Color(0xFF0B4733),
        // 황동 — 조치 필요(표식 전용). 둘째 면(container)은 색을 싣지 않는다.
        secondary: const Color(0xFF906804),
        onSecondary: const Color(0xFFFFFFFF),
        secondaryContainer: const Color(0xFFE7EAED),
        onSecondaryContainer: const Color(0xFF1D222A),
        // 붓꽃 — 지켜보기 · 모의 모드 띠. 솔잎과 색각 이상에서도 갈린다.
        tertiary: const Color(0xFF5950AE),
        onTertiary: const Color(0xFFFFFFFF),
        tertiaryContainer: const Color(0xFFEAEBFD),
        onTertiaryContainer: const Color(0xFF373170),
        // 석류 — 막힘 · 정지.
        error: const Color(0xFFC52B30),
        onError: const Color(0xFFFFFFFF),
        errorContainer: const Color(0xFFFDE7E4),
        onErrorContainer: const Color(0xFF8D1A1E),
        // 면 — 바탕 · 카드 · 누르는 면이 밝기만으로 갈린다(차가운 기운이 아주 옅은 회색 — 솔잎이 맑게 보인다).
        surface: const Color(0xFFF3F4F7),
        onSurface: const Color(0xFF161A20),
        onSurfaceVariant: const Color(0xFF5A5F68),
        surfaceContainerLowest: const Color(0xFFFFFFFF),
        surfaceContainerLow: const Color(0xFFF8F9FB),
        surfaceContainer: const Color(0xFFEEF0F3),
        surfaceContainerHigh: const Color(0xFFECEDF1),
        surfaceContainerHighest: const Color(0xFFE1E4E9),
        outline: const Color(0xFF868B93),
        outlineVariant: const Color(0xFFE3E5E9),
        inverseSurface: const Color(0xFF262A32),
        onInverseSurface: const Color(0xFFF2F3F7),
        inversePrimary: const Color(0xFF88E0BC),
      );

  static ColorScheme _darkScheme() =>
      ColorScheme.fromSeed(
        seedColor: _pine,
        brightness: Brightness.dark,
        dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
      ).copyWith(
        primary: const Color(0xFF55D0A3),
        onPrimary: const Color(0xFF002418),
        primaryContainer: const Color(0xFF144634),
        onPrimaryContainer: const Color(0xFFCBF3E1),
        secondary: const Color(0xFFE7BE68),
        onSecondary: const Color(0xFF382409),
        secondaryContainer: const Color(0xFF33373D),
        onSecondaryContainer: const Color(0xFFE2E5E9),
        tertiary: const Color(0xFFAAA9F5),
        onTertiary: const Color(0xFF231D50),
        tertiaryContainer: const Color(0xFF373565),
        onTertiaryContainer: const Color(0xFFE3E4FA),
        error: const Color(0xFFFD6C6B),
        onError: const Color(0xFF2F0A08),
        errorContainer: const Color(0xFF5C1718),
        onErrorContainer: const Color(0xFFFBDFDC),
        surface: const Color(0xFF121417),
        onSurface: const Color(0xFFEBEDF0),
        onSurfaceVariant: const Color(0xFFA5A9B1),
        surfaceContainerLowest: const Color(0xFF0C0D10),
        surfaceContainerLow: const Color(0xFF1C1F23),
        surfaceContainer: const Color(0xFF27292F),
        surfaceContainerHigh: const Color(0xFF2B2E34),
        surfaceContainerHighest: const Color(0xFF363940),
        outline: const Color(0xFF747981),
        outlineVariant: const Color(0xFF2C2F34),
        inverseSurface: const Color(0xFFE6E8EC),
        onInverseSurface: const Color(0xFF1E2228),
        inversePrimary: _pine,
      );

  // ── 글자 ────────────────────────────────────────────────────────────────────

  static const List<FontFeature> _tnum = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  /// 한 단계 = (크기, 줄 높이 px, 굵기, 자간). 한글은 자간을 살짝 좁히고 줄 간격은 넓힌다.
  static TextStyle _t(double size, double line, FontWeight w, double track) =>
      TextStyle(
        fontSize: size,
        height: line / size,
        fontWeight: w,
        letterSpacing: track,
        fontFeatures: _tnum,
        leadingDistribution: TextLeadingDistribution.even,
      );

  /// 제목은 크고 굵게, 설명은 작고 흐리게 — 단계 사이를 넓게 벌려 숫자가 먼저 읽히게 한다.
  static TextTheme _text() => TextTheme(
    displayLarge: _t(48, 56, FontWeight.w700, -1.4),
    displayMedium: _t(40, 48, FontWeight.w700, -1.2),
    displaySmall: _t(34, 42, FontWeight.w700, -1.0),
    headlineLarge: _t(30, 38, FontWeight.w700, -0.8),
    headlineMedium: _t(26, 34, FontWeight.w700, -0.7),
    headlineSmall: _t(22, 30, FontWeight.w700, -0.5),
    titleLarge: _t(20, 28, FontWeight.w700, -0.45),
    titleMedium: _t(17.5, 25, FontWeight.w700, -0.35),
    titleSmall: _t(16, 23, FontWeight.w600, -0.25),
    bodyLarge: _t(16, 25, FontWeight.w400, -0.2),
    bodyMedium: _t(15, 23, FontWeight.w400, -0.15),
    bodySmall: _t(13.5, 20, FontWeight.w400, -0.1),
    labelLarge: _t(15.5, 21, FontWeight.w600, -0.2),
    labelMedium: _t(13, 18, FontWeight.w500, -0.05),
    labelSmall: _t(12, 16, FontWeight.w500, 0),
  );

  // ── 조립 ────────────────────────────────────────────────────────────────────

  static ThemeData _build(ColorScheme cs, Brightness b) {
    final bool light = b == Brightness.light;
    // 카드 = 바탕보다 한 단 위(밝음 = 흰색 · 어두움 = 살짝 밝은 면).
    final Color card = light
        ? cs.surfaceContainerLowest
        : cs.surfaceContainerLow;
    final ThemeData base = ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: cs,
      fontFamily: fontFamily,
      package: fontPackage,
      textTheme: _text(),
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );
    final TextTheme tt = base.textTheme;
    const BorderRadius r12 = BorderRadius.all(Radius.circular(12));
    const BorderRadius r16 = BorderRadius.all(Radius.circular(16));
    const BorderRadius r24 = BorderRadius.all(Radius.circular(24));
    // 누르는 면 · 입력칸 — 바탕 위에서도 흰 카드 위에서도 보이는 옅은 회색.
    final Color fill = light ? cs.surfaceContainerHigh : cs.surfaceContainer;

    return base.copyWith(
      extensions: <ThemeExtension<dynamic>>[
        if (light) AaqHeroTones.light else AaqHeroTones.dark,
      ],
      scaffoldBackgroundColor: cs.surface,
      canvasColor: cs.surface,
      dividerColor: cs.outlineVariant,
      splashColor: cs.onSurface.withValues(alpha: 0.05),
      highlightColor: cs.onSurface.withValues(alpha: 0.04),
      appBarTheme: AppBarTheme(
        backgroundColor: cs.surface,
        foregroundColor: cs.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 4,
        toolbarHeight: 60,
        titleTextStyle: tt.titleLarge?.copyWith(color: cs.onSurface),
      ),
      cardTheme: CardThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 6),
        shape: const RoundedRectangleBorder(borderRadius: r24),
        clipBehavior: Clip.antiAlias,
      ),
      dividerTheme: DividerThemeData(
        color: cs.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        minVerticalPadding: 14,
        iconColor: cs.onSurfaceVariant,
        titleTextStyle: tt.titleSmall?.copyWith(color: cs.onSurface),
        subtitleTextStyle: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        leadingAndTrailingTextStyle: tt.labelMedium?.copyWith(
          color: cs.onSurfaceVariant,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 56),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          shape: const RoundedRectangleBorder(borderRadius: r16),
          textStyle: tt.labelLarge?.copyWith(
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      // 둘째 버튼 — 테두리 대신 옅은 면.
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
          ),
          side: BorderSide.none,
          backgroundColor: fill,
          disabledBackgroundColor: fill.withValues(alpha: 0.5),
          foregroundColor: cs.onSurface,
          textStyle: tt.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: const RoundedRectangleBorder(borderRadius: r12),
          textStyle: tt.labelLarge,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          minimumSize: const Size(64, 48),
          backgroundColor: fill,
          foregroundColor: cs.onSurface,
          shape: const RoundedRectangleBorder(borderRadius: r16),
          textStyle: tt.labelLarge,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(Size(48, 44)),
          side: const WidgetStatePropertyAll<BorderSide>(BorderSide.none),
          shape: const WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: r16),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (Set<WidgetState> s) =>
                s.contains(WidgetState.selected) ? cs.onSurface : fill,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (Set<WidgetState> s) => s.contains(WidgetState.selected)
                ? cs.surface
                : cs.onSurfaceVariant,
          ),
          textStyle: WidgetStatePropertyAll<TextStyle?>(tt.labelLarge),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: card,
        selectedColor: cs.primaryContainer,
        // 누를 수 있는 칩만 선을 가진다 — 누를 수 없는 표식(선 없음)과 눈으로 갈린다.
        side: BorderSide(color: cs.outlineVariant, width: 1.2),
        shape: const StadiumBorder(),
        labelStyle: tt.labelMedium?.copyWith(
          color: cs.onSurface,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        showCheckmark: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        // 라이트는 반투명 — 흰 카드든 강조된 회색 카드든 늘 뒤보다 한 단계 짙다.
        fillColor: light ? cs.onSurface.withValues(alpha: 0.07) : fill,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 14,
        ),
        border: const _FieldBorder(),
        enabledBorder: const _FieldBorder(),
        disabledBorder: const _FieldBorder(),
        focusedBorder: _FieldBorder(BorderSide(color: cs.primary, width: 2)),
        errorBorder: _FieldBorder(BorderSide(color: cs.error, width: 1.5)),
        focusedErrorBorder: _FieldBorder(BorderSide(color: cs.error, width: 2)),
        labelStyle: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
        // 뜬 이름은 0.75 배로 그려진다 — 눈에 보이는 크기 12.75.
        floatingLabelStyle: tt.labelMedium?.copyWith(
          color: cs.onSurfaceVariant,
          fontSize: 17,
        ),
        hintStyle: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
        helperStyle: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
      ),
      // 탭바 — 고른 탭은 알약이 아니라 «채운 아이콘 + 진한 글자»로.
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 66,
        indicatorColor: Colors.transparent,
        overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
        iconTheme: WidgetStateProperty.resolveWith(
          (Set<WidgetState> s) => IconThemeData(
            size: 27,
            color: s.contains(WidgetState.selected) ? cs.onSurface : cs.outline,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (Set<WidgetState> s) => tt.labelSmall?.copyWith(
            color: s.contains(WidgetState.selected)
                ? cs.onSurface
                : cs.onSurfaceVariant,
            fontWeight: s.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: card,
        indicatorColor: cs.primaryContainer,
        selectedLabelTextStyle: tt.labelMedium?.copyWith(
          color: cs.onSurface,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: tt.labelMedium?.copyWith(
          color: cs.onSurfaceVariant,
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelStyle: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        unselectedLabelStyle: tt.titleSmall?.copyWith(
          fontWeight: FontWeight.w500,
        ),
        labelColor: cs.onSurface,
        unselectedLabelColor: cs.onSurfaceVariant,
        indicatorColor: cs.onSurface,
        dividerColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(28)),
        ),
        titleTextStyle: tt.titleLarge?.copyWith(color: cs.onSurface),
        contentTextStyle: tt.bodyMedium?.copyWith(color: cs.onSurface),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: cs.outlineVariant,
        dragHandleSize: const Size(40, 5),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: cs.inverseSurface,
        contentTextStyle: tt.bodyMedium?.copyWith(color: cs.onInverseSurface),
        actionTextColor: cs.inversePrimary,
        shape: const RoundedRectangleBorder(borderRadius: r16),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: cs.primary,
        linearTrackColor: cs.surfaceContainerHighest,
        linearMinHeight: 8,
        borderRadius: const BorderRadius.all(Radius.circular(4)),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(7)),
        ),
        side: BorderSide(color: cs.outline, width: 1.6),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        shape: const Border(),
        collapsedShape: const Border(),
        iconColor: cs.onSurfaceVariant,
        collapsedIconColor: cs.onSurfaceVariant,
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: cs.error,
        textColor: cs.onError,
        textStyle: tt.labelSmall?.copyWith(fontWeight: FontWeight.w700),
        largeSize: 20,
        padding: const EdgeInsets.symmetric(horizontal: 7),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: cs.inverseSurface, borderRadius: r12),
        textStyle: tt.bodySmall?.copyWith(color: cs.onInverseSurface),
      ),
    );
  }
}

/// 입력칸 테두리 — 채운 면 안에 이름이 들어가고, 고른 칸 · 틀린 칸만 선을 두른다.
///
/// 🔵 `OutlineInputBorder` 는 뜬 이름을 위 선에 걸친다 — 선이 없는 채운 칸에서는 면 모서리에 글자가 잘린 듯 보인다.
class _FieldBorder extends OutlineInputBorder {
  const _FieldBorder([BorderSide side = BorderSide.none])
    : super(
        borderSide: side,
        borderRadius: const BorderRadius.all(Radius.circular(16)),
      );

  @override
  bool get isOutline => false;

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is _FieldBorder
      ? _FieldBorder(BorderSide.lerp(a.borderSide, borderSide, t))
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is _FieldBorder
      ? _FieldBorder(BorderSide.lerp(borderSide, b.borderSide, t))
      : super.lerpTo(b, t);

  // 선에 이름 자리를 비우지 않는다(이름은 칸 안에 있다).
  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) => super.paint(canvas, rect, textDirection: textDirection);
}

/// 큰 면 하나의 색 — 바탕 · 그 위 글자 · 그 위 아이콘.
@immutable
class AaqHeroTone {
  /// 만든다.
  const AaqHeroTone({
    required this.tone,
    required this.ink,
    required this.mark,
  });

  /// 바탕.
  final Color tone;

  /// 글자.
  final Color ink;

  /// 아이콘 — 글자보다 색이 산다.
  final Color mark;

  static AaqHeroTone _lerp(AaqHeroTone a, AaqHeroTone b, double t) =>
      AaqHeroTone(
        tone: Color.lerp(a.tone, b.tone, t)!,
        ink: Color.lerp(a.ink, b.ink, t)!,
        mark: Color.lerp(a.mark, b.mark, t)!,
      );
}

/// 운영 홈 맨 위 상태 카드의 색(정상 · 지켜보기 · 정지).
///
/// 🔵 큰 면은 작은 아이콘 · 글자와 같은 색을 쓰지 않는다 — 어두운 화면에서 밝은 파스텔이 화면을 채우면 눈이 부시고 싸 보인다.
///    두 모드 모두 «깊은 바탕 + 옅은 글자 + 살아 있는 아이콘» 한 꼴이다.
@immutable
class AaqHeroTones extends ThemeExtension<AaqHeroTones> {
  /// 만든다.
  const AaqHeroTones({
    required this.normal,
    required this.watch,
    required this.stop,
  });

  /// 밝은 화면.
  static const AaqHeroTones light = AaqHeroTones(
    normal: AaqHeroTone(
      tone: Color(0xFF064D38),
      ink: Color(0xFFE8F8F0),
      mark: Color(0xFF8AE7C1),
    ),
    watch: AaqHeroTone(
      tone: Color(0xFF3E3583),
      ink: Color(0xFFF2F2FD),
      mark: Color(0xFFC7C8FE),
    ),
    stop: AaqHeroTone(
      tone: Color(0xFF9B171F),
      ink: Color(0xFFFDF2F1),
      mark: Color(0xFFFFC3BE),
    ),
  );

  /// 어두운 화면.
  static const AaqHeroTones dark = AaqHeroTones(
    normal: AaqHeroTone(
      tone: Color(0xFF0D412F),
      ink: Color(0xFFD6F3E6),
      mark: Color(0xFF73DCB3),
    ),
    watch: AaqHeroTone(
      tone: Color(0xFF353068),
      ink: Color(0xFFE7E8FA),
      mark: Color(0xFFB5B5FC),
    ),
    stop: AaqHeroTone(
      tone: Color(0xFF7A1B1D),
      ink: Color(0xFFFCE5E3),
      mark: Color(0xFFFFA098),
    ),
  );

  /// 정상.
  final AaqHeroTone normal;

  /// 지켜보기 · 축소.
  final AaqHeroTone watch;

  /// 중지 · 정지.
  final AaqHeroTone stop;

  @override
  AaqHeroTones copyWith({
    AaqHeroTone? normal,
    AaqHeroTone? watch,
    AaqHeroTone? stop,
  }) => AaqHeroTones(
    normal: normal ?? this.normal,
    watch: watch ?? this.watch,
    stop: stop ?? this.stop,
  );

  @override
  AaqHeroTones lerp(AaqHeroTones? other, double t) => other == null
      ? this
      : AaqHeroTones(
          normal: AaqHeroTone._lerp(normal, other.normal, t),
          watch: AaqHeroTone._lerp(watch, other.watch, t),
          stop: AaqHeroTone._lerp(stop, other.stop, t),
        );
}
