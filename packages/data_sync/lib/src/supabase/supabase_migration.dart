// 🆕 Supabase 이주 SQL — 부트스트랩 판을 이미 적용한 프로젝트를 지금 판으로 올린다(설계 13 §8 R339 D9e1 · 01 §8 미결 228 ⓐ ·
// 계약 v1.37 01 §46 K324 · K325).
//
// 🔵 왜 따로인가 — 부트스트랩 묶음(`supabase_bootstrap.dart`)은 이미 적용된 프로젝트(`operator_lease` 있음)에서 첫 문장이 멈춘다
//    («판 올림 = 따로 이주 SQL 몫»). 발주자 프로젝트는 2026-12-02 판 [kSupabaseAppliedEdition] 을 적용했다(13 §10 · R321 판).
// 🔵 이 판이 올리는 것 = 둘째 조각(리스 RPC 본문)만 — `device_retire` 신설 · `lease_claim` 셋째 인자 `p_ticket_nonce` · `lease_revoke`
//    티켓 지움. 다른 조각(배치 D · `rm_*` · push RPC 둘 · 페어링 · 표 권한)은 그 판과 글자가 같다(시험이 조각 지문으로 묶는다 — 다른 조각이
//    바뀌면 이 이주 SQL 로는 모자라다 → 시험 실패 → 새 이주 SQL).
// 🔴 차례 = 가드(부트스트랩 적용 ∧ 넘김 티켓 열 있음) → 옛 두 인자 `lease_claim(text, text)` 지움(겹쳐 두면 PostgREST 가 어느 함수인지
//    못 고른다) → 둘째 조각 원문 그대로(`create or replace` · 권한 회수 · 주기) → commit. 한 트랜잭션 — 중간 실패 = 아무것도 바뀌지 않는다.
// 🔴 다시 붙여 넣어도 같은 결과다(지움 = `if exists` · 나머지 = `create or replace` · 권한 문장) — «이미 적용됨» 가드를 두지 않는다.
// 🔴 글자 = 공개 저장소 원문뿐 — 주소 · ref · 키 · 토큰 0.

import 'supabase_bootstrap.dart' show SupabaseBootstrapSql;
import 'supabase_bootstrap_sources.dart' show kSupabaseLeaseRpcSql;

/// 발주자 프로젝트에 적용된 부트스트랩 판(2026-12-02 · SQL Editor Run · 설계 13 §10 · R321 판).
const String kSupabaseAppliedEdition = '82c86beaf12a';

/// 🆕 이주 SQL 한 판 — [fromEdition] 을 적용한 프로젝트 → [toEdition](지금 부트스트랩 묶음 판).
class SupabaseMigrationSql {
  const SupabaseMigrationSql._({
    required this.text,
    required this.fromEdition,
    required this.toEdition,
  });

  /// 묶는다 — [to] = 지금 부트스트랩 완성 판(판 글자만 머리에 적는다 · 이주 글자는 둘째 조각 원문).
  factory SupabaseMigrationSql.fromApplied(SupabaseBootstrapSql to) {
    if (!to.complete) {
      throw ArgumentError.value(to.edition, 'to', '미완 판으로는 이주 SQL 을 만들지 않는다');
    }
    if (to.edition == kSupabaseAppliedEdition) {
      throw ArgumentError.value(to.edition, 'to', '적용된 판과 같다 — 올릴 것이 없다');
    }
    const String from = kSupabaseAppliedEdition;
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
      ..writeln('  if not exists (')
      ..writeln('    select 1')
      ..writeln('      from information_schema.columns c')
      ..writeln(
        "     where c.table_schema = 'public' and c.table_name = 'operator_lease' and c.column_name = 'ticket_hash'",
      )
      ..writeln('  ) then')
      ..writeln(
        "    raise exception 'AAQ 이주 SQL — 리스 표에 넘김 티켓 열이 없습니다(판 $from 보다 옛 판). 아무것도 바뀌지 않았습니다.';",
      )
      ..writeln('  end if;')
      ..writeln('end')
      ..writeln(r'$guard$;')
      ..writeln()
      ..writeln(
        '-- ════ 옛 두 인자 lease_claim — 셋째 인자(p_ticket_nonce) 판과 겹쳐 두지 않는다 ════',
      )
      ..writeln('drop function if exists public.lease_claim(text, text);')
      ..writeln()
      ..writeln(
        '-- ════ 2/7 operator 리스 RPC(packages/data_sync/sql/supabase_lease_rpc.sql) — 부트스트랩 둘째 조각 원문 그대로 ════',
      )
      ..write(kSupabaseLeaseRpcSql)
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
