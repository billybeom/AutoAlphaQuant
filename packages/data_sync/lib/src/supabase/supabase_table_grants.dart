// 부트스트랩 일곱째 조각 — 표 권한(설계 13 §8 R287 · R321 · 01 §8 미결 271 · 314 · 01 §6-4).
//
// 🔴 왜 — Supabase 는 2026-05-30 부터 새 프로젝트, 2026-10-30 부터 모든 프로젝트에서 public 의 새 표에 자동 권한을 주지 않는다(changelog
//    45329 «Tables not exposed to Data API automatically»). 명시 grant 가 없으면 RLS 정책을 보기도 전에 42501 로 막힌다 — 기기 행 쓰기 ·
//    기기 원장 읽기(R-01 · o_07 ④) · 첫 클레임(⑤) · 뷰어 rm_* · `command_open`(security invoker) 이 전부 선다/안 선다가 이것에 달렸다.
// 🔵 입력 = 앞 조각의 글자(표 · 정책) — 이 파일은 표 · 명령을 짓지 않는다. 정책이 있는 (표 · 명령)만 authenticated 에 준다 ·
//    정책이 없는 표(`recovery_secret` · `pairing_ticket`) = 권한 0 · anon = 전부 0.
// 🔴 정책에서 뽑지 않는 주기는 **하나뿐**이다 — [_ticketReadGrant](🆕 R321 · 미결 314): service_role 은 클라이언트가 아니라 정책이 없고(RLS 를
//    건너뛴다), 자동 권한도 2026-10-30 뒤로 없다. Edge Function `viewer-pair` 가 사용자를 만들기 **전에** 하는 티켓 확인(R311 VP2)이 그 힘으로
//    읽는다 — 없으면 42501 → 502(닫힌 쪽 · 페어링이 되지 않는다). 함수가 service_role 로 만지는 표는 이것뿐이라 두 열 읽기만 준다.
// 🔴 먼저 전부 걷고 다시 준다 — 자동 권한이 있던 옛 규칙의 프로젝트에서도 같은 권한이 된다(RLS 가 막지 못하는 TRUNCATE 포함 · PGlite
//    `tool/pglite/grants_harness.mjs` 두 꼴 대조). service_role 도 걷는다 — RLS 를 건너뛰는 역할이라 표 권한이 유일한 벽이다(표를 쓰는 길 =
//    security definer RPC 뿐 — 표 주인의 힘으로 돌아 이 걷기와 무관). 🔵 비밀 키를 어디에도 두지 않는다(X3 ⑨)는 그대로다 — Auth 관리 문은 이
//    조각이 막지 못한다.
// 🔴 모르는 꼴(정책이 authenticated 밖 · 모르는 명령 · 없는 표 · 티켓 표 없음)은 [StateError] — 조용히 빠뜨리지 않는다.

/// 정책이 쓸 수 있는 명령(배치 D · rm_* = 이 둘뿐 — 쓰기는 security definer RPC).
const Set<String> _commands = <String>{'select', 'insert'};

/// 🆕 Edge Function `viewer-pair` 가 service_role 로 읽는 표(앞 조각에 있어야 한다).
const String _ticketTable = 'pairing_ticket';

/// 🔴 🆕 정책에서 뽑지 않는 유일한 주기(R321) — 해시로 찾아 만료를 본다: 두 열 · 읽기 · service_role 뿐(소유자 · 낸 기기 · 쓰기 · 다른 표 0).
const String _ticketReadGrant =
    'grant select (ticket_hash, expires_at) on table public.$_ticketTable to service_role;';

final RegExp _comment = RegExp(r'--[^\n]*');
final RegExp _table = RegExp(
  r'create\s+table\s+(?:if\s+not\s+exists\s+)?(?:public\.)?([a-z_][a-z0-9_]*)',
  caseSensitive: false,
);
final RegExp _policyHead = RegExp(r'create\s+policy\b', caseSensitive: false);
final RegExp _policy = RegExp(
  r'create\s+policy\s+([a-z_][a-z0-9_]*)\s+on\s+(?:public\.)?([a-z_][a-z0-9_]*)\s+for\s+([a-z]+)\s+to\s+([a-z_, ]+?)\s+(?:using|with)\b',
  caseSensitive: false,
);

/// 🔴 [sql](앞 조각의 글자)의 표마다 «걷기 → 정책이 준 명령만 주기»(결정적 · 표 차례 = 글자 차례 · 명령 차례 = select · insert) · 맨 끝 =
/// 정책에서 뽑지 않은 한 줄.
String supabaseTableGrantsSql(String sql) {
  final String body = sql.replaceAll(_comment, '');
  final Map<String, Set<String>> want = <String, Set<String>>{
    for (final RegExpMatch m in _table.allMatches(body))
      m.group(1)!.toLowerCase(): <String>{},
  };
  final List<RegExpMatch> policies = _policy.allMatches(body).toList();
  final int heads = _policyHead.allMatches(body).length;
  if (policies.length != heads) {
    throw StateError('읽지 못한 정책이 있다($heads 개 가운데 ${policies.length} 개)');
  }
  for (final RegExpMatch m in policies) {
    final String table = m.group(2)!.toLowerCase();
    final String cmd = m.group(3)!.toLowerCase();
    final String role = m.group(4)!.trim().toLowerCase();
    if (role != 'authenticated') throw StateError('정책 ${m.group(1)} 역할 $role');
    if (!_commands.contains(cmd)) {
      throw StateError('정책 ${m.group(1)} 명령 $cmd');
    }
    final Set<String>? cmds = want[table];
    if (cmds == null) throw StateError('정책 ${m.group(1)} 의 표 $table 이 없다');
    cmds.add(cmd);
  }
  if (!want.containsKey(_ticketTable)) {
    throw StateError('service_role 이 읽을 표 $_ticketTable 이 없다');
  }
  final StringBuffer b = StringBuffer()
    ..writeln(
      '-- 새 표에는 자동 권한이 없다(Supabase 2026-05-30 · 2026-10-30) — 정책이 있는 (표 · 명령)만 authenticated 에 준다 · anon 0.',
    )
    ..writeln('-- 정책이 없는 표(권한 0) = RPC 안에서만 읽고 쓴다.');
  for (final MapEntry<String, Set<String>> e in want.entries) {
    b.writeln(
      'revoke all on table public.${e.key} from public, anon, authenticated, service_role;',
    );
    final List<String> cmds = <String>[
      for (final String c in _commands)
        if (e.value.contains(c)) c,
    ];
    if (cmds.isNotEmpty) {
      b.writeln(
        'grant ${cmds.join(', ')} on table public.${e.key} to authenticated;',
      );
    }
  }
  b
    ..writeln(
      '-- service_role 에 주는 것은 다음 한 줄뿐이다(정책에서 뽑지 않은 유일한 주기) — Edge Function viewer-pair 가 사용자를 만들기 전에 티켓을 확인한다.',
    )
    ..writeln(_ticketReadGrant);
  return b.toString();
}
