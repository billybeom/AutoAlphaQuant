# read_model_client — 뷰어 전용 읽기 패키지

> 설계 13 §8 **R53**(E11i) · 지도 **D1**(발주자 결정 2026-11-04 — 뷰어 전용 읽기 패키지 신설) · 01 §1-1 의존 표 · 04 M8 §2-4 스키마 버전 게이트.

## 왜 따로 있나

viewer 앱(`apps/app_viewer_ios`)이 `data_sync` 를 의존하면 `data_sync` → `core_engine` 으로 **엔진 · 원장 코드가 viewer 빌드에 들어간다**(지도 X1). viewer 에는 «주문 · 원장 쓰기를 부를 통로 자체가 없어야» 한다 — 그래서 viewer 는 이 패키지로만 읽기 모델에 닿고, `data_sync` 는 **operator 전용**이 된다.

## 의존 규칙(🔴 기계 검사)

| 허용 | 🔴 금지 |
|---|---|
| `domain_contracts` · (뒤에) Supabase 순수 Dart 클라이언트(지도 D2) | `core_engine` · `broker_gateway` · `trading_runtime` · `data_sync` · `sqlite3` · `decimal`(화면 쪽과 같은 까닭 — 금액 산술 금지) · `flutter` |

- `tool/check_boundaries.sh` **[9]** 이 이 패키지의 `pubspec` 직접 의존과 `lib/` import 를 본다.
- **[8]** 이 viewer 앱의 **전이 의존 그래프**(`path:` 를 재귀로 따라감)에 `core_engine` · `broker_gateway` · `trading_runtime` · `data_sync` · `sqlite3` 가 없는지 본다.

## 지금 있는 것

| 파일 | 내용 |
|---|---|
| `lib/src/version_gate.dart` | 🆕 E11i — **스키마 버전 게이트**(M4-8 · D17): `readModelGate(원격 스탬프)` → `ok` · `degraded` · `incompatible`. 행을 못 읽음 · `schema_version` 다름 · `hash_format_version` 다름 · `contract_version` major 다름 = **incompatible** · 원격 minor 가 더 큼 = degraded · 그 밖 = ok. 기준 = 이 빌드에 컴파일된 계약 상수. 🆕 E11-viewer-223 `readModelGateAfter` — 창구가 행을 못 읽음(`FormatException`) = incompatible(미결 223 ⓔ). |
| `lib/src/allocation_columns.dart` | E11q-s04a — S04 배분 7열 → `AllocationEditorVm`(v1.28 · 무변경 — 아래 `ReadModelReaders.allocationEditor` 와 같은 VM). |
| `lib/src/read_model_rows.dart` | 🆕 E11-viewer-223 — **22표 행 → 계약 DTO**(01 §8 미결 223 ⓐ · 계약 v1.36 §45): 결속 읽개 25(`ReadModelReaders`) = 계약 상수 `ReadModelTables` 하나로 접두 떼기 · 펼친 키 다시 묶기 · 제외 키 = 뷰어 판 값 → `X.fromJson` 한 번. 🔴 못 읽으면 `FormatException`(열 없음 · 형 틀림 · 모르는 와이어 값 · null 칸이 DTO 기본 값으로 메워짐). 시리즈 + 점(🆕 R290 받은 차례 = 조회의 `series_rank`) · DTO 밖 목록 열(`sleeve_catalog` · `rhythm` · 🆕 `range_presets`). |
| `lib/src/list_envelope.dart` | 🆕 E11-viewer-223 — **목록 봉투 · `ListResult`**(미결 223 ⓑ · K310): `rm_list_envelope` 행 → 봉투 · `listResultOf`(limit+1 → `hasMore` · 받은 차례 그대로 · 봉투를 꼭 받는다 — 빈 상태를 지어내지 않는다). 🆕 R297(미결 285) 봉투 행 **없음** = 부재(`ReadModelRowMissing` — 창구가 던진다 · 게이트 무변경) · 봉투 행이 **있는데** 열 없음 · 꼴 틀림 · 다른 `list_code` · 둘 = `FormatException`(incompatible) 그대로. 🆕 R290 빈 문장 차례 = 회차(`scope_empty_label`) → 전체 빔(`empty_label`) → 필터(`filtered_empty_label`) · 행이 있으면 0(계약 v1.39 K340). |
| `lib/src/read_model_source.dart` | 🆕 E11-viewer-223 — **원천 창구 뼈대**: `ReadModelSource`(select · watch · 🆕 R310 `watchPair` = 목록 행 + 봉투를 **한 시점의 짝**으로 — 실물은 한 주기에 봉투 → 행 → 봉투를 읽어 앞뒤 봉투가 같을 때만 낸다 · 다르면 한 번 더, 또 다르면 `unsteady` · 지난 짝 그대로면 뒤 봉투를 묻지 않는다(평소 = 조회마다 한 번) · 서버에서 봉투가 아직인 동안(push 가 끝나는 중 · 보류된 봉투 — 13 R293)은 그대로 남는다: 새 행 옆의 옛 기준 시각은 내고 0행 옆의 옛 봉투는 창구가 부재로 낸다) · 🆕 R345 `selectPair` = `watchPair` 의 한 번 판(`Future` — 머리 → 행 → 머리 · 미결 313) · `ReadModelQuery`(표 하나 · 조건(같음 · 🆕 R290 비지 않음 · 거래일 범위 양끝 `ReadModelDateSpan` · 목록 안) · 차례 · 개수 — 표 상수 밖 열 = ArgumentError) · `ReadModelRowMissing`(부재) · 🆕 R294 `ReadModelSourceFailure`(읽지 못함 — 망 · 서버 · 세션 · 폐기 · 나눠 읽기 어긋남 · 표 부재 · 응답 꼴). 네트워크 0. |
| `lib/src/viewer_repositories.dart` | 🆕 E11-viewer-223 — **뷰어 계약 창구 뼈대** `ViewerReadModels`(저장소 14 · 원천 하나 · 화면 모드 하나): 모드별 1행 · 키 한 행 · jsonb 목록(슬리브 · 리듬 · 🆕 기간 프리셋) · `is_default` 행(미결 223 ⓓ) · 봉투 · 🆕 R290 **행 표 목록 6**(일지 · 회차 · 알림 수신함 · 원장 차이 · blind 대기 · 시리즈 점 = 차례 열이 비지 않은 행 · 차례 열 오름차순 · 인자 = 열 같음 · 거래일 양끝 · 알림 `min` · 모드 인자 기본값 = 화면 모드) = 선다 · 엔진이 보내지 않는 목록(보유 · 안내 수신함 · 이력) · 체인 조각 · 조립 VM · 폰 전용(원천 열 0 = 223 ⓒ) · 사용자 지정 구간 · 회차 `range` = `UnsupportedError`. 🆕 R297 봉투 행 없음(행 표 목록 · 리듬 다 같은 길) = `ReadModelRowMissing`(push 전이거나 그 표의 행이 아직 다 가지 않았다 — 13 R293 · 봉투가 오면 다시 낸다 · 못 읽는 행은 그보다 먼저). 무필터 목록이 0행인데 봉투 빈 문장이 null = `ReadModelRowMissing`(행과 봉투의 때가 다르다 — 빈 목록으로 그리지 않는다). 🆕 R310(미결 287) 봉투가 있는 창구 다섯은 행과 봉투를 늘 한 시점의 짝으로 읽는다(`watchPair` — 따로 읽은 둘을 맞추지 않는다). 🆕 R345(미결 313) 시리즈도 머리 행과 점을 한 시점의 짝으로 읽는다(`selectPair` — 머리 → 점 → 머리 · 서버는 점 → 머리 차례로 받으므로 덜 끝난 push 는 그대로 남는다). 게이트 `watchGate()`(여럿 · 칸 모자람 · 표 부재 · 그 밖 오류 = incompatible · 🆕 R294 원천이 읽지 못한 것 · 🆕 R310(미결 286) 그 모드 행 **없음**(`ReadModelRowMissing` — 첫 push 전 · 화면 모드가 다름 · 업데이트로 풀리지 않는다) = 스트림 **오류** — 게이트 값을 바꾸지 않는다. 🔴 받는 쪽 = 앞 값 유지 · 첫 값 전 오류 = 본문을 그리지 않는다). |
| `lib/src/supabase/viewer_read_source.dart` | 🆕 R294 — **읽기 원천 실물** `ViewerReadSource`(`ViewerRest` 위 PostgREST · Realtime 0): 조건 = `and=(…)` 한 칸(글자 값 = 큰따옴표) · 차례 + 키 열 · 🔴 `limit` null = **전부**(서버 상한이 얼마든 `count=exact` 전체 개수까지 이어 읽는다 · 여러 쪽이면 앞쪽을 다시 읽어 그대로이고 키가 겹치지 않을 때만 낸다 — 다르면 한 번 더, 또 다르면 `unsteady`) · `watch` = 듣자마자 한 번 + 15초(겹침 0 · 바뀔 때만 · 멈춤 = 남은 쪽도 읽지 않음 · 취소 곧바로 · 실패 = 오류 하나 뒤 다시 · 오류 뒤 첫 성공은 같은 값도 낸다) · 0행 = 자기 기기 행을 읽어 폐기(`revoked`)와 부재를 가른다 · 새 토큰으로도 403 인 표 = 다시 읽힐 때까지 토큰을 새로 받지 않는다 · 실패 = `ReadModelSourceFailure` 하나(토큰 · 주소 · 키 · 행 값 0 · `FormatException` 0). |
| `lib/src/supabase/viewer_rest.dart` · `viewer_session.dart` · `viewer_command_api.dart` | 🆕 R277 — PostgREST 얇은 호출기(🆕 R294 `prefer` · `Content-Range` · 세션 부름에도 같은 상한 · 🆕 R298 세션이 **지금은 못 줌**(던짐 · 상한 — `ViewerSessionFailure`) = `network`, **없음**(null)만 `notPaired` · `notSignedIn` · 토큰을 받는 사이 다시 페어링되면 보내지 않고 · 읽는 사이면 응답을 쓰지 않음 · 🆕 R345(미결 288 ⓒ) 상한을 넘긴 요청은 **끊는다**(`AbortableRequest` · 본문까지 — 조립 앱 클라이언트의 연결 · 유휴 상한에 기대지 않는다) · 넘겨 주기(redirect)를 따르지 않는다(토큰 · 공개 키를 다른 곳으로 싣지 않는다)) · 세션 포트 · 뷰어 `CommandApi`(E11m-b). |
| `lib/src/supabase/viewer_command_gate.dart` | 🆕 R354(01 §8 미결 400 ⓐ · 계약 v1.51 K485 · K486) — **뷰어 명령 열기 판정** `ViewerCommandGate`(`ViewerCommandOpen` · `ViewerCommandClosed` + 까닭 다섯 = 계약 `ViewerCommandGateText` 차례): «안다» = 배치 D `operator_run_mode` 행 있음 ∧ 그 `lease_epoch` = `operator_lease.epoch` ∧ 화면 모드 = 그 `run_mode` · 리스 행 없음 = 세대 다름 · 꼴 아님(여럿 · 모르는 모드 · 세대 정수 아님) = 못 읽음 · 질의 오류 `schema` = 서버 칸 없음 · 그 밖 실패 = 못 읽음. 구독 = `ViewerReadSource.watchCommandGate`(🔴 행 → 리스 차례 — 리스 세대는 늘기만 하므로 행 **뒤에** 읽은 세대가 같을 때만 그 행이 지금 운영 폰의 것 · 행 0 = 폐기 확인 뒤 리스를 묻지 않음 · 같은 주기 · 멈춤 · 취소 · 값만 낸다(오류 0) · 바뀔 때만). |
| `lib/src/supabase/viewer_server_clock.dart` | 🆕 R351(01 §8 미결 392) — **뷰어 신뢰 시각** `ViewerServerClock`: `ViewerRest` 가 받은 읽기 응답(2xx)의 `Date` 위쪽 끝(`Date` + 1초 + 왕복) + 단조 시계 · 운영 폰 E11k-a 와 같은 규칙 · 상수(왕복 5초 · 닻 10분 · 벽시계 ↔ 단조 2초) · 시각만 재는 요청 0 · 인증 서버 응답은 쓰지 않음. `ViewerFreshnessClock` = 화면 시계 칸(모름 = 9999-12-31 → 신선도 판정 «오래됨» 쪽). 🔴 신선도 표시에만 — 돈 · 안전 판정 0(PostgREST 머리는 소유자 SQL 이 덮을 수 있다 · T1). |
| `lib/src/supabase/viewer_auth_session.dart` | 🆕 R298 — **세션 구현** `ViewerAuthSession`(E11m-c 첫 조각 · 01 §8 미결 247 · 288): 한 벌 `ViewerPairing`(주소 · 공개 키 · 기기 id · 새로고침 토큰)을 글자 하나로 보관(`ViewerSessionVault` 포트 — 구현 = 조립 앱 iOS 키체인) · 새로고침 = 동시에 하나 · 상한을 넘긴 요청은 끊는다 · 만료 5분 앞부터 **뒤에서** 새로 받고 부르는 쪽에는 살아 있는 토큰을 곧바로 · 🔴 늘 **보관소에 쓴 것을 아는** 토큰으로 묻는다(못 썼으면 그것은 부모 — 서버가 회전 없이 지금 토큰을 준다) · 답을 못 받은 토큰은 답을 받을 때까지 그것으로만 → 보관 실패 · 앱의 죽음 · 사라진 응답 · 늦게 닿은 요청에도 세션이 끊기지 않는다 · 새로 받아도 401 이 이어지면 15초 → 두 배 → 5분 쉼 · 인증 서버가 답했는데 안 주면 15초 쉼 · 망이 끊긴 것은 안 쉼 · 세션 끝남은 응답 본문의 글자로만(계약 코드 0 — K365) · `adopt` = 다시 페어링(같은 한 벌을 다시 눌러도 되돌리지 않는다). |
| `lib/src/supabase/viewer_pairing_client.dart` | 🆕 R311 — **페어링 클라이언트** `ViewerPairingClient`(E11m-c 둘째 조각 · 01 §8 미결 247 ⓐ · 앱에 하나): QR 의 세 값(주소 · 공개 키 · 티켓) → Edge Function `viewer-pair`(`supabase/functions/viewer-pair/index.ts` · 배포 = 발주자 · 17 절차서 «V-01 때») → 한 벌 `ViewerPairing` → `adopt`. 결과 = 값(`ViewerPairingOutcome`: 성공 · 티켓 무효 · 만료 · 기기 자격 · 우리 QR 아님 · 망 · 서버 · 보관소) + 서버의 거절 글자 그대로 — 뜻은 본문 `code` 하나(상태 · 문장으로 짓지 않는다 — K365) · V-01 글자 0(미결 291). 🔴 기기 id 는 부를 때마다 새로 · 스스로 다시 부르지 않는다(응답을 잃으면 같은 QR 로 다시 → 무효면 새 QR) · 보관소에 못 썼으면 받은 한 벌을 쥐고 있다가 같은 QR 로 다시 누르면 쓰기만 · 같은 QR 을 거듭 읽어도 한 번(나가 있는 부름에 함께 · 성공한 뒤 15초는 그 성공 그대로 — 그 뒤에는 서버에 다시 묻는다: 끝난 기기에 옛 QR 로 «성공»을 보이지 않게) · 다른 QR 은 뒤에 · 상한 60초. |
| `lib/src/supabase/viewer_random.dart` | 🆕 R311 — 무작위 글자(uuid v4 · 16진 — 명령 창구와 페어링 클라이언트가 함께). |

## 아직 없는 것

- Edge Function `viewer-pair` **배포**(발주자 · `pairing_ticket` 읽기 권한 = 부트스트랩 SQL 의 맨 끝 한 줄 — 01 §8 314 · R321) · QR 페이로드의 꼴 · V-01 글자(미결 291) · 키체인 · QR 스캔 구현(조립 · 01 §8 미결 247) · 화면 모드 원천(01 §8 미결 252) · 실 PostgREST 실측(첫 실기기 — 시험은 원문 문법을 따른 가짜 서버).
- 게이트가 서기 전(설정 행 없음 · 망 · 세션 · 폐기)에 본문 대신 그릴 글자 — ✅ 계약 v1.50 `ViewerGateText`(01 §8 미결 312) · 그리기 = 뷰어 iOS 조립(13 R345). 여기는 까닭을 오류 형으로만 준다.
- 보유 행 · 안내 수신함 · 이력 — 차례 열은 있으나 엔진이 그 표를 보내지 않는다(13 R275 L9) · 체인 조각 셋 — 엔진 · 운영 원천 0(01 §48 K339).
- 조립 VM 원천(미결 223 ⓒ) — 계약 판.
- 게이트 결과를 셸 배너에 잇기(조립) — 🟡 게이트 상태 열거형 · 배너 문자열의 계약 자리는 계약 창 몫.
