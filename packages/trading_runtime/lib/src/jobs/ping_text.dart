// 바깥 감시로 보내는 신호 메모 — 텔레그램 · 메일에 그대로 실리는 글(설계 13 §8 R454).
//
// 🔴 받는 사람은 앱을 보고 있지 않다 — 메모 한 줄로 «언제 돈 작업이 어떻게 됐나»를 알 수 있어야 한다. 그래서 시작 · 성공에도 메모를
//    적는다(메모가 비면 바깥 알림에 «마지막으로 받은 신호»가 빈칸으로 나온다).
// 🔴 오류 원문은 지우지 않는다 — 한국어 첫 문장 뒤에 «이유»로 붙인다(진단은 원문으로 한다). 영어 껍데기(`…Error(한글)`)만 벗긴다.
// 🔴 계좌 · 종목 이름은 여기서도 적지 않는다(밖으로 나가는 글).

/// 신호 메모 문구.
abstract final class PingText {
  /// 시작.
  static const String started = '작업을 시작했습니다.';

  /// 성공(본체가 따로 적은 메모가 없을 때).
  static const String done = '작업을 마쳤습니다.';

  /// 휴장.
  static const String holiday = '휴장일이라 작업하지 않았습니다.';

  /// 본체 실패.
  static const String failed = '작업이 실패했습니다.';

  /// 실행 기록 실패.
  static const String runLogFailed = '작업 결과를 기록하지 못했습니다.';

  /// 모드 가드 거부.
  static const String modeRejected = '지금 설정으로는 할 수 없는 작업이라 멈췄습니다.';

  /// 재개 가드 실패.
  static const String resumeFailed = '재개 점검에 실패해 작업을 시작하지 않았습니다.';

  /// 알림 발송 실패.
  static const String alertFailed = '작업은 끝났지만 앱 알림을 보내지 못했습니다.';

  /// 잔고 대조 — 모두 맞음.
  static const String reconMatched = '잔고가 장부와 일치합니다.';

  /// 잔고 대조 — 첫 판만 어긋남.
  static const String reconTransient = '처음에는 잔고가 장부와 달랐지만 다시 대조했더니 일치했습니다.';

  /// 잔고 대조 — 다시 봐도 어긋남.
  static const String reconBlocked = '다시 대조해도 잔고가 장부와 다릅니다. 앱에서 확인해 주세요.';

  /// 잔고 대조 — 못 읽은 계좌가 있음.
  static const String reconUnavailable = '잔고를 읽지 못한 계좌가 있어 대조를 마치지 못했습니다.';

  /// 🆕 R457(미결 663 ㉮) — 실전 확정 직후 감시 체크를 켜는 첫 신호(작업이 돈 것이 아니다 — 그렇게 읽히지 않게 적는다).
  static const String firstPing =
      '실전으로 옮긴 직후 감시를 켜려고 보낸 첫 신호입니다. 이 작업은 실전에서 아직 실행되지 않았습니다.';

  /// 🆕 R496(미결 746) — 감시 키를 다른 프로젝트의 것으로 바꾼 뒤, 새로 만든 체크를 켜는 첫 신호(작업이 돈 것이 아니다).
  static const String newKeyPing =
      '감시 키를 바꾼 뒤 새 체크를 켜려고 보낸 첫 신호입니다. 이 작업이 실행됐다는 뜻은 아닙니다.';
}

final RegExp _hangul = RegExp('[가-힣]');

// `EquitySnapshotError(한글)` · `KisSessionUnavailable: 한글` · `Bad state: 한글` 의 껍데기.
final RegExp _paren = RegExp(r'^_?[A-Z][A-Za-z]*\((.*)\)$', dotAll: true);
final RegExp _colon = RegExp(
  r'^(?:_?[A-Z][A-Za-z]*|Bad state|Invalid argument\(s\)): (.*)$',
  dotAll: true,
);

/// 오류를 «이유» 글로 — 한글이 든 까닭이면 영어 껍데기를 벗기고, 아니면 원문 그대로 · 200자 상한.
String pingReasonOf(Object error) {
  final String raw = '$error'.trim();
  String s = raw;
  for (final RegExp shell in <RegExp>[_paren, _colon]) {
    final String? inner = shell.firstMatch(s)?.group(1)?.trim();
    if (inner != null && _hangul.hasMatch(inner)) {
      s = inner;
      break;
    }
  }
  return s.length <= 200 ? s : '${s.substring(0, 200)}…';
}

/// 실패 메모 — [head](한 문장) + 이유.
String pingFailureText(String head, Object error) =>
    '$head\n이유: ${pingReasonOf(error)}';

/// 메모 앞에 작업이 시작된 때(한국 시각)를 붙인다 — 알림은 며칠 뒤에 다시 읽히기도 한다.
String pingStamped(DateTime startUtc, String text) {
  final DateTime k = startUtc.toUtc().add(const Duration(hours: 9));
  String two(int n) => n.toString().padLeft(2, '0');
  return '[${k.month}월 ${k.day}일 ${two(k.hour)}:${two(k.minute)}] $text';
}

/// 🆕 R457(미결 663 ㉮) — 실전 확정 직후 첫 신호의 메모([sentUtc] = 보낸 때 · 다른 메모와 같은 꼴).
String firstPingNote(DateTime sentUtc) =>
    pingStamped(sentUtc, PingText.firstPing);

/// 🆕 R496(미결 746) — 감시 키를 바꾼 뒤 새 체크를 켜는 첫 신호의 메모([sentUtc] = 보낸 때).
String newKeyPingNote(DateTime sentUtc) =>
    pingStamped(sentUtc, PingText.newKeyPing);
