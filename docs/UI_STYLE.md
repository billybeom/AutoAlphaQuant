# 화면 스타일 — «상태가 곧 색»

새 화면을 만들거나 고칠 때 이 한 장을 따른다. 지키면 밝은 모드와 어두운 모드가 저절로 맞고, 어기면 CI 가 실패한다.

- 색 · 글자 · 카드 · 단추 · 칩 · 입력칸 · 앱바의 정본 = [`packages/ui_shell/lib/src/theme/aaq_theme.dart`](../packages/ui_shell/lib/src/theme/aaq_theme.dart). 전 화면의 모양을 바꾸려면 화면이 아니라 이 파일을 고친다.
- 검사 = `bash tool/check_style.sh`(`melos run check:style` · CI «경계 규칙» 잡).
- 눈으로 보기 = `python tool/preview_screens.py <묶음>[:<골든 시험 이름>]`.
- 큰 글자로 보기 = `python tool/preview_screens.py --text 1.3,2.0 --width 360 <묶음>`. 넘침 · 잘린 글 · 좁은 글 · 닿지 않는 단추를 점검 줄로 함께 적는다.

## 새 화면을 만드는 차례

1. 아래 표의 색 역할과 공용 조각으로 짠다. 색 값 · 글자 크기 · 밝기 나누기를 화면에 적지 않는다.
2. 읽는 중 · 비어 있음 · 읽지 못함 · 막힘 상태도 같이 만든다. 맨 글자 한 줄로 두지 않는다.
3. `test/golden` 에 밝음 · 어둠 두 벌의 골든 시험을 더한다.
4. `preview_screens.py` 로 실제 테마로 그린 그림을 두 모드 다 열어 본다. 골든 사진은 시험 글꼴 · 기본 테마라 실제 색이 보이지 않는다.
5. `check_style.sh` 를 돌린다.

## 색 — 뜻으로 고른다

| 뜻 | 글자 · 아이콘 | 옅은 면 | 면 위 글자 |
|---|---|---|---|
| 정상 · 주 동작 | `primary`(솔잎) | `primaryContainer` | `onPrimaryContainer` |
| 조치 필요 | `secondary`(황동) | — (`secondaryContainer` 는 색 없는 둘째 면이다) | — |
| 지켜보기 · 오래됨 · 모의 | `tertiary`(붓꽃) | `tertiaryContainer` | `onTertiaryContainer` |
| 막힘 · 정지 · 되돌릴 수 없음 | `error`(석류) | `errorContainer` | `onErrorContainer` |
| 보통 글 | `onSurface` | `surface`(바탕) · 카드 = `Card` | — |
| 보조 글 | `onSurfaceVariant` | `surfaceContainer`(카드 안의 칸) | `onSurface` |

- `UiLevel` 은 묶음의 `…LevelLook` 으로 아이콘과 색을 함께 얻는다. 색만으로 말하지 않는다 — 아이콘이나 글자가 늘 같이 있다.
- 손익의 빨강 · 파랑을 상태 색과 섞지 않는다.

## 모양

- **면으로 나눈다.** 테두리 · 그림자 · 그라데이션으로 나누지 않는다. 테두리는 고른 칸과 잘못된 입력에만.
- **카드** = 함께 읽는 것 한 묶음. `Card` 의 기본 모양을 그대로 쓴다(모서리 24 · 안쪽 여백 18~20).
- **모서리** = 카드 24 · 알림 20 · 단추와 입력칸 16 · 작은 면 12~14 · 칩 99(알약).
- **단추** = 화면이나 카드마다 `FilledButton` 하나(앞으로 가는 동작). 나머지는 `OutlinedButton`(옅은 면), 덜 중요한 것은 `TextButton`. 되돌릴 수 없는 쪽의 글자는 `error` 색이고, 기본 자리는 안전한 쪽이 갖는다.
- **글자** = `textTheme` 단계만. 화면 상태 `headlineSmall` · 묶음 제목 `titleMedium` · 줄 제목 `titleSmall` · 본문 `bodyMedium` · 보조 줄 `bodySmall` + `onSurfaceVariant` · 칩 `labelSmall`~`labelMedium`. 기울임 · 다른 글꼴은 쓰지 않는다.
- **간격** = 화면 가장자리 16 · 카드 사이 12 · 카드 안 줄 사이 4~8 · 단추 앞 12~14.

## 상태마다 쓰는 공용 조각

`ui_*` 는 서로 의존하지 못하므로 묶음마다 같은 모양의 조각을 갖는다. 새 조각을 만들기 전에 여기서 찾는다.

| 묶음 | 읽지 못함 · 비어 있음 | 알림 · 오래됨 | 카드 · 상태 표식 |
|---|---|---|---|
| `ui_shell` · `common/shell_common.dart` | `ShellErrorView` · `ShellEmpty` · `ShellSkeleton` | `ShellStaleBanner` · `ShellHoldBanner` | `ShellPanel` · `ShellRowGroup` · `ShellIconTile` · `ShellPill` |
| `ui_settings` · `common/settings_common.dart` | `SettingsErrorView` · `SettingsSkeleton` | `SettingsStaleBanner` | `SettingsPanel` · `SettingsLevelTile` |
| `ui_analytics` · `widgets/` | `AnalyticsErrorView` · `AnalyticsNotYetView` | `StaleBanner` · `SafetyBlockBanner` · `AnalyticsNoticeCard` | `AnalyticsRowsCard` · `TrustBadgeView` |
| `ui_journal` · `common/journal_common.dart` | `JournalErrorView` · `JournalEmpty` | `JournalStaleBanner` | `JournalEntryCard` |
| `ui_safety` · `common/` | `SafetyReadFailed` | `SafetyAskPanel`(한 번 더 묻기) · `SafetyStaleNotice`(아래는 마지막으로 읽은 값 · 목록 맨 앞에 늘 둔다) | `safetyLevelLook` · `safetyActionButton` |

## 까닭 있는 예외

규칙을 벗어날 까닭이 있으면 그 줄 바로 위에 적는다. 까닭이 비어 있으면 예외로 치지 않는다.

```dart
// style-ok: QR 은 카메라가 읽는 흑백 — 어두운 모드에서도 뒤집지 않는다
..color = const Color(0xFF000000)
```

지금 있는 예외 = QR 흑백 · 그래프 눈금 글자 · 비중 막대와 미리보기 그림의 모서리 · 화면 모드 고르는 카드 · 시계 자리 글자색 · 빈 껍데기 웹 앱.
