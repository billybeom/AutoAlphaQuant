// 🆕 R347(설계 13 §8 · R345 VA1 · VA4 · VA6 · VA8) — 뷰어 조립 한 벌: http 클라이언트 → 세션 → 읽기 원천 → 창구 묶음 → 칸.
//
// 🔴 세션 보관소 = 실물 0(R345 VA6 · 01 §8 미결 386): iOS 실물은 키체인 = 새 의존 → 발주자 판단 뒤(R345c).
//    그 전 = 보관한 글자 없음 → 세션 = `notPaired` → 게이트 글자 «연결 정보가 없거나 만료»(312 ⓒ) · 망 요청 0.
// 🔴 읽기 화면 모드 = 실전(R345 VA4) — 모의 기간에는 운영 폰이 실전 행을 올리지 않았으므로 게이트가 «올리기 전»을 그린다(사실 그대로).
//    🆕 R354(01 §8 미결 400 · 계약 v1.51 K485) «운영 폰이 지금 도는 모드» = 배치 D `operator_run_mode` 행 + 리스 세대 —
//    화면 모드와 같을 때만 명령이 열린다(모의 기간 = «다른 모드» 닫힘 · 사실 그대로). 화면 모드를 그 행으로 바꾸지 않는다(VA4 그대로).
// 🔴 http = 하나(세션 새로고침 · 읽기가 같은 클라이언트) — 끊는 요청 · 상한은 read_model_client 가 진다(288 ⓒ · R345 VA3).
// 🆕 R354 — 읽기 원천 · 명령 창구 · 명령 판정 = 같은 `ViewerRest` 하나(같은 세션 · 같은 신뢰 시각 · 같은 화면 모드).
// 🆕 R351(01 §8 미결 392) 시계 = 신뢰 시각 하나 — 읽기 응답의 `Date` 가 기준점을 세우고(`ViewerRest`) 화면 시계 칸 넷이 그것을
//    본다(`ViewerFreshnessClock` · 모름 = 신선도 «오래됨» 쪽). 기기 시계는 감시값일 뿐 시각의 원천이 아니다.

import 'package:domain_contracts/domain_contracts.dart' show Clock, RunMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:read_model_client/read_model_client.dart'
    show
        ViewerAuthSession,
        ViewerCommandApi,
        ViewerFreshnessClock,
        ViewerReadModels,
        ViewerReadSource,
        ViewerRest,
        ViewerServerClock,
        ViewerSessionVault;

import 'viewer_app.dart' show viewerReadModelsProvider;
import 'viewer_commands.dart' show ViewerCommands, viewerCommandOverrides;
import 'viewer_read_models.dart';
import 'viewer_shell.dart';

/// 읽기 화면 모드(R345 VA4 · 252 닫힌 쪽).
const RunMode viewerReadMode = RunMode.live;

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

/// 🆕 R354 한 세션의 읽기 · 명령 한 벌(같은 `ViewerRest`).
typedef ViewerWiring = ({ViewerReadModels models, ViewerCommands commands});

/// 한 벌 — [client] 하나로 세션 · 읽기 원천 · 명령 창구 · 명령 판정을 세운다 · [serverClock] = 읽기 응답이 기준점을 세울 신뢰 시각(392).
ViewerWiring viewerWiringOf(
  http.Client client,
  ViewerSessionVault vault, {
  required ViewerServerClock serverClock,
}) {
  final ViewerRest rest = ViewerRest(
    client,
    ViewerAuthSession(client, vault),
    serverClock: serverClock,
  );
  final ViewerReadSource source = ViewerReadSource(rest);
  return (
    models: ViewerReadModels(source: source, mode: viewerReadMode),
    commands: (
      api: ViewerCommandApi(rest, mode: viewerReadMode),
      gate: () => source.watchCommandGate(viewerReadMode),
    ),
  );
}

/// 창구 묶음 — [viewerWiringOf] 의 읽기 쪽(R347 · 🆕 R351 [serverClock] = 신뢰 시각 · 392).
ViewerReadModels viewerReadModelsOf(
  http.Client client,
  ViewerSessionVault vault, {
  required ViewerServerClock serverClock,
}) => viewerWiringOf(client, vault, serverClock: serverClock).models;

/// 🆕 R351 앱 한 벌(`main`) — 신뢰 시각 하나가 읽기(기준점) · 화면 시계 칸(신선도)을 잇는다(392) · [wall] = 기기 벽시계(감시값) ·
/// [monotonic] = 단조 시계(시험만 넣는다 · 기본 = `Stopwatch`).
List<Override> viewerAssembly(
  http.Client client,
  ViewerSessionVault vault, {
  required Clock wall,
  Duration Function()? monotonic,
}) {
  final ViewerServerClock serverClock = ViewerServerClock(
    wall: wall,
    monotonic: monotonic,
  );
  final ViewerWiring w = viewerWiringOf(
    client,
    vault,
    serverClock: serverClock,
  );
  return viewerAppOverrides(
    w.models,
    clock: ViewerFreshnessClock(serverClock),
    commands: w.commands,
  );
}

/// 앱 칸 전부 — 창구 묶음 · 화면 저장소 22 · 셸 · 🆕 R354 명령(판정 · J-4 창구).
List<Override> viewerAppOverrides(
  ViewerReadModels models, {
  required Clock clock,
  required ViewerCommands commands,
}) => <Override>[
  viewerReadModelsProvider.overrideWithValue(models),
  ...viewerReadModelOverrides(models),
  ...viewerShellOverrides(clock: clock),
  ...viewerCommandOverrides(commands),
];
