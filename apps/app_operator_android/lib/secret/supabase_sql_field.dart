// o_07 ① Supabase 부트스트랩 SQL 칸 — 전문을 복사해 주는 자리(설계 13 §8 R287 · 01 §6-4 «앱이 SQL 텍스트를 표시하고 발주자가
// 붙여 넣는다» · 01 §39 K232 · §43 K289 «o_07 ① 화면»).
//
// 🔴 앱은 SQL 을 실행하지 않는다(`service_role` 0) — 사람이 대시보드 SQL Editor 에서 한 번 누른다.
// 🔴 전문 = data_sync `SupabaseBootstrapSql`(공개 저장소 원문뿐 · 주소 · 키 · 토큰 0 → 캡처 막기 · 클립보드 정리 대상 아님).
// 🔴 미완 판(여섯 조각이 다 없음) = 복사 버튼 0(K232).
// 🔵 자리 = 로그인 칸(`SECRET_SUPABASE_LOGIN`) 위 — 한 화면 슬롯 하나(K241)는 그대로 · R-01(재시작)에는 없다(쓰기 0 · 이미 적용됨).

import 'package:data_sync/data_sync.dart' show SupabaseBootstrapSql;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

/// 🔴 이 위젯의 글자(조립 앱 몫 — 계약 VM 밖의 플랫폼 칸).
abstract final class SupabaseSqlLabels {
  /// 제목(판).
  static String title(String edition) => 'SQL 전체 · 버전 $edition';

  /// 안내.
  static const String guide =
      'Supabase 대시보드의 SQL Editor에 전문을 그대로 붙여 넣고 Run을 한 번 누르세요. 아래에서 '
      '로그인해 두면 이 화면이 스스로 확인합니다(1분마다).';

  /// PC 에서 할 때.
  static const String pc =
      'PC에서 하려면 앱 저장소의 '
      'packages/data_sync/sql/supabase_bootstrap_full.sql을 쓰세요. 첫 줄의 '
      '버전이 위와 같아야 합니다.';

  /// 복사 버튼.
  static const String copy = 'SQL 전체 복사';

  /// 복사함.
  static const String copied = '복사했습니다.';

  /// 복사 실패.
  static const String failed = '복사하지 못했습니다. 다시 누르세요.';

  /// 미완 판.
  static const String incomplete = '이 앱에 들어 있는 SQL은 아직 완성되지 않았습니다. 붙여 넣지 마세요.';
}

/// o_07 ① SQL 전문 칸.
class SupabaseSqlField extends StatefulWidget {
  /// 만든다 — [sql] = 전문 한 판(칸이 설 때 한 번 묶는다).
  const SupabaseSqlField({
    super.key,
    required this.sql,
    this.copy = _copyToClipboard,
  });

  /// 전문.
  final SupabaseBootstrapSql Function() sql;

  /// 복사(시험 = 가짜).
  final Future<void> Function(String text) copy;

  static Future<void> _copyToClipboard(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  @override
  State<SupabaseSqlField> createState() => _SupabaseSqlFieldState();
}

class _SupabaseSqlFieldState extends State<SupabaseSqlField> {
  late final SupabaseBootstrapSql _sql = widget.sql();
  String? _note;

  Future<void> _copy() async {
    String note;
    try {
      await widget.copy(_sql.text);
      note = SupabaseSqlLabels.copied;
    } on Object {
      note = SupabaseSqlLabels.failed;
    }
    if (mounted) setState(() => _note = note);
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme theme = Theme.of(context).textTheme;
    final String? note = _note;
    return Padding(
      key: const Key('m4-supabase-sql'),
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            SupabaseSqlLabels.title(_sql.edition),
            key: const Key('m4-supabase-sql-title'),
            style: theme.titleSmall,
          ),
          if (!_sql.complete)
            const Text(
              SupabaseSqlLabels.incomplete,
              key: Key('m4-supabase-sql-incomplete'),
            )
          else ...<Widget>[
            const Text(SupabaseSqlLabels.guide),
            Text(SupabaseSqlLabels.pc, style: theme.bodySmall),
            OutlinedButton(
              key: const Key('m4-supabase-sql-copy'),
              onPressed: _copy,
              child: const Text(SupabaseSqlLabels.copy),
            ),
            if (note != null)
              Text(note, key: const Key('m4-supabase-sql-note')),
          ],
        ],
      ),
    );
  }
}
