// lib/src/theme/aaq_theme.dart — 공용 테마 «차분한 계기판» (운영 앱 · 뷰어 iOS 가 같이 쓴다)
//
// 🔵 셸 몫(Scaffold · AppBar · SafeArea 와 같은 자리) — 화면 본문은 색 · 글자를 Theme 에서만 꺼낸다.
//    이 파일만 바꾸면 전 화면의 색 · 글자 · 카드 · 버튼 · 칩 · 입력칸 · 앱바 · 탭바가 함께 바뀐다.
// 🔴 주 색 = 청록. 한국식 손익 색(오름 = 빨강 · 내림 = 파랑)과 겹치지 않게 빨강 · 파랑을 주 색으로 쓰지 않는다.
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

  /// 청록 잉크 — 주 색의 씨앗.
  static const Color _teal = Color(0xFF0E5E63);

  static ColorScheme _lightScheme() =>
      ColorScheme.fromSeed(
        seedColor: _teal,
        dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
      ).copyWith(
        primary: _teal,
        onPrimary: const Color(0xFFFFFFFF),
        primaryContainer: const Color(0xFFCFE8E6),
        onPrimaryContainer: const Color(0xFF04363A),
        secondary: const Color(0xFF4A6266),
        onSecondary: const Color(0xFFFFFFFF),
        secondaryContainer: const Color(0xFFDCE6E7),
        onSecondaryContainer: const Color(0xFF16292C),
        // 모의 모드 띠 · 진행 중 — 청록과 갈리는 차분한 보라 회색.
        tertiary: const Color(0xFF55578F),
        onTertiary: const Color(0xFFFFFFFF),
        tertiaryContainer: const Color(0xFFE2E1F5),
        onTertiaryContainer: const Color(0xFF1D1F52),
        error: const Color(0xFFB42318),
        onError: const Color(0xFFFFFFFF),
        errorContainer: const Color(0xFFFCE4E1),
        onErrorContainer: const Color(0xFF5E0B05),
        // 면 — 바탕은 차가운 광물 회색, 카드는 흰색(한 단 위).
        surface: const Color(0xFFF1F4F5),
        onSurface: const Color(0xFF17242A),
        onSurfaceVariant: const Color(0xFF56666D),
        surfaceContainerLowest: const Color(0xFFFFFFFF),
        surfaceContainerLow: const Color(0xFFF7F9FA),
        surfaceContainer: const Color(0xFFEAEFF0),
        surfaceContainerHigh: const Color(0xFFE4EAEC),
        surfaceContainerHighest: const Color(0xFFDDE4E6),
        outline: const Color(0xFF85959A),
        outlineVariant: const Color(0xFFD3DBDE),
        inverseSurface: const Color(0xFF223035),
        onInverseSurface: const Color(0xFFE9F0F1),
        inversePrimary: const Color(0xFF7FD3CC),
      );

  static ColorScheme _darkScheme() =>
      ColorScheme.fromSeed(
        seedColor: _teal,
        brightness: Brightness.dark,
        dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
      ).copyWith(
        primary: const Color(0xFF5FC7C0),
        onPrimary: const Color(0xFF00363A),
        primaryContainer: const Color(0xFF0B4C50),
        onPrimaryContainer: const Color(0xFFBDEDEA),
        secondary: const Color(0xFFA9C2C5),
        onSecondary: const Color(0xFF14282B),
        secondaryContainer: const Color(0xFF2A3E41),
        onSecondaryContainer: const Color(0xFFD3E6E8),
        tertiary: const Color(0xFFB9BAF0),
        onTertiary: const Color(0xFF262960),
        tertiaryContainer: const Color(0xFF3B3E77),
        onTertiaryContainer: const Color(0xFFE2E1FF),
        error: const Color(0xFFFF8A7E),
        onError: const Color(0xFF5E0B05),
        errorContainer: const Color(0xFF7A1A12),
        onErrorContainer: const Color(0xFFFFDAD5),
        surface: const Color(0xFF0F1719),
        onSurface: const Color(0xFFE3EBEC),
        onSurfaceVariant: const Color(0xFF9DB0B5),
        surfaceContainerLowest: const Color(0xFF0A1113),
        surfaceContainerLow: const Color(0xFF152023),
        surfaceContainer: const Color(0xFF192428),
        surfaceContainerHigh: const Color(0xFF1F2C30),
        surfaceContainerHighest: const Color(0xFF263539),
        outline: const Color(0xFF6E8187),
        outlineVariant: const Color(0xFF2F4146),
        inverseSurface: const Color(0xFFE3EBEC),
        onInverseSurface: const Color(0xFF223035),
        inversePrimary: _teal,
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

  static TextTheme _text() => TextTheme(
    displayLarge: _t(48, 56, FontWeight.w700, -1.2),
    displayMedium: _t(40, 48, FontWeight.w700, -1.0),
    displaySmall: _t(32, 40, FontWeight.w700, -0.8),
    headlineLarge: _t(28, 36, FontWeight.w700, -0.6),
    headlineMedium: _t(24, 32, FontWeight.w700, -0.5),
    headlineSmall: _t(21, 29, FontWeight.w700, -0.4),
    titleLarge: _t(19, 26, FontWeight.w600, -0.3),
    titleMedium: _t(16.5, 24, FontWeight.w600, -0.2),
    titleSmall: _t(15, 21, FontWeight.w600, -0.15),
    bodyLarge: _t(16, 25, FontWeight.w400, -0.15),
    bodyMedium: _t(15, 23, FontWeight.w400, -0.1),
    bodySmall: _t(13, 19, FontWeight.w400, -0.05),
    labelLarge: _t(15, 20, FontWeight.w600, -0.1),
    labelMedium: _t(13, 18, FontWeight.w500, 0),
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
    const BorderRadius r8 = BorderRadius.all(Radius.circular(8));
    const BorderRadius r12 = BorderRadius.all(Radius.circular(12));
    final BorderSide hair = BorderSide(color: cs.outlineVariant);

    return base.copyWith(
      scaffoldBackgroundColor: cs.surface,
      canvasColor: cs.surface,
      dividerColor: cs.outlineVariant,
      appBarTheme: AppBarTheme(
        backgroundColor: cs.surface,
        foregroundColor: cs.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 4,
        titleTextStyle: tt.titleLarge?.copyWith(color: cs.onSurface),
        shape: Border(bottom: hair),
      ),
      cardTheme: CardThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
        shape: RoundedRectangleBorder(borderRadius: r12, side: hair),
        clipBehavior: Clip.antiAlias,
      ),
      dividerTheme: DividerThemeData(
        color: cs.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 12,
        iconColor: cs.onSurfaceVariant,
        titleTextStyle: tt.titleSmall?.copyWith(color: cs.onSurface),
        subtitleTextStyle: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        leadingAndTrailingTextStyle: tt.labelMedium?.copyWith(
          color: cs.onSurfaceVariant,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: const RoundedRectangleBorder(borderRadius: r12),
          textStyle: tt.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: const RoundedRectangleBorder(borderRadius: r12),
          side: BorderSide(color: cs.outline),
          foregroundColor: cs.onSurface,
          textStyle: tt.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 44),
          shape: const RoundedRectangleBorder(borderRadius: r8),
          textStyle: tt.labelLarge,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          minimumSize: const Size(64, 48),
          backgroundColor: cs.secondaryContainer,
          foregroundColor: cs.onSecondaryContainer,
          shape: const RoundedRectangleBorder(borderRadius: r12),
          textStyle: tt.labelLarge,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: card,
        selectedColor: cs.primaryContainer,
        side: hair,
        shape: const RoundedRectangleBorder(borderRadius: r8),
        labelStyle: tt.labelMedium?.copyWith(color: cs.onSurface),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        showCheckmark: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(borderRadius: r12, borderSide: hair),
        enabledBorder: OutlineInputBorder(borderRadius: r12, borderSide: hair),
        focusedBorder: OutlineInputBorder(
          borderRadius: r12,
          borderSide: BorderSide(color: cs.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: r12,
          borderSide: BorderSide(color: cs.error),
        ),
        labelStyle: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
        hintStyle: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
        helperStyle: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: cs.primaryContainer,
        indicatorShape: const RoundedRectangleBorder(borderRadius: r12),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (Set<WidgetState> s) => tt.labelMedium?.copyWith(
            color: s.contains(WidgetState.selected)
                ? cs.onSurface
                : cs.onSurfaceVariant,
            fontWeight: s.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: card,
        indicatorColor: cs.primaryContainer,
        selectedLabelTextStyle: tt.labelMedium?.copyWith(
          color: cs.onSurface,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelTextStyle: tt.labelMedium?.copyWith(
          color: cs.onSurfaceVariant,
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelStyle: tt.titleSmall,
        unselectedLabelStyle: tt.titleSmall?.copyWith(
          fontWeight: FontWeight.w500,
        ),
        labelColor: cs.onSurface,
        unselectedLabelColor: cs.onSurfaceVariant,
        indicatorColor: cs.primary,
        dividerColor: cs.outlineVariant,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(18)),
        ),
        titleTextStyle: tt.titleLarge?.copyWith(color: cs.onSurface),
        contentTextStyle: tt.bodyMedium?.copyWith(color: cs.onSurface),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: cs.outline,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: cs.inverseSurface,
        contentTextStyle: tt.bodyMedium?.copyWith(color: cs.onInverseSurface),
        actionTextColor: cs.inversePrimary,
        shape: const RoundedRectangleBorder(borderRadius: r12),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: cs.primary,
        linearTrackColor: cs.surfaceContainerHighest,
        linearMinHeight: 6,
        borderRadius: const BorderRadius.all(Radius.circular(3)),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(5)),
        ),
        side: BorderSide(color: cs.outline, width: 1.5),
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
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: cs.inverseSurface, borderRadius: r8),
        textStyle: tt.bodySmall?.copyWith(color: cs.onInverseSurface),
      ),
    );
  }
}
