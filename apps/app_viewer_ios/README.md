# app_viewer_ios — viewer 타깃 (iOS)

> **한 줄**: **읽기 전용** 조회 앱입니다. 엔진도 주문도 브로커 키도 이 앱에 없습니다. 예외는 딱 둘 — 저널 작성과 **킬스위치 «발동»**.
> **정본**: 청사진 §7 결정 1·2·6 · `00_README_개발착수패키지.md` §4·§5 · `01_M2_도메인계약_초안.md` §1-3·§2-10·§6-4.

---

## 1. 역할

| 항목 | 내용 |
|---|---|
| 타깃 역할 | viewer — 조회 + 저널 작성 + 킬스위치 발동 |
| 플랫폼 | iOS(아이폰·아이패드). 여러 대 설치 가능 — 리스는 operator 1대만 잡습니다 |
| 할 수 없는 일 | 엔진 실행 · 주문 · 브로커 키 입력·보관 · 킬스위치 **해제** · 원장 직접 쓰기 |
| 데이터 출처 | Supabase 읽기 모델(미러). 로컬 SQLite 정본은 operator 폰에만 있습니다 |

## 2. 빌드 제외 규칙 — 이 타깃에 **컴파일되지 않는 것**

경계 규칙 ③(00_README §5)은 리뷰가 아니라 **의존 목록**으로 강제됩니다. 아래는 `pubspec.yaml`에 없으므로 이 앱에서 import하면 빌드가 깨집니다.

| 제외 대상 | 어디 있나 | 왜 |
|---|---|---|
| 주문·브로커 호출 | `broker_gateway` (전이 경로 없음) | 뷰어에서 주문이 나가면 리스(1대 강제)가 무의미해집니다 |
| 🆕 원장 쓰기 · 키 금고 · 로컬 SQLite | `data_sync`(🆕 operator 전용 · 설계 13 §8 R53) | 읽기는 `read_model_client` 로만 — `data_sync` 를 두면 `core_engine` 까지 전이로 들어왔다(지도 X1). 🔴 `tool/check_boundaries.sh` [8] 이 **전이 의존 그래프**를 본다 |
| 엔진 판정·계산 | `core_engine` | 두 곳에서 계산하면 두 숫자가 생깁니다(경계 규칙 ①) |
| FGS·정확 알람·잡 스케줄 | `trading_runtime` | iOS는 애초에 이런 상시 실행을 허용하지 않습니다(§3) |
| 브로커 키 입력 위젯 | `ui_settings`의 키 화면 | ⚠️ 패키지는 의존하되 **키 입력 화면은 라우팅에 넣지 않습니다** — §4 계약 요청 참조 |
| 킬스위치 **해제** 화면 | `ui_safety`의 해제 마법사 | 해제는 48h 대기 + 체크리스트 7항 + 저널. operator에서만 |

> 🔴 「넣지 않기로 했다」와 「컴파일되지 않는다」는 다릅니다. 지금 완전히 기계적인 것은 위 4줄(패키지 부재 — 직접이든 전이든)이고, 아래 2줄(`ui_settings`·`ui_safety` 내부 화면)은 **§4의 계약 요청이 반영되기 전까지 규칙 수준**입니다. 이 차이를 README에 남겨 둡니다 — 숨기면 나중에 "막혀 있는 줄 알았다"가 됩니다.

## 3. iOS 플랫폼 제약

| 제약 | 내용 | 결과 |
|---|---|---|
| 백그라운드 실행 없음 | iOS는 Android FGS에 해당하는 상시 실행을 주지 않습니다 | **엔진을 iOS에 올릴 수 없습니다**(결정 1의 실질 근거). viewer 역할이 선택이 아니라 제약입니다 |
| 푸시 | P0 알림은 서버 푸시로 받습니다. 앱이 꺼져 있어도 도착해야 합니다 | ⚠️ APNs 인증서·번들 ID는 발주자 계정 작업(§5) |
| 배포 | 개인 배포는 TestFlight 또는 개발자 서명(7일) | ⚠️ 미결 — v1 배포 경로는 결정되지 않았습니다 |
| 시계 | 🔴 기기 시계를 믿지 않습니다. 마찰 카운트다운의 신뢰 시각은 Supabase 서버 시각(01 §1-3) | 화면은 `SafetyState.releaseProgress`를 **그대로 표시**합니다 · 🆕 R351 «멈췄다»(신선도) 판정의 지금 = 읽기 응답 `Date` 로 고친 신뢰 시각(§6) |

## 4. ⚠️ 계약 요청 2건 (M5·M4 소유 — 이 앱이 임의로 정하지 않음)

1. **`ui_safety` 발동 전용 진입점** — 지금 viewer는 `ui_safety` 패키지 전체를 의존합니다. 발동만 쓰고 해제 화면은 안 쓴다는 것이 «규칙»으로만 있고 «빌드»로는 없습니다. `package:ui_safety/kill_switch_trigger.dart`처럼 **해제 화면을 전이 참조하지 않는 별도 라이브러리**를 M5가 내놓으면, viewer가 그것만 import해 진짜 빌드 제외가 됩니다. → M5에 요청.
2. ~~**`data_sync` 읽기 전용 표면**~~ ✅ **해소(2026-11-04 · 설계 13 §8 R53 · 지도 D1 발주자 결정)** — viewer 전용 읽기 패키지 `packages/read_model_client` 를 새로 두고 viewer `pubspec` 에서 `data_sync` 를 뺐습니다(`data_sync` = operator 전용). 지금 그 패키지에는 스키마 버전 게이트(M4-8)만 있고, Supabase 읽기 · 명령 INSERT 4종은 E11l2 · E11m 에서 들어옵니다. RLS 로 서버에서 한 번 더 막는 것(01 §6-4)은 그대로입니다.

## 5. 네이티브 폴더는 아직 없습니다

`ios/` 폴더를 일부러 만들지 않았습니다(SDK 부재 — 손으로 쓴 Xcode 프로젝트는 버전과 어긋납니다). SDK 설치 후:

```bash
cd apps/app_viewer_ios

# ⚠️ 기존 pubspec.yaml·README.md·lib/main.dart를 덮어쓸 수 있습니다.
#    임시 폴더에 만들어 ios/ 만 복사해 오는 편이 안전합니다.
# ⚠️ macOS + Xcode가 있어야 합니다. Windows에서는 생성만 되고 빌드는 안 됩니다.
flutter create --platforms=ios --project-name=app_viewer_ios --org=com.billybeom.autoalphaquant .
```

- ✅ `--org` = **`com.billybeom.autoalphaquant`** (발주자 확정 2026-09-06, operator 타깃과 같은 접두). 번들 ID는 `com.billybeom.autoalphaquant.<project-name>` — iOS는 밑줄 불가이므로 `--project-name`을 `viewer`처럼 밑줄 없는 이름으로(상세 설계에서 확정). 네이티브 폴더는 임시 폴더에 만들어 플랫폼 폴더만 복사하십시오.
- `android/`·`web/`는 이 타깃에 만들지 않습니다.

## 6. 조립 (🆕 R347 · 설계 13 §8)

| 파일 | 하는 일 |
|---|---|
| `lib/main.dart` | `http.Client` 하나 → `viewerApp`(🆕 R357 원천 한 벌 `viewerLinkOf` = 세션 → `ViewerRest` 하나 → 읽기 원천 · 뿌리 `ViewerRunModeRoot` = 실행 모드 읽기 → 모드마다 칸 `viewerScopeOf` → 🆕 R354 `viewerWiringOf` = 창구 묶음 · 명령 창구 · 명령 판정 → `viewerAppOverrides`) → 앱 |
| `lib/viewer_assembly.dart` | 🆕 R357 읽기 화면 모드 = 운영 폰 «지금 실행 모드»(01 §8 미결 413 ⓐ · 첫 앎 전 = 실전 = R345 VA4 의 닫힌 쪽) · 원천 한 벌(`ViewerLink` · 모드가 바뀌어도 그대로) · 모드마다 한 벌(`viewerWiringOf` · `viewerScopeOf`) · 세션 보관소 = 실물 0(`ViewerEmptyVault` · 386) · 칸 한 벌(🆕 R354 명령 한 벌 포함) |
| `lib/viewer_run_mode.dart` | 🆕 R357 뿌리 `ViewerRunModeRoot` — 실행 모드 읽기 하나(15초 · `watchRunMode`)를 듣고 화면 모드(`viewerScreenModeAfter`)가 바뀌면 앱 칸(`ProviderScope`)을 그 모드 열쇠로 새로 짓는다(읽기 22표 · 명령 창구 · 명령 판정 · 셸 · 보던 화면이 함께 처음부터 · 세션은 그대로) · 첫 읽기 전 = 도는 표시(`v00-mode-loading` · 실전 칸을 먼저 세우지 않는다) · 앎 뒤 모름 = 모드 그대로(판정만 그 까닭으로 닫힘) · 명령 판정 = 같은 읽기를 그 칸 모드와 견준 것(요청 수 = R354 와 같다) |
| `lib/viewer_commands.dart` | 🆕 R354(01 §8 미결 400 ⓑ · 394 ⓐ) 명령 판정 칸 · J-4 blind 채점 자리(판정 «안다» 일 때만 본문 · 닫힘 = 계약 `ViewerCommandGateText` 한 줄 · 첫 값 전 = 도는 표시) · 킬스위치 칸 표지(열림 = «운영 폰 실행 모드 · 실전» · 닫힘 = 그 한 줄 · 첫 값 전 = «모드 모름» · 누를 것 0) |
| `lib/viewer_app.dart` | 게이트 → 계약 `ViewerGateText` 한 줄(첫 값 전 오류 · `incompatible`) · 배너 + 셸(`degraded` · 앞 값 뒤 오류) · 셸(`ok`) |
| `lib/viewer_shell.dart` | 라우트 본문(읽기 화면 + 🆕 R354 J-4 = 판정 자리) · 시계 칸(🆕 R351 조립 = 신뢰 시각 · 🆕 R357 `viewerScopeOf` 가 모드마다 같은 시계 하나를 넣는다) · 링크 열기 · 셸 명령 칸(알림 확인 · 미리보기 = null · 킬스위치 칸 = 판정 표지) |
| `lib/viewer_read_models.dart` | 화면 패키지 저장소 칸 22 ← `ViewerReadModels` |

- 🔴 **명령은 판정이 «안다» 일 때만 열립니다**(🆕 R354 · 01 §8 미결 400 · 계약 v1.51 K485): 배치 D `operator_run_mode` 한 행을 먼저, 리스(`operator_lease.epoch`)를 **그 뒤에** 읽어 행 있음 ∧ 세대 같음 ∧ 화면 모드 = 그 실행 모드일 때만 J-4 blind 채점 본문을 세웁니다. 그 밖 = 계약 한 줄 다섯(행 없음 · 세대 다름 · 다른 모드 · 못 읽음 · 서버 칸 없음). 🆕 R357 화면 모드 = 판정이 «안다» 고 한 실행 모드라 모의 기간에도 읽기 · 명령이 모의 표로 섭니다(«다른 모드» = 모드가 바뀌는 틈 · 곧 새 칸). 모름 = 마지막으로 안 모드 그대로 + 그 까닭 한 줄(첫 앎 전 = 실전). 판정이 틀려도 소비기가 실행 모드 · 세대 불일치를 거부합니다(원장에 닿지 않음).
- 🔴 **아직 없는 명령**: 저널 작성(T-3 · 폼 = 운영 폰 전용) · 킬스위치 발동(01 §8 미결 412 — `ui_safety` T-1 가드 · 뷰어 킬스위치 판정 창구 0 · 🆕 R357 판단 = T-1 원래 꼴(발동 전용 진입 라이브러리 · 해제는 운영 폰만) 권고 · 발주자 확인 대기 · 길 0) · 안내 수신함 만료 확인(394 — 읽기 원천 0 · 운영 폰 전용 명령) · 성과 탐색 공시 열람 기록(01 §8 미결 411 — 🆕 R357 판단 = `viewedAt` = 기기 시계(계약상 참고값 · 집계 달 = 엔진 수신 시각) · 그 라우트를 등록하는 카드에서 그 라우트 칸만 · 화면 시계로 짓지 않음 · R351 W7).
- 🔴 **페어링(V-01 QR) · 키체인 보관소는 아직 없습니다** — 새 의존(01 §8 미결 386 · 발주자 판단) 뒤 R345c. 그 전에는 «연결 정보가 없거나 만료» 한 줄만 그립니다(망 요청 0).
- 🔵 시계 = 🆕 R351 신뢰 시각(`ViewerFreshnessClock` ← `ViewerServerClock` · `read_model_client` · 01 §8 미결 392) — 읽기 응답(2xx)의 `Date` 위쪽 끝 + 단조 시계(운영 폰 E11k-a 와 같은 규칙 · 상수). 닻이 없거나 10분 넘었거나 잠듦 · 시계 바꿈을 보면 **모름** = 화면 신선도 판정이 «오래된 데이터» 쪽(닫힌 쪽 · 새 글자 0). 기기 시계(`ViewerDeviceClock`)는 감시값만 — 화면 칸에 바로 넣지 않습니다. 이 시각은 신선도 표시에만 씁니다(돈 · 안전 판정 0).
- 🔵 기계 경계: `tool/check_boundaries.sh` [6](🆕 R351 · J-3 폼 import 0) · [7](플래너) · [8](전이 의존) + `test/viewer_lib_guard_test.dart` — J-3 폼 · 플래너 · `ui_safety` · 엔진 import 0 · 사용자 글자 리터럴 0.

## 7. 금지

viewer에도 금지 4항(00_README §6)이 그대로 적용되고, 여기에 **한 줄이 더 붙습니다**: 🔴 **엔진·주문·키 관련 패키지를 `pubspec.yaml`에 추가하지 마십시오.** 그 한 줄이 이 타깃의 안전 근거 전부입니다.
