// E16c — X1-3 비상 재발급 6종 체크리스트 · 키 재사용 거부(설계 13 §8 R119 C4~C6).
//
// 🔵 잡는 것: ① 6 항목 차례 · 값 항목 넷 · 확인 항목 둘 ② KIS 늘 필수 · 안 쓰는 서비스 = 해당 없음
//    ③ 🔴 새 지문 ∈ 옛 지문 = KEY_REUSED ④ 지문 꼴 · 확인 항목에 지문 · 두 번 · 신뢰 시각 모름 = 거부
//    ⑤ 받을수록 남은 항목 줄고 다 받으면 완료 · 불변(옛 판 그대로).
import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

final DateTime _t = DateTime.utc(2026, 12, 2, 1);
const Set<String> _prior = <String>{'aaaa1111', 'bbbb2222'};

void main() {
  test('6 항목 차례 · 글자 · 값 항목 넷 · 확인 항목 둘', () {
    expect(ReissueItem.values.map((ReissueItem i) => i.wire), <String>[
      'KIS_APP_KEY',
      'MESSENGER_TOKEN',
      'WATCHDOG_PING_KEY',
      'GITHUB_PAT',
      'SUPABASE_SESSION',
      'GOOGLE_ACCESS',
    ]);
    expect(
      ReissueItem.values.where((ReissueItem i) => !i.hasSecret),
      <ReissueItem>[ReissueItem.supabaseSession, ReissueItem.googleAccess],
    );
  });

  test('🔴 KIS 앱키 = 늘 필수 · 안 쓰는 서비스 = 해당 없음', () {
    final ReissueChecklist c = ReissueChecklist.start(<ReissueItem>{
      ReissueItem.watchdogPingKey,
      ReissueItem.supabaseSession,
    });
    expect(c.remaining, <ReissueItem>[
      ReissueItem.kisAppKey,
      ReissueItem.watchdogPingKey,
      ReissueItem.supabaseSession,
    ]);
    expect(c.notApplicable, <ReissueItem>[
      ReissueItem.messengerToken,
      ReissueItem.githubPat,
      ReissueItem.googleAccess,
    ]);
    expect(
      ReissueChecklist.start(const <ReissueItem>{}).remaining,
      <ReissueItem>[ReissueItem.kisAppKey],
    );
    final (ReissueChecklist? x, String? code) = c.accept(
      ReissueItem.googleAccess,
      fingerprint: null,
      priorFingerprints: _prior,
      trustedNowUtc: _t,
    );
    expect(x, isNull);
    expect(code, ReissueCodes.notApplicable);
  });

  test('🆕 R367 — 값 칸 차례 = 남은 시크릿 항목 가운데 첫 하나 · 확인 항목은 건너뜀 · 다 받으면 없음', () {
    ReissueChecklist c = ReissueChecklist.start(<ReissueItem>{
      ReissueItem.githubPat,
      ReissueItem.supabaseSession,
    });
    final List<ReissueItem?> turns = <ReissueItem?>[c.secretTurn];
    for (final (ReissueItem i, String fp) in <(ReissueItem, String)>[
      (ReissueItem.kisAppKey, 'cccc3333'),
      (ReissueItem.githubPat, 'dddd4444'),
    ]) {
      c = c
          .accept(
            i,
            fingerprint: fp,
            priorFingerprints: _prior,
            trustedNowUtc: _t,
          )
          .$1!;
      turns.add(c.secretTurn);
    }
    expect(turns, <ReissueItem?>[
      ReissueItem.kisAppKey,
      ReissueItem.githubPat,
      null,
    ]);
    expect(c.remaining, <ReissueItem>[ReissueItem.supabaseSession]);
  });

  test('🔴 옛 값과 같은 지문 = KEY_REUSED · 다른 지문 = 받음', () {
    final ReissueChecklist c = ReissueChecklist.start(const <ReissueItem>{});
    final (ReissueChecklist? r, String? reused) = c.accept(
      ReissueItem.kisAppKey,
      fingerprint: 'bbbb2222',
      priorFingerprints: _prior,
      trustedNowUtc: _t,
    );
    expect(r, isNull);
    expect(reused, ReissueCodes.keyReused);
    final (ReissueChecklist? ok, String? none) = c.accept(
      ReissueItem.kisAppKey,
      fingerprint: 'cccc3333',
      priorFingerprints: _prior,
      trustedNowUtc: _t,
    );
    expect(none, isNull);
    expect(ok!.complete, isTrue);
    expect(ok.entries[ReissueItem.kisAppKey]!.fingerprint, 'cccc3333');
    expect(ok.entries[ReissueItem.kisAppKey]!.atUtc, _t);
    expect(c.complete, isFalse, reason: '옛 판은 그대로');
  });

  test('지문 꼴 · 확인 항목에 지문 · 두 번 · 신뢰 시각 모름 = 거부', () {
    final ReissueChecklist c = ReissueChecklist.start(<ReissueItem>{
      ReissueItem.googleAccess,
    });
    String? code(
      ReissueChecklist on,
      ReissueItem i,
      String? fp, {
      bool unknown = false,
    }) => on
        .accept(
          i,
          fingerprint: fp,
          priorFingerprints: _prior,
          trustedNowUtc: unknown ? null : _t,
        )
        .$2;
    expect(
      code(c, ReissueItem.kisAppKey, null),
      ReissueCodes.fingerprintRequired,
    );
    expect(
      code(c, ReissueItem.kisAppKey, 'CCCC3333'),
      ReissueCodes.fingerprintRequired,
    );
    expect(
      code(c, ReissueItem.kisAppKey, 'cccc333'),
      ReissueCodes.fingerprintRequired,
    );
    expect(
      code(c, ReissueItem.googleAccess, 'cccc3333'),
      ReissueCodes.fingerprintUnexpected,
    );
    expect(
      code(c, ReissueItem.kisAppKey, 'cccc3333', unknown: true),
      ReissueCodes.trustedTimeUnknown,
    );
    final ReissueChecklist once = c
        .accept(
          ReissueItem.googleAccess,
          fingerprint: null,
          priorFingerprints: _prior,
          trustedNowUtc: _t,
        )
        .$1!;
    expect(code(once, ReissueItem.googleAccess, null), ReissueCodes.duplicate);
    expect(once.entries[ReissueItem.googleAccess]!.fingerprint, isNull);
  });

  group('🆕 R377(미결 446) 다시 기록', () {
    ReissueChecklist put(ReissueChecklist c, ReissueItem i, String? fp) => c
        .accept(
          i,
          fingerprint: fp,
          priorFingerprints: _prior,
          trustedNowUtc: _t,
        )
        .$1!;
    String? code(
      ReissueChecklist c,
      ReissueItem i,
      String? fp, {
      bool unknown = false,
    }) => c
        .accept(
          i,
          fingerprint: fp,
          priorFingerprints: _prior,
          trustedNowUtc: unknown ? null : _t,
        )
        .$2;

    test(
      '🔴 다른 새 값 = 다시 받는다(마지막이 이김) · 같은 값 = DUPLICATE · 옛 값 · 꼴 · 시각 = 거부 그대로',
      () {
        final ReissueChecklist one = put(
          ReissueChecklist.start(const <ReissueItem>{}),
          ReissueItem.kisAppKey,
          'cccc3333',
        );
        expect(
          code(one, ReissueItem.kisAppKey, 'cccc3333'),
          ReissueCodes.duplicate,
        );
        expect(
          code(one, ReissueItem.kisAppKey, _prior.first),
          ReissueCodes.keyReused,
        );
        expect(
          code(one, ReissueItem.kisAppKey, 'CCCC'),
          ReissueCodes.fingerprintRequired,
        );
        expect(
          code(one, ReissueItem.kisAppKey, 'dddd4444', unknown: true),
          ReissueCodes.trustedTimeUnknown,
        );
        final ReissueChecklist two = put(
          one,
          ReissueItem.kisAppKey,
          'dddd4444',
        );
        expect(two.entries, hasLength(1));
        expect(two.entries[ReissueItem.kisAppKey]!.fingerprint, 'dddd4444');
        expect(two.complete, isTrue);
        expect(one.entries[ReissueItem.kisAppKey]!.fingerprint, 'cccc3333');
        // 첫 값으로 되돌아가도 마지막 값과 다르면 받는다.
        final ReissueChecklist back = put(
          two,
          ReissueItem.kisAppKey,
          'cccc3333',
        );
        expect(back.entries[ReissueItem.kisAppKey]!.fingerprint, 'cccc3333');
      },
    );

    test('🔴 다시 열림 = 받은 값 항목만 다시 남음 · 차례가 그 항목으로 · 다시 받으면 그 항목만 닫힌다', () {
      ReissueChecklist c = ReissueChecklist.start(<ReissueItem>{
        ReissueItem.watchdogPingKey,
        ReissueItem.githubPat,
        ReissueItem.supabaseSession,
      });
      c = put(c, ReissueItem.kisAppKey, 'cccc3333');
      c = put(c, ReissueItem.watchdogPingKey, 'dddd4444');
      c = put(c, ReissueItem.supabaseSession, null);
      expect(c.reopened, isEmpty);
      final ReissueChecklist r = c.reopen(ReissueItem.values.toSet());
      expect(r.reopened, <ReissueItem>{
        ReissueItem.kisAppKey,
        ReissueItem.watchdogPingKey,
      });
      expect(r.remaining, <ReissueItem>[
        ReissueItem.kisAppKey,
        ReissueItem.watchdogPingKey,
        ReissueItem.githubPat,
      ]);
      expect(r.secretTurn, ReissueItem.kisAppKey);
      expect(r.entries, hasLength(3), reason: '기록은 그대로');
      expect(c.remaining, <ReissueItem>[ReissueItem.githubPat]);
      final ReissueChecklist k = put(r, ReissueItem.kisAppKey, 'eeee5555');
      expect(k.reopened, <ReissueItem>{ReissueItem.watchdogPingKey});
      expect(k.secretTurn, ReissueItem.watchdogPingKey);
      final ReissueChecklist all = put(
        put(k, ReissueItem.githubPat, 'ffff6666'),
        ReissueItem.watchdogPingKey,
        'abab7777',
      );
      expect(all.complete, isTrue);
      expect(
        all.reopen(<ReissueItem>{ReissueItem.githubPat}).complete,
        isFalse,
      );
    });
  });

  test('받을수록 남은 항목이 줄고 다 받으면 완료', () {
    ReissueChecklist c = ReissueChecklist.start(ReissueItem.values.toSet());
    expect(c.remaining, ReissueItem.values);
    var n = 0;
    for (final ReissueItem i in ReissueItem.values) {
      expect(c.complete, isFalse);
      c = c
          .accept(
            i,
            fingerprint: i.hasSecret ? '0000000${n++}' : null,
            priorFingerprints: _prior,
            trustedNowUtc: _t,
          )
          .$1!;
    }
    expect(c.complete, isTrue);
    expect(c.remaining, isEmpty);
    expect(c.notApplicable, isEmpty);
  });
}
