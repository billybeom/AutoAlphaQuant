// 시험 도우미 — 가짜 PostgREST(🆕 R294 · 설계 13 §8 R277 VC8 «가짜 HTTP · 실 프로젝트 호출 0»).
//
// 🔴 구현(`viewer_read_source.dart`)을 부르지 않는다 — 질의 글자를 PostgREST 12 · 13 원문(`QueryParams.hs` · `RangeQuery.hs`)의
//    문법 그대로 따로 풀어서 메모리 행에 건다:
//    · 값 = `pLogicSingleVal` · `pListElement`(따옴표 = `\` 다음 글자 그대로 · 닫는 따옴표 뒤는 `,` · `)` 뿐 · 아니면 따옴표도 글자)
//    · `in` = 원문 `In` — 값이 빈 글자 하나뿐이면 «빈 목록»(0행) · 목록 값의 NUL 뒤는 잘린다(`pgBuildArrayLiteral`)
//    · 조건 = SQL 3값(null 칸은 어느 비교에도 맞지 않는다) · 차례 = asc 널 끝 · desc 널 앞
//    · `db-max-rows`(서버 상한) · `limit` · `offset` · `Content-Range`(`첫-끝/전체` · 빈 쪽 `*/전체`) · 200 · 206 · 416
//    · RLS(`ReadModelRls.selectUsing`) — 이 기기가 ACTIVE 가 아니면 `rm_*` 는 0행(오류가 아니다).
// 🔴 차례가 다 정해지지 않은 질의(동률)는 부를 때마다 다른 차례로 준다(서버가 차례를 보장하지 않는 것의 가장 나쁜 꼴).

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:read_model_client/read_model_client.dart';

/// 새면 안 되는 글자(토큰 · 키 · 주소).
const List<String> fakeSecrets = <String>[
  'tok-SECRET-1',
  'tok-SECRET-2',
  'sb_publishable_SECRET',
  'proj-ref-SECRET',
  'viewer-device-SECRET',
];

/// 가짜 세션.
final class FakeSession implements ViewerSession {
  ViewerEndpoint? ep = ViewerEndpoint(
    Uri.parse('https://proj-ref-SECRET.supabase.test'),
    'sb_publishable_SECRET',
  );
  String? device = 'viewer-device-SECRET';
  List<String?> tokens = <String?>['tok-SECRET-1', 'tok-SECRET-2'];
  int refreshes = 0;

  /// 끝나지 않는 부름(`endpoint` · `token` · `refresh` · `device` — 보관소 · 새로고침이 멎음).
  final Set<String> hang = <String>{};

  static Future<T> _never<T>() => Completer<T>().future;

  /// 기기 id 읽기가 던진다(보관 실패).
  bool deviceThrows = false;

  @override
  Future<ViewerEndpoint?> endpoint() async =>
      hang.contains('endpoint') ? await _never<ViewerEndpoint?>() : ep;

  @override
  Future<String?> accessToken({bool forceRefresh = false}) async {
    if (forceRefresh) refreshes++;
    if (hang.contains(forceRefresh ? 'refresh' : 'token')) {
      return _never<String?>();
    }
    return tokens[min(refreshes, tokens.length - 1)];
  }

  @override
  Future<String?> deviceId() async {
    if (deviceThrows) throw const FormatException('보관 실패');
    if (hang.contains('device')) return _never<String?>();
    return device;
  }
}

/// 응답을 가로챈다 — null = 정상 처리.
typedef FakeHook = FutureOr<http.Response?> Function(
  http.Request request,
  int index,
);

/// 가짜 PostgREST.
final class FakePostgrest {
  FakePostgrest({this.maxRows, int seed = 1}) : _random = Random(seed);

  /// 서버 상한(`db-max-rows` · null = 없음).
  int? maxRows;

  final Random _random;

  final Map<String, List<ReadModelRow>> _tables =
      <String, List<ReadModelRow>>{};

  /// `app_device` 행.
  List<Map<String, Object?>> deviceRows = <Map<String, Object?>>[
    <String, Object?>{
      'owner_uid': '11111111-2222-4333-8444-555555555555',
      'role': 'viewer',
      'status': 'ACTIVE',
    },
  ];

  /// 받은 요청(차례).
  final List<http.Request> requests = <http.Request>[];

  /// 요청마다 먼저 부른다(차례 번호 = 0부터).
  FakeHook? hook;

  /// 응답을 낸 **뒤** 부른다(쪽 사이에 행을 바꾼다).
  void Function(int index)? after;

  /// 지금 처리 중인 요청 수의 최댓값(겹침 검사).
  int maxInFlight = 0;
  int _inFlight = 0;

  late final http.Client client = MockClient(_handle);

  /// 표 행.
  List<ReadModelRow> rowsOf(String table) =>
      _tables.putIfAbsent(table, () => <ReadModelRow>[]);

  /// 표 행을 통째로 바꾼다.
  void put(String table, Iterable<ReadModelRow> rows) =>
      _tables[table] = List<ReadModelRow>.of(rows);

  /// 표 [table] 에 온 요청.
  List<http.Request> of(String table) => <http.Request>[
    for (final http.Request r in requests)
      if (r.url.path == '/rest/v1/$table') r,
  ];

  bool get _active =>
      deviceRows.length == 1 && deviceRows.single['status'] == 'ACTIVE';

  Future<http.Response> _handle(http.Request r) async {
    final int index = requests.length;
    requests.add(r);
    _inFlight++;
    maxInFlight = max(maxInFlight, _inFlight);
    try {
      final http.Response? taken = await hook?.call(r, index);
      return taken ?? _serve(r);
    } finally {
      _inFlight--;
      after?.call(index);
    }
  }

  http.Response _serve(http.Request r) {
    final List<String> path = r.url.pathSegments;
    if (r.method != 'GET' ||
        path.length != 3 ||
        path[0] != 'rest' ||
        path[1] != 'v1') {
      return error(404, 'PGRST125');
    }
    final String table = path[2];
    if (table == 'app_device') return json(deviceRows);
    if (!_tables.containsKey(table)) return error(404, 'PGRST205');
    return _select(_active ? _tables[table]! : const <ReadModelRow>[], r);
  }

  http.Response _select(List<ReadModelRow> all, http.Request r) {
    final Map<String, List<String>> q = r.url.queryParametersAll;
    final Set<String> known = <String>{
      'select',
      'and',
      'order',
      'limit',
      'offset',
    };
    if (q.keys.any((String k) => !known.contains(k)) ||
        q.values.any((List<String> v) => v.length != 1) ||
        q['select']?.single != '*') {
      return error(400, 'PGRST100');
    }
    final List<FakeCondition> conds;
    final List<(String, bool)> order;
    try {
      conds = q['and'] == null
          ? const <FakeCondition>[]
          : parseAnd(q['and']!.single);
      order = _parseOrder(q['order']?.single);
    } on FormatException {
      return error(400, 'PGRST100');
    }
    final List<ReadModelRow> hit = <ReadModelRow>[
      for (final ReadModelRow row in all)
        if (conds.every((FakeCondition c) => c.matches(row))) row,
    ];
    // 동률 = 부를 때마다 다른 차례(먼저 섞고 · 안정 정렬).
    hit.shuffle(_random);
    final List<(int, ReadModelRow)> tagged = <(int, ReadModelRow)>[
      for (int i = 0; i < hit.length; i++) (i, hit[i]),
    ];
    tagged.sort((a, b) {
      for (final (String col, bool desc) in order) {
        final int c = _compare(a.$2[col], b.$2[col]);
        if (c != 0) return desc ? -c : c;
      }
      return a.$1.compareTo(b.$1);
    });
    final int offset = int.parse(q['offset']?.single ?? '0');
    final int? limit = q['limit'] == null
        ? null
        : int.parse(q['limit']!.single);
    final int? cap = limit == null
        ? maxRows
        : (maxRows == null ? limit : min(limit, maxRows!));
    Iterable<ReadModelRow> page = tagged
        .map(((int, ReadModelRow) t) => t.$2)
        .skip(offset);
    if (cap != null) page = page.take(cap);
    final List<ReadModelRow> out = page.toList();
    final bool exact = r.headers['prefer'] == 'count=exact';
    final int total = hit.length;
    if (exact && offset > total) return error(416, 'PGRST103');
    final String range = out.isEmpty
        ? '*'
        : '$offset-${offset + out.length - 1}';
    return json(
      out,
      status: exact && out.length < total ? 206 : 200,
      contentRange: '$range/${exact ? total : '*'}',
    );
  }

  /// asc = 널 끝(desc = 뒤집혀 널 앞).
  static int _compare(Object? a, Object? b) {
    if (a == null || b == null) {
      return a == null ? (b == null ? 0 : 1) : -1;
    }
    if (a is bool && b is bool) return (a ? 1 : 0) - (b ? 1 : 0);
    return (a as Comparable<Object>).compareTo(b);
  }

  /// JSON 응답(UTF-8 바이트 · charset 없음).
  static http.Response json(
    Object? body, {
    int status = 200,
    String? contentRange,
  }) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: <String, String>{
      'content-type': 'application/json',
      'content-range': ?contentRange,
    },
  );

  /// PostgREST 오류 본문.
  static http.Response error(int status, String code) => json(<String, Object?>{
    'code': code,
    'message': 'relation x',
  }, status: status);

  static List<(String, bool)> _parseOrder(String? text) => <(String, bool)>[
    if (text != null)
      for (final String term in text.split(','))
        switch (RegExp(r'^([a-z0-9_]+)\.(asc|desc)$').firstMatch(term)) {
          final RegExpMatch m => (m.group(1)!, m.group(2) == 'desc'),
          null => throw const FormatException('order'),
        },
  ];
}

/// 조건 하나(`and=(…)` 원소).
final class FakeCondition {
  FakeCondition(this.column, this.op, this.values, {required this.negated});

  final String column;
  final String op;
  final List<String> values;
  final bool negated;

  bool matches(ReadModelRow row) {
    final Object? v = row[column];
    if (op == 'is') {
      final bool hit = switch (values.single) {
        'null' => v == null,
        'true' => v == true,
        'false' => v == false,
        final String s => throw FormatException('is.$s'),
      };
      return negated ? !hit : hit;
    }
    if (v == null) return false; // SQL 3값 — 뒤집어도 모름.
    final bool hit = switch (op) {
      'eq' => _text(v) == values.single,
      'gte' => _order(v, values.single) >= 0,
      'lte' => _order(v, values.single) <= 0,
      'in' =>
        !(values.length == 1 && values.single.isEmpty) &&
            values
                .map((String s) => s.split('\u0000').first)
                .contains(_text(v)),
      final String s => throw FormatException(s),
    };
    return negated ? !hit : hit;
  }

  static String _text(Object v) => '$v';

  static int _order(Object v, String s) =>
      v is num ? v.compareTo(num.parse(s)) : (v as String).compareTo(s);
}

/// `and` 질의 값 → 조건 — PostgREST `pRequestLogicTree`(이 패키지가 쓰는 만큼만 · 그 밖 = [FormatException]).
List<FakeCondition> parseAnd(String text) => _LogicParser(text).parse();

final class _LogicParser {
  _LogicParser(this.s);

  final String s;
  int i = 0;

  Never _fail() => throw FormatException('logic tree', s, i);

  String? get _peek => i < s.length ? s[i] : null;

  void _expect(String c) {
    if (_peek != c) _fail();
    i++;
  }

  List<FakeCondition> parse() {
    _expect('(');
    final List<FakeCondition> out = <FakeCondition>[_condition()];
    while (_peek == ',') {
      i++;
      out.add(_condition());
    }
    _expect(')');
    if (i != s.length) _fail();
    return out;
  }

  String _word(RegExp re) {
    final Match? m = re.matchAsPrefix(s, i);
    if (m == null) _fail();
    i = m.end;
    return m.group(0)!;
  }

  FakeCondition _condition() {
    final String column = _word(RegExp(r'[a-z0-9_]+'));
    _expect('.');
    bool negated = false;
    if (s.startsWith('not.', i)) {
      negated = true;
      i += 4;
    }
    final String op = _word(RegExp(r'eq|gte|lte|is|in'));
    _expect('.');
    final List<String> values;
    if (op == 'in') {
      _expect('(');
      values = <String>[_value()];
      while (_peek == ',') {
        i++;
        values.add(_value());
      }
      _expect(')');
    } else if (op == 'is') {
      values = <String>[_word(RegExp(r'null|true|false'))];
    } else {
      values = <String>[
        s.startsWith('{', i) ? _pgArray() ?? _value() : _value(),
      ];
    }
    return FakeCondition(column, op, values, negated: negated);
  }

  /// `try (pQuotedValue <* notFollowedBy (noneOf ",)")) <|> many (noneOf ",)")`.
  String _value() {
    final int start = i;
    if (_peek == '"') {
      final StringBuffer b = StringBuffer();
      i++;
      while (i < s.length && s[i] != '"') {
        if (s[i] == r'\') i++;
        if (i >= s.length) break;
        b.write(s[i]);
        i++;
      }
      if (_peek == '"') {
        i++;
        if (_peek == null || _peek == ',' || _peek == ')') return b.toString();
      }
      i = start;
    }
    while (i < s.length && s[i] != ',' && s[i] != ')') {
      i++;
    }
    return s.substring(start, i);
  }

  /// `pPgArray` — `{…}`.
  String? _pgArray() {
    final Match? m = RegExp(r'\{[^{}]*\}').matchAsPrefix(s, i);
    if (m == null) return null;
    i = m.end;
    return m.group(0);
  }
}
