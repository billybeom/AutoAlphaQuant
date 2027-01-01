// lib/src/common/journal_common.dart
//
// 공통 위젯 — J-1·J-2·J-3·J-5 에서 재사용되는 부품.
//
// 🔴 이 파일은 배럴(lib/ui_journal.dart)에 export 하지 않는다(02 §주입 구조).
// 🔴 렌더 불변 «순수 이동» — 패딩·순서·위젯 종류·조건은 timeline.dart 원본 그대로.

import 'dart:math' as math;

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/labels.dart';
import '../timeline.dart';

// ── Tone color helper ─────────────────────────────────────────────────────────

/// 사유 칩·상태 칩의 배경색 — [ChipTone] → [colorScheme] 매핑.
///
/// 🔴 값이 아닌 [colorScheme] 기반이라 색 리터럴을 쓰지 않는다.
Color journalToneColor(BuildContext context, ChipTone tone) {
  final ColorScheme cs = Theme.of(context).colorScheme;
  return switch (tone) {
    ChipTone.caution => cs.errorContainer,
    ChipTone.blocked => cs.error,
    ChipTone.neutral => cs.surfaceContainerHighest,
    ChipTone.prevented => cs.surfaceContainerHighest,
  };
}

/// [journalToneColor] 위에 얹는 글자색 — 짝을 맞춘다(대비 확보).
Color journalToneInk(BuildContext context, ChipTone tone) {
  final ColorScheme cs = Theme.of(context).colorScheme;
  return switch (tone) {
    ChipTone.caution => cs.onErrorContainer,
    ChipTone.blocked => cs.onError,
    ChipTone.neutral => cs.onSurface,
    ChipTone.prevented => cs.onSurface,
  };
}

// ── Text roles · tags (모양만 — 글자 · 순서 · 키는 화면이 정한다) ─────────────

/// 보조 줄 — 기준 시각 · 수수료 · 출처처럼 «읽어도 되고 안 읽어도 되는» 글자.
TextStyle? journalQuietStyle(BuildContext context) {
  final ThemeData th = Theme.of(context);
  return th.textTheme.bodySmall?.copyWith(
    color: th.colorScheme.onSurfaceVariant,
  );
}

/// 표식 글자 — 칸보다 긴 글을 자르지 않고 다음 줄로 넘긴다(R498).
///
/// Chip 의 글자는 기본이 한 줄이라 긴 사유의 끝이 흐려지며 사라졌다.
/// 🔴 여백을 Chip 이 아니라 여기서 준다(부르는 쪽은 `padding` · `labelPadding` = 0) — Chip 은
/// 여백을 빼지 않은 폭으로 높이를 먼저 재서, 여백만큼 모자라 접힌 줄은 아래가 잘린다.
/// 한 줄짜리의 크기와 글자 자리는 Chip 이 여백을 줄 때와 같다(차이 1px 안).
class _TagLabel extends StatelessWidget {
  const _TagLabel(this.label, {this.style});

  final String label;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final EdgeInsets chip =
        ChipTheme.of(context).padding?.resolve(Directionality.of(context)) ??
        const EdgeInsets.all(8);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        chip.left + 8,
        math.max(chip.top, 6),
        chip.right + 8,
        math.max(chip.bottom, 6),
      ),
      child: Text(label, style: style, softWrap: true, maxLines: 8),
    );
  }
}

/// 누를 수 없는 표식 — 테두리 없이 채운다. 누를 수 있는 칩(테두리)과 눈으로 갈린다.
class JournalTag extends StatelessWidget {
  const JournalTag({
    super.key,
    required this.label,
    this.background,
    this.foreground,
    this.avatar,
  });

  final String label;
  final Color? background;
  final Color? foreground;
  final Widget? avatar;

  @override
  Widget build(BuildContext context) {
    final ThemeData th = Theme.of(context);
    final TextStyle? style = th.textTheme.labelMedium?.copyWith(
      color: foreground ?? th.colorScheme.onSurface,
    );
    // 그림이 앞에 붙는 표식은 짧은 상태 이름뿐이라 Chip 의 한 줄 그대로 둔다.
    final bool wraps = avatar == null;
    return Chip(
      avatar: avatar,
      label: wraps ? _TagLabel(label, style: style) : Text(label, style: style),
      padding: wraps ? EdgeInsets.zero : null,
      labelPadding: wraps ? EdgeInsets.zero : null,
      backgroundColor: background ?? th.colorScheme.surfaceContainerHigh,
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}

/// 카드 안의 옅은 면 — 그 카드의 «답»(방향 · 수량 · 가격)을 담는다.
class JournalInset extends StatelessWidget {
  const JournalInset({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainer,
      borderRadius: const BorderRadius.all(Radius.circular(16)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

/// 상태 알약 — 상태 색 점 + 글자. 누를 수 없다.
class JournalStatePill extends StatelessWidget {
  const JournalStatePill({super.key, required this.color, required this.text});

  final Color color;
  final Text text;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: color.withValues(alpha: 0.12),
      shape: const StadiumBorder(),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.circle, size: 8, color: color),
          const SizedBox(width: 7),
          Flexible(child: text),
        ],
      ),
    ),
  );
}

/// 빈 상태 — 가운데 한 문장(엔진 · 화면 문구 그대로).
class JournalEmpty extends StatelessWidget {
  const JournalEmpty({super.key, required this.text, required this.icon});

  final Text text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 56, 32, 40),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: <Widget>[
            Icon(icon, size: 44, color: cs.outline),
            const SizedBox(height: 14),
            DefaultTextStyle.merge(
              style: TextStyle(color: cs.onSurfaceVariant),
              textAlign: TextAlign.center,
              child: text,
            ),
          ],
        ),
      ),
    );
  }
}

/// «이름 값» 한 쌍 — 이름은 흐리게, 값은 또렷하게.
class JournalPair extends StatelessWidget {
  const JournalPair({
    super.key,
    required this.label,
    required this.value,
    this.extra,
  });

  final String label;
  final String value;

  /// 값 뒤에 붙는 둘째 값(비중 등).
  final String? extra;

  @override
  Widget build(BuildContext context) {
    final TextStyle? strong = Theme.of(context).textTheme.labelLarge;
    final String? second = extra;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: <Widget>[
        Text(label, style: journalQuietStyle(context)),
        const SizedBox(width: 6),
        Flexible(child: Text(value, style: strong)),
        if (second != null) ...<Widget>[
          const SizedBox(width: 6),
          Flexible(child: Text(second, style: strong)),
        ],
      ],
    );
  }
}

/// 저널 본문의 «항목 이름 + 내용» — J-4 · J-3R 이 같은 꼴을 쓴다.
class JournalField extends StatelessWidget {
  const JournalField({super.key, required this.label, required this.text});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ThemeData th = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: th.textTheme.labelMedium?.copyWith(
              color: th.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(text),
        ],
      ),
    );
  }
}

// ── As-of header ──────────────────────────────────────────────────────────────

class JournalAsOfHeader extends StatelessWidget {
  const JournalAsOfHeader({super.key, required this.asOf});

  final AsOf asOf;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Text(asOf.label, style: journalQuietStyle(context)),
    );
  }
}

// ── Stale banner (F3 / A4) ────────────────────────────────────────────────────

class JournalStaleBanner extends StatelessWidget {
  const JournalStaleBanner({super.key, required this.asOf});

  final AsOf asOf;

  @override
  Widget build(BuildContext context) {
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
                JournalLabels.staleBannerTitle,
                style: th.textTheme.titleSmall?.copyWith(color: ink),
              ),
              if (asOf.staleLabel != null)
                Text(
                  asOf.staleLabel!,
                  style: th.textTheme.bodySmall?.copyWith(color: ink),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Blocking flags — top-2 cards + overflow count (F4 / A5) ──────────────────

class JournalBlockingFlags extends StatelessWidget {
  const JournalBlockingFlags({super.key, required this.flags});

  /// Already filtered to blocking-only (not markerOnly). Engine-sorted order.
  final List<BlockFlag> flags;

  @override
  Widget build(BuildContext context) {
    final int overflowCount = flags.length > 2 ? flags.length - 2 : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ...flags.take(2).map((BlockFlag f) => _BlockFlagCard(flag: f)),
        if (overflowCount > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Text('+$overflowCount'),
          ),
      ],
    );
  }
}

/// ⓔ Banner card — arrow present only when clearDeepLink is non-null (§11-4).
class _BlockFlagCard extends ConsumerWidget {
  const _BlockFlagCard({required this.flag});

  final BlockFlag flag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? clearLink = flag.clearDeepLink;
    final ThemeData th = Theme.of(context);
    final Color ink = th.colorScheme.onErrorContainer;
    return Card(
      color: th.colorScheme.errorContainer,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.warning_amber_rounded, color: th.colorScheme.error),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    flag.label,
                    style: th.textTheme.titleSmall?.copyWith(color: ink),
                  ),
                ),
                // ⓔ arrow ABSENT (not disabled) when clearDeepLink == null
                if (clearLink != null)
                  IconButton(
                    icon: Icon(Icons.arrow_forward_ios, size: 16, color: ink),
                    onPressed: () =>
                        ref.read(journalLinkOpenerProvider).open(clearLink),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(flag.clearInstruction, style: TextStyle(color: ink)),
            // ⓔ checkpointLabel — rendered only when non-null
            if (flag.checkpointLabel != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  flag.checkpointLabel!,
                  style: th.textTheme.bodySmall?.copyWith(color: ink),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Marker-only flags — grey info chip row (F4b / A5) ─────────────────────────

class JournalMarkerChips extends StatelessWidget {
  const JournalMarkerChips({super.key, required this.flags});

  /// Already filtered to markerOnly flags.
  final List<BlockFlag> flags;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: flags
            .map(
              (BlockFlag f) => JournalTag(
                label: f.label,
                background: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest,
              ),
            )
            .toList(growable: false),
      ),
    );
  }
}

// ── Reason chip with optional tap ─────────────────────────────────────────────

class JournalReasonChip extends ConsumerWidget {
  const JournalReasonChip({super.key, required this.chip});

  final ReasonChip chip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? link = chip.detailDeepLink;
    if (link != null) {
      return ActionChip(
        label: _TagLabel(chip.label),
        padding: EdgeInsets.zero,
        labelPadding: EdgeInsets.zero,
        onPressed: () => ref.read(journalLinkOpenerProvider).open(link),
      );
    }
    return JournalTag(label: chip.label);
  }
}

// ── Journal entry card ────────────────────────────────────────────────────────

/// ⓐ Renders display strings (*Text · sideLabel) — never raw values.
/// ⓑ No screen-side hiding — *Text already contains "숨김" / "120주?" from engine.
/// ⓔ [tappable] = true: row tap opens entry.detailDeepLink; null → no reaction.
///    [tappable] = false: InkWell is absent (e.g. fill rows in J-2).
class JournalEntryCard extends ConsumerWidget {
  const JournalEntryCard({
    super.key,
    required this.entry,
    this.tappable = true,
  });

  final TradeJournalEntry entry;
  final bool tappable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isPrevented = entry.statusTone == ChipTone.prevented;
    final String? detailLink = entry.detailDeepLink;
    final TextTheme tt = Theme.of(context).textTheme;
    final TextStyle? quiet = journalQuietStyle(context);

    Widget card = Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // ── Status / deviation / prevented chips ───────────────────────
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: <Widget>[
                if (entry.mode.isSim)
                  const JournalTag(label: JournalLabels.simulation),
                JournalTag(label: entry.statusLabel),
                if (entry.deviation.isDeviation)
                  JournalTag(label: entry.deviation.label),
                if (isPrevented) const Icon(Icons.lock_outline, size: 18),
              ],
            ),
            const SizedBox(height: 12),
            // ── Symbol + account alias ─────────────────────────────────────
            Text(entry.symbolLabel, style: tt.titleMedium),
            if (entry.accountAlias != null)
              Text(entry.accountAlias!, style: quiet),
            const SizedBox(height: 12),
            // ── ⓐ Direction and values — *Text only; raw values not shown ─
            // 방향 · 수량 · 가격 = 이 카드의 답 → 옅은 면에 한 줄로 크게.
            JournalInset(
              child: Wrap(
                spacing: 14,
                runSpacing: 2,
                children: <Widget>[
                  Text(entry.sideLabel, style: tt.titleSmall),
                  Text(entry.quantityText, style: tt.titleSmall),
                  Text(entry.priceText, style: tt.titleSmall),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // ── 비용 · Metadata — 보조 줄 ──────────────────────────────────
            Wrap(
              spacing: 12,
              runSpacing: 2,
              children: <Widget>[
                Text(
                  '${JournalLabels.commission}: ${entry.commissionText}',
                  style: quiet,
                ),
                Text('${JournalLabels.tax}: ${entry.taxText}', style: quiet),
                Text(entry.visibilityLabel, style: quiet),
                Text(entry.originLabel, style: quiet),
                if (entry.backdate.isBackdated)
                  Text(entry.backdate.label, style: quiet),
                Text(entry.costSourceLabel, style: quiet),
              ],
            ),
            if (entry.reasons.isNotEmpty) const SizedBox(height: 12),
            // ── ⓔ Reason chips — chip tap opens chip.detailDeepLink ───────
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: <Widget>[
                ...entry.reasons
                    .take(3)
                    .map((ReasonChip r) => JournalReasonChip(chip: r)),
                if (entry.reasons.length > 3)
                  Text('+${entry.reasons.length - 3}', style: quiet),
              ],
            ),
          ],
        ),
      ),
    );

    // Greyscale filter for SIM rows (F5 / A6).
    if (entry.mode.isSim) {
      card = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: card,
      );
    }

    // ⓔ Row tap — present only when tappable == true AND detailDeepLink is non-null.
    if (tappable && detailLink != null) {
      return InkWell(
        onTap: () => ref.read(journalLinkOpenerProvider).open(detailLink),
        child: card,
      );
    }
    return card;
  }
}

// ── Skeleton (loading state) ──────────────────────────────────────────────────

class JournalSkeleton extends StatelessWidget {
  const JournalSkeleton({super.key});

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

// ── Error state ───────────────────────────────────────────────────────────────

class JournalErrorView extends StatelessWidget {
  const JournalErrorView({
    super.key,
    required this.onRetry,
    this.lastAsOfLabel,
  });

  final VoidCallback onRetry;
  final String? lastAsOfLabel;

  @override
  Widget build(BuildContext context) {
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
          if (lastAsOfLabel != null) ...<Widget>[
            Text(lastAsOfLabel!, style: journalQuietStyle(context)),
            const SizedBox(height: 14),
          ],
          FilledButton(
            onPressed: onRetry,
            child: const Text(JournalLabels.retry),
          ),
        ],
      ),
    );
  }
}

// ── 🆕 R3 — 공통 배너 조각(J-4 · 01 §16-8 K17) ─────────────────────────────

/// 차단 카드(최대 2 + 넘침 수)와 표식 칩 — 받은 순서 그대로. 차단/표식 분리는 여기 한 곳.
class JournalSafetyBanners extends StatelessWidget {
  const JournalSafetyBanners({super.key, required this.safety});

  final SafetyState? safety;

  @override
  Widget build(BuildContext context) {
    final List<BlockFlag> flags = safety?.activeFlags ?? <BlockFlag>[];
    final List<BlockFlag> blockingFlags = flags
        .where((BlockFlag f) => !FlagIds.markerOnly.contains(f.flagId))
        .toList();
    final List<BlockFlag> markerFlags = flags
        .where((BlockFlag f) => FlagIds.markerOnly.contains(f.flagId))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (blockingFlags.isNotEmpty)
          JournalBlockingFlags(flags: blockingFlags),
        if (markerFlags.isNotEmpty) JournalMarkerChips(flags: markerFlags),
      ],
    );
  }
}

/// 고르는 칸의 바탕 — 글자 입력칸과 같은 면 · 같은 모서리로 보이게 한다(밑줄 없음).
class JournalSelectBox extends StatelessWidget {
  const JournalSelectBox({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: const InputDecoration(
      contentPadding: EdgeInsets.symmetric(horizontal: 18, vertical: 6),
    ),
    child: DropdownButtonHideUnderline(child: child),
  );
}
