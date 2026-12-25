// 🆕 계약 v1.63(01 §71 · 01 §8 미결 553 · 13 §8 R425) — «아직 값이 없다»와 «읽지 못했다»를 가르는 예외 하나.
// 🔴 뜻 = 원장은 멀쩡하고 그 값을 처음 만드는 작업의 예정 시각이 아직 오지 않았다. 그 밖의 실패(무결성 점검 중 · 예정 시각이 지났는데도
//    값이 없음 · 파일 오류)는 이 타입으로 던지지 않는다 — 화면이 진짜 실패를 «아직 없음»으로 숨기지 않게 한다.
// 🔴 문장 = 던지는 쪽(운영 앱 조립)이 만든다. 화면은 [text] 를 그대로 그린다(타입 이름 · 코드로 문장을 짓지 않는다).

/// 아직 값이 없다(첫 작업 전).
final class NotYetAvailable implements Exception {
  /// 만든다 — [text] = 화면에 그대로 그릴 문장(빈 글자 금지).
  const NotYetAvailable(this.text);

  /// 언제 보이는지까지 말하는 문장.
  final String text;

  @override
  String toString() => 'NotYetAvailable($text)';
}
