// 🆕 계약 v1.50(01 §58 · K479 · 01 §8 미결 312 · 160 뷰어 몫) — 뷰어 게이트가 서기 전 · 게이트 값의 고정 글자 카탈로그.
// 🔴 표지 글자 상수라 C-5 사전 대상(`lib/src/labels/`) 밖에 둔다(`ViewerPairingText` · `CommandStatusText` 선례 · byDomain 0).
// 🔴 누가 쓰나 = 뷰어 조립(읽기 창구 `watchGate()` 의 값 · 오류를 그리는 셸) — 뷰어에는 폰 엔진이 없다. 까닭은 이미 오류 형으로
//    갈린다(read_model_client `ReadModelRowMissing` · `ReadModelSourceFailure.kind`) — 조립은 그 갈래를 여기 한 줄에 잇기만 한다
//    (문장을 짓지 않는다 · 코드 → 문구 매핑 금지).
// 🔴 게이트가 서기 전(첫 값 전 오류)에는 본문을 그리지 않는다(R294 VS7) — 이 글자 한 줄만 그린다.
// 🔴 «업데이트»를 말하는 것은 게이트 값 둘([ViewerGateText.degraded] · [ViewerGateText.incompatible])뿐 — 첫 올리기 전 · 망 ·
//    세션 · 폐기는 업데이트로 풀리지 않는다(R294 · R310 — 망이 끊긴 것을 «앱을 업데이트하세요»로 그리지 않는다).
// 🔴 주소 · 키 · 기기 id · 상태 코드 · 표 이름 · 판 번호 · 금액 · 계좌 0.

import 'enums/ui.dart';

/// 뷰어 게이트 한 줄(등급 · 글자).
final class ViewerGateNotice {
  const ViewerGateNotice._(this.level, this.headline);

  /// 색 · 아이콘 근거.
  final UiLevel level;

  /// 그릴 한 줄.
  final String headline;
}

/// 뷰어 게이트 고정 글자.
abstract final class ViewerGateText {
  /// ⓐ 설정 행이 없다 — 운영 폰이 아직 올리지 않았다(첫 push 전) · 이 기기의 화면 모드 행이 아직 없다(252) ·
  /// `ReadModelRowMissing`(설정 행). 🔴 업데이트로 풀리지 않는다.
  static const ViewerGateNotice notPushed = ViewerGateNotice._(
    UiLevel.info,
    '운영 폰이 아직 이 모드의 기록을 올리지 않았습니다. 운영 폰이 기록을 올리면 여기에 나타납니다.',
  );

  /// ⓑ 망 · 시간 초과 · 서버 오류 · 나눠 읽는 사이 바뀜 · 응답 꼴 — `ReadModelSourceFailureKind` `network` · `server` ·
  /// `unsteady` · `badResponse`. 잠시 뒤 다시.
  static const ViewerGateNotice unreachable = ViewerGateNotice._(
    UiLevel.watch,
    '서버에서 기록을 읽지 못했습니다. 잠시 뒤 다시 여세요.',
  );

  /// ⓒ 연결 정보 · 세션이 없거나 거절됨 — `notPaired` · `notSignedIn` · `unauthorized`. 다시 연결(V-01).
  static const ViewerGateNotice signedOut = ViewerGateNotice._(
    UiLevel.act,
    '이 기기의 연결 정보가 없거나 만료되었습니다. 운영 폰에서 QR 코드를 새로 띄워 다시 연결하세요.',
  );

  /// ⓒ 폐기 — `revoked`(`PAIRING_TOKEN_REVOKED` · 자기 기기 행을 읽었을 때만). 운영 폰이 끊었다 · 다시 연결(V-01).
  static const ViewerGateNotice revoked = ViewerGateNotice._(
    UiLevel.act,
    '운영 폰에서 이 기기의 연결을 끊었습니다. 다시 보려면 운영 폰에서 QR 코드를 새로 띄워 연결하세요.',
  );

  /// 게이트 값 `degraded`(배너 + 본문 · 일부 카드 해당 없음) — 운영 폰 쪽 계약 부 판이 이 앱보다 크다(01 §8 미결 160).
  static const ViewerGateNotice degraded = ViewerGateNotice._(
    UiLevel.watch,
    '운영 폰의 앱이 이 앱보다 새 버전이라 일부 카드는 보이지 않습니다. 이 앱을 업데이트하세요.',
  );

  /// 게이트 값 `incompatible`(본문 중단 · 안내만) — 스키마 · 해시 형식 · 계약 주 판이 다르거나 설정 행을 읽을 수 없다 ·
  /// 서버가 이 물음을 받지 않았다(`schema`). 어느 쪽이 낡았는지 모르므로 둘 다 말한다(160).
  static const ViewerGateNotice incompatible = ViewerGateNotice._(
    UiLevel.blocked,
    '운영 폰과 이 앱의 기록 형식이 맞지 않아 내용을 보여 주지 않습니다. 운영 폰과 이 앱을 모두 최신 버전으로 업데이트하세요.',
  );

  /// 전부(차례 = 위 그대로 — 시험 · 조립 표 확인용).
  static const List<ViewerGateNotice> all = <ViewerGateNotice>[
    notPushed,
    unreachable,
    signedOut,
    revoked,
    degraded,
    incompatible,
  ];
}

/// 🆕 v1.51(01 §59 · K486 · 01 §8 미결 252 ⓑ) 뷰어 명령을 막은 까닭 — 명령 버튼 자리에 그리는 한 줄(게이트는 이미 섰다 · 읽기 본문은 그대로).
/// 🔴 판정 원천 = 배치 D `operator_run_mode` 한 행 + `operator_lease.epoch`(계약 `OperatorRunModeColumns` 머리) — 조립은 갈래만 고른다
///    (문장을 짓지 않는다). 🔴 «안다» = 행 있음 ∧ 세대 같음 ∧ 화면 모드 = 그 실행 모드일 때뿐 — 그 밖 = 이 다섯 가운데 하나 · 명령 버튼 0.
/// 🔴 «업데이트» 0 — 다섯 다 앱을 바꿔서 풀리지 않는다 · 주소 · 키 · 표 이름 · 세대 숫자 · 상태 코드 0.
abstract final class ViewerCommandGateText {
  /// ⓐ 행 없음 — 운영 폰이 아직 실행 모드를 올리지 않았다(이주 SQL 뒤 첫 깨어남 전 · 운영 폰이 아직 리스를 쥐지 않음).
  static const ViewerGateNotice runModeNotPushed = ViewerGateNotice._(
    UiLevel.info,
    '운영 폰이 지금 모의인지 실전인지 아직 알려 주지 않아 요청을 보낼 수 없습니다. 운영 폰이 알려 주면 보낼 수 있습니다.',
  );

  /// ⓑ 세대 다름 — 행의 리스 세대 ≠ 지금 리스 세대(운영 폰 교체 · 비상 회수 뒤 새 운영 폰이 아직 덮지 않음). 옛 값을 지금 값으로 읽지 않는다.
  static const ViewerGateNotice runModeStale = ViewerGateNotice._(
    UiLevel.watch,
    '운영 폰이 바뀐 뒤 모의인지 실전인지 아직 알려 주지 않아 요청을 보낼 수 없습니다. 새 운영 폰이 알려 주면 보낼 수 있습니다.',
  );

  /// ⓒ 화면 모드 ≠ 운영 폰 지금 실행 모드 — 보내도 운영 폰이 «다른 실행 모드»로 거부한다(`RUN_MODE_MISMATCH` · 킬스위치 포함).
  static const ViewerGateNotice otherRunMode = ViewerGateNotice._(
    UiLevel.watch,
    '이 화면은 운영 폰의 지금 모드(모의·실전)와 다른 모드의 기록입니다. 여기서는 요청을 보낼 수 없습니다.',
  );

  /// ⓓ 망 · 시간 초과 · 서버 오류 · 응답 꼴 — 읽지 못함. 잠시 뒤 다시(원천이 스스로 다시 읽는다).
  static const ViewerGateNotice runModeUnreachable = ViewerGateNotice._(
    UiLevel.watch,
    '운영 폰이 지금 모의인지 실전인지 읽지 못해 요청을 보낼 수 없습니다. 잠시 뒤 다시 여세요.',
  );

  /// ⓔ 서버에 그 칸이 아직 없다(이주 SQL 을 붙이기 전 · 서버가 그 물음을 받지 않음 = `schema`) — 기다려도 풀리지 않는다(ⓓ 와 조치가 다르다).
  static const ViewerGateNotice serverNotReady = ViewerGateNotice._(
    UiLevel.act,
    '서버가 아직 업데이트되지 않아 요청을 보낼 수 없습니다. 서버 업데이트(SQL 실행)를 마치면 보낼 수 있습니다.',
  );

  /// 전부(차례 = 위 그대로 — 시험 · 조립 표 확인용).
  static const List<ViewerGateNotice> all = <ViewerGateNotice>[
    runModeNotPushed,
    runModeStale,
    otherRunMode,
    runModeUnreachable,
    serverNotReady,
  ];
}

/// 🆕 v1.52(01 §60 · K497 · 01 §8 미결 402 · R351 W6) 뷰어 신뢰 시각의 까닭 한 줄 — 게이트는 이미 섰다 · 본문은 그대로.
/// 🔴 판정 원천 = read_model_client `ViewerServerClock`(R351 — 기준점 · 기한 · 두 시계 어긋남 · 수치 = 운영 폰 E11k-a 그대로) ·
///    조립(다음 뷰어 카드)은 갈래만 고른다(문장을 짓지 않는다). 🔴 이 글자는 판정을 바꾸지 않는다 — 모름 = 신선도 «오래됨»(닫힌 쪽)이
///    이미 섰고, 기기 시계 차이는 기준점이 고친다(차이 = 판정 조건 아님 · 392 결정).
/// 🔵 [serverTimeUnknown] = 모름 셋(① 기준점 없음 ② 기한 넘음 ③ 기기가 잠듦 · 시계 바꿈)을 한 줄로 — 셋 다 할 일이 같다(다음 읽기가 푼다).
/// 🔵 [deviceClockOff] = 기준점이 선 채로 기기 시계가 서버와 크게 다를 때 — 문턱 = 조립 몫 · 권고 = 있는 값 `kViewerTimeMaxAge`(새 수치 0).
/// 🔴 «업데이트» 0 · 주소 · 키 · 시각 · 차이 숫자 · 상태 코드 0.
abstract final class ViewerClockText {
  /// 서버 시각 모름 — 신선도를 모두 «오래됨»으로 둔 까닭(«오래된 데이터» 배너 곁 한 줄). 다음 읽기가 기준점을 세우면 풀린다.
  static const ViewerGateNotice serverTimeUnknown = ViewerGateNotice._(
    UiLevel.info,
    '서버 시각을 아직 확인하지 못해 모든 기록을 오래된 데이터로 표시합니다. 서버에서 기록을 다시 읽으면 표시가 사라집니다.',
  );

  /// 기기 시계가 서버와 크게 다름 — 신선도는 서버 시각으로 보므로 화면은 맞다 · 기기 설정을 고치라는 안내만.
  static const ViewerGateNotice deviceClockOff = ViewerGateNotice._(
    UiLevel.info,
    '이 기기의 시계가 서버 시각과 많이 다릅니다. 기록이 최신인지는 서버 시각으로 판단합니다. 기기 설정에서 날짜와 시간을 자동으로 맞추세요.',
  );

  /// 전부(차례 = 위 그대로 — 시험 · 조립 표 확인용).
  static const List<ViewerGateNotice> all = <ViewerGateNotice>[
    serverTimeUnknown,
    deviceClockOff,
  ];
}
