/// AutoAlphaQuant 뷰어 전용 읽기 패키지(설계 13 §8 R53 · 지도 D1).
///
/// 🔴 엔진 · 주문 · 원장 코드가 없다 — viewer 앱은 이 패키지로만 읽기 모델에 닿는다(01 §1-1).
library;

// 🆕 E11q-s04a — S04 배분 `rm_config_view` 7열 → 계약 VM(01 §8 미결 210 의 함수 몫 · 못 읽으면 던진다 — K206).
export 'src/allocation_columns.dart' show allocationEditorVmFromColumns;

// 🆕 E11-viewer-223 — 목록 봉투(`rm_list_envelope`) · `ListResult` 조립(01 §8 미결 223 ⓑ · K310).
export 'src/list_envelope.dart'
    show ReadModelListEnvelope, listEnvelopeOfRow, listResultOf;
// 🆕 E11-viewer-223 — 읽기 모델 22표 행 → 계약 DTO(01 §8 미결 223 ⓐ · 계약 v1.36 §45).
export 'src/read_model_rows.dart'
    show
        ReadModelReader,
        ReadModelReaders,
        ReadModelRow,
        decodeReadModelJson,
        opsRhythmOfRow,
        performanceSeriesOfRows,
        rangePresetsOfRow,
        readModelBindingColumns,
        readModelBindingJson,
        sleeveCatalogOfRow;
// 🆕 E11-viewer-223 — 읽기 모델 원천 창구 뼈대(네트워크 0) · 🆕 R290 조건 꼴(비지 않음 · 거래일 범위 · 목록 안) · 🆕 R294 원천 실패 형.
export 'src/read_model_source.dart'
    show
        ReadModelDateSpan,
        ReadModelOrder,
        ReadModelPair,
        ReadModelQuery,
        ReadModelRowMissing,
        ReadModelSource,
        ReadModelSourceFailure,
        ReadModelSourceFailureKind;
// 🆕 R298(E11m-c 첫 조각 · 01 §8 미결 247 · 288) — 뷰어 세션 구현(새로고침 하나 · 만료 앞 새로고침 · 토큰 회전 보관 포트).
export 'src/supabase/viewer_auth_session.dart'
    show ViewerAuthSession, ViewerPairing, ViewerSessionVault;
// 🆕 R277(E11m-b · 설계 13 §8 R277) — 뷰어 `CommandApi`(뷰어 4종 INSERT · `command_status` 읽기 · 큐 없음).
export 'src/supabase/viewer_command_api.dart'
    show ViewerCommandApi, ViewerCommandFailure, ViewerCommandFailureKind;
// 🆕 R354(01 §8 미결 400 ⓐ · 계약 v1.51 K485 · K486) — 뷰어 명령 열기 판정(운영 폰 «지금 실행 모드» · 닫힘 까닭 = 계약 다섯 줄).
// 🆕 R357(01 §8 미결 413 ⓐ) — 견주기 전 실행 모드 읽기 · 화면 모드 따르기(첫 앎 전 = 실전 · 앎 뒤 모름 = 그대로).
export 'src/supabase/viewer_command_gate.dart'
    show
        ViewerCommandClosed,
        ViewerCommandClosedReason,
        ViewerCommandGate,
        ViewerCommandOpen,
        ViewerRunModeKnown,
        ViewerRunModeRead,
        ViewerRunModeUnknown,
        viewerCommandClosedOf,
        viewerCommandGateFor,
        viewerCommandGateOf,
        viewerRunModeReadOf,
        viewerRunModeUnknownOf,
        viewerScreenModeAfter,
        viewerScreenModeBeforeKnown;
// 🆕 R311(E11m-c 둘째 조각 · 01 §8 미결 247 ⓐ) — 뷰어 페어링 클라이언트(QR 의 티켓 → Edge Function `viewer-pair` → 세션 `adopt`).
export 'src/supabase/viewer_pairing_client.dart'
    show ViewerPairingClient, ViewerPairingOutcome, ViewerPairingResult;
// 🆕 R294(설계 13 §8 R277 VC10) — 뷰어 읽기 원천 실물(PostgREST select · 나눠 읽기 · 주기 watch · Realtime 0).
//    🆕 R370 읽기 주기 상수(뷰어 앱 화면 시계 주기가 같은 값 · 01 §8 미결 403).
export 'src/supabase/viewer_read_source.dart'
    show ViewerReadSource, kViewerReadPollInterval;
// 🆕 R277 — 뷰어 PostgREST 얇은 호출기(`http` · 공개 키 + 접근 토큰 · 401/403 = 토큰 새로 한 번).
export 'src/supabase/viewer_rest.dart'
    show ViewerRest, ViewerRestFailure, ViewerRestResult;
// 🆕 R351(01 §8 미결 392) — 뷰어 신뢰 시각(읽기 응답 `Date` 기준점 + 단조 시계 · 운영 폰 E11k-a 와 같은 판정) · 화면 시계 칸
//    (모름 = 신선도 «오래됨» 쪽).
export 'src/supabase/viewer_server_clock.dart'
    show
        ViewerFreshnessClock,
        ViewerServerClock,
        ViewerTimeAnchor,
        kViewerTimeClockAgreement,
        kViewerTimeMaxAge,
        kViewerTimeMaxRoundTrip,
        viewerAnchoredNow,
        viewerHttpDateUtc,
        viewerTimeAnchorOf;
// 🆕 R277 — 뷰어 세션 포트(01 §8 미결 247) · 🆕 R298 «지금은 못 준다» 예외 형.
export 'src/supabase/viewer_session.dart'
    show
        ViewerEndpoint,
        ViewerSession,
        ViewerSessionFailure,
        ViewerSessionFailureKind;
// 🆕 E11i — 스키마 버전 게이트(M4-8 · D17).
export 'src/version_gate.dart'
    show
        ContractVersion,
        ReadModelGate,
        ReadModelVersionStamp,
        compiledVersionStamp,
        readModelGate,
        readModelGateAfter,
        readModelGateOfRow;
// 🆕 E11-viewer-223 — 뷰어 계약 창구 뼈대(22표 → 계약 저장소 · 서지 않는 창구 = UnsupportedError).
export 'src/viewer_repositories.dart' show ViewerReadModels;
