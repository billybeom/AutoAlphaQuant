// 원장 파일을 열지 않은 것(01 §8 미결 275 ⓐ · 설계 13 §8 R299 LR1 · LR14 · R314).
//
// 🔴 여는 길(`openLocalLedger` · `openLedgerDatabase` · `ensureLedgerSchema` · `runLedgerMigration`)이 거부한 **그 자리**에서 종류를 붙인다 — 부르는 쪽이
//    던진 글자를 가르거나 파일을 다시 들여다보지 않는다. 종류 → 글자 = 계약 `LedgerOpenRefusalText`.
// 🔴 거부는 거부다 — 이 형은 이름표일 뿐 여는 길 · 고치는 길 · 다시 만드는 길을 더하지 않는다.
// 🔵 [StateError] 를 잇는다 — 앞 판의 부르는 쪽이 잡던 것을 그대로 잡게.

import 'package:core_engine/core_engine.dart' show LedgerOpenKind;
import 'package:sqlite3/sqlite3.dart' show SqliteException;

/// SQLite 가 «파일이 손상됐다»고 말하는 결과 코드 — SQLITE_CORRUPT · SQLITE_NOTADB.
const Set<int> _damageCodes = <int>{11, 26};

/// 원장 파일을 열지 않았다.
class LedgerOpenRefusal extends StateError {
  /// 만든다 — [message] · [cause] 는 진단용(🔴 경로 · SQL 이 들어 있을 수 있어 화면 · 알림 글자에 싣지 않는다).
  ///
  /// [headerBroken] = 본체 머리가 SQLite 꼴이 아님을 열기 **앞**에 봤다(R315 `requireLedgerHeader` — 열었으면 SQLite 가 NOTADB 라 했을 것).
  LedgerOpenRefusal(
    this.kind,
    super.message, {
    this.cause,
    this._headerBroken = false,
  });

  /// 까닭의 종류.
  final LedgerOpenKind kind;

  /// 던져진 것(이 거부가 감싼 것 · 없으면 null).
  final Object? cause;

  final bool _headerBroken;

  /// 파일이 손상됐나(SQLite 가 말했거나 머리가 SQLite 꼴이 아니다) — 🔴 [LedgerOpenKind.openFailed] 에서만 참일 수 있다.
  bool get damaged {
    final Object? c = cause;
    return kind == LedgerOpenKind.openFailed &&
        (_headerBroken ||
            c is SqliteException && _damageCodes.contains(c.resultCode));
  }
}

/// [open] 을 한다 — 던지면 종류 [kind] 의 [LedgerOpenRefusal] 로 다시 던진다(이미 그 형이면 그대로 · 쌓인 자리 그대로).
T ledgerOpenGuarded<T>(LedgerOpenKind kind, T Function() open) {
  try {
    return open();
  } on LedgerOpenRefusal {
    rethrow;
  } on Object catch (e, at) {
    Error.throwWithStackTrace(LedgerOpenRefusal(kind, '$e', cause: e), at);
  }
}
