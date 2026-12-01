// 로컬 원장의 표 본문(`sqlite_master`) — 읽기 · 대조 · 지문(설계 13 §8 R289 · 01 §8 미결 261).
//
// 🔴 판 번호(`schema_version`)만으로는 «같은 번호 · 다른 표»를 못 알아본다 — v1 을 번호 그대로 고칠 때(R20 Q0) 먼저 만든 파일이
//    조용히 열리고 나중에 SQL 오류로 죽는다(미결 261). 그래서 파일의 표 · 색인 · 트리거 · 뷰 본문을 **이 앱이 지금 설치할 본문**과 대조한다.
// 🔴 기대 본문 = 같은 스크립트를 빈 메모리 DB 에 실행해 되읽은 것(손으로 적은 사본 0 — 스크립트가 바뀌면 기대도 같이 바뀐다).
// 🔵 대조 = 낱말 열(주석 · 공백 · 대소문자 · 식별자 따옴표는 뜻이 아니다 · 글자 값 `'…'` 은 그대로). SPEC 주석만 고친 판이 폰을
//    못 열게 하지 않고, SQLite 판이 `RENAME` 뒤 따옴표를 다르게 적어도 같은 표다.

import 'dart:convert' show utf8;

import 'package:crypto/crypto.dart' show sha256;
import 'package:sqlite3/sqlite3.dart';

/// 원장 파일 하나의 표 본문 — 표 · 색인 · 트리거 · 뷰.
class LedgerBody {
  /// 만든다.
  const LedgerBody(this.objects);

  /// [db] 에서 읽는다 — SQLite 가 스스로 만드는 것(`sqlite_…` — 자동 색인 · 통계)은 뺀다.
  factory LedgerBody.read(Database db) => LedgerBody(<String, String>{
    for (final Row r in db.select(
      'SELECT type, name, sql FROM sqlite_master '
      r"WHERE name NOT LIKE 'sqlite\_%' ESCAPE '\'",
    ))
      '${r['type']} ${r['name']}': r['sql'] as String,
  });

  /// [scripts] 를 빈 메모리 DB 에 차례로 실행한 본문.
  factory LedgerBody.ofScripts(Iterable<String> scripts) {
    final Database db = sqlite3.openInMemory();
    try {
      scripts.forEach(db.execute);
      return LedgerBody.read(db);
    } finally {
      db.close();
    }
  }

  /// `«종류» «이름»` → DDL(색인 · 트리거의 DDL 은 붙은 표 이름을 담는다).
  final Map<String, String> objects;

  /// 🔴 이 본문(파일)이 [expected] 와 다른 자리 — 같으면 빈 목록(`남음` · `다름` · `없음` · 이름순).
  List<String> differencesFrom(LedgerBody expected) => <String>[
    for (final MapEntry<String, String> e in expected.objects.entries)
      if (objects[e.key] case final String mine) ...<String>[
        if (!_same(mine, e.value)) '다름 ${e.key}',
      ] else
        '없음 ${e.key}',
    for (final String key in objects.keys)
      if (!expected.objects.containsKey(key)) '남음 $key',
  ]..sort();

  /// 지문 — 낱말 열의 sha256(16진 64자). 🔵 v1 을 얼린 뒤 본문이 바뀌면 시험이 이것으로 안다(R20 Q0).
  String get fingerprint {
    final List<String> lines = <String>[
      for (final MapEntry<String, String> e in objects.entries)
        '${e.key}\t${ddlTokens(e.value).join(' ')}\n',
    ]..sort();
    return sha256.convert(utf8.encode(lines.join())).toString();
  }
}

// 글자 그대로 같으면 낱말로 나누지 않는다(여는 길의 흔한 경우).
bool _same(String a, String b) =>
    a == b || ddlTokens(a).join('\n') == ddlTokens(b).join('\n');

/// 낱말 — 🔴 차례가 뜻이다: 주석 → 글자 값 → 따옴표 식별자 → 낱말 → 공백 → 기호 하나.
final RegExp _token = RegExp(
  r'--[^\n]*|/\*[\s\S]*?(?:\*/|$)'
  r"|('(?:[^']|'')*')"
  r'|"((?:[^"]|"")*)"|`((?:[^`]|``)*)`|\[([^\]]*)\]'
  r'|((?:[\w$.]|[^\x00-\x7F])+)'
  r'|\s+'
  r'|([\s\S])',
);

final RegExp _plainName = RegExp(r'^[A-Za-z_]\w*$');

/// DDL [sql] 의 낱말 열 — 주석 · 공백을 버리고 글자 값은 그대로 · 나머지는 대문자로.
List<String> ddlTokens(String sql) => <String>[
  for (final RegExpMatch m in _token.allMatches(sql))
    if (m.group(1) case final String literal)
      literal
    else if (m.group(2) ?? m.group(3) ?? m.group(4) case final String name)
      // 🔵 이름 꼴이 아니면 따옴표를 남긴다(`"a b"` 와 낱말 둘을 같다고 보지 않는다).
      _plainName.hasMatch(name) ? name.toUpperCase() : m.group(0)!
    else if (m.group(5) ?? m.group(6) case final String word)
      word.toUpperCase(),
];
