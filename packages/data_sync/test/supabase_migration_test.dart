// 🆕 D9e1(설계 13 §8 R339 · 01 §8 미결 228 ⓐ · 계약 v1.37 K324 · K325) — 첫 Supabase 이주 SQL(적용된 판 82c86beaf12a → 지금 판).
//
// 🔵 잡는 것(정적 — CI 에 Postgres 0): ① 파일 = 생성기 글자 바이트 그대로 · 머리 = 두 판 ② 🔴 이 이주 SQL 은 둘째 조각(리스 RPC)만 올린다 —
//    다른 조각(배치 D · rm_* · push 둘 · 페어링 · 표 권한)은 적용된 판과 지문이 같다(바뀌면 이 시험이 멈춘다 → 새 이주 SQL) ③ 차례 = 한
//    트랜잭션 · 가드 → 옛 두 인자 지움 → 둘째 조각 원문 → commit · 지우기 = 그 하나 · 예외 = 가드 안 둘 ④ 판이 같거나 미완 = 만들지 않는다
//    ⑤ 주소 · 키 0.
// 🔵 행동(옛 판 + 이주 = 새 판 함수 정의 · 권한 · 상태 그대로 · 두 번 = 같다 · 가드 멈춤) = PGlite `tool/pglite/lease_handover_harness.mjs`(CI 밖).

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:data_sync/data_sync.dart';
import 'package:data_sync/src/supabase/supabase_bootstrap_sources.dart';
import 'package:test/test.dart';

String _sha(String s) => sha256.convert(utf8.encode(s)).toString();

/// 적용된 판(82c86beaf12a · 2026-12-02) 때 둘째 조각 밖 조각의 sha256 — 앱 main `0102a9dc` 에서 잼(R339).
const Map<String, String> _appliedPieces = <String, String>{
  'batchD': '910ad40671a4bc0670fe66060d8b804f82b13e5f55887082c35314620efc3405',
  'rm': '0ef5589e8d0dfe467291aba8581502421749ec5652f6f1902e8582344bd5f5fc',
  'rmPush': 'eb14b5a43387cac1daed214921c35f09659dc69879ed03fe455772f2d9f738bb',
  'opsPush': 'ef0970c5f7a64f8fe520642e77a45f4b51428cf6f3ff87cb1098ab64ce96d4e8',
  'pairing': '1ad790fa0b5e821d20eb1ef5fa5e5a3cc77fb8dc513005b19acb471ef19fcbb3',
  'grants': '371a8cc85b93a5abb211dfc5638bb265f4db6b6c6c25fe1fefde012ece509f33',
};

/// 적용된 판 때 둘째 조각(리스 RPC)의 sha256 — 이 판은 이것을 바꾼다.
const String _appliedLease =
    '330f2c821ef2f0bdeaab131bb8d12e03573c1c763a3b2d6411a29a5f332234cf';

/// 주석을 뺀 SQL.
String _code(String sql) => sql.replaceAll(RegExp(r'--[^\n]*'), '');

void main() {
  final String rm = supabaseReadModelsSql();
  final SupabaseBootstrapSql to = SupabaseBootstrapSql.assemble(
    readModelsSql: rm,
  );
  final SupabaseMigrationSql m = SupabaseMigrationSql.fromApplied(to);
  final String file = File('sql/supabase_migrate_$kSupabaseAppliedEdition.sql')
      .readAsStringSync();

  group('① 파일 · 판', () {
    test(
      '🔴 파일 = 생성기 글자 바이트 그대로(dart run tool/gen_supabase_bootstrap_full.dart)',
      () {
        expect(file, m.text);
        expect(file, isNot(contains('\r')));
      },
    );

    test('머리 = 적용된 판 → 지금 부트스트랩 판 · 둘이 다르다', () {
      expect(kSupabaseAppliedEdition, '82c86beaf12a');
      expect(m.fromEdition, kSupabaseAppliedEdition);
      expect(m.toEdition, to.edition);
      expect(to.edition, isNot(kSupabaseAppliedEdition));
      expect(
        file,
        startsWith(
          '-- AutoAlphaQuant Supabase 이주 SQL — 판 82c86beaf12a → 판 ${to.edition}\n',
        ),
      );
      expect(
        File('sql/supabase_bootstrap_full.sql').readAsStringSync(),
        startsWith('-- AutoAlphaQuant Supabase 부트스트랩 SQL — 판 ${to.edition}\n'),
      );
    });
  });

  group('② 🔴 둘째 조각만 올린다', () {
    test('둘째 조각 밖 = 적용된 판과 지문이 같다(바뀌면 새 이주 SQL)', () {
      final Map<String, String> now = <String, String>{
        'batchD': _sha(kSupabaseBatchDSql),
        'rm': _sha(rm),
        'rmPush': _sha(kSupabaseReadModelPushRpcSql),
        'opsPush': _sha(kSupabaseOpsPushRpcSql),
        'pairing': _sha(kSupabaseCommandPairingRpcSql),
        'grants': _sha(supabaseTableGrantsSql('$kSupabaseBatchDSql\n$rm')),
      };
      expect(
        now,
        _appliedPieces,
        reason: '이 이주 SQL 은 둘째 조각(리스 RPC)만 다시 붙인다 — 다른 조각이 바뀌었으면 그 몫의 이주 SQL 을 새로 만든다',
      );
    });

    test('둘째 조각 = 적용된 판과 다르다(올릴 것이 있다) · 이주 SQL 에 원문 그대로 한 번', () {
      expect(_sha(kSupabaseLeaseRpcSql), isNot(_appliedLease));
      expect(file.indexOf(kSupabaseLeaseRpcSql), greaterThan(0));
      expect(
        file.indexOf(kSupabaseLeaseRpcSql),
        file.lastIndexOf(kSupabaseLeaseRpcSql),
      );
    });
  });

  group('③ 차례 · 안전 꼴', () {
    final String code = _code(file);

    test('한 트랜잭션 · 가드 → 옛 두 인자 지움 → 둘째 조각 → commit', () {
      final int begin = file.indexOf('\nbegin;\n');
      final int guard = file.indexOf(r'do $guard$');
      final int drop = file.indexOf(
        'drop function if exists public.lease_claim(text, text);',
      );
      final int lease = file.indexOf(kSupabaseLeaseRpcSql);
      final int commit = file.lastIndexOf('commit;');
      expect(begin, greaterThan(0));
      expect(guard, greaterThan(begin));
      expect(drop, greaterThan(guard));
      expect(lease, greaterThan(drop));
      expect(commit, greaterThan(lease));
      expect(file.substring(commit), 'commit;\n');
      expect(
        RegExp(r'^begin;$', multiLine: true).allMatches(file),
        hasLength(1),
      );
      expect(
        RegExp(r'^commit;$', multiLine: true).allMatches(file),
        hasLength(1),
      );
    });

    test('🔴 지우기 = 옛 두 인자 lease_claim 하나뿐 · 표 · 행 0', () {
      expect(
        RegExp(r'\bdrop\b').allMatches(code).map((RegExpMatch x) => x.start),
        hasLength(1),
      );
      expect(code, isNot(contains('truncate')));
      expect(RegExp(r'\bdelete\s+from\b').hasMatch(code), isFalse);
      expect(RegExp(r'\balter\s+table\b').hasMatch(code), isFalse);
      expect(RegExp(r'\bcreate\s+table\b').hasMatch(code), isFalse);
    });

    test('가드 = 부트스트랩 적용(operator_lease) ∧ 넘김 티켓 열 — 예외는 가드 안 둘뿐', () {
      final int g0 = file.indexOf(r'do $guard$');
      final int g1 = file.indexOf(r'$guard$;', g0);
      final String guard = file.substring(g0, g1);
      expect(guard, contains("to_regclass('public.operator_lease') is null"));
      expect(guard, contains("c.column_name = 'ticket_hash'"));
      expect(RegExp('raise exception').allMatches(guard), hasLength(2));
      expect(RegExp('raise exception').allMatches(code), hasLength(2));
      // «이미 적용됨» 멈춤 0 — 다시 붙여 넣어도 같은 결과(create or replace · if exists).
      expect(file, isNot(contains('이미 적용된 프로젝트입니다')));
      expect(file, contains('다시 붙여 넣어도 같은 결과입니다'));
    });

    test('새 서명 = 둘째 조각이 준다(세 인자 lease_claim · device_retire)', () {
      expect(
        code,
        contains(
          'grant execute on function public.lease_claim(text, text, text) to authenticated;',
        ),
      );
      expect(
        code,
        contains(
          'grant execute on function public.device_retire(text, bigint, text, int) to authenticated;',
        ),
      );
      expect(code, isNot(contains('to anon')));
    });

    test('🔴 주소 · 키 · 토큰 0', () {
      expect(file, isNot(contains('supabase.co')));
      expect(file, isNot(contains('service_role_key')));
      expect(file, isNot(contains('sb_secret')));
      expect(file, isNot(contains('eyJ')));
    });
  });

  group('④ 만들지 않는 때', () {
    test('미완 판(rm_* 없음) = ArgumentError', () {
      expect(
        () => SupabaseMigrationSql.fromApplied(SupabaseBootstrapSql.assemble()),
        throwsArgumentError,
      );
    });
  });
}
