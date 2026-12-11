// 🆕 R354(설계 13 §8 · 01 §8 미결 400 ⓑ · 394 ⓐ · 계약 v1.51 §59 K485 · K486) — 뷰어 명령 열기: 실행 모드 판정 → 명령 화면 · 표지.
//
// 🔴 명령은 «안다» 일 때만 화면에 닿는다 — 판정(`ViewerReadSource.watchCommandGate` · 01 §8 400 ⓐ)이 `ViewerCommandOpen` 일 때만
//    명령 화면 본문을 세운다. 닫힘 = 계약 `ViewerCommandGateText` 한 줄(본문 대신 · 명령 버튼 0) · 첫 값 전 = 도는 표시(명령 0).
// 🔴 들인 명령 화면 = J-4 blind 채점 하나(394 ⓐ · 발주자 위임 — 권고대로) — 명령 창구 칸 하나만 넘기면 선다(화면 패키지 0줄).
//    안내 수신함 = 읽기 원천 0(R275 L9) + 명령(`deferAdviceConfirm`) = 운영 폰 전용 → 빼 둔다(394).
//    성과 탐색 = 명령 본문 `viewedAt` 이 화면 시계(`ViewerFreshnessClock` — R351 W7 금지) → 시각 원천 따로(01 §8 미결 411).
//    킬스위치 발동 = `ui_safety`(T-1 가드) · 뷰어 `KillSwitchGateRepository` 0 → 01 §8 미결 412(이 판에서도 칸은 누르지 못한다).
// 🔴 닫힘이 화면을 치운다 — 채점 중 판정이 닫히면 본문이 계약 한 줄로 바뀐다(고른 답은 버린다 · 닫힌 채 보낼 길 0).
// 🔴 이 판정이 틀려도 원장에 닿지 않는다 — 소비기가 실행 모드 · 세대 불일치를 거부한다(R274 A3 · 01 §8 400 🔴 안전).
// 🔴 표지(킬스위치 칸) = 계약 `RunModeText` «운영 폰 실행 모드 · 실전»(가운데 점 = 조립 몫 — 계약 주석) · 닫힘 = 그 계약 한 줄 ·
//    첫 값 전 = `ModeMarkerText.unknown`(R347 막힌 표지 그대로).
// 🔴 이 앱은 조립만 한다 — 판정은 `read_model_client` · 글자는 계약(금지 2항 · 코드 → 문구 매핑 0).
// 🆕 R357(01 §8 미결 413 ⓐ) 판정 스트림 = 뿌리(`viewer_run_mode.dart`)가 실행 모드 읽기(`watchRunMode`) 하나를 이 칸의 화면 모드와
//    견준 것(`viewerCommandGateFor`) — 화면 모드가 운영 폰 실행 모드를 따르므로 평소 = 열림 · 모드가 바뀌면 칸째 새로 짓는다.

import 'package:domain_contracts/domain_contracts.dart'
    show CommandApi, ModeMarkerText, RunMode, RunModeText, ViewerGateNotice;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:read_model_client/read_model_client.dart'
    show
        ViewerCommandClosed,
        ViewerCommandGate,
        ViewerCommandOpen,
        viewerCommandClosedOf;
import 'package:ui_journal/ui_journal.dart'
    show JournalBlindReview, journalBlindReviewCommandApiProvider;

import 'viewer_app.dart' show ViewerNoticeLook, viewerNoticeLookOf;

/// 명령 한 벌 — 창구(`ViewerCommandApi`) + 판정 스트림(같은 세션 · 같은 화면 모드 · 조립이 넣는다).
typedef ViewerCommands = ({
  CommandApi api,
  Stream<ViewerCommandGate> Function() gate,
});

/// 명령 판정 — 값만 온다(못 읽음 = 닫힘 값 · 🆕 R357 뿌리가 실행 모드 읽기를 견준 것) · 조립(`viewerCommandOverrides`)이 넣는다.
final StreamProvider<ViewerCommandGate> viewerCommandGateProvider =
    StreamProvider<ViewerCommandGate>(
      (Ref ref) => throw UnimplementedError(
        'viewerCommandGateProvider must be overridden',
      ),
    );

/// 명령 칸 — 판정 · J-4 채점 창구(394 ⓐ). 그 밖 명령 칸 = 주입 0(던지는 기본값 · 화면 등록 0).
List<Override> viewerCommandOverrides(ViewerCommands commands) => <Override>[
  viewerCommandGateProvider.overrideWith((Ref ref) => commands.gate()),
  journalBlindReviewCommandApiProvider.overrideWithValue(commands.api),
];

/// 지금 판정 — 첫 값 전 = null · 🔵 오류 = 닫힘(못 읽음 갈래 · 앞 값보다 먼저 — 열린 앞 값을 오류 뒤에 쓰지 않는다).
ViewerCommandGate? viewerCommandGateNow(AsyncValue<ViewerCommandGate> a) {
  if (a.hasError) return viewerCommandClosedOf(a.error!);
  return a.valueOrNull;
}

/// 명령 화면 자리 — 판정이 열렸을 때만 [child] 를 세운다(닫힘 = 계약 한 줄 · 첫 값 전 = 도는 표시).
class ViewerCommandRoute extends ConsumerWidget {
  /// 만든다.
  const ViewerCommandRoute({required this.child, super.key});

  /// 열렸을 때의 본문(명령 화면).
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (viewerCommandGateNow(ref.watch(viewerCommandGateProvider))) {
        null => const Center(
          child: CircularProgressIndicator(key: Key('v02-cmd-loading')),
        ),
        ViewerCommandOpen() => child,
        ViewerCommandClosed(:final ViewerGateNotice notice) =>
          ViewerCommandClosedView(notice),
      };
}

/// J-4 blind 채점 본문(394 ⓐ) — 명령 판정 뒤에만 선다.
Widget viewerBlindReviewBody(Map<String, String> _) =>
    const ViewerCommandRoute(child: JournalBlindReview());

/// 닫힌 명령 화면 — 계약 한 줄(본문 대신 · 명령 버튼 0 · 다시 열기 = 원천이 주기로 다시 읽는다).
class ViewerCommandClosedView extends StatelessWidget {
  /// 만든다.
  const ViewerCommandClosedView(this.notice, {super.key});

  /// 그릴 한 줄.
  final ViewerGateNotice notice;

  @override
  Widget build(BuildContext context) {
    final ViewerNoticeLook look = viewerNoticeLookOf(
      notice.level,
      Theme.of(context).colorScheme,
    );
    return Center(
      key: const Key('v02-cmd-closed'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(look.icon, size: 40, color: look.ink),
            const SizedBox(height: 16),
            Text(
              notice.headline,
              key: const Key('v02-cmd-closed-headline'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      ),
    );
  }
}

/// 열린 표지 글자 — 계약 «운영 폰 실행 모드 · 실전» 꼴(두 조각 = 계약 · 가운데 점 = 조립 몫).
String viewerRunModeMarkerOf(RunMode mode) =>
    '${RunModeText.operatorFieldLabel} · ${RunModeText.nameOf(mode)}';

/// 킬스위치 칸 — 명령 판정 표지(누르지 못한다 · 발동 = 01 §8 미결 412).
class ViewerCommandMarker extends ConsumerWidget {
  /// 만든다.
  const ViewerCommandMarker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return switch (viewerCommandGateNow(ref.watch(viewerCommandGateProvider))) {
      null => const ViewerKillSwitchBlocked(),
      ViewerCommandOpen(:final RunMode runMode) => _MarkerChip(
        chipKey: const Key('v02-marker-open'),
        icon: Icons.sync_alt,
        ink: cs.primary,
        label: viewerRunModeMarkerOf(runMode),
      ),
      ViewerCommandClosed(:final ViewerGateNotice notice) => _MarkerChip(
        chipKey: const Key('v02-marker-closed'),
        icon: viewerNoticeLookOf(notice.level, cs).icon,
        ink: viewerNoticeLookOf(notice.level, cs).ink,
        label: notice.headline,
      ),
    };
  }
}

/// 표지 한 칸 — 누를 것 0 · 긴 글자 = 말줄임(전문 = 길게 누르기 풍선).
class _MarkerChip extends StatelessWidget {
  const _MarkerChip({
    required this.chipKey,
    required this.icon,
    required this.ink,
    required this.label,
  });

  final Key chipKey;
  final IconData icon;
  final Color ink;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Tooltip(
      message: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 200),
        child: Chip(
          key: chipKey,
          avatar: Icon(icon, size: 18, color: ink),
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
    ),
  );
}

/// 킬스위치 칸의 막힌 표지 — 판정 첫 값 전(운영 폰이 지금 도는 실행 모드를 아직 모른다) · 누를 수 없다(R347).
class ViewerKillSwitchBlocked extends StatelessWidget {
  /// 만든다.
  const ViewerKillSwitchBlocked({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 8),
    child: Tooltip(
      message: ModeMarkerText.unknown,
      child: Chip(
        key: Key('v01-kill-blocked'),
        avatar: Icon(Icons.block, size: 18),
        label: Text(ModeMarkerText.unknown),
      ),
    ),
  );
}
