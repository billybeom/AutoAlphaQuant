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
    '서버에서 기록을 읽지 못했습니다. 잠시 뒤 다시 여십시오.',
  );

  /// ⓒ 연결 정보 · 세션이 없거나 거절됨 — `notPaired` · `notSignedIn` · `unauthorized`. 다시 연결(V-01).
  static const ViewerGateNotice signedOut = ViewerGateNotice._(
    UiLevel.act,
    '이 기기의 연결 정보가 없거나 만료되었습니다. 운영 폰에서 QR 코드를 새로 띄워 다시 연결하십시오.',
  );

  /// ⓒ 폐기 — `revoked`(`PAIRING_TOKEN_REVOKED` · 자기 기기 행을 읽었을 때만). 운영 폰이 끊었다 · 다시 연결(V-01).
  static const ViewerGateNotice revoked = ViewerGateNotice._(
    UiLevel.act,
    '운영 폰에서 이 기기의 연결을 끊었습니다. 다시 보려면 운영 폰에서 QR 코드를 새로 띄워 연결하십시오.',
  );

  /// 게이트 값 `degraded`(배너 + 본문 · 일부 카드 해당 없음) — 운영 폰 쪽 계약 부 판이 이 앱보다 크다(01 §8 미결 160).
  static const ViewerGateNotice degraded = ViewerGateNotice._(
    UiLevel.watch,
    '운영 폰의 앱이 이 앱보다 새 판이라 일부 카드는 보이지 않습니다. 이 앱을 업데이트하십시오.',
  );

  /// 게이트 값 `incompatible`(본문 중단 · 안내만) — 스키마 · 해시 형식 · 계약 주 판이 다르거나 설정 행을 읽을 수 없다 ·
  /// 서버가 이 물음을 받지 않았다(`schema`). 어느 쪽이 낡았는지 모르므로 둘 다 말한다(160).
  static const ViewerGateNotice incompatible = ViewerGateNotice._(
    UiLevel.blocked,
    '운영 폰과 이 앱의 기록 형식이 맞지 않아 내용을 보여 주지 않습니다. 운영 폰과 이 앱을 모두 최신 판으로 올리십시오.',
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
