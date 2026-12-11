// 🆕 R347(설계 13 §8 · R345 VA1 · VA4 · VA6 · VA8) — 뷰어 조립 한 벌: http 클라이언트 → 세션 → 읽기 원천 → 창구 묶음 → 칸.
//
// 🔴 세션 보관소 = 실물 0(R345 VA6 · 01 §8 미결 386): iOS 실물은 키체인 = 새 의존 → 발주자 판단 뒤(R345c).
//    그 전 = 보관한 글자 없음 → 세션 = `notPaired` → 게이트 글자 «연결 정보가 없거나 만료»(312 ⓒ) · 망 요청 0.
// 🔴 읽기 화면 모드 = 실전(R345 VA4) — 모의 기간에는 운영 폰이 실전 행을 올리지 않았으므로 게이트가 «올리기 전»을 그린다(사실 그대로).
//    «운영 폰이 지금 도는 모드»를 읽을 칸은 계약에 없다(252 → 다음 계약 창 1.51 후보) — 가장 최근 push · 사람이 고름 · 빌드 값으로
//    지어내지 않는다.
// 🔴 http = 하나(세션 새로고침 · 읽기가 같은 클라이언트) — 끊는 요청 · 상한은 read_model_client 가 진다(288 ⓒ · R345 VA3).
// 🆕 R351(01 §8 미결 392) 시계 = 신뢰 시각 하나 — 읽기 응답의 `Date` 가 기준점을 세우고(`ViewerRest`) 화면 시계 칸 넷이 그것을
//    본다(`ViewerFreshnessClock` · 모름 = 신선도 «오래됨» 쪽). 기기 시계는 감시값일 뿐 시각의 원천이 아니다.

import 'package:domain_contracts/domain_contracts.dart' show Clock, RunMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:read_model_client/read_model_client.dart'
    show
        ViewerAuthSession,
        ViewerFreshnessClock,
        ViewerReadModels,
        ViewerReadSource,
        ViewerRest,
        ViewerServerClock,
        ViewerSessionVault;

import 'viewer_app.dart' show viewerReadModelsProvider;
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

/// 창구 묶음 — [client] 하나로 세션 · 읽기 원천을 세운다 · 🆕 R351 [serverClock] = 읽기 응답이 기준점을 세울 신뢰 시각(392).
ViewerReadModels viewerReadModelsOf(
  http.Client client,
  ViewerSessionVault vault, {
  required ViewerServerClock serverClock,
}) => ViewerReadModels(
  source: ViewerReadSource(
    ViewerRest(
      client,
      ViewerAuthSession(client, vault),
      serverClock: serverClock,
    ),
  ),
  mode: viewerReadMode,
);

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
  return viewerAppOverrides(
    viewerReadModelsOf(client, vault, serverClock: serverClock),
    clock: ViewerFreshnessClock(serverClock),
  );
}

/// 앱 칸 전부 — 창구 묶음 · 화면 저장소 22 · 셸.
List<Override> viewerAppOverrides(
  ViewerReadModels models, {
  required Clock clock,
}) => <Override>[
  viewerReadModelsProvider.overrideWithValue(models),
  ...viewerReadModelOverrides(models),
  ...viewerShellOverrides(clock: clock),
];
