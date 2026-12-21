// 🆕 R357(설계 13 §8 R357 · 01 §8 미결 413 ⓐ · 발주자 위임 — 권고대로) — 뷰어 화면 모드 = 운영 폰 «지금 실행 모드» 따르기.
//
// 🔴 원천 = 실행 모드 읽기 하나(`ViewerReadSource.watchRunMode` · 15초 주기 · 앱이 살아 있는 동안 이 뿌리가 듣는다) — 화면 모드와
//    명령 판정이 같은 읽기를 나눠 쓴다(판정 = 그 화면 모드와 견줌 `viewerCommandGateFor` · 요청 수 = R354 와 같다).
// 🔴 화면 모드 = `viewerScreenModeAfter`(read_model_client) — 첫 앎 전 = 실전 · 앎 = 그 실행 모드 · 앎 뒤 모름 = 그대로.
//    이 파일은 판정을 짓지 않는다(금지 2항 · 조립만 — 판정 = read_model_client · 글자 = 계약).
// 🔴 첫 읽기 전 = 앱 칸을 짓지 않는다(도는 표시 하나) — 실전 칸을 먼저 세우면 모의 기간에 실전 «올리기 전»이 잠깐 비친다.
//    첫 읽기 = 안다든 모른다든 한 번(보관소가 비면 망 요청 없이 곧바로 «못 읽음» → 실전 칸 → «연결 정보 없음» · R347 그대로).
// 🔴 모드가 바뀌면 앱 칸 전부(ProviderScope)를 그 모드 열쇠로 새로 짓는다 — 읽기 22표 · 명령 창구 · 명령 판정 · 셸 · 보던 화면이
//    함께 처음부터(고른 답 · 열린 길은 버린다). 세션(http · 토큰 · 신뢰 시각 · 403 기억)은 그대로(조립이 원천 한 벌을 쥔다).
//    기각 = 안쪽 ProviderScope 만 갈아 끼움(화면 패키지 칸을 읽는 것들은 바깥 컨테이너에 산다 — `ui_*` 0줄로는 서지 않는다) ·
//    같은 컨테이너에서 창구만 바꿈(구독 · 캐시가 옛 모드 값을 낸다).
// 🔴 이 판정이 틀려도 원장에 닿지 않는다 — 소비기가 실행 모드 · 세대 불일치를 거부한다(R274 A3 · 01 §8 400 🔴 안전).

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart' show RunMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:read_model_client/read_model_client.dart'
    show
        ViewerCommandGate,
        ViewerRunModeRead,
        viewerCommandGateFor,
        viewerScreenModeAfter,
        viewerScreenModeBeforeKnown;
import 'package:ui_shell/ui_shell.dart' show AaqTheme;

/// 한 화면 모드의 앱 칸 — [gate] = 그 화면 모드의 명령 판정(뿌리가 실행 모드 읽기에서 잇는다).
typedef ViewerScopeOf = List<Override> Function(
  RunMode mode,
  Stream<ViewerCommandGate> Function() gate,
);

/// 뿌리 — 실행 모드 읽기를 듣고 화면 모드마다 앱 칸을 새로 짓는다.
class ViewerRunModeRoot extends StatefulWidget {
  /// 만든다 — [reads] · [scopeOf] 는 이 뿌리가 사는 동안 그대로다(바꿔 넣어도 처음 것을 쓴다).
  const ViewerRunModeRoot({
    required this.reads,
    required this.scopeOf,
    required this.child,
    super.key,
  });

  /// 실행 모드 읽기(한 번 듣는다 · 이 뿌리가 사라지면 그친다).
  final Stream<ViewerRunModeRead> Function() reads;

  /// 화면 모드 → 앱 칸(모드가 바뀔 때만 부른다).
  final ViewerScopeOf scopeOf;

  /// 앱(칸 아래).
  final Widget child;

  @override
  State<ViewerRunModeRoot> createState() => _ViewerRunModeRootState();
}

class _ViewerRunModeRootState extends State<ViewerRunModeRoot> {
  /// 받은 읽기를 지금 칸의 명령 판정으로 나른다.
  final StreamController<ViewerRunModeRead> _feed =
      StreamController<ViewerRunModeRead>.broadcast();

  late final StreamSubscription<ViewerRunModeRead> _sub;

  /// 마지막 읽기(첫 읽기 전 = null) — 새 칸의 명령 판정이 이것부터 낸다.
  ViewerRunModeRead? _last;

  /// 지금 화면 모드(첫 읽기 전 = null · 칸 0).
  RunMode? _mode;

  /// 지금 화면 모드의 칸(모드가 바뀔 때만 다시 짓는다 — 같은 모드에서 칸이 흔들리지 않게).
  List<Override> _overrides = const <Override>[];

  @override
  void initState() {
    super.initState();
    _sub = widget.reads().listen(_onRead);
  }

  void _onRead(ViewerRunModeRead read) {
    _last = read;
    final RunMode next = viewerScreenModeAfter(
      _mode ?? viewerScreenModeBeforeKnown,
      read,
    );
    if (next != _mode) {
      setState(() {
        _mode = next;
        _overrides = widget.scopeOf(next, () => _gateOf(next));
      });
    }
    _feed.add(read);
  }

  /// [mode] 칸의 명령 판정 — 마지막 읽기부터 · 그 뒤 읽기마다 견준다 · 같은 판정은 다시 내지 않는다.
  Stream<ViewerCommandGate> _gateOf(RunMode mode) {
    StreamSubscription<ViewerRunModeRead>? feed;
    late final StreamController<ViewerCommandGate> out;
    out = StreamController<ViewerCommandGate>(
      onListen: () {
        // 나르는 길을 먼저 잇고 마지막 읽기를 낸다 — 그 사이에 온 읽기가 빠지지 않게(마지막 읽기 = 그보다 앞).
        feed = _feed.stream.listen(
          (ViewerRunModeRead r) => out.add(viewerCommandGateFor(mode, r)),
        );
        final ViewerRunModeRead? now = _last;
        if (now != null) out.add(viewerCommandGateFor(mode, now));
      },
      // 기다리지 않는다 — 나르는 길(broadcast) 떼기는 곧바로 끝나고, 취소된 흘림의 close 는 이 onCancel 이 끝난 뒤에야
      // 끝난다(기다리면 취소가 영영 안 끝남 · `.first` 멈춤 · 독립 검토 minor).
      onCancel: () {
        unawaited(feed?.cancel());
        unawaited(out.close());
      },
    );
    return out.stream.distinct();
  }

  @override
  void dispose() {
    unawaited(_sub.cancel());
    unawaited(_feed.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final RunMode? mode = _mode;
    if (mode == null) return const ViewerRunModeLoading();
    return ProviderScope(
      key: ValueKey<RunMode>(mode),
      overrides: _overrides,
      child: widget.child,
    );
  }
}

/// 첫 실행 모드 읽기 전 — 도는 표시 하나(글자 0 — 계약에 «불러오는 중» 글자 없음 · R347 VB3 과 같은 꼴).
class ViewerRunModeLoading extends StatelessWidget {
  /// 만든다.
  const ViewerRunModeLoading({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'AutoAlphaQuant',
    theme: AaqTheme.light(),
    darkTheme: AaqTheme.dark(),
    home: const Scaffold(
      body: Center(
        child: CircularProgressIndicator(key: Key('v00-mode-loading')),
      ),
    ),
  );
}
