// R475(01 §8 미결 665 · 677 G2a-N2) — 원장 사본에서 시크릿이 든 자리(표 · 한국 날)를 칸 단위로 찾기.
//
// 🔵 잡는 것: ① 옆 칸 글자(16진 · 숫자)와 이어지지 않는다 — 계좌번호만 든 칸은 막고 해시 속 우연은 지나간다 ② 날 = 해시 모집단의 축 칸
//    (다른 시각 칸이 앞에 있어도) · 모집단 밖 = 시각으로 읽히는 첫 칸 · 없으면 null ③ 같은 자리 = 한 번 · 차례 = 표 이름 ④ 바이트 칸 =
//    본다 · 숫자 칸 = 안 본다(바이트 스캔과 같은 뜻) ⑤ 큰 표(묶음 여러 번)에서도 그 행만 ⑥ 글자 = 셋까지 + «외 N» · 값 0.

import 'dart:convert';
import 'dart:typed_data';

import 'package:data_sync/data_sync.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

const String _account = '87654321';

void main() {
  late Database db;
  setUp(() => db = sqlite3.openInMemory());
  tearDown(() => db.close());

  List<SecretPlace> places([List<String> values = const <String>[_account]]) =>
      secretPlacesIn(db, exactValues: values);

  test('🔴 옆 칸이 16진 · 숫자로 끝나거나 시작해도 = 계좌번호만 든 칸은 자리로 남는다', () {
    db
      ..execute('CREATE TABLE t (a TEXT, b TEXT, c TEXT)')
      ..execute('INSERT INTO t VALUES (?, ?, ?)', <Object?>[
        'abc',
        _account,
        '012',
      ]);
    expect(places(), <SecretPlace>[(table: 't', day: null)]);
  });

  test('해시 · 더 긴 숫자 속 우연 = 자리 0 · 숫자 칸 = 안 본다', () {
    db
      ..execute('CREATE TABLE t (a TEXT, n INTEGER)')
      ..execute('INSERT INTO t VALUES (?, ?)', <Object?>[
        'ab${_account}cd',
        int.parse(_account),
      ])
      ..execute('INSERT INTO t VALUES (?, ?)', <Object?>['00$_account', 1]);
    expect(places(), isEmpty);
  });

  test('바이트 칸도 본다 · 글자 섞인 값 · 토큰 꼴(값을 몰라도)도 자리로 남는다', () {
    db
      ..execute('CREATE TABLE b (x BLOB)')
      ..execute('INSERT INTO b VALUES (?)', <Object?>[
        Uint8List.fromList(utf8.encode('k=$_account;')),
      ])
      ..execute('CREATE TABLE k (x TEXT)')
      ..execute('INSERT INTO k VALUES (?)', <Object?>['ab-made-up-key-77-cd'])
      ..execute('CREATE TABLE p (x TEXT)')
      ..execute('INSERT INTO p VALUES (?)', <Object?>['ghp_${'a' * 36}']);
    expect(
      places(const <String>[_account, 'made-up-key-77'])
          .map((SecretPlace p) => p.table),
      <String>['b', 'k', 'p'],
    );
  });

  test('날 = 모집단 축 칸(앞에 다른 시각 칸이 있어도) · 모집단 밖 = 시각으로 읽히는 첫 칸 · 한국 날', () {
    db
      ..execute(
        'CREATE TABLE cash_flow (seen_at TEXT, recorded_at TEXT, note TEXT)',
      )
      ..execute('INSERT INTO cash_flow VALUES (?, ?, ?)', <Object?>[
        '2026-10-01T01:00:00.000Z',
        // UTC 20시 = 한국 다음 날.
        '2026-11-02T20:00:00.000Z',
        _account,
      ])
      ..execute('CREATE TABLE memo (note TEXT, at TEXT)')
      ..execute('INSERT INTO memo VALUES (?, ?)', <Object?>[
        '계좌 $_account',
        '2026-12-05T01:00:00.000Z',
      ]);
    expect(places(), <SecretPlace>[
      (table: 'cash_flow', day: '2026-11-03'),
      (table: 'memo', day: '2026-12-05'),
    ]);
  });

  test('큰 표(묶음 여러 번) = 든 행의 날만 · 같은 표 · 같은 날은 한 번', () {
    db.execute('CREATE TABLE memo (note TEXT, at TEXT)');
    final PreparedStatement add = db.prepare('INSERT INTO memo VALUES (?, ?)');
    for (int i = 0; i < 900; i++) {
      final String day = '2026-12-${'${i ~/ 100 + 1}'.padLeft(2, '0')}';
      add.execute(<Object?>[
        // 맨 앞 · 묶음 가운데 · 맨 끝 행에만 심는다(3 · 350 · 351 · 899).
        <int>[3, 350, 351, 899].contains(i) ? '계좌 $_account' : 'x' * 1000,
        '${day}T01:00:00.000Z',
      ]);
    }
    add.close();
    expect(places(), <SecretPlace>[
      (table: 'memo', day: '2026-12-01'),
      (table: 'memo', day: '2026-12-04'),
      (table: 'memo', day: '2026-12-09'),
    ]);
  });

  test('보고 글자 = 표@날 셋까지 · 나머지 «외 N» · 날 없음 = - · 빈 목록 = 빈 글', () {
    SecretPlace at(String t, [String? day]) => (table: t, day: day);
    expect(secretPlacesText(const <SecretPlace>[]), '');
    expect(
      secretPlacesText(<SecretPlace>[at('a', '2026-11-02')]),
      'a@2026-11-02',
    );
    expect(
      secretPlacesText(<SecretPlace>[at('a'), at('b'), at('c')]),
      'a@-, b@-, c@-',
    );
    expect(
      secretPlacesText(<SecretPlace>[
        for (final String t in <String>['a', 'b', 'c', 'd', 'e']) at(t),
      ]),
      'a@-, b@-, c@- 외 2',
    );
  });
}
