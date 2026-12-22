// 🆕 R370(설계 13 §8 · 01 §8 미결 403 · 426) — 뷰어 화면 시계의 박자 · 시각 까닭 한 줄.
//
// 🔴 왜 있나(403): 화면은 저마다 시계 칸을 듣고(`ref.watch`) 그 «지금»으로 신선도(`observedAt + staleAfter`)를 본다. 칸의 시계가 늘 같은
//    객체이고 읽기 원천은 행이 **바뀔 때만** 내므로, 운영 폰 엔진이 멈추면(읽기는 되는데 행이 그대로) 다시 그릴 사건이 없어
//    «오래된 데이터» 표지가 뜨지 않았다. → 박자마다 **새 시계 객체**를 내어 듣는 화면이 다시 판정하게 한다(행은 다시 읽지 않는다 ·
//    `ui_*` 0줄 · 한 번 읽는 화면(리포트 보관함)에도 닿는다).
// 🔵 박자 = 읽기 주기(`kViewerReadPollInterval` 15초 — 새 수치 0) + 앞으로 돌아온 순간 + 기준점이 까닭 줄을 바꾼 순간. 늦어도
//    «기한 + 주기 하나» 안에 표지가 선다.
// 🔴 박자는 본문이 서 있을 때만 돈다([ViewerClockBeat]) — 게이트가 멈추거나 화면 모드 · 앱이 바뀌면 타이머 0.
// 🔴 까닭 줄(426) = 판정 원천 `ViewerServerClock.notice` 의 계약 글자(`ViewerClockText`) 그대로 — 문장 · 판정을 짓지 않는다.

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart' show ViewerGateNotice;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:read_model_client/read_model_client.dart'
    show ViewerFreshnessClock, ViewerServerClock, kViewerReadPollInterval;

/// 뷰어 신뢰 시각 하나(읽기 응답이 기준점을 세운다 · 392) — 조립이 넣는다.
final Provider<ViewerServerClock> viewerServerClockProvider =
    Provider<ViewerServerClock>(
      (Ref ref) => throw UnimplementedError(
        'viewerServerClockProvider must be overridden',
      ),
    );

/// 박자 수 — 값에는 뜻이 없다(바뀌면 화면 시계 · 까닭 줄이 다시 선다).
final StateProvider<int> viewerClockBeatProvider = StateProvider<int>(
  (Ref ref) => 0,
);

/// 화면 시계 — 시각은 늘 같은 신뢰 시각 · 박자마다 **새 객체**(칸을 듣는 화면이 다시 그린다 · 403).
final Provider<ViewerFreshnessClock> viewerScreenClockProvider =
    Provider<ViewerFreshnessClock>((Ref ref) {
      ref.watch(viewerClockBeatProvider);
      return ViewerFreshnessClock(ref.watch(viewerServerClockProvider));
    });

/// 시각 까닭 한 줄(없으면 null · 426) — 박자마다 다시 본다.
///
/// 🔵 autoDispose — 본문이 없는 동안(박자 0)의 값을 쥐고 있지 않는다(본문이 다시 서면 그때 새로 본다).
final AutoDisposeProvider<ViewerGateNotice?> viewerClockNoticeProvider =
    Provider.autoDispose<ViewerGateNotice?>((Ref ref) {
      ref.watch(viewerClockBeatProvider);
      return ref.watch(viewerServerClockProvider).notice;
    });

/// 박자 — 서 있는 동안만 [viewerClockBeatProvider] 를 올린다(사라지면 타이머 · 구독 0).
class ViewerClockBeat extends ConsumerStatefulWidget {
  /// 만든다.
  const ViewerClockBeat({required this.child, super.key});

  /// 본문.
  final Widget child;

  @override
  ConsumerState<ViewerClockBeat> createState() => _ViewerClockBeatState();
}

class _ViewerClockBeatState extends ConsumerState<ViewerClockBeat> {
  late final Timer _timer;
  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<void> _notice;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(kViewerReadPollInterval, (_) => _beat());
    // 앞으로 돌아온 순간 — 뒤에 있던 동안 타이머가 멈췄다(기다리지 않고 다시 판정한다).
    _lifecycle = AppLifecycleListener(onResume: _beat);
    // 기준점이 까닭 줄을 바꾼 순간(모름이 풀림) — 다음 박자까지 «오래됨»으로 두지 않는다.
    _notice = ref
        .read(viewerServerClockProvider)
        .noticeChanges
        .listen((_) => _beat());
  }

  void _beat() => ref.read(viewerClockBeatProvider.notifier).state++;

  @override
  void dispose() {
    _timer.cancel();
    _lifecycle.dispose();
    unawaited(_notice.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
