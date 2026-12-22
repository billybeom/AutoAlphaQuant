// 🆕 R347(설계 13 §8 · R345 VA1 · VA4 · VA6 · VA8) — 뷰어 조립 한 벌: http 클라이언트 → 세션 → 읽기 원천 → 창구 묶음 → 칸.
//
// 🔴 세션 보관소 = 실물 0(R345 VA6 · 01 §8 미결 386): iOS 실물은 키체인 = 새 의존 → 발주자 판단 뒤(R345c).
//    그 전 = 보관한 글자 없음 → 세션 = `notPaired` → 게이트 글자 «연결 정보가 없거나 만료»(312 ⓒ) · 망 요청 0.
// 🆕 R357(01 §8 미결 413 ⓐ · 발주자 위임 — 권고대로) 읽기 화면 모드 = 운영 폰 «지금 실행 모드»(배치 D `operator_run_mode` 행 +
//    리스 세대 · R354 판정이 «안다» 고 한 모드) — 읽기 22표 · 명령 창구 · 명령 판정이 같은 모드로 함께 바뀌고 바뀌는 순간 앱 칸을
//    새로 짓는다(`viewer_run_mode.dart`). 첫 앎 전 = 실전(R345 VA4 의 닫힌 쪽 그대로) · 앎 뒤 모름 = 마지막으로 안 모드 그대로 ·
//    명령 = 화면 모드 = 그 실행 모드일 때만 열린다(모름 = 그 까닭으로 닫힘 · 거짓 0).
// 🔴 http = 하나(세션 새로고침 · 읽기가 같은 클라이언트) — 끊는 요청 · 상한은 read_model_client 가 진다(288 ⓒ · R345 VA3).
// 🆕 R354 — 읽기 원천 · 명령 창구 · 명령 판정 = 같은 `ViewerRest` 하나(같은 세션 · 같은 신뢰 시각 · 같은 화면 모드).
//    🆕 R357 — 그 원천 한 벌(`ViewerLink`)은 화면 모드가 바뀌어도 그대로다(모드마다 새로 짓는 것 = 창구 묶음 · 명령 창구 · 칸).
// 🆕 R351(01 §8 미결 392) 시계 = 신뢰 시각 하나 — 읽기 응답의 `Date` 가 기준점을 세우고(`ViewerRest`) 화면 시계 칸 넷이 그것을
//    본다(`ViewerFreshnessClock` · 모름 = 신선도 «오래됨» 쪽). 기기 시계는 감시값일 뿐 시각의 원천이 아니다.
//    🆕 R370(01 §8 미결 403 · 426) 화면 시계는 읽기 주기마다 새 객체로 다시 선다 · 같은 신뢰 시각이 까닭 한 줄도 낸다(`viewer_clock.dart`).

import 'package:domain_contracts/domain_contracts.dart' show Clock, RunMode;
import 'package:flutter/widgets.dart' show Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:read_model_client/read_model_client.dart'
    show
        ViewerAuthSession,
        ViewerCommandApi,
        ViewerCommandGate,
        ViewerReadModels,
        ViewerReadSource,
        ViewerRest,
        ViewerServerClock,
        ViewerSessionVault;

import 'viewer_app.dart' show AutoAlphaQuantViewerApp, viewerReadModelsProvider;
import 'viewer_commands.dart' show ViewerCommands, viewerCommandOverrides;
import 'viewer_read_models.dart';
import 'viewer_run_mode.dart' show ViewerRunModeRoot, ViewerScopeOf;
import 'viewer_shell.dart';

/// 세션 보관소 — 실물 0(R345 VA6 · 386): 읽기 = 없음 · 쓰기 = 하지 못함(페어링 길이 아직 없다 — R345c).
final class ViewerEmptyVault implements ViewerSessionVault {
  /// 만든다.
  const ViewerEmptyVault();

  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async =>
      throw StateError('viewer session vault is not built yet (386)');
}

/// 🆕 R357 한 세션의 원천 한 벌 — 화면 모드가 바뀌어도 그대로(같은 http · 세션 · 신뢰 시각 · 읽기 원천 · 403 기억).
typedef ViewerLink = ({
  ViewerRest rest,
  ViewerReadSource source,
  ViewerServerClock serverClock,
});

/// 원천 한 벌 — [client] 하나로 세션 · `ViewerRest` · 읽기 원천을 세운다 · [serverClock] = 읽기 응답이 기준점을 세울 신뢰 시각(392).
ViewerLink viewerLinkOf(
  http.Client client,
  ViewerSessionVault vault, {
  required ViewerServerClock serverClock,
}) {
  final ViewerRest rest = ViewerRest(
    client,
    ViewerAuthSession(client, vault),
    serverClock: serverClock,
  );
  return (rest: rest, source: ViewerReadSource(rest), serverClock: serverClock);
}

/// 🆕 R354 한 화면 모드의 읽기 · 명령 한 벌(같은 `ViewerRest`).
typedef ViewerWiring = ({ViewerReadModels models, ViewerCommands commands});

/// 한 화면 모드의 한 벌 — 읽기 22표 · 명령 창구가 [mode] 하나 · [gate] = 그 모드의 명령 판정(🆕 R357 뿌리가 실행 모드 읽기에서
/// 잇는다 — 판정 주기 읽기를 모드마다 따로 돌리지 않는다).
ViewerWiring viewerWiringOf(
  ViewerLink link,
  RunMode mode, {
  required Stream<ViewerCommandGate> Function() gate,
}) => (
  models: ViewerReadModels(source: link.source, mode: mode),
  commands: (api: ViewerCommandApi(link.rest, mode: mode), gate: gate),
);

/// 🆕 R357 화면 모드마다의 앱 칸 — 원천 한 벌 · 신뢰 시각 하나(신선도 · 까닭 줄 · 392)를 모든 모드가 나눠 쓴다.
ViewerScopeOf viewerScopeOf(ViewerLink link) =>
    (RunMode mode, Stream<ViewerCommandGate> Function() gate) {
      final ViewerWiring w = viewerWiringOf(link, mode, gate: gate);
      return viewerAppOverrides(
        w.models,
        serverClock: link.serverClock,
        commands: w.commands,
      );
    };

/// 앱 한 벌(`main`) — 🆕 R357 뿌리 = 운영 폰 실행 모드 따르기(`ViewerRunModeRoot`) · 🆕 R351 신뢰 시각 하나가 읽기(기준점) ·
/// 화면 시계 칸(신선도)을 잇는다(392) · [wall] = 기기 벽시계(감시값) · [monotonic] = 단조 시계(시험만 넣는다 · 기본 = `Stopwatch`).
Widget viewerApp(
  http.Client client,
  ViewerSessionVault vault, {
  required Clock wall,
  Duration Function()? monotonic,
}) {
  final ViewerLink link = viewerLinkOf(
    client,
    vault,
    serverClock: ViewerServerClock(wall: wall, monotonic: monotonic),
  );
  return ViewerRunModeRoot(
    reads: link.source.watchRunMode,
    scopeOf: viewerScopeOf(link),
    child: const AutoAlphaQuantViewerApp(),
  );
}

/// 앱 칸 전부 — 창구 묶음 · 화면 저장소 22 · 셸(시계 = [serverClock]) · 🆕 R354 명령(판정 · J-4 창구).
List<Override> viewerAppOverrides(
  ViewerReadModels models, {
  required ViewerServerClock serverClock,
  required ViewerCommands commands,
}) => <Override>[
  viewerReadModelsProvider.overrideWithValue(models),
  ...viewerReadModelOverrides(models),
  ...viewerShellOverrides(serverClock: serverClock),
  ...viewerCommandOverrides(commands),
];
