// 🆕 D9e1(설계 13 §8 R339) 첫 이주 SQL · 🆕 R350(계약 v1.51 · 01 §59 · 01 §8 미결 252) 둘째 판 — 적용된 판 f3b4093c53e7 → 지금 판.
//
// 🔵 잡는 것(정적 — CI 에 Postgres 0): ① 파일 = 생성기 글자 바이트 그대로 · 머리 = 두 판 · 옛 판 이주 파일 0 ② 🔴 이 이주 SQL 은 배치 D 새 표 ·
//    다섯째 · 일곱째 조각만 올린다 — 다른 조각(리스 RPC · rm_* · rm_push · 페어링)은 적용된 판과 지문이 같다(바뀌면 이 시험이 멈춘다 → 새
//    이주 SQL) · 배치 D 의 그 밖 바뀜 = 주석뿐 ③ 차례 = 한 트랜잭션 · 가드 → 새 표 → 정책 지우고 다시 → 다섯째 → 일곱째 → commit · 지우기 =
//    그 정책 하나 · 예외 = 가드 안 둘 ④ 판이 같거나 미완 = 만들지 않는다 ⑤ 주소 · 키 0.
// 🔵 행동(옛 판 + 이주 = 새 판 표 · 정책 · 함수 · 권한 · 두 번 = 같다 · 가드 멈춤 · 새 표 push) = PGlite `tool/pglite/run_mode_harness.mjs`(CI 밖).

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:data_sync/data_sync.dart';
import 'package:data_sync/src/supabase/supabase_bootstrap_sources.dart';
import 'package:test/test.dart';

String _sha(String s) => sha256.convert(utf8.encode(s)).toString();

/// 적용된 판(f3b4093c53e7 · 2026-12-08) 때 이 이주 SQL 이 다시 붙이지 않는 조각의 sha256 — 앱 main `5b50f103` 에서 잼(R350).
const Map<String, String> _appliedKept = <String, String>{
  'lease': '08e25e1b717cbb41d8b8f45ba10f5ecf25b66dacc2d8c9b9c6d1ffefe37a6f91',
  'rm': '0ef5589e8d0dfe467291aba8581502421749ec5652f6f1902e8582344bd5f5fc',
  'rmPush': 'eb14b5a43387cac1daed214921c35f09659dc69879ed03fe455772f2d9f738bb',
  'pairing': '1ad790fa0b5e821d20eb1ef5fa5e5a3cc77fb8dc513005b19acb471ef19fcbb3',
};

/// 적용된 판 때 이 판이 바꾸는 조각의 sha256(배치 D · 다섯째 · 일곱째).
const Map<String, String> _appliedChanged = <String, String>{
  'batchD': '910ad40671a4bc0670fe66060d8b804f82b13e5f55887082c35314620efc3405',
  'opsPush': 'ef0970c5f7a64f8fe520642e77a45f4b51428cf6f3ff87cb1098ab64ce96d4e8',
  'grants': '371a8cc85b93a5abb211dfc5638bb265f4db6b6c6c25fe1fefde012ece509f33',
};

/// 🔴 적용된 판 배치 D 의 주석을 뺀 글자 sha256 — 이 판의 배치 D 에서 새 표 절을 빼면 이것과 같아야 한다(그 밖 바뀜 = 주석뿐).
const String _appliedBatchDCode =
    '0810b2ad620ab92b95c67a72aac1f95697cf1de6495f29bfe61c336317f34c79';

/// 주석을 뺀 SQL(줄 끝 공백 · 빈 줄 접음).
String _code(String sql) => sql
    .replaceAll(RegExp(r'--[^\n]*'), '')
    .split('\n')
    .map((String l) => l.trimRight())
    .where((String l) => l.isNotEmpty)
    .join('\n');

/// 이 판 배치 D 의 새 표 절(`create table … operator_run_mode` ~ 그 select 정책 끝).
String _newTableBlock(String d) {
  final int a = d.indexOf('create table if not exists operator_run_mode (');
  final String tail =
      'create policy operator_run_mode_select on operator_run_mode ';
  final int p = d.indexOf(tail);
  return d.substring(a, d.indexOf(';\n', p) + 2);
}

void main() {
  final String rm = supabaseReadModelsSql();
  final SupabaseBootstrapSql to = SupabaseBootstrapSql.assemble(
    readModelsSql: rm,
  );
  final SupabaseMigrationSql m = SupabaseMigrationSql.fromApplied(to);
  final String file = File('sql/supabase_migrate_$kSupabaseAppliedEdition.sql')
      .readAsStringSync();
  final String grants = supabaseTableGrantsSql('$kSupabaseBatchDSql\n$rm');

  group('① 파일 · 판', () {
    test(
      '🔴 파일 = 생성기 글자 바이트 그대로(dart run tool/gen_supabase_bootstrap_full.dart)',
      () {
        expect(file, m.text);
        expect(file, isNot(contains('\r')));
      },
    );

    test('머리 = 적용된 판 → 지금 부트스트랩 판 · 둘이 다르다 · 이주 파일 = 지금 판 하나', () {
      expect(kSupabaseAppliedEdition, 'f3b4093c53e7');
      expect(m.fromEdition, kSupabaseAppliedEdition);
      expect(m.toEdition, to.edition);
      expect(to.edition, isNot(kSupabaseAppliedEdition));
      expect(
        file,
        startsWith(
          '-- AutoAlphaQuant Supabase 이주 SQL — 판 f3b4093c53e7 → 판 ${to.edition}\n',
        ),
      );
      expect(
        File('sql/supabase_bootstrap_full.sql').readAsStringSync(),
        startsWith('-- AutoAlphaQuant Supabase 부트스트랩 SQL — 판 ${to.edition}\n'),
      );
      // 옛 판(82c86beaf12a → f3b4093c53e7) 파일은 지웠다 — 이주 파일이 둘이면 어느 것을 붙일지 헷갈린다.
      final List<String> migs = Directory('sql')
          .listSync()
          .map((FileSystemEntity e) => e.uri.pathSegments.last)
          .where((String n) => n.startsWith('supabase_migrate_'))
          .toList();
      expect(migs, <String>['supabase_migrate_$kSupabaseAppliedEdition.sql']);
    });
  });

  group('② 🔴 올리는 조각', () {
    test('리스 RPC · rm_* · rm_push · 페어링 = 적용된 판과 지문이 같다(바뀌면 새 이주 SQL)', () {
      expect(
        <String, String>{
          'lease': _sha(kSupabaseLeaseRpcSql),
          'rm': _sha(rm),
          'rmPush': _sha(kSupabaseReadModelPushRpcSql),
          'pairing': _sha(kSupabaseCommandPairingRpcSql),
        },
        _appliedKept,
        reason: '이 이주 SQL 은 배치 D 새 표 · 다섯째 · 일곱째 조각만 붙인다 — 다른 조각이 바뀌었으면 그 몫의 이주 SQL 을 새로 만든다',
      );
    });

    test('배치 D · 다섯째 · 일곱째 = 적용된 판과 다르다(올릴 것이 있다)', () {
      expect(_sha(kSupabaseBatchDSql), isNot(_appliedChanged['batchD']));
      expect(_sha(kSupabaseOpsPushRpcSql), isNot(_appliedChanged['opsPush']));
      expect(_sha(grants), isNot(_appliedChanged['grants']));
    });

    test('🔴 배치 D 의 바뀜 = 새 표 절 + 주석뿐(그 절을 빼면 적용된 판과 코드 글자가 같다)', () {
      final String block = _newTableBlock(kSupabaseBatchDSql);
      expect(
        block,
        startsWith('create table if not exists operator_run_mode ('),
      );
      final String without = kSupabaseBatchDSql.replaceFirst(block, '');
      expect(_sha(_code(without)), _appliedBatchDCode);
    });

    test('새 표 절 · 다섯째 · 일곱째 = 원문 그대로 한 번씩(손으로 다시 적은 글자 0)', () {
      final String block = _newTableBlock(kSupabaseBatchDSql);
      // 표 · RLS · 정책 — 정책 앞에 «지우고 다시» 한 줄만 끼운다.
      final String want = block.replaceFirst(
        'create policy operator_run_mode_select',
        'drop policy if exists operator_run_mode_select on operator_run_mode;\n'
            'create policy operator_run_mode_select',
      );
      expect(file, contains(want));
      for (final String piece in <String>[kSupabaseOpsPushRpcSql, grants]) {
        expect(file.indexOf(piece), greaterThan(0));
        expect(file.indexOf(piece), file.lastIndexOf(piece));
      }
      // 일곱째 조각 = 부트스트랩 전문의 그것과 같은 글자.
      expect(to.text, contains(grants));
      expect(
        grants,
        contains(
          'grant select on table public.operator_run_mode to authenticated;',
        ),
      );
      // 다시 붙이지 않는 조각은 싣지 않는다.
      for (final String piece in <String>[
        kSupabaseLeaseRpcSql,
        kSupabaseReadModelPushRpcSql,
        kSupabaseCommandPairingRpcSql,
      ]) {
        expect(file, isNot(contains(piece)));
      }
    });
  });

  group('③ 차례 · 안전 꼴', () {
    final String code = _code(file);

    test('한 트랜잭션 · 가드 → 새 표 → 정책 지우고 다시 → 다섯째 → 일곱째 → commit', () {
      final int begin = file.indexOf('\nbegin;\n');
      final int guard = file.indexOf(r'do $guard$');
      final int table = file.indexOf(
        'create table if not exists operator_run_mode (',
      );
      final int rls = file.indexOf(
        'alter table operator_run_mode enable row level security;',
      );
      final int drop = file.indexOf(
        'drop policy if exists operator_run_mode_select on operator_run_mode;',
      );
      final int policy = file.indexOf(
        'create policy operator_run_mode_select on operator_run_mode',
      );
      final int ops = file.indexOf(kSupabaseOpsPushRpcSql);
      final int grant = file.indexOf(grants);
      final int commit = file.lastIndexOf('commit;');
      expect(begin, greaterThan(0));
      expect(guard, greaterThan(begin));
      expect(table, greaterThan(guard));
      expect(rls, greaterThan(table));
      expect(drop, greaterThan(rls));
      expect(policy, greaterThan(drop));
      expect(ops, greaterThan(policy));
      expect(grant, greaterThan(ops));
      expect(commit, greaterThan(grant));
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

    test(
      '🔴 지우기 = 새 표 정책 하나뿐 · 표 · 행 · 함수 0 · 표 만들기 = 새 표 하나(if not exists)',
      () {
        expect(RegExp(r'\bdrop\b').allMatches(code), hasLength(1));
        expect(
          code,
          contains(
            'drop policy if exists operator_run_mode_select on operator_run_mode;',
          ),
        );
        expect(code, isNot(contains('truncate')));
        expect(RegExp(r'\bdelete\s+from\b').hasMatch(code), isFalse);
        expect(RegExp(r'\bcreate\s+table\b').allMatches(code), hasLength(1));
        expect(
          code,
          contains('create table if not exists operator_run_mode ('),
        );
        expect(
          RegExp(r'\balter\s+table\s+(\w+)')
              .allMatches(code)
              .map((RegExpMatch x) => x.group(1))
              .toList(),
          <String>['operator_run_mode'],
        );
        expect(
          RegExp(r'\bcreate\s+policy\s+(\w+)')
              .allMatches(code)
              .map((RegExpMatch x) => x.group(1))
              .toList(),
          <String>['operator_run_mode_select'],
        );
        expect(
          RegExp(r'create or replace function public\.(\w+)')
              .allMatches(code)
              .map((RegExpMatch x) => x.group(1))
              .toList(),
          <String>['op_push'],
        );
      },
    );

    test(
      '가드 = 부트스트랩 적용(operator_lease) ∧ 적용된 판 표지(device_retire) — 예외는 가드 안 둘뿐',
      () {
        final int g0 = file.indexOf(r'do $guard$');
        final int g1 = file.indexOf(r'$guard$;', g0);
        final String guard = file.substring(g0, g1);
        expect(guard, contains("to_regclass('public.operator_lease') is null"));
        expect(
          guard,
          contains(
            "to_regprocedure('public.device_retire(text, bigint, text, integer)') is null",
          ),
        );
        expect(RegExp('raise exception').allMatches(guard), hasLength(2));
        expect(RegExp('raise exception').allMatches(code), hasLength(2));
        // «이미 적용됨» 멈춤 0 — 다시 붙여 넣어도 같은 결과(if not exists · 지우고 다시 · create or replace · 걷고 주기).
        expect(file, isNot(contains('이미 적용된 프로젝트입니다')));
        expect(file, contains('다시 붙여 넣어도 같은 결과입니다'));
      },
    );

    test('새 갈래 · 권한 = 다섯째 · 일곱째 조각이 준다', () {
      expect(code, contains("'operator_run_mode'"));
      expect(code, contains('insert into public.operator_run_mode as t'));
      expect(
        code,
        contains(
          'grant execute on function public.op_push(text, bigint, text, jsonb) to authenticated;',
        ),
      );
      expect(
        code,
        contains(
          'revoke all on table public.operator_run_mode from public, anon, authenticated, service_role;',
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
