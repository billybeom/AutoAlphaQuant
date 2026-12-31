// lib/src/credentials.dart
//
// Credentials — M9 S02 broker credential management (contract v1.20).
//
// 🔴 Body only — scrolls in the parent height. Every card stands at all times (four at most), not only the seen ones:
//    a card that is torn down takes the key pasted into it along (R483 · open issue 692).
// 🔴 Card count and order = received as-is. No sorting, filtering, counting.
// 🔴 Received strings are drawn as-is. Slot name goes only to the injected builder.
// 🔴 Write = SettingsActions action called once per tap (_run). Links open once (_open).
// 🔵 v1.67 (01 §75) — a card may bring a «change» place. Closed = one button (no slot, no call); open = notice +
//    slot + verify + cancel. One open at a time. Closed again only when the key was stored (OK / WATCH) or the place is gone.
// 🔵 R483 (692) — the answer is told in the card whose button was pressed, right under the buttons, brought into sight and
//    read aloud. There is no line at the top any more: from the third card it was off screen.

import 'dart:async';
import 'dart:math' as math;

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/labels.dart';
import 'common/settings_common.dart';
import 'settings_providers.dart';

// ── Data provider ──────────────────────────────────────────────────────────────

final StreamProvider<CredentialListVm> _credentialsProvider =
    StreamProvider<CredentialListVm>(
      (Ref ref) => ref.watch(settingsRepositoryProvider).watchCredentials(),
    );

// ── Credentials ────────────────────────────────────────────────────────────────

/// M9 S02 broker credential management.
class Credentials extends ConsumerStatefulWidget {
  const Credentials({super.key});

  @override
  ConsumerState<Credentials> createState() => _CredentialsState();
}

class _CredentialsState extends ConsumerState<Credentials> {
  bool _busy = false;
  bool _failed = false;
  ActionResult? _result;

  /// Card index whose button was pressed last — the answer stands in that card (null = nothing pressed yet).
  int? _pressed;

  /// The one answer on screen (measured to bring it into sight).
  final GlobalKey _answer = GlobalKey();

  /// The cards as they were at the press. The answer changes them (new check line, slot gone, same-account warning) a moment
  /// before or after it is told; the first such change after it can push the answer out of sight → brought back once.
  /// null = done, or the person took over the scrolling.
  List<CredentialCardVm>? _follow;

  /// Card index whose change place is open (null = none).
  int? _changing;

  List<CredentialCardVm>? get _cards =>
      ref.read(_credentialsProvider).valueOrNull?.cards;

  Future<void> _run(
    int card,
    SettingsActions a,
    SettingsActionCall call, {
    bool change = false,
  }) async {
    final List<CredentialCardVm>? before = _cards;
    setState(() {
      _busy = true;
      // The last answer goes away first: the same words again are a new answer (and are read aloud again).
      _failed = false;
      _result = null;
      _pressed = card;
      _follow = null;
    });
    try {
      final ActionResult r = await a.run(call.id, args: call.args);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failed = false;
        _result = r;
        // Stored → close. Refused or nothing changed → keep it open with what was pasted.
        if (change && (r.level == UiLevel.ok || r.level == UiLevel.watch)) {
          _changing = null;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failed = true;
        _result = null;
      });
    }
    _follow = listEquals(before, _cards) ? before : null;
    _reveal();
  }

  /// Moves only as far as needed: the whole answer, and the name of its card when both fit.
  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final BuildContext? at = _answer.currentContext;
      if (!mounted || at == null) return;
      final RenderObject answer = at.findRenderObject()!;
      RenderObject card = answer;
      at.visitAncestorElements((Element e) {
        if (e.widget is! _CredentialCard) return true;
        card = e.findRenderObject()!;
        return false;
      });
      final RenderAbstractViewport view = RenderAbstractViewport.of(answer);
      final ScrollPosition p = Scrollable.of(at).position;
      final double top = view.getOffsetToReveal(card, 0).offset;
      final double bottom = view.getOffsetToReveal(answer, 1).offset;
      final double to = math
          .max(math.min(p.pixels, top), bottom)
          .clamp(p.minScrollExtent, p.maxScrollExtent);
      if (to == p.pixels) return;
      unawaited(
        p.animateTo(
          to,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  void _setChanging(int? i) {
    setState(() {
      _changing = i;
      _follow = null;
    });
  }

  void _open(LinkAction link) {
    ref.read(settingsLinkOpenerProvider).open(link.deepLink);
  }

  @override
  Widget build(BuildContext context) {
    // The open place left the list (e.g. that key was found dead → its card has its own slot) → do not reopen by itself.
    ref.listen(_credentialsProvider, (
      AsyncValue<CredentialListVm>? before,
      AsyncValue<CredentialListVm> now,
    ) {
      final int? i = _changing;
      final List<CredentialCardVm>? cards = now.valueOrNull?.cards;
      if (cards == null) return;
      if (_follow != null && !listEquals(_follow, cards)) {
        _follow = null;
        _reveal();
      }
      if (i == null) return;
      if (i >= cards.length || cards[i].change == null) _setChanging(null);
    });
    final AsyncValue<CredentialListVm> data = ref.watch(_credentialsProvider);

    if (data.hasError) {
      return SettingsErrorView(
        key: const Key('m9s02-fail'),
        onRetry: () {
          ref.invalidate(_credentialsProvider);
        },
        lastAsOfLabel: data.valueOrNull?.asOf.label,
      );
    }

    final CredentialListVm? vm = data.valueOrNull;
    if (vm == null) {
      return const SettingsSkeleton(key: Key('m9s02-loading'));
    }

    final Clock clock = ref.watch(settingsClockProvider);
    final SettingsActions? actions = ref.watch(settingsActionsProvider);
    final SettingsSlotBuilder? slot = ref.watch(settingsSlotBuilderProvider);
    final bool stale = vm.asOf.observedAt
        .add(vm.asOf.staleAfter)
        .isBefore(clock.nowUtc());
    final ColorScheme cs = Theme.of(context).colorScheme;
    final ActionResult? r = _result;
    final Widget? answer = r != null
        ? _Answer.result(r)
        : _failed
        ? const _Answer.notAccepted()
        : null;
    final LinkAction? runbook = vm.leakRunbookLink;

    final Widget body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (stale)
          SettingsStaleBanner(key: const Key('m9s02-stale'), asOf: vm.asOf),
        if (vm.lockedLabel != null)
          Padding(
            key: const Key('m9s02-locked'),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: Text(vm.lockedLabel!),
          ),
        if (vm.modeNotice != null)
          Padding(
            key: const Key('m9s02-notice'),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: Text(vm.modeNotice!),
          ),
        for (final (int i, CredentialCardVm card) in vm.cards.indexed)
          _CredentialCard(
            key: ValueKey<String>('m9s02-card-$i'),
            index: i,
            card: card,
            cs: cs,
            actions: actions,
            slot: slot,
            busy: _busy,
            changing: _changing == i,
            answer: answer != null && _pressed == i
                ? KeyedSubtree(key: _answer, child: answer)
                : null,
            onRun: (SettingsActions a, SettingsActionCall call) =>
                _run(i, a, call),
            onRunChange: (SettingsActions a, SettingsActionCall call) =>
                _run(i, a, call, change: true),
            onChanging: (bool open) => _setChanging(open ? i : null),
            onOpen: _open,
          ),
        if (runbook != null)
          InkWell(
            key: const Key('m9s02-runbook'),
            onTap: () {
              _open(runbook);
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      runbook.label,
                      style: settingsTitleStyle(context),
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
          ),
        SettingsAsOfLine(key: const Key('m9s02-asof'), asOf: vm.asOf),
      ],
    );
    return NotificationListener<ScrollStartNotification>(
      onNotification: (ScrollStartNotification n) {
        if (n.dragDetails != null) _follow = null;
        return false;
      },
      child: SingleChildScrollView(child: body),
    );
  }
}

// ── _Answer ────────────────────────────────────────────────────────────────────

/// What the pressed button came back with. A live region: screen readers say it without being asked.
class _Answer extends StatelessWidget {
  const _Answer.result(ActionResult this.result);

  /// The press did not go through at all.
  const _Answer.notAccepted() : result = null;

  final ActionResult? result;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final ActionResult? r = result;
    final String? reason = r?.reasonCode;
    return Semantics(
      key: Key(r == null ? 'm9s02-not-accepted' : 'm9s02-result'),
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: cs.surfaceContainer,
          borderRadius: const BorderRadius.all(Radius.circular(12)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: r == null
              ? SizedBox(
                  width: double.infinity,
                  child: Text(SettingsLabels.notAccepted),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Icon(
                          settingsLevelLook(cs, r.level).$1,
                          key: const Key('m9s02-result-level'),
                          size: 24,
                          color: settingsLevelLook(cs, r.level).$2,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            r.headline,
                            style: settingsTitleStyle(context),
                          ),
                        ),
                      ],
                    ),
                    if (reason != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 36, top: 4),
                        child: Text(reason, style: settingsQuietStyle(context)),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

// ── _CredentialCard ────────────────────────────────────────────────────────────

class _CredentialCard extends StatelessWidget {
  const _CredentialCard({
    super.key,
    required this.index,
    required this.card,
    required this.cs,
    required this.actions,
    required this.slot,
    required this.busy,
    required this.changing,
    required this.answer,
    required this.onRun,
    required this.onRunChange,
    required this.onChanging,
    required this.onOpen,
  });

  final int index;
  final CredentialCardVm card;
  final ColorScheme cs;
  final SettingsActions? actions;
  final SettingsSlotBuilder? slot;
  final bool busy;
  final bool changing;

  /// What this card's button came back with (null = another card's, or nothing yet).
  final Widget? answer;
  final Future<void> Function(SettingsActions a, SettingsActionCall call) onRun;
  final Future<void> Function(SettingsActions a, SettingsActionCall call)
  onRunChange;
  final void Function(bool open) onChanging;
  final void Function(LinkAction link) onOpen;

  @override
  Widget build(BuildContext context) {
    final String? sealLabel = card.sealLabel;
    final String? slotId = card.credentialSlotId;
    final SettingsSlotBuilder? place = slot;
    final SettingsActions? a = actions;
    final SettingsActionCall? verify = card.verifyAction;
    final LinkAction? rotate = card.rotateLink;
    final String? expires = card.expiresText;
    final String? verified = card.lastVerifiedText;
    final String? requirement = card.requirementLabel;
    final String? why = card.whyLine;
    final String? account = card.accountText;
    final String? accountWarn = card.accountWarnText;
    final CredentialChangeVm? change = card.change;
    final Widget? told = answer;

    return SettingsPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(
                settingsLevelLook(cs, card.level).$1,
                key: ValueKey<String>('m9s02-level-$index'),
                size: 24,
                color: settingsLevelLook(cs, card.level).$2,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(card.kindLabel, style: settingsTitleStyle(context)),
                    Text(card.healthLabel),
                    Text(card.usageLabel, style: settingsQuietStyle(context)),
                    if (account != null)
                      Text(account, style: settingsQuietStyle(context)),
                    if (expires != null)
                      Text(expires, style: settingsQuietStyle(context)),
                    if (verified != null)
                      Text(verified, style: settingsQuietStyle(context)),
                    if (requirement != null)
                      Text(requirement, style: settingsQuietStyle(context)),
                    if (why != null)
                      Text(why, style: settingsQuietStyle(context)),
                    if (accountWarn != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: cs.tertiaryContainer,
                            borderRadius: const BorderRadius.all(
                              Radius.circular(12),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            child: Text(
                              accountWarn,
                              style: TextStyle(color: cs.onTertiaryContainer),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (sealLabel != null)
            Padding(
              key: ValueKey<String>('m9s02-seal-$index'),
              padding: const EdgeInsets.only(left: 36, top: 8),
              child: Text(sealLabel, style: settingsQuietStyle(context)),
            ),
          if (place != null && slotId != null)
            Padding(
              key: ValueKey<String>('m9s02-slot-$index'),
              padding: const EdgeInsets.only(left: 36, top: 8),
              child: place(slotId),
            ),
          if (a != null && verify != null)
            Padding(
              padding: const EdgeInsets.only(left: 36, top: 8),
              child: OutlinedButton(
                key: ValueKey<String>('m9s02-verify-$index'),
                onPressed: busy
                    ? null
                    : () {
                        unawaited(onRun(a, verify));
                      },
                child: Text(verify.label),
              ),
            ),
          if (a != null && place != null && change != null && !changing)
            Padding(
              padding: const EdgeInsets.only(left: 36, top: 8),
              child: OutlinedButton(
                key: ValueKey<String>('m9s02-change-$index'),
                onPressed: busy
                    ? null
                    : () {
                        onChanging(true);
                      },
                child: Text(change.openLabel),
              ),
            ),
          if (a != null && place != null && change != null && changing)
            Padding(
              key: ValueKey<String>('m9s02-change-open-$index'),
              padding: const EdgeInsets.only(left: 36, top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(change.noticeText),
                  Padding(
                    key: ValueKey<String>('m9s02-change-slot-$index'),
                    padding: const EdgeInsets.only(top: 8),
                    child: place(change.credentialSlotId),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      OutlinedButton(
                        key: ValueKey<String>('m9s02-change-verify-$index'),
                        onPressed: busy
                            ? null
                            : () {
                                unawaited(onRunChange(a, change.verifyAction));
                              },
                        child: Text(change.verifyAction.label),
                      ),
                      TextButton(
                        key: ValueKey<String>('m9s02-change-cancel-$index'),
                        onPressed: busy
                            ? null
                            : () {
                                onChanging(false);
                              },
                        child: Text(SettingsLabels.cancel),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          if (told != null)
            Padding(
              padding: const EdgeInsets.only(left: 36, top: 8),
              child: told,
            ),
          if (rotate != null)
            InkWell(
              key: ValueKey<String>('m9s02-rotate-$index'),
              onTap: () {
                onOpen(rotate);
              },
              child: Padding(
                padding: const EdgeInsets.only(left: 36, top: 8, bottom: 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        rotate.label,
                        style: settingsTitleStyle(context),
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
