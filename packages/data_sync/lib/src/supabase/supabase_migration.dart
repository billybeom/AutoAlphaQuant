// 🆕 Supabase 이주 SQL — 부트스트랩 판을 이미 적용한 프로젝트를 지금 판으로 올린다(설계 13 §8 R339 D9e1 첫 판 · 🆕 R350 계약 v1.51 둘째 판 ·
// 01 §59 · 01 §8 미결 252).
//
// 🔵 왜 따로인가 — 부트스트랩 묶음(`supabase_bootstrap.dart`)은 이미 적용된 프로젝트(`operator_lease` 있음)에서 첫 문장이 멈춘다
//    («판 올림 = 따로 이주 SQL 몫»). 발주자 프로젝트는 2026-12-08 판 [kSupabaseAppliedEdition] 을 적용했다(첫 이주 SQL `82c86beaf12a` →
//    `f3b4093c53e7` 붙임 · 13 §8 R340 · 미결 371 — 그 파일은 이 판에서 지웠다 · 원문 = 앱 git 기록 `5b50f103`).
// 🔵 이 판이 올리는 것(계약 v1.51) = ① 배치 D 새 표 `operator_run_mode`(운영 폰 «지금 실행 모드» 한 행 · RLS · select 정책 하나) ·
//    ⑤ `op_push` 원문(여섯째 표 갈래) · ⑦ 표 권한 원문(새 표 몫 두 줄이 더해진 조각 — 걷고 다시 주기라 통째로 다시 붙여도 같다).
//    배치 D 의 그 밖 바뀜 = 주석뿐(미결 380 리스 절 머리 글자 — 동작 0). 다른 조각(리스 RPC · `rm_*` · `rm_push` · 페어링)은 적용된 판과 글자가
//    같다(시험이 조각 지문으로 묶는다 — 다른 조각이 바뀌면 이 이주 SQL 로는 모자라다 → 시험 실패 → 새 이주 SQL).
// 🔴 차례 = 가드(부트스트랩 적용 ∧ 적용된 판의 표지 `device_retire` 함수 있음) → 새 표(배치 D 원문 그대로 · `create table if not exists`) →
//    정책 다시 만듦(`drop policy if exists` → 배치 D 원문 그대로) → 다섯째 조각 원문 → 일곱째 조각 원문 → commit. 한 트랜잭션 — 중간 실패 =
//    아무것도 바뀌지 않는다.
// 🔴 다시 붙여 넣어도 같은 결과다(표 = `if not exists` · RLS 켬 = 멱등 · 정책 = 지우고 다시 · 함수 = `create or replace` · 권한 = 걷고 주기) —
//    «이미 적용됨» 가드를 두지 않는다. 지우는 것 = 이 판이 만드는 정책 하나뿐(표 · 행 · 함수 0).
// 🔴 글자 = 공개 저장소 원문뿐 — 주소 · ref · 키 · 토큰 0.

import 'supabase_bootstrap.dart' show SupabaseBootstrapSql;
import 'supabase_bootstrap_sources.dart'
    show kSupabaseBatchDSql, kSupabaseOpsPushRpcSql;
import 'supabase_read_models.dart' show supabaseReadModelsSql;
import 'supabase_table_grants.dart' show supabaseTableGrantsSql;

/// 발주자 프로젝트에 적용된 부트스트랩 판(2026-12-08 · 첫 이주 SQL `82c86beaf12a` → 이 판 · SQL Editor Run · 설계 13 §8 R340 · 미결 371).
const String kSupabaseAppliedEdition = 'f3b4093c53e7';

/// 이 판이 더하는 배치 D 표(계약 `OpsPushTables.operatorRunMode` 글자).
const String _newTable = 'operator_run_mode';

/// 그 표의 select 정책 이름(배치 D 글자).
const String _newPolicy = 'operator_run_mode_select';

/// 🔴 배치 D 원문에서 [from] 으로 시작해 처음 나오는 `;` 줄 끝까지(원문 그대로 — 손으로 다시 적지 않는다 · 없으면 [StateError]).
String _slice(String from) {
  final int at = kSupabaseBatchDSql.indexOf(from);
  if (at < 0) throw StateError('배치 D 에 «$from» 이 없다');
  final int end = kSupabaseBatchDSql.indexOf(';\n', at);
  if (end < 0) throw StateError('배치 D «$from» 의 끝 ; 이 없다');
  return kSupabaseBatchDSql.substring(at, end + 2);
}

/// 🆕 이주 SQL 한 판 — [fromEdition] 을 적용한 프로젝트 → [toEdition](지금 부트스트랩 묶음 판).
class SupabaseMigrationSql {
  const SupabaseMigrationSql._({
    required this.text,
    required this.fromEdition,
    required this.toEdition,
  });

  /// 묶는다 — [to] = 지금 부트스트랩 완성 판(판 글자만 머리에 적는다 · 이주 글자는 원문 조각).
  factory SupabaseMigrationSql.fromApplied(SupabaseBootstrapSql to) {
    if (!to.complete) {
      throw ArgumentError.value(to.edition, 'to', '미완 판으로는 이주 SQL 을 만들지 않는다');
    }
    if (to.edition == kSupabaseAppliedEdition) {
      throw ArgumentError.value(to.edition, 'to', '적용된 판과 같다 — 올릴 것이 없다');
    }
    const String from = kSupabaseAppliedEdition;
    final String table = _slice('create table if not exists $_newTable (');
    final String rls = _slice(
      'alter table $_newTable enable row level security;',
    );
    final String policy = _slice('create policy $_newPolicy on $_newTable ');
    final String grants = supabaseTableGrantsSql(
      '$kSupabaseBatchDSql\n${supabaseReadModelsSql()}',
    );
    final StringBuffer b = StringBuffer()
      ..writeln('-- AutoAlphaQuant Supabase 이주 SQL — 판 $from → 판 ${to.edition}')
      ..writeln('-- 부트스트랩 판 $from 을 이미 적용한 프로젝트에서만 씁니다(새 프로젝트 = 부트스트랩 SQL 전문).')
      ..writeln(
        '-- Supabase 대시보드 → SQL Editor 에 이 전문을 그대로 붙여 넣고 Run 을 한 번 누릅니다.',
      )
      ..writeln('-- 한 트랜잭션입니다 — 중간에 실패하면 아무것도 바뀌지 않습니다. 다시 붙여 넣어도 같은 결과입니다.')
      ..writeln('begin;')
      ..writeln()
      ..writeln(r'do $guard$')
      ..writeln('begin')
      ..writeln("  if to_regclass('public.operator_lease') is null then")
      ..writeln(
        "    raise exception 'AAQ 이주 SQL — 부트스트랩이 적용되지 않은 프로젝트입니다(부트스트랩 SQL 전문을 쓰십시오). 아무것도 바뀌지 않았습니다.';",
      )
      ..writeln('  end if;')
      ..writeln(
        "  if to_regprocedure('public.device_retire(text, bigint, text, integer)') is null then",
      )
      ..writeln(
        "    raise exception 'AAQ 이주 SQL — 리스 넘김 함수가 없습니다(판 $from 보다 옛 판). 아무것도 바뀌지 않았습니다.';",
      )
      ..writeln('  end if;')
      ..writeln('end')
      ..writeln(r'$guard$;')
      ..writeln()
      ..writeln(
        '-- ════ 1/7 배치 D 새 표 $_newTable(packages/domain_contracts/ddl/batch_d_supabase.sql) — 원문 그대로 ════',
      )
      ..write(table)
      ..write(rls)
      ..writeln('drop policy if exists $_newPolicy on $_newTable;')
      ..write(policy)
      ..writeln()
      ..writeln(
        '-- ════ 5/7 운영 폰 공유 표 push RPC(packages/data_sync/sql/supabase_ops_push_rpc.sql) — 부트스트랩 다섯째 조각 원문 그대로 ════',
      )
      ..write(kSupabaseOpsPushRpcSql)
      ..writeln()
      ..writeln('-- ════ 7/7 표 권한 — 부트스트랩 일곱째 조각 원문 그대로(걷고 다시 주기) ════')
      ..write(grants)
      ..writeln()
      ..writeln('commit;');
    return SupabaseMigrationSql._(
      text: b.toString(),
      fromEdition: from,
      toEdition: to.edition,
    );
  }

  /// 붙여 넣을 전문.
  final String text;

  /// 이 이주 SQL 을 써야 하는 프로젝트의 판.
  final String fromEdition;

  /// 붙여 넣은 뒤의 판(= 지금 부트스트랩 묶음 판).
  final String toEdition;
}
