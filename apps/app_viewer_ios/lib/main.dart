// AutoAlphaQuant — viewer 타깃 진입점 (iOS)
//
// 🔴 읽기 전용 타깃이다. 엔진도, 주문도, 브로커 키도 이 앱에 없다(pubspec 주석 참조).
//    쓰기는 두 갈래뿐이다 — ① 저널 작성 ② 킬스위치 «발동». 둘 다 append-only 명령으로 나가고, 서버 RLS가 한 번 더 막는다(01 §6-4).
//    🆕 R347 — 둘 다 아직 닫혀 있다: 운영 폰이 지금 도는 실행 모드를 알 칸이 없다(01 §8 미결 252 · 다음 계약 창).
//    🆕 R354(01 §8 미결 400 · 계약 v1.51) — 그 칸(배치 D `operator_run_mode` + 리스 세대)을 읽어 «안다» 일 때만 명령을 연다:
//    J-4 blind 채점(394 ⓐ). 저널 작성 = T-3 그대로 0 · 킬스위치 발동 = 아직 0(01 §8 미결 412 · 칸 = 판정 표지).
// 🔴 이 앱은 조립만 한다 — 사용자에게 보이는 문장은 계약 · 화면 패키지 글자다(금지 2항).
// 🆕 R347(설계 13 §8 · R345 «R345b») — 조립 몸통: 세션 → 읽기 원천 → 창구 묶음 → 게이트 → 셸.
//    "엔진이 멈췄다" 판정은 push된 상태값이 아니라 `AsOf.observedAt` 신선도에서 파생한다(01 §1-3) — 화면 패키지 몫.
//    페어링(V-01 QR) · 키체인 보관소 = 새 의존(01 §8 미결 386) → R345c.
//    🆕 R351 — 신선도의 «지금» = 신뢰 시각(읽기 응답 `Date` 기준점 · 01 §8 미결 392) · 기기 시계 = 감시값.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'viewer_app.dart';
import 'viewer_assembly.dart';
import 'viewer_shell.dart' show ViewerDeviceClock;

void main() {
  // 🔵 앱이 살아 있는 동안 하나(프로세스와 함께 사라진다).
  final http.Client client = http.Client();
  runApp(
    ProviderScope(
      overrides: viewerAssembly(
        client,
        const ViewerEmptyVault(),
        wall: const ViewerDeviceClock(),
      ),
      child: const AutoAlphaQuantViewerApp(),
    ),
  );
}
