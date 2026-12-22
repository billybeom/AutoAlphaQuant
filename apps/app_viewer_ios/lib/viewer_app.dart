// 🆕 R347(설계 13 §8 · R345 VA5 · 01 §8 미결 312 · 160 뷰어 몫 · R294 VS7) — 뷰어 앱 루트 = 게이트 → 셸.
//
// 🔴 게이트가 서기 전(첫 값 전 오류)에는 본문을 그리지 않는다 — 계약 `ViewerGateText` 한 줄만 그린다(R294 VS7 · K479).
//    셸(`ShellRoot`)은 그 전에 만들지 않는다 — 설정 행을 셸이 따로 또 읽지 않게(게이트가 그 행을 이미 본다).
// 🔴 까닭은 이미 오류 형으로 갈린다(`ReadModelRowMissing` · `ReadModelSourceFailure.kind`) — 이 파일은 그 갈래를 계약 한 줄에
//    잇기만 한다(문장을 짓지 않는다 · 코드 → 문구 매핑 금지). 모르는 오류 형 = «읽지 못함»(업데이트로 풀린다고 말하지 않는다).
// 🔴 게이트 값: `ok` = 셸 · `degraded` = 배너 + 셸 · `incompatible` = 본문 멈춤 + 글자.
// 🔴 앞 값이 선 뒤의 오류 = 앞 값 그대로(망이 끊겼다고 본문을 치우지 않는다 — R294) + 그 오류의 글자를 배너로(본문 위 · 다음 읽기가
//    되면 걷힌다 · 폐기 · 연결 없음은 저절로 풀리지 않으므로 말없이 낡은 본문만 두지 않는다).
// 🔴 읽기는 원천이 주기로 되풀이한다(15초 · 오류 뒤에도) — 이 화면에 «다시 시도» 단추를 두지 않는다.
// 🆕 R370(01 §8 미결 403 · 426) 본문이 서 있는 동안 화면 시계의 박자(`ViewerClockBeat`)가 돈다 — 엔진이 멈춰 행이 그대로여도 화면이 신선도를
//    다시 판정한다. 시각 까닭 한 줄(계약 `ViewerClockText`) = 게이트 배너 아래 · 본문 위(없으면 자리 0 · 읽기가 풀면 사라진다).

import 'package:domain_contracts/domain_contracts.dart'
    show UiLevel, ViewerGateNotice, ViewerGateText;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:read_model_client/read_model_client.dart'
    show
        ReadModelGate,
        ReadModelRowMissing,
        ReadModelSourceFailure,
        ReadModelSourceFailureKind,
        ViewerReadModels;
import 'package:ui_shell/ui_shell.dart'
    show AaqTheme, ShellBandOverlay, ShellRoot;

import 'viewer_clock.dart' show ViewerClockBeat, viewerClockNoticeProvider;

/// 뷰어 읽기 창구 묶음 — 조립(`main`)이 넣는다.
final Provider<ViewerReadModels> viewerReadModelsProvider =
    Provider<ViewerReadModels>(
      (Ref ref) => throw UnimplementedError(
        'viewerReadModelsProvider must be overridden',
      ),
    );

/// 게이트(설정 행 판정) — 값 = 게이트 · 오류 = 읽지 못한 까닭.
final StreamProvider<ReadModelGate> viewerGateProvider =
    StreamProvider<ReadModelGate>(
      (Ref ref) => ref.watch(viewerReadModelsProvider).watchGate(),
    );

/// 읽지 못한 까닭 → 계약 한 줄(01 §8 미결 312 · R345 VA5).
///
/// 🔵 C-12 — 전부 받는 갈래 0: 실패 갈래는 열거값마다(갈래가 늘면 컴파일이 막는다) · 형 판정은 `is` 로.
ViewerGateNotice viewerGateNoticeOf(Object error) {
  if (error is ReadModelRowMissing) return ViewerGateText.notPushed;
  // 모르는 오류 형 = «읽지 못함»(업데이트라고 말하지 않는다 · VA5).
  if (error is! ReadModelSourceFailure) return ViewerGateText.unreachable;
  return switch (error.kind) {
    ReadModelSourceFailureKind.network ||
    ReadModelSourceFailureKind.server ||
    ReadModelSourceFailureKind.unsteady ||
    ReadModelSourceFailureKind.badResponse => ViewerGateText.unreachable,
    ReadModelSourceFailureKind.notPaired ||
    ReadModelSourceFailureKind.notSignedIn ||
    ReadModelSourceFailureKind.unauthorized => ViewerGateText.signedOut,
    ReadModelSourceFailureKind.revoked => ViewerGateText.revoked,
    // 창구는 이것을 게이트 값 `incompatible` 로 바꿔 낸다 — 오류로 오면 같은 글자(닫힌 쪽).
    ReadModelSourceFailureKind.schema => ViewerGateText.incompatible,
  };
}

/// viewer 앱 루트(iOS). 조회 + (명령이 열리면) 저널 작성 + 킬스위치 발동.
class AutoAlphaQuantViewerApp extends StatelessWidget {
  /// 만든다.
  const AutoAlphaQuantViewerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'AutoAlphaQuant',
    theme: AaqTheme.light(),
    darkTheme: AaqTheme.dark(),
    home: const ViewerGateRoot(),
  );
}

/// 게이트 → 글자 한 줄 또는 셸.
class ViewerGateRoot extends ConsumerWidget {
  /// 만든다.
  const ViewerGateRoot({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<ReadModelGate> a = ref.watch(viewerGateProvider);
    final ReadModelGate? gate = a.valueOrNull;
    final Object? error = a.hasError ? a.error : null;
    if (gate == null) {
      if (error != null) return ViewerGateNoticeView(viewerGateNoticeOf(error));
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(key: Key('v00-gate-loading')),
        ),
      );
    }
    final ViewerGateNotice? after = error == null
        ? null
        : viewerGateNoticeOf(error);
    return switch (gate) {
      ReadModelGate.incompatible => const ViewerGateNoticeView(
        ViewerGateText.incompatible,
      ),
      ReadModelGate.degraded => _Body(<ViewerGateNotice>[
        ViewerGateText.degraded,
        ?after,
      ]),
      ReadModelGate.ok => _Body(<ViewerGateNotice>[?after]),
    };
  }
}

/// 본문 — 줄(게이트 배너 · 🆕 R370 시각 까닭 — 있으면) 아래 셸(모드 띠 포함) · 화면 시계의 박자가 함께 산다(403).
class _Body extends StatelessWidget {
  const _Body(this.banners);

  final List<ViewerGateNotice> banners;

  @override
  Widget build(BuildContext context) =>
      ViewerClockBeat(child: _BodyLines(banners));
}

/// 줄 + 셸.
class _BodyLines extends ConsumerWidget {
  const _BodyLines(this.banners);

  final List<ViewerGateNotice> banners;

  // 🔵 줄이 오가도 셸 자리는 같다(열 · 키 고정) — 셸이 다시 만들어지지 않는다(보던 화면 그대로).
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ViewerGateNotice? clock = ref.watch(viewerClockNoticeProvider);
    final List<(String, ViewerGateNotice)> lines = <(String, ViewerGateNotice)>[
      for (final (int i, ViewerGateNotice n) in banners.indexed)
        ('v00-gate-banner-$i', n),
      if (clock != null) ('v00-clock-notice', clock),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final (int i, (String key, ViewerGateNotice n)) in lines.indexed)
          // 화면 위 여백(노치)은 첫 줄만 진다.
          MediaQuery.removePadding(
            key: ValueKey<String>(key),
            context: context,
            removeTop: i > 0,
            child: ViewerGateBanner(n),
          ),
        Expanded(
          key: const Key('v00-gate-body'),
          child: MediaQuery.removePadding(
            context: context,
            removeTop: lines.isNotEmpty,
            child: const ShellBandOverlay(child: ShellRoot()),
          ),
        ),
      ],
    );
  }
}

/// 게이트 글자 한 줄 — 본문 대신(게이트 전 · `incompatible`).
class ViewerGateNoticeView extends StatelessWidget {
  /// 만든다.
  const ViewerGateNoticeView(this.notice, {super.key});

  /// 그릴 한 줄.
  final ViewerGateNotice notice;

  @override
  Widget build(BuildContext context) {
    final ViewerNoticeLook look = viewerNoticeLookOf(
      notice.level,
      Theme.of(context).colorScheme,
    );
    return Scaffold(
      key: const Key('v00-gate-notice'),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(look.icon, size: 48, color: look.ink),
                const SizedBox(height: 16),
                Text(
                  notice.headline,
                  key: const Key('v00-gate-headline'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 게이트 글자 배너 — 본문 위 한 줄(`degraded` · 앞 값 뒤 오류 · 🆕 R370 시각 까닭).
class ViewerGateBanner extends StatelessWidget {
  /// 만든다.
  const ViewerGateBanner(this.notice, {super.key});

  /// 그릴 한 줄.
  final ViewerGateNotice notice;

  @override
  Widget build(BuildContext context) {
    final ViewerNoticeLook look = viewerNoticeLookOf(
      notice.level,
      Theme.of(context).colorScheme,
    );
    return Material(
      color: look.tone,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: <Widget>[
              Icon(look.icon, color: look.ink),
              const SizedBox(width: 12),
              Expanded(child: Text(notice.headline)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 등급 → 아이콘 · 색(글자 0) · 🆕 R354 — 명령 판정 한 줄 · 표지도 같은 모양(`viewer_commands.dart`).
typedef ViewerNoticeLook = ({IconData icon, Color ink, Color tone});

/// [level] 의 모양(아이콘 · 글자색 · 바탕색).
ViewerNoticeLook viewerNoticeLookOf(UiLevel level, ColorScheme cs) =>
    switch (level) {
      UiLevel.ok => (
        icon: Icons.check_circle_outline,
        ink: cs.primary,
        tone: cs.primaryContainer,
      ),
      UiLevel.info => (
        icon: Icons.info_outline,
        ink: cs.secondary,
        tone: cs.secondaryContainer,
      ),
      UiLevel.watch => (
        icon: Icons.visibility_outlined,
        ink: cs.tertiary,
        tone: cs.tertiaryContainer,
      ),
      UiLevel.act => (
        icon: Icons.warning_amber_outlined,
        ink: cs.error,
        tone: cs.errorContainer,
      ),
      UiLevel.blocked => (
        icon: Icons.block,
        ink: cs.error,
        tone: cs.errorContainer,
      ),
    };
