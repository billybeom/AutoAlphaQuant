// lib/src/common/shell_common.dart
//
// 공용 조각 — ShellAsOfHeader · ShellStaleBanner · ShellSkeleton ·
// ShellErrorView · ShellPlaceholder · 모양 조각(ShellIconTile · ShellPill · ShellEmpty).
//
// 🔴 배럴(lib/ui_shell.dart)에 export 하지 않는다 — R13b 가 상대 경로로 import.
// 🔴 Scaffold·AppBar·SafeArea 없음(OpsRhythm 본문 규칙).

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';

import '../../l10n/labels.dart';

// ── As-of header ───────────────────────────────────────────────────────────────

/// 기준일 고지 — 맨 위(M6 JournalAsOfHeader 같은 모양).
class ShellAsOfHeader extends StatelessWidget {
  const ShellAsOfHeader({super.key, required this.asOf});

  final AsOf asOf;

  @override
  Widget build(BuildContext context) {
    final ThemeData th = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
      child: Text(
        asOf.label,
        style: th.textTheme.bodySmall?.copyWith(
          color: th.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

// ── 모양 조각 ──────────────────────────────────────────────────────────────────

/// 아이콘 칸 — 옅은 색 면 위의 아이콘. 줄 맨 앞에서 «무엇에 대한 줄인지»를 맡는다.
class ShellIconTile extends StatelessWidget {
  const ShellIconTile({
    super.key,
    required this.icon,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background ?? cs.surfaceContainer,
        borderRadius: const BorderRadius.all(Radius.circular(13)),
      ),
      child: SizedBox.square(
        dimension: 42,
        child: Icon(icon, size: 22, color: foreground ?? cs.onSurface),
      ),
    );
  }
}

/// 알약 표식 — 짧은 상태 · 남은 날짜. 누를 수 없다.
class ShellPill extends StatelessWidget {
  const ShellPill({
    super.key,
    required this.text,
    this.textKey,
    this.background,
    this.foreground,
  });

  final String text;

  /// 글자에 붙는 키(화면 시험이 글자를 찾는 자리).
  final Key? textKey;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final ThemeData th = Theme.of(context);
    final ColorScheme cs = th.colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: background ?? cs.surfaceContainer,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        child: Text(
          text,
          key: textKey,
          style: th.textTheme.labelMedium?.copyWith(
            color: foreground ?? cs.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// 보조 줄 — 기준 시각 · 설명 · 식별자처럼 흐리게 읽히는 글자.
TextStyle? shellQuietStyle(BuildContext context) {
  final ThemeData th = Theme.of(context);
  return th.textTheme.bodySmall?.copyWith(
    color: th.colorScheme.onSurfaceVariant,
  );
}

/// 함께 읽는 것들의 묶음 — 카드 한 장(본문 여백 20).
class ShellPanel extends StatelessWidget {
  const ShellPanel({super.key, required this.child, this.color});

  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) => Card(
    color: color,
    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

/// 줄 묶음 — 카드 한 장 안에 줄을 쌓고 사이에 가는 선을 긋는다. 줄마다 눌린다.
class ShellRowGroup extends StatelessWidget {
  const ShellRowGroup({super.key, required this.rows, this.indent = 74});

  final List<Widget> rows;

  /// 가는 선의 왼쪽 들여쓰기 — 기본 = 아이콘 칸 다음 글자 자리.
  final double indent;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final (int i, Widget r) in rows.indexed) ...<Widget>[
            if (i > 0) Divider(height: 1, indent: indent, endIndent: 20),
            r,
          ],
        ],
      ),
    ),
  );
}

/// 빈 상태 — 가운데 한 문장(엔진 · 화면 문구 그대로).
class ShellEmpty extends StatelessWidget {
  const ShellEmpty({super.key, required this.text, required this.icon});

  final Text text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final ThemeData th = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 72, 32, 32),
      child: Column(
        children: <Widget>[
          Icon(icon, size: 44, color: th.colorScheme.outline),
          const SizedBox(height: 14),
          DefaultTextStyle.merge(
            style: TextStyle(color: th.colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center,
            child: text,
          ),
        ],
      ),
    );
  }
}

// ── Stale banner ───────────────────────────────────────────────────────────────

/// 오래된 데이터 배너.
class ShellStaleBanner extends StatelessWidget {
  const ShellStaleBanner({super.key, required this.asOf});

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
          borderRadius: const BorderRadius.all(Radius.circular(18)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                ShellLabels.staleBannerTitle,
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

// ── Hold banner ────────────────────────────────────────────────────────────────

/// hold 줄 — 엔진 문장(SafetyState.holdLabels)을 받은 차례대로 · 줄마다 같은 꼴(01 §44 K295).
class ShellHoldBanner extends StatelessWidget {
  const ShellHoldBanner({super.key, required this.labels});

  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Card(
      color: cs.tertiaryContainer,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: <Widget>[
            for (final (int i, String l) in labels.indexed)
              Row(
                key: ValueKey<String>('hold-line-$i'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    Icons.pause_circle_outline,
                    color: cs.onTertiaryContainer,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l,
                      style: TextStyle(color: cs.onTertiaryContainer),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

// ── Skeleton ───────────────────────────────────────────────────────────────────

/// 로딩 스켈레톤 — 스피너 없음.
class ShellSkeleton extends StatelessWidget {
  const ShellSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      itemCount: 6,
      itemBuilder: (BuildContext context, int index) => const Card(
        margin: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: SizedBox(height: 132),
      ),
    );
  }
}

// ── Error view ─────────────────────────────────────────────────────────────────

/// 에러 상태 — 재시도 버튼 + 선택적 기준일 레이블.
class ShellErrorView extends StatelessWidget {
  const ShellErrorView({super.key, required this.onRetry, this.lastAsOfLabel});

  final VoidCallback onRetry;
  final String? lastAsOfLabel;

  @override
  Widget build(BuildContext context) {
    final String? label = lastAsOfLabel;
    final ThemeData th = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: <Widget>[
          if (label != null)
            Text(
              label,
              textAlign: TextAlign.center,
              style: th.textTheme.bodySmall?.copyWith(
                color: th.colorScheme.onSurfaceVariant,
              ),
            ),
          FilledButton(
            onPressed: onRetry,
            child: const Text(ShellLabels.retry),
          ),
        ],
      ),
    );
  }
}

// ── Placeholder ────────────────────────────────────────────────────────────────

/// 빈 자리 — 글자 없는 SizedBox.expand().
class ShellPlaceholder extends StatelessWidget {
  const ShellPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox.expand();
  }
}
