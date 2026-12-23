// R287 — o_07 ① SQL 전문 칸 — 복사 = 전문 그대로 · 미완 판 = 버튼 0 · 실패 = 글자(던지지 않는다) · 실행 0.

import 'dart:async';

import 'package:app_operator_android/secret/supabase_sql_field.dart';
import 'package:data_sync/data_sync.dart'
    show SupabaseBootstrapSql, supabaseReadModelsSql;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

SupabaseBootstrapSql _full() =>
    SupabaseBootstrapSql.assemble(readModelsSql: supabaseReadModelsSql());

Future<void> _pump(WidgetTester t, SupabaseSqlField f) => t.pumpWidget(
  MaterialApp(
    home: Scaffold(body: ListView(children: <Widget>[f])),
  ),
);

void main() {
  testWidgets('🔴 복사 = 전문 그대로(한 글자도 손대지 않음) · 판 · 안내 · 복사함 글자', (
    WidgetTester t,
  ) async {
    final List<String> copied = <String>[];
    final SupabaseBootstrapSql sql = _full();
    await _pump(
      t,
      SupabaseSqlField(sql: () => sql, copy: (String s) async => copied.add(s)),
    );
    expect(find.text('SQL 전체 · 버전 ${sql.edition}'), findsOneWidget);
    expect(find.text(SupabaseSqlLabels.guide), findsOneWidget);
    expect(find.text(SupabaseSqlLabels.pc), findsOneWidget);
    expect(find.byKey(const Key('m4-supabase-sql-note')), findsNothing);
    await t.tap(find.byKey(const Key('m4-supabase-sql-copy')));
    await t.pump();
    expect(copied, <String>[sql.text]);
    expect(find.text(SupabaseSqlLabels.copied), findsOneWidget);
    expect(find.byKey(const Key('m4-supabase-sql-incomplete')), findsNothing);
  });

  testWidgets('🔴 미완 판 = 복사 버튼 0 · 붙여 넣지 말라는 글자', (WidgetTester t) async {
    await _pump(t, SupabaseSqlField(sql: SupabaseBootstrapSql.assemble));
    expect(find.byKey(const Key('m4-supabase-sql-copy')), findsNothing);
    expect(find.text(SupabaseSqlLabels.incomplete), findsOneWidget);
    expect(find.text(SupabaseSqlLabels.guide), findsNothing);
  });

  testWidgets('복사 실패 = 실패 글자 · 다시 누르면 다시', (WidgetTester t) async {
    int n = 0;
    await _pump(
      t,
      SupabaseSqlField(
        sql: _full,
        copy: (String _) async {
          if (n++ == 0) throw PlatformException(code: 'X');
        },
      ),
    );
    await t.tap(find.byKey(const Key('m4-supabase-sql-copy')));
    await t.pump();
    expect(find.text(SupabaseSqlLabels.failed), findsOneWidget);
    await t.tap(find.byKey(const Key('m4-supabase-sql-copy')));
    await t.pump();
    expect(find.text(SupabaseSqlLabels.copied), findsOneWidget);
    expect(find.text(SupabaseSqlLabels.failed), findsNothing);
  });

  testWidgets('기본 복사 = 시스템 클립보드에 전문', (WidgetTester t) async {
    String? board;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall c) async {
        if (c.method == 'Clipboard.setData') {
          board = (c.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await _pump(t, SupabaseSqlField(sql: _full));
    await t.tap(find.byKey(const Key('m4-supabase-sql-copy')));
    await t.pump();
    expect(board, _full().text);
  });

  testWidgets('복사 중 화면을 떠나도 오류 0', (WidgetTester t) async {
    final Completer<void> gate = Completer<void>();
    await _pump(
      t,
      SupabaseSqlField(sql: _full, copy: (String _) => gate.future),
    );
    await t.tap(find.byKey(const Key('m4-supabase-sql-copy')));
    await t.pumpWidget(const SizedBox.shrink());
    gate.complete();
    await t.pump();
    expect(t.takeException(), isNull);
  });

  testWidgets('다시 그려도 전문은 한 번만 묶는다', (WidgetTester t) async {
    int built = 0;
    SupabaseSqlField f() => SupabaseSqlField(
      sql: () {
        built++;
        return _full();
      },
    );
    await _pump(t, f());
    await _pump(t, f());
    expect(built, 1);
  });
}
