// o_07 ① — 발주자가 PC 에서 그대로 복사해 쓰는 부트스트랩 SQL 전문을 다시 뽑는다(설계 13 §8 R287).
// 🆕 D9e1(설계 13 §8 R339) — 같은 판의 이주 SQL(적용된 판 `kSupabaseAppliedEdition` → 이 판)도 함께 뽑는다
//    (🆕 R350 계약 v1.51 — 적용된 판 = f3b4093c53e7 · 옛 판 82c86beaf12a 의 이주 파일은 지웠다).
//
// 쓰는 법(packages/data_sync 에서): dart run tool/gen_supabase_bootstrap_full.dart
// 🔴 손으로 고치지 않는다 — 폰 앱 «SQL 전문 복사» 와 같은 글자다(시험 `test/supabase_round_trip_test.dart` 이 바이트로 대조한다 ·
//    이주 SQL = `test/supabase_migration_test.dart`).
// 🔴 값 0 — 공개 저장소 원문뿐(주소 · ref · 키 · 토큰 없음).

import 'dart:io';

import 'package:data_sync/src/supabase/supabase_bootstrap.dart'
    show SupabaseBootstrapSql;
import 'package:data_sync/src/supabase/supabase_migration.dart'
    show SupabaseMigrationSql, kSupabaseAppliedEdition;
import 'package:data_sync/src/supabase/supabase_read_models.dart'
    show supabaseReadModelsSql;

void main() {
  final SupabaseBootstrapSql s = SupabaseBootstrapSql.assemble(
    readModelsSql: supabaseReadModelsSql(),
  );
  final File out = File.fromUri(
    Platform.script.resolve('../sql/supabase_bootstrap_full.sql'),
  );
  out.writeAsStringSync(s.text);
  stdout.writeln(
    '${out.path}: 판 ${s.edition} · ${s.text.length}자 · complete ${s.complete}',
  );
  final SupabaseMigrationSql m = SupabaseMigrationSql.fromApplied(s);
  final File mig = File.fromUri(
    Platform.script.resolve(
      '../sql/supabase_migrate_$kSupabaseAppliedEdition.sql',
    ),
  );
  mig.writeAsStringSync(m.text);
  stdout.writeln(
    '${mig.path}: 판 ${m.fromEdition} → ${m.toEdition} · ${m.text.length}자',
  );
}
