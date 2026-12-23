// lib/src/common/settings_common.dart
//
// 공용 조각 — SettingsAsOfLine · SettingsStaleBanner · SettingsSkeleton ·
// SettingsErrorView · settingsLevelLook.
//
// 🔴 배럴(lib/ui_settings.dart)에 export 하지 않는다 — 화면 파일이 상대 경로로 import.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';

import '../../l10n/labels.dart';

// ── Level look ─────────────────────────────────────────────────────────────────

/// UiLevel 5값 → (아이콘, 색) 쌍.
(IconData, Color) settingsLevelLook(ColorScheme cs, UiLevel l) => switch (l) {
  UiLevel.ok => (Icons.check_circle_outline, cs.primary),
  UiLevel.info => (Icons.info_outline, cs.onSurfaceVariant),
  UiLevel.watch => (Icons.visibility_outlined, cs.tertiary),
  UiLevel.act => (Icons.error_outline, cs.secondary),
  UiLevel.blocked => (Icons.block, cs.error),
};

/// 상태 아이콘 칸 — [settingsLevelLook] 아이콘을 옅은 상태 색 면 위에.
class SettingsLevelTile extends StatelessWidget {
  const SettingsLevelTile({super.key, required this.level, this.iconKey});

  final UiLevel level;

  /// 아이콘에 붙는 키(화면 시험이 아이콘 · 색을 찾는 자리).
  final Key? iconKey;

  @override
  Widget build(BuildContext context) {
    final (IconData, Color) look = settingsLevelLook(
      Theme.of(context).colorScheme,
      level,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: look.$2.withValues(alpha: 0.1),
        borderRadius: const BorderRadius.all(Radius.circular(13)),
      ),
      child: SizedBox.square(
        dimension: 42,
        child: Center(
          child: Icon(look.$1, key: iconKey, size: 24, color: look.$2),
        ),
      ),
    );
  }
}

// ── Text roles · panel (모양만 — 글자 · 순서 · 키는 화면이 정한다) ─────────────

/// 묶음 제목 — 한 묶음의 이름이나 지금 값.
TextStyle? settingsHeadStyle(BuildContext context) =>
    Theme.of(context).textTheme.titleMedium;

/// 줄 제목 — 한 줄이 무엇인지.
TextStyle? settingsTitleStyle(BuildContext context) =>
    Theme.of(context).textTheme.titleSmall;

/// 보조 줄 — 마지막 확인 시각 · 설명 · 식별자.
TextStyle? settingsQuietStyle(BuildContext context) {
  final ThemeData th = Theme.of(context);
  return th.textTheme.bodySmall?.copyWith(
    color: th.colorScheme.onSurfaceVariant,
  );
}

/// 함께 읽는 줄들의 묶음 — 카드 한 장.
class SettingsPanel extends StatelessWidget {
  const SettingsPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;

  /// 줄마다 눌리는 묶음(목록)은 [EdgeInsets.zero] — 눌림 표시가 카드 끝까지 닿는다.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: padding,
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

// ── As-of line ─────────────────────────────────────────────────────────────────

/// 기준일 고지 — 맨 아래 흐린 글씨(05 §0-4).
class SettingsAsOfLine extends StatelessWidget {
  const SettingsAsOfLine({super.key, required this.asOf});

  final AsOf asOf;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Text(asOf.label, style: settingsQuietStyle(context)),
    );
  }
}

// ── Stale banner ───────────────────────────────────────────────────────────────

/// 오래된 데이터 배너 — 맨 위.
class SettingsStaleBanner extends StatelessWidget {
  const SettingsStaleBanner({super.key, required this.asOf});

  final AsOf asOf;

  @override
  Widget build(BuildContext context) {
    final String? staleLabel = asOf.staleLabel;
    final ThemeData th = Theme.of(context);
    final Color ink = th.colorScheme.onTertiaryContainer;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: th.colorScheme.tertiaryContainer,
          borderRadius: const BorderRadius.all(Radius.circular(20)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                SettingsLabels.staleBannerTitle,
                style: th.textTheme.titleSmall?.copyWith(color: ink),
              ),
              if (staleLabel != null)
                Text(
                  staleLabel,
                  style: th.textTheme.bodySmall?.copyWith(color: ink),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Skeleton ───────────────────────────────────────────────────────────────────

/// 로딩 스켈레톤 — 스피너 없음.
class SettingsSkeleton extends StatelessWidget {
  const SettingsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      itemCount: 6,
      itemBuilder: (BuildContext context, int index) => const Card(
        margin: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: SizedBox(height: 72),
      ),
    );
  }
}

// ── Error view ─────────────────────────────────────────────────────────────────

/// 에러 상태 — 재시도 버튼 + 선택적 기준일 레이블.
class SettingsErrorView extends StatelessWidget {
  const SettingsErrorView({
    super.key,
    required this.onRetry,
    this.lastAsOfLabel,
  });

  final VoidCallback onRetry;
  final String? lastAsOfLabel;

  @override
  Widget build(BuildContext context) {
    final String? label = lastAsOfLabel;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.cloud_off_rounded,
            size: 44,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: 14),
          if (label != null) ...<Widget>[
            Text(label, style: settingsQuietStyle(context)),
            const SizedBox(height: 14),
          ],
          FilledButton(onPressed: onRetry, child: Text(SettingsLabels.retry)),
        ],
      ),
    );
  }
}
