// 시험 도우미 — 메모리 읽기 모델 원천(조건(같음 · 🆕 R290 비지 않음 · 거래일 범위 · 목록 안) · 차례 · 개수 · 바뀌면 다시 냄).

import 'dart:async';
import 'dart:convert';

import 'package:read_model_client/read_model_client.dart';

/// 메모리 원천.
final class MemorySource implements ReadModelSource {
  final Map<String, List<ReadModelRow>> _tables =
      <String, List<ReadModelRow>>{};

  /// 바뀐 표 이름 — 🆕 R297 그 표의 구독만 다시 낸다(실물 원천처럼 — 한 표가 바뀌었다고 다른 조회가 깨어나지 않는다).
  final StreamController<String> _changes =
      StreamController<String>.broadcast();

  /// 받은 조회(차례대로).
  final List<ReadModelQuery> queries = <ReadModelQuery>[];

  /// 원천 오류(설정 시 모든 읽기가 이 오류 — RLS 거부 · 표 부재 흉내).
  Exception? failure;

  /// 🆕 R290 조건 · 차례를 어기는 원천 흉내(null = 바른 원천).
  List<ReadModelRow> Function(ReadModelQuery, List<ReadModelRow>)? tamper;

  /// 표 행을 통째로 바꾼다.
  void put(String table, List<ReadModelRow> rows) {
    _tables[table] = rows;
    _changes.add(table);
  }

  /// 닫는다.
  Future<void> close() => _changes.close();

  List<ReadModelRow> _run(ReadModelQuery q) {
    queries.add(q);
    final Exception? f = failure;
    if (f != null) throw f;
    final List<ReadModelRow> rows = <ReadModelRow>[
      for (final ReadModelRow r in _tables[q.table.name] ?? <ReadModelRow>[])
        if (_matches(q, r)) r,
    ];
    rows.sort((ReadModelRow a, ReadModelRow b) {
      for (final ReadModelOrder o in q.orderBy) {
        final int c = (a[o.column]! as Comparable<Object>).compareTo(
          b[o.column]!,
        );
        if (c != 0) return o.descending ? -c : c;
      }
      return 0;
    });
    final int? n = q.limit;
    final List<ReadModelRow> out = n == null ? rows : rows.take(n).toList();
    return tamper?.call(q, out) ?? out;
  }

  /// 서버 뜻 그대로 — 조건은 모두 함께 · null 칸은 범위 · 목록 안에 맞지 않는다(SQL 3값).
  static bool _matches(ReadModelQuery q, ReadModelRow r) =>
      q.equals.entries.every(
        (MapEntry<String, Object?> e) => r[e.key] == e.value,
      ) &&
      q.notNull.every((String c) => r[c] != null) &&
      q.between.entries.every((MapEntry<String, ReadModelDateSpan> e) {
        final Object? v = r[e.key];
        return v is String &&
            v.compareTo(e.value.from.yyyyMmDd) >= 0 &&
            v.compareTo(e.value.to.yyyyMmDd) <= 0;
      }) &&
      q.within.entries.every(
        (MapEntry<String, List<Object>> e) => e.value.contains(r[e.key]),
      );

  @override
  Future<List<ReadModelRow>> select(ReadModelQuery query) async => _run(query);

  @override
  Stream<List<ReadModelRow>> watch(ReadModelQuery query) =>
      _watch(<String>{query.table.name}, () => _run(query));

  static String _textOf(Object? value) => jsonEncode(
    value is ReadModelPair ? <Object?>[value.rows, value.envelope] : value,
  );

  /// 🆕 R310 한 시점의 짝 — 두 표 가운데 하나가 바뀌면 그때의 둘을 함께 낸다(어느 한쪽의 옛 값을 들고 있지 않는다).
  @override
  Stream<ReadModelPair> watchPair(
    ReadModelQuery rows,
    ReadModelQuery envelope,
  ) => _watch(<String>{
    rows.table.name,
    envelope.table.name,
  }, () => (rows: _run(rows), envelope: _run(envelope)));

  /// 🆕 R345 한 번 읽는 짝 — 머리 → 행(메모리는 한 시점이라 뒤 머리를 다시 볼 것이 없다 · 받은 조회 차례 = 실물의 앞 두 요청).
  @override
  Future<ReadModelPair> selectPair(
    ReadModelQuery rows,
    ReadModelQuery envelope,
  ) async {
    final List<ReadModelRow> head = _run(envelope);
    return (rows: _run(rows), envelope: head);
  }

  /// 🆕 R310 값이 그대로면 다시 내지 않는다 · 오류 뒤에는 같은 값도 낸다(실물 원천처럼 — 시험 원천이 더 시끄러우면 «다시 내지 않는다»는
  /// 결함을 가린다).
  Stream<T> _watch<T>(Set<String> tables, T Function() read) {
    late final StreamController<T> out;
    StreamSubscription<String>? changes;
    String? last;
    void push() {
      try {
        final T now = read();
        final String text = _textOf(now);
        if (text == last) return;
        last = text;
        out.add(now);
      } on Exception catch (e, st) {
        last = null;
        out.addError(e, st);
      }
    }

    out = StreamController<T>(
      onListen: () {
        push();
        changes = _changes.stream
            .where(tables.contains)
            .listen((String _) => push());
      },
      onCancel: () async {
        await changes?.cancel();
        await out.close();
      },
    );
    return out.stream;
  }
}
