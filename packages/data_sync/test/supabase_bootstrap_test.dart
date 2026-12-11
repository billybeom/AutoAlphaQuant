// E11k-e2 — o_07 ① 부트스트랩 SQL 묶음 · 리스 RPC 본문 · 복구 코드 해시 꼴(설계 13 §8 R221 · 계약 v1.29 `schema/supabase_rpc.dart` ·
// `LeaseRpcResultCodes` · 01 §6-4 리스 RPC 표).
//
// 🔵 잡는 것(정적 — CI 에 Postgres 0): ① 원문 조각 = 두 SQL 파일 바이트 그대로(생성기 다시 돌림) ② RPC 서명 = 계약 이름 · 인자 차례 ·
//    반환 칸 그대로 · 거부 글자 = 계약 사전 5 전부 · 그 밖 0 ③ security definer · search_path '' · 실행 권한 = authenticated 만(anon 회수) ·
//    세 RPC 같은 잠금 · CAS 꼴(바뀐 행 수 확인) · T = 엔진 `kLeaseTtl` · `server_now` · 확장 0 ④ 묶음 차례 · 한 트랜잭션 · 가드 ·
//    미완 판 = 첫 문장이 멈춤 · 판 = 원문이 바뀌면 바뀜 ⑤ 복구 코드 해시 = Postgres 가 계산한 고정 벡터 · 서버 정규식과 같은 글자.
// 🔵 실행 검증(Postgres 16 · PGlite) = 설계 13 §8 R221 기록 · 실 프로젝트 동시 클레임 = E11k-f.
// 🆕 D9e1(설계 13 §8 R339 · 계약 v1.37 K324 · K325 · 01 §8 미결 228 ⓐ) — 함수 = `LeaseRpcNames` ∪ `LeaseHandoverRpcNames`(넷) ·
//    인자 = 두 표 합집합 · 거부 글자 = `LeaseRpcResultCodes` ∪ `LeaseHandoverResultCodes`(여덟) 전부 · 그 밖 0(K291 결 — 엔진이 SQL 을 지을 때
//    합집합으로 넓힌다). 행동 = PGlite `tool/pglite/lease_handover_harness.mjs`(CI 밖).

import 'dart:io';

import 'package:core_engine/core_engine.dart' show kLeaseTtl;
import 'package:data_sync/data_sync.dart';
import 'package:data_sync/src/supabase/supabase_bootstrap_sources.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show
        LeaseHandoverResultCodes,
        LeaseHandoverRpcNames,
        LeaseHandoverRpcParams,
        LeaseRpcColumns,
        LeaseRpcNames,
        LeaseRpcParams,
        LeaseRpcResultCodes;
import 'package:test/test.dart';

/// 🆕 R321 — 정책에서 뽑지 않은 유일한 주기(01 §8 미결 314 · 17 §6 «V-01 때» ①과 같은 글자).
const String _ticketRead =
    'grant select (ticket_hash, expires_at) on table public.pairing_ticket to service_role;';

/// 주석을 뺀 SQL(`--` 줄 끝까지 — 리스 RPC 원문에는 문자열 안 `--` 가 없다).
String _code(String sql) => sql.replaceAll(RegExp(r'--[^\n]*'), '');

final String _rpc = _code(kSupabaseLeaseRpcSql);

/// 🆕 R339 — 리스 조각의 함수 넷(계약 두 표 합집합).
final Set<String> _fns = <String>{
  ...LeaseRpcNames.values,
  ...LeaseHandoverRpcNames.values,
};

/// 🆕 R339 — 거부 글자 여덟(계약 두 사전 합집합).
final Set<String> _codes = <String>{
  ...LeaseRpcResultCodes.values,
  ...LeaseHandoverResultCodes.values,
};

/// `create or replace function public.<이름>(…)` 의 인자 이름 차례.
List<String> _params(String name) {
  final RegExpMatch? m = RegExp(
    'create or replace function public\\.$name\\(([^)]*)\\)',
  ).firstMatch(_rpc);
  expect(m, isNotNull, reason: '$name — 함수 정의가 없다');
  return m!
      .group(1)!
      .split(',')
      .map((String p) => p.trim().split(RegExp(r'\s+')).first)
      .toList();
}

/// 함수 하나의 본문(`$fn$` … `$fn$`).
String _body(String name) {
  final int at = _rpc.indexOf('function public.$name(');
  final int open = _rpc.indexOf(r'$fn$', at);
  final int close = _rpc.indexOf(r'$fn$', open + 4);
  return _rpc.substring(open, close);
}

void main() {
  group('① 원문 조각', () {
    test('배치 D = 계약 사본 원문 · 리스 RPC = sql/ 원문(바이트)', () {
      expect(
        kSupabaseBatchDSql,
        File('../domain_contracts/ddl/batch_d_supabase.sql').readAsStringSync(),
        reason: 'tool/make_supabase_bootstrap.py 를 다시 돌린다',
      );
      expect(
        kSupabaseLeaseRpcSql,
        File('sql/supabase_lease_rpc.sql').readAsStringSync(),
        reason: 'tool/make_supabase_bootstrap.py 를 다시 돌린다',
      );
    });
  });

  group('② RPC = 계약 표', () {
    test('이름 4(🆕 device_retire) · 인자 차례 · 인자 5 + 넘김 3 전부', () {
      expect(_params(LeaseRpcNames.claim), <String>[
        LeaseRpcParams.deviceId,
        LeaseRpcParams.recoveryCodeHash,
        LeaseHandoverRpcParams.ticketNonce,
      ]);
      expect(_params(LeaseHandoverRpcNames.retire), <String>[
        LeaseRpcParams.deviceId,
        LeaseRpcParams.epoch,
        LeaseHandoverRpcParams.ticketNonceHash,
        LeaseHandoverRpcParams.ticketTtlMinutes,
      ]);
      expect(
        <String>{for (final String n in _fns) ..._params(n)},
        <String>{...LeaseRpcParams.values, ...LeaseHandoverRpcParams.values},
        reason: '두 표 인자 전부 · 그 밖 0',
      );
      expect(_params(LeaseRpcNames.renew), <String>[
        LeaseRpcParams.deviceId,
        LeaseRpcParams.epoch,
      ]);
      expect(_params(LeaseRpcNames.revoke), <String>[
        LeaseRpcParams.deviceId,
        LeaseRpcParams.recoveryCode,
        LeaseRpcParams.newRecoveryCodeHash,
      ]);
      expect(
        RegExp(r'create or replace function public\.(\w+)\(')
            .allMatches(_rpc)
            .map((RegExpMatch m) => m.group(1))
            .toSet(),
        _fns,
        reason: '계약 밖 함수 0(PostgREST 에 그대로 드러난다)',
      );
      // 첫 클레임 아닌 클레임 = 해시 없이 부른다(E11k-e1 · `claim(deviceId:)`).
      expect(_rpc, contains('p_recovery_code_hash text default null'));
      // 🆕 논스 없이 부른다(지금 클라이언트 · 이주 전 서버 · 대기 티켓 없음).
      expect(_rpc, contains('p_ticket_nonce text default null'));
      // 🆕 은퇴 인자는 기본값 없음(넷 다 필수).
      expect(_body(LeaseHandoverRpcNames.retire), isNot(contains('default')));
    });

    test('반환 = 한 행 (code · epoch · expires_at) — 넷 다 같은 꼴', () {
      final List<RegExpMatch> m = RegExp(
        r'returns table \((\w+) text, (\w+) bigint, (\w+) timestamptz\)',
      ).allMatches(_rpc).toList();
      expect(m, hasLength(4));
      for (final RegExpMatch r in m) {
        expect(
          <String?>{r.group(1), r.group(2), r.group(3)},
          <String>{
            LeaseRpcColumns.code,
            LeaseRpcColumns.epoch,
            LeaseRpcColumns.expiresAt,
          },
        );
        expect(r.group(1), LeaseRpcColumns.code);
      }
      // 🔴 반환은 `return query select …` 한 줄씩 — 거부도 예외(HTTP 오류)로 알리지 않는다.
      expect(_rpc, isNot(contains('raise exception')));
      expect(_rpc, isNot(contains('raise ')));
    });

    test('거부 글자 = 계약 사전 5 + 넘김 3 전부 · 그 밖 0', () {
      final Set<String> used = RegExp(r"'([A-Z_]+)'::text")
          .allMatches(_rpc)
          .map((RegExpMatch m) => m.group(1)!)
          .toSet();
      expect(used, _codes);
      expect(_codes, hasLength(8));
      // 함수마다 표의 거부가 나온다(01 §6-4 리스 RPC 표).
      expect(
        _body(LeaseRpcNames.claim),
        contains(LeaseRpcResultCodes.heldByOther),
      );
      expect(
        _body(LeaseRpcNames.claim),
        contains(LeaseRpcResultCodes.recoveryCodeRequired),
      );
      expect(_body(LeaseRpcNames.renew), contains(LeaseRpcResultCodes.lost));
      expect(
        _body(LeaseRpcNames.revoke),
        contains(LeaseRpcResultCodes.recoveryCodeInvalid),
      );
      for (final String n in _fns) {
        expect(
          _body(n),
          contains(LeaseRpcResultCodes.deviceNotEligible),
          reason: n,
        );
      }
      // 🆕 넘김 — 클레임 = 셋 다 · 은퇴 = 티켓 필요 · LOST · 갱신 · 회수 = 넘김 글자 0.
      for (final String c in LeaseHandoverResultCodes.values) {
        expect(_body(LeaseRpcNames.claim), contains(c), reason: c);
        expect(_body(LeaseRpcNames.renew), isNot(contains(c)), reason: c);
        expect(_body(LeaseRpcNames.revoke), isNot(contains(c)), reason: c);
      }
      final String retire = _body(LeaseHandoverRpcNames.retire);
      expect(retire, contains(LeaseHandoverResultCodes.ticketRequired));
      expect(retire, contains(LeaseRpcResultCodes.lost));
      expect(retire, isNot(contains(LeaseHandoverResultCodes.ticketInvalid)));
      expect(retire, isNot(contains(LeaseHandoverResultCodes.ticketExpired)));
      expect(retire, isNot(contains(LeaseRpcResultCodes.heldByOther)));
    });
  });

  group('③ 안전 꼴', () {
    test('security definer · search_path \'\' · 실행 권한 = authenticated 만', () {
      expect(
        RegExp(r"security definer\s+set search_path = ''").allMatches(_rpc),
        hasLength(4),
      );
      for (final (String n, String sig) in <(String, String)>[
        (LeaseRpcNames.claim, 'text, text, text'),
        (LeaseRpcNames.renew, 'text, bigint'),
        (LeaseRpcNames.revoke, 'text, text, text'),
        (LeaseHandoverRpcNames.retire, 'text, bigint, text, int'),
      ]) {
        expect(
          _rpc,
          contains('revoke all on function public.$n($sig) from public, anon;'),
        );
        expect(
          _rpc,
          contains(
            'grant execute on function public.$n($sig) to authenticated;',
          ),
        );
      }
      expect(_rpc, isNot(contains('to anon')));
      // 🆕 옛 두 인자 서명 = 이 조각에 없다(지우기 = 이주 SQL 몫).
      expect(_rpc, isNot(contains('lease_claim(text, text)')));
      expect(
        RegExp(r'(revoke all|grant execute) on function').allMatches(_rpc),
        hasLength(8),
      );
      // search_path '' — 표 이름은 늘 스키마를 붙인다.
      expect(
        RegExp(
          r'(from|update|into)\s+(operator_lease|app_device|recovery_secret)\b',
        ).hasMatch(_rpc),
        isFalse,
      );
    });

    test('부르는 기기 판정 = auth.uid() 의 운영 기기 · REVOKED · RETIRED 제외(셋 다)', () {
      for (final String n in LeaseRpcNames.values) {
        final String b = _body(n);
        expect(b, contains('auth.uid()'), reason: n);
        expect(b, contains('d.auth_uid = v_uid'), reason: n);
        expect(b, contains('d.owner_uid = v_uid'), reason: n);
        expect(
          b,
          contains("d.status not in ('REVOKED', 'RETIRED')"),
          reason: n,
        );
        expect(b, isNot(contains('app_metadata')), reason: n);
      }
    });

    // 🆕 리뷰 3차 C-2 · I-U2(미결 236 ⓑ · R267) — 행동 = PGlite `tool/pglite/lease_harness.mjs`(CI 밖) · CI 는 글자로 지킨다.
    test('🔴 운영 사용자 고정 — 셋 다 기기 판정 뒤 «해시 소유자 ≠ 부른 사용자 = 자격 없음»', () {
      const String check =
          '  perform 1 from public.recovery_secret r where r.owner_uid <> v_uid;\n'
          '  if found then\n'
          "    return query select 'LEASE_DEVICE_NOT_ELIGIBLE'::text, null::bigint, null::timestamptz;\n"
          '    return;\n'
          '  end if;\n';
      for (final String n in LeaseRpcNames.values) {
        final String b = _body(n);
        expect(b, contains(check), reason: n);
        final int device = b.indexOf("d.status not in ('REVOKED', 'RETIRED')");
        expect(b.indexOf(check), greaterThan(device), reason: n);
        // 리스 행을 읽거나 바꾸기 전에 거른다.
        expect(
          b.indexOf(check),
          lessThan(b.indexOf('public.operator_lease')),
          reason: n,
        );
      }
      // 🆕 은퇴 — 기기 판정(REVOKED 만 제외 · RETIRED = 재발급) 뒤 · 리스 행 앞.
      final String r = _body(LeaseHandoverRpcNames.retire);
      expect(r, contains(check));
      expect(r.indexOf(check), greaterThan(r.indexOf("d.status <> 'REVOKED'")));
      expect(r.indexOf(check), lessThan(r.indexOf('public.operator_lease')));
    });

    test('🆕 은퇴 기기 판정 = auth.uid() 의 운영 기기 · REVOKED 만 제외(RETIRED = 재발급 길 · 보유 ∧ 같은 epoch 가 거른다)', () {
      final String b = _body(LeaseHandoverRpcNames.retire);
      expect(b, contains('d.auth_uid = v_uid'));
      expect(b, contains('d.owner_uid = v_uid'));
      expect(b, contains("d.status <> 'REVOKED'"));
      expect(b, isNot(contains("not in ('REVOKED', 'RETIRED')")));
      expect(b, isNot(contains('app_metadata')));
      expect(
        b,
        contains(
          '  if v_holder <> p_device_id or v_epoch <> p_epoch then\n'
          "    return query select 'LEASE_LOST'::text, v_epoch, v_exp;",
        ),
      );
      // 티켓 인자 꼴 = 리스 행을 읽기 전에 본다(아무것도 바꾸지 않는다) · 꼴 = 16진 64 소문자(클라이언트 `retire` 와 같은 글자).
      const String hashShape =
          "     or p_ticket_nonce_hash !~ '^[0-9a-f]{64}\$'\n";
      expect(b, contains(hashShape));
      expect(RegExp(r'p_ticket_nonce_hash !~').allMatches(b), hasLength(1));
      expect(
        b.indexOf(hashShape),
        lessThan(b.indexOf('public.operator_lease')),
      );
      expect(b, contains('or p_ticket_ttl_minutes <= 0'));
      expect(b, contains('or p_ticket_ttl_minutes is null'));
    });

    test('같은 잠금 · CAS(바뀐 행 수 · epoch 조건) · T = 엔진 kLeaseTtl', () {
      for (final String n in _fns) {
        expect(
          _body(n),
          contains('pg_advisory_xact_lock(1094799692)'),
          reason: n,
        );
      }
      expect(
        RegExp(
          r'where l\.id = 1 and l\.epoch = v_epoch and l\.device_id = v_holder',
        ).allMatches(_rpc),
        hasLength(4),
        reason: 'claim 넘어옴 · 🆕 claim 넘김 티켓 · revoke · 🆕 retire = 읽은 값 조건부 쓰기',
      );
      expect(
        _body(LeaseRpcNames.claim),
        contains(
          'where l.id = 1 and l.epoch = v_epoch and l.device_id = v_holder and l.ticket_hash = v_ticket;',
        ),
      );
      expect(_body(LeaseRpcNames.renew), contains('and l.epoch = p_epoch'));
      expect(_body(LeaseRpcNames.renew), contains('and l.expires_at > now()'));
      expect(_rpc, contains('get diagnostics v_rows = row_count;'));
      expect(_rpc, contains('on conflict (id) do nothing;'));
      final Iterable<RegExpMatch> ttl = RegExp(
        r"now\(\) \+ interval '(\d+) minutes'",
      ).allMatches(_rpc);
      expect(ttl, hasLength(2));
      for (final RegExpMatch m in ttl) {
        expect(int.parse(m.group(1)!), kLeaseTtl.inMinutes);
      }
    });

    test('첫 클레임 = 복구 해시와 같은 트랜잭션 · 그 밖 클레임은 해시를 읽지 않는다', () {
      final String b = _body(LeaseRpcNames.claim);
      final int first = b.indexOf('if p_recovery_code_hash is null');
      final int other = b.indexOf('elsif v_holder = p_device_id');
      expect(first, greaterThan(0));
      expect(other, greaterThan(first));
      expect(
        b.substring(first, other),
        contains('insert into public.recovery_secret'),
      );
      expect(b.substring(other), isNot(contains('p_recovery_code_hash')));
      expect(b.substring(other), isNot(contains('recovery_secret')));
      // 🆕 넘김 티켓 갈래(첫 클레임 뒤 · 같은 기기 · 만료 넘김 앞)도 해시를 읽지 않는다.
      final int ticket = b.indexOf('elsif v_ticket is not null then');
      expect(ticket, greaterThan(first));
      expect(ticket, lessThan(other));
      expect(
        b.substring(ticket, other),
        isNot(contains('p_recovery_code_hash')),
      );
      expect(b.substring(ticket, other), isNot(contains('recovery_secret')));
      // 리스 행이 먼저 서고(CAS) 그 뒤에 해시 — 진 쪽 해시가 남지 않는다.
      expect(
        b.indexOf('insert into public.operator_lease'),
        lessThan(b.indexOf('insert into public.recovery_secret')),
      );
    });

    test('핵심 문장(행동 검증 = PGlite 실행 · CI 는 글자로 지킨다 — R221)', () {
      final String claim = _body(LeaseRpcNames.claim);
      // 같은 기기 = epoch 그대로 · 다른 기기에서 넘어옴 = +1 · 다른 기기 유효 = 거부.
      expect(
        claim,
        contains(
          'case when v_holder = p_device_id then v_epoch else v_epoch + 1 end',
        ),
      );
      // 🆕 리뷰 3차 C-1 · D-01(미결 236 ⓐ · R267) — 만료된 남의 리스 = 그 기기가 REVOKED · RETIRED 일 때만 넘김.
      expect(
        claim,
        contains(
          'elsif v_holder = p_device_id\n'
          '     or (v_exp <= now()\n'
          '         and not exists (\n'
          '           select 1\n'
          '             from public.app_device h\n'
          '            where h.device_id = v_holder\n'
          "              and h.status not in ('REVOKED', 'RETIRED'))) then",
        ),
      );
      expect(claim, isNot(contains('or v_exp <= now() then')));
      final String revoke = _body(LeaseRpcNames.revoke);
      // 대조 = 같은 정규화 · 같은 식 · 틀리면 거부.
      expect(
        revoke,
        contains(
          "v_norm := upper(regexp_replace(coalesce(p_recovery_code, ''), '[^0-9A-Za-z]', '', 'g'));",
        ),
      );
      expect(
        revoke,
        contains(
          "encode(sha256(convert_to(split_part(v_hash, ':', 2) || ':' || v_norm, 'UTF8')), 'hex')\n"
          "        <> split_part(v_hash, ':', 3) then",
        ),
      );
      // 같은 트랜잭션: 옛 보유 기기 REVOKED · 해시 교체.
      expect(revoke, contains("set status = 'REVOKED'"));
      expect(
        revoke,
        contains('set code_hash = p_new_recovery_code_hash, algo = \'sha256\''),
      );
      // 🆕 비상 = 대기 넘김 티켓도 같은 쓰기에서 지운다.
      expect(
        revoke,
        contains(
          '     set device_id = p_device_id, epoch = v_epoch + 1, expires_at = v_now, updated_at = v_now,\n'
          '         ticket_hash = null, ticket_expires_at = null\n',
        ),
      );
    });

    test(
      '🆕 넘김 티켓(K325) — 다름 → 만료 차례 · 맞음 = epoch+1 · 티켓 지움 · 평문 논스 = 대조만',
      () {
        final String claim = _body(LeaseRpcNames.claim);
        final int req = claim.indexOf(
          "if p_ticket_nonce is null or p_ticket_nonce = '' then",
        );
        final int inv = claim.indexOf(
          "if encode(sha256(convert_to(p_ticket_nonce, 'UTF8')), 'hex') <> v_ticket then",
        );
        final int exp = claim.indexOf('if v_ticket_exp <= now() then');
        expect(req, greaterThan(0));
        expect(inv, greaterThan(req));
        expect(exp, greaterThan(inv), reason: '논스를 모르는 쪽에 만료를 알리지 않는다');
        expect(
          claim,
          contains(
            '       set device_id = p_device_id, epoch = v_new_epoch, expires_at = v_new_exp, updated_at = now(),\n'
            '           ticket_hash = null, ticket_expires_at = null\n',
          ),
        );
        expect(claim.substring(exp), contains('v_new_epoch := v_epoch + 1;'));
        // 평문 논스 = sha256 대조에만 — 저장 0(insert · set 에 없다).
        expect(
          RegExp(r'p_ticket_nonce\b').allMatches(claim).length,
          3,
          reason: '빈칸 확인 둘 · 대조 하나',
        );
        // 대기 티켓 읽기 = 리스 행과 같은 잠긴 읽기.
        expect(
          claim,
          contains(
            '  select l.device_id, l.epoch, l.expires_at, l.ticket_hash, l.ticket_expires_at\n'
            '    into v_holder, v_epoch, v_exp, v_ticket, v_ticket_exp\n',
          ),
        );
      },
    );

    test(
      '🆕 은퇴(K324) — 한 쓰기에 리스 만료 · 티켓 · epoch 그대로 · 그다음 RETIRED · 반환 = 티켓 만료',
      () {
        final String b = _body(LeaseHandoverRpcNames.retire);
        expect(
          b,
          contains(
            '     set expires_at = least(l.expires_at, v_now), updated_at = v_now,\n'
            '         ticket_hash = p_ticket_nonce_hash, ticket_expires_at = v_ticket_exp\n',
          ),
        );
        expect(
          b,
          contains(
            'v_ticket_exp := v_now + make_interval(mins => p_ticket_ttl_minutes);',
          ),
        );
        expect(RegExp(r'\bepoch\s*=\s*v_epoch\s*\+').hasMatch(b), isFalse);
        expect(b, isNot(contains('set device_id')));
        final int lease = b.indexOf('update public.operator_lease l');
        final int dev = b.indexOf("set status = 'RETIRED'");
        expect(lease, greaterThan(0));
        expect(dev, greaterThan(lease), reason: '리스 CAS 가 실패하면 RETIRED 0');
        expect(
          b,
          contains('  return query select null::text, v_epoch, v_ticket_exp;'),
        );
        // 서버 상수 0 — TTL = 인자뿐.
        expect(b, isNot(contains("interval '")));
      },
    );

    test('server_now · 확장 · 비밀 0', () {
      expect(_rpc, isNot(contains('drop function'))); // 🆕 지우기 = 이주 SQL 만
      expect(_rpc, isNot(contains('server_now'))); // 주석 밖(C-64 ③ 과 같은 잣대)
      expect(_rpc, isNot(contains('create extension')));
      expect(_rpc, isNot(contains('pgsodium')));
      expect(_rpc, isNot(contains('crypt(')));
      expect(kSupabaseLeaseRpcSql, isNot(contains('supabase.co')));
    });
  });

  group('④ 묶음', () {
    const String rm = '-- rm 시험 조각\ncreate table if not exists rm_x (a int);';

    test('미완 판(rm_* 없음) = complete false · 첫 문장이 멈춘다', () {
      final SupabaseBootstrapSql s = SupabaseBootstrapSql.assemble();
      expect(s.complete, isFalse);
      expect(
        SupabaseBootstrapSql.assemble(readModelsSql: '  \n').complete,
        isFalse,
      );
      final int stop = s.text.indexOf(r'do $incomplete$');
      expect(stop, greaterThan(0));
      expect(stop, lessThan(s.text.indexOf(r'do $guard$')));
      expect(stop, lessThan(s.text.indexOf('create table')));
      expect(s.text, contains('미완'));
      expect(s.toString(), contains('미완'));
    });

    test('완성 판 = 한 트랜잭션 · 가드 → 배치 D → 리스 RPC → rm_* 차례 · 미완 멈춤 0', () {
      final SupabaseBootstrapSql s = SupabaseBootstrapSql.assemble(
        readModelsSql: rm,
      );
      expect(s.complete, isTrue);
      final String t = s.text;
      expect(t, isNot(contains(r'$incomplete$')));
      expect(t.indexOf('begin;'), lessThan(t.indexOf(r'do $guard$')));
      expect(t.indexOf(r'do $guard$'), lessThan(t.indexOf(kSupabaseBatchDSql)));
      expect(
        t.indexOf(kSupabaseBatchDSql),
        lessThan(t.indexOf(kSupabaseLeaseRpcSql)),
      );
      expect(t.indexOf(kSupabaseLeaseRpcSql), lessThan(t.indexOf(rm)));
      expect(t.trimRight(), endsWith('commit;'));
      expect('begin;'.allMatches(t), hasLength(1));
      expect(t, contains("to_regclass('public.operator_lease') is not null"));
      expect(
        t,
        startsWith('-- AutoAlphaQuant Supabase 부트스트랩 SQL — 판 ${s.edition}\n'),
      );
      expect(t, isNot(contains('supabase.co')));
    });

    test('🔴 🆕 R287 ⑦ 표 권한 = 맨 끝(표 · 정책 · 함수 뒤 · commit 앞) · 미완 판에도 있다', () {
      for (final SupabaseBootstrapSql s in <SupabaseBootstrapSql>[
        SupabaseBootstrapSql.assemble(readModelsSql: supabaseReadModelsSql()),
        SupabaseBootstrapSql.assemble(),
      ]) {
        final int at = s.text.indexOf('-- ════ 7/7 표 권한');
        expect(
          at,
          greaterThan(s.text.lastIndexOf('create or replace function')),
        );
        expect(at, greaterThan(s.text.lastIndexOf('create policy')));
        expect(at, greaterThan(s.text.lastIndexOf('create table')));
        expect(at, lessThan(s.text.lastIndexOf('commit;')));
        for (final int i in <int>[1, 2, 3, 4, 5, 6, 7]) {
          expect('-- ════ $i/7 '.allMatches(s.text), hasLength(1));
        }
      }
    });

    // 🔵 v1.51(01 §59 K484 · 미결 252) — 배치 D `operator_run_mode` +1 → 표 33 · 주기 31(select → authenticated).
    test('🔴 🆕 R287 ⑦ 표 권한 = 정책 그대로 — 표 33 · 걷기 33(service_role 까지 — R321) · 정책에서 뽑은 주기 31 · anon 주기 0 · 정책 0 표 둘 = 0', () {
      final String t = SupabaseBootstrapSql.assemble(
        readModelsSql: supabaseReadModelsSql(),
      ).text;
      final String g = t.substring(t.indexOf('-- ════ 7/7 표 권한'));
      final Map<String, String> granted = <String, String>{
        for (final RegExpMatch m in RegExp(
          r'^grant ([a-z, ]+) on table public\.([a-z0-9_]+) to ([a-z, ]+);$',
          multiLine: true,
        ).allMatches(g))
          m.group(2)!: '${m.group(1)} → ${m.group(3)}',
      };
      final List<String> revoked = <String>[
        for (final RegExpMatch m in RegExp(
          r'^revoke all on table public\.([a-z0-9_]+) from public, anon, authenticated, service_role;$',
          multiLine: true,
        ).allMatches(g))
          m.group(1)!,
      ];
      expect(revoked, hasLength(33));
      expect(revoked.toSet(), hasLength(33));
      expect(granted, hasLength(31));
      expect(granted['operator_run_mode'], 'select → authenticated');
      expect(granted.keys, isNot(contains('recovery_secret')));
      expect(granted.keys, isNot(contains('pairing_ticket')));
      expect(granted.remove('app_device'), 'select, insert → authenticated');
      expect(granted.remove('command_queue'), 'select, insert → authenticated');
      expect(granted.values.toSet(), <String>{'select → authenticated'});
      // 걷기가 주기보다 앞(같은 표).
      for (final String k in revoked) {
        final int r = g.indexOf('revoke all on table public.$k from');
        final int w = g.indexOf(' on table public.$k to authenticated;');
        if (w >= 0) expect(r, lessThan(w), reason: k);
      }
    });

    // 🆕 R321(01 §8 미결 314) — 행동(두 꼴의 Postgres · 함수 원문) = PGlite `tool/pglite/grants_harness.mjs` ·
    // 저장소 뿌리 `supabase/functions/tests/viewer_pair_pglite.mjs`(CI 밖) · CI 는 글자로 지킨다.
    group('🔴 🆕 R321 ⑦ 정책에서 뽑지 않은 주기 = 하나(service_role 의 티켓 두 열 읽기)', () {
      final RegExp fromPolicy = RegExp(
        r'^grant (select|select, insert) on table public\.[a-z0-9_]+ to authenticated;$',
      );
      for (final (String name, SupabaseBootstrapSql s)
          in <(String, SupabaseBootstrapSql)>[
            (
              '완성 판',
              SupabaseBootstrapSql.assemble(
                readModelsSql: supabaseReadModelsSql(),
              ),
            ),
            ('미완 판', SupabaseBootstrapSql.assemble()),
          ]) {
        final String g = s.text.substring(s.text.indexOf('-- ════ 7/7 표 권한'));

        test('$name — 그 한 줄 말고는 전부 정책이 준 것(authenticated)이다', () {
          final List<String> extra = <String>[
            for (final String l in _code(g).split('\n'))
              if (l.toLowerCase().contains('grant') && !fromPolicy.hasMatch(l))
                l,
          ];
          expect(extra, <String>[_ticketRead]);
        });

        test('$name — 티켓 표를 걷은 뒤 · 맨 끝 문장', () {
          expect(
            g.indexOf('revoke all on table public.pairing_ticket from'),
            inExclusiveRange(0, g.indexOf(_ticketRead)),
          );
          expect(g, endsWith('\n$_ticketRead\n\ncommit;\n'));
        });

        test('$name — 묶음 전체에서 service_role 에 주는 것도 이것뿐(함수 실행 권한 0)', () {
          expect(
            RegExp(
              r'\bgrant\b[^;]*\bservice_role\b',
              caseSensitive: false,
            ).allMatches(_code(s.text)).map((RegExpMatch m) => m.group(0)),
            <String>[_ticketRead.substring(0, _ticketRead.length - 1)],
          );
        });
      }

      test('두 열 = 배치 D 의 열 · 함수 viewer-pair 가 비밀 키로 읽는 열 전부(더도 덜도 0)', () {
        final Set<String> columns = RegExp(r'\(([a-z_, ]+)\)')
            .firstMatch(_ticketRead)!
            .group(1)!
            .split(', ')
            .toSet();
        final String table = RegExp(
          r'create table if not exists pairing_ticket \(([\s\S]*?)\n\);',
        ).firstMatch(kSupabaseBatchDSql)!.group(1)!;
        for (final String c in columns) {
          expect(table, matches(RegExp('\\n  $c\\s')), reason: c);
        }
        final String fn = File('../../supabase/functions/viewer-pair/index.ts')
            .readAsStringSync();
        // 함수가 표를 만지는 부름 = 셋(티켓 = 비밀 키 · 기기 행 · 클레임 = 그 사용자의 토큰).
        final List<RegExpMatch> calls = RegExp(
          r"call\('([A-Z]+)', [`'](/rest/v1/[^`']*)[`'], (\w+)",
        ).allMatches(fn).toList();
        expect(calls, hasLength('/rest/v1/'.allMatches(fn).length));
        expect(
          <String?>[for (final RegExpMatch m in calls) m.group(3)],
          <String>['admin', 'self', 'self'],
        );
        final RegExpMatch read = RegExp(
          r'^/rest/v1/pairing_ticket\?select=([a-z_,]+)&([a-z_]+)=eq\.',
        ).firstMatch(calls.first.group(2)!)!;
        expect(calls.first.group(1), 'GET');
        expect(<String>{...read.group(1)!.split(','), read.group(2)!}, columns);
      });

      test('🔴 배치 D 는 그대로 — 티켓 표의 정책 0(클라이언트는 아무도 읽지 못한다)', () {
        expect(
          _code(kSupabaseBatchDSql),
          isNot(matches(RegExp(r'create policy [a-z_]+ on pairing_ticket\b'))),
        );
        expect(_code(kSupabaseBatchDSql), isNot(contains('service_role')));
      });
    });

    group('🆕 R287 표 권한 만들기', () {
      const String tbl =
          'create table if not exists a (x int);\n'
          'create table if not exists pairing_ticket (t int);\n';
      String p(String s) => supabaseTableGrantsSql('$tbl$s');

      test('정책 없음 = 걷기만(넷 모두에게서) · 정책 밖 한 줄만 남는다', () {
        for (final String t in <String>['a', 'pairing_ticket']) {
          expect(
            p(''),
            contains(
              'revoke all on table public.$t from public, anon, authenticated, service_role;\n',
            ),
          );
        }
        expect('grant '.allMatches(p('')), hasLength(1));
        expect(p(''), endsWith('\n$_ticketRead\n'));
      });

      test('🔴 🆕 R321 티켓 표가 없음(주석 속뿐) = StateError(정책 밖 한 줄을 조용히 빠뜨리지도 · 없는 표에 주지도 않는다)', () {
        for (final String sql in <String>[
          '',
          'create table if not exists a (x int);\n',
          'create table if not exists a (x int);\n-- create table if not exists pairing_ticket (t int);\n',
          'create table if not exists pairing_tickets (t int);\n',
        ]) {
          expect(() => supabaseTableGrantsSql(sql), throwsStateError);
        }
      });

      test('🆕 R321 티켓 표에 정책이 생겨도 정책 밖 한 줄은 그대로 하나', () {
        final String g = p(
          'create policy s on pairing_ticket for select to authenticated using (true);',
        );
        expect(
          g,
          contains(
            'grant select on table public.pairing_ticket to authenticated;\n',
          ),
        );
        expect('service_role;'.allMatches(g), hasLength(3)); // 걷기 둘 · 주기 하나
        expect(g, endsWith('\n$_ticketRead\n'));
      });

      test('정책 둘(insert · select) = 한 줄 · 차례 = select, insert · public. 접두 · 대문자 · 줄바꿈', () {
        expect(
          p(
            'CREATE POLICY i ON public.a FOR INSERT\n  TO authenticated WITH CHECK (true);\n'
            'create policy s on a for select to authenticated using (true);',
          ),
          allOf(
            contains(
              '\ngrant select, insert on table public.a to authenticated;\n',
            ),
            endsWith('\n$_ticketRead\n'),
          ),
        );
      });

      test('🔴 같은 명령 정책 둘 = 한 번 · 다른 표는 그대로', () {
        final String g = supabaseTableGrantsSql(
          '${tbl}create table b (x int);\n'
          'create policy s1 on a for select to authenticated using (true);\n'
          'create policy s2 on a for select to authenticated using (false);',
        );
        expect(' to authenticated;'.allMatches(g), hasLength(1));
        expect('grant '.allMatches(g), hasLength(2));
        expect(g, contains('revoke all on table public.b from'));
        expect(g, isNot(contains('grant select on table public.b')));
      });

      test('🔴 주석 속 표 · 정책은 보지 않는다', () {
        final String g = p(
          '-- create table if not exists ghost (x int);\n'
          '-- create policy s on ghost for select to authenticated using (true);\n',
        );
        expect(g, isNot(contains('ghost')));
      });

      for (final (String name, String bad) in <(String, String)>[
        (
          'anon 에 준 정책',
          'create policy s on a for select to anon using (true);',
        ),
        (
          '역할 둘',
          'create policy s on a for select to anon, authenticated using (true);',
        ),
        (
          '모르는 명령 update',
          'create policy s on a for update to authenticated using (true);',
        ),
        ('all', 'create policy s on a for all to authenticated using (true);'),
        (
          '없는 표',
          'create policy s on zzz for select to authenticated using (true);',
        ),
        ('역할 안 적음(= public)', 'create policy s on a for select using (true);'),
        (
          '명령 안 적음(= all)',
          'create policy s on a to authenticated using (true);',
        ),
      ]) {
        test('🔴 $name = StateError(조용히 빠뜨리지 않는다)', () {
          expect(() => p(bad), throwsStateError);
        });
      }
    });

    test('판 = 원문 셋의 sha256 앞 12 — rm_* 가 바뀌면 바뀐다 · 같은 원문 = 같은 판', () {
      final SupabaseBootstrapSql a = SupabaseBootstrapSql.assemble();
      final SupabaseBootstrapSql b = SupabaseBootstrapSql.assemble(
        readModelsSql: rm,
      );
      final SupabaseBootstrapSql c = SupabaseBootstrapSql.assemble(
        readModelsSql: '$rm ',
      );
      expect(a.edition, matches(RegExp(r'^[0-9a-f]{12}$')));
      expect(<String>{a.edition, b.edition, c.edition}, hasLength(3));
      expect(
        SupabaseBootstrapSql.assemble(readModelsSql: rm).edition,
        b.edition,
      );
    });
  });

  group('⑤ 복구 코드 해시', () {
    const String salt1 = '00112233445566778899aabbccddeeff';
    test('Postgres 가 계산한 고정 벡터와 같다(정규화 포함)', () {
      // 벡터 = PGlite(Postgres 16) `encode(sha256(convert_to(salt || ':' || upper(regexp_replace(code, '[^0-9A-Za-z]', '', 'g')), 'UTF8')), 'hex')`.
      const String d1 =
          'd8f1603121808b8a4d01a5fa3af78642104b1e575b683c2215fb53b019136737';
      expect(
        recoveryCodeHash('ABCDE-FGHJK-MNPQR-STUVW', saltHex: salt1),
        'sha256:$salt1:$d1',
      );
      expect(
        recoveryCodeHash(' abcde fghjk-mnpqr stuvw ', saltHex: salt1),
        'sha256:$salt1:$d1',
      );
      expect(
        recoveryCodeHash(
          'wxyz2-34567-abcde-fghjk',
          saltHex: 'ffeeddccbbaa99887766554433221100',
        ),
        'sha256:ffeeddccbbaa99887766554433221100:'
        'e37e280b0d7ec8251173416a73d8c92411e9aa81766f71d41de60254e4b1b862',
      );
      // 영숫자 밖(한글 포함)은 지운다 — 서버 `[^0-9A-Za-z]` 와 같다.
      expect(normalizeRecoveryCode('가A1-b2'), 'A1B2');
      expect(
        recoveryCodeHash('가A1-b2', saltHex: '0123456789abcdef0123456789abcdef'),
        'sha256:0123456789abcdef0123456789abcdef:'
        '9a71d33f71663207b3493231a5c63a7afc81f07e061cc23f61552c0fa6a36a1b',
      );
    });

    test('꼴 아님 = null(소금 길이 · 대문자 소금 · 빈 코드)', () {
      expect(recoveryCodeHash('ABC', saltHex: '0011'), isNull);
      expect(recoveryCodeHash('ABC', saltHex: salt1.toUpperCase()), isNull);
      expect(recoveryCodeHash(' - - ', saltHex: salt1), isNull);
      expect(recoveryCodeHash('', saltHex: salt1), isNull);
    });

    test('해시 꼴 = 서버 정규식과 같은 글자(SQL 원문에서 읽는다)', () {
      final Set<String> server = RegExp(r"!~ '(\^sha256[^']*)'")
          .allMatches(_rpc)
          .map((RegExpMatch m) => m.group(1)!)
          .toSet();
      expect(server, <String>{kRecoveryCodeHashShape.pattern});
      expect(
        kRecoveryCodeHashShape.hasMatch(
          recoveryCodeHash('ABCDE', saltHex: salt1)!,
        ),
        isTrue,
      );
    });
  });
}
