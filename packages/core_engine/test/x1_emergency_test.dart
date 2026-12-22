// 🆕 E16t3c(R244) — X1-3 비상 앞쪽 복원 전 기록 재료(01 §8 미결 218 ⓒ ⓓ · 06 X1-3).
//
// 🔵 잡는 것: ① 판 이름 꼴 `rec-{한국 날}-{순번}` ② 재발급 적용 = KIS(늘) + 감시 핑 키 + 🆕 GitHub 토큰(D9g2 R361 · 미결 306) +
//    Supabase 로그인(이 앱이 쥐는 것만) ③ 저장 차례로 다시 세우기 = 받음 · 남음 · 끝 ④ 어긋난 기록(같은 항목 둘 · 해당 없음 · 지문 꼴)
//    = FormatException(저널 깨짐).
import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

void main() {
  final DateTime at = DateTime.utc(2026, 11, 21, 15, 30); // 한국 11-22 00:30

  test('판 이름 = 한국 날 · 순번 1 이상', () {
    expect(x1EmergencyRunIdOf(at, 1), 'rec-2026-11-22-1');
    expect(() => x1EmergencyRunIdOf(at, 0), throwsArgumentError);
  });

  test(
    '🔴 적용 = KIS 늘 + 감시 핑 키 + 🆕 GitHub 토큰 + Supabase 로그인 · 나머지 = 해당 없음',
    () {
      final ReissueChecklist c = reissueChecklistOf(const <X1ReissueRecord>[]);
      expect(c.applicable, <ReissueItem>{
        ReissueItem.kisAppKey,
        ReissueItem.watchdogPingKey,
        ReissueItem.githubPat,
        ReissueItem.supabaseSession,
      });
      expect(c.notApplicable, <ReissueItem>[
        ReissueItem.messengerToken,
        ReissueItem.googleAccess,
      ]);
      // 🆕 D9g2(R361 GH1) — GitHub 토큰 = 값이 있는 항목(지문 필수 · 확인만 아님).
      expect(ReissueItem.githubPat.hasSecret, isTrue);
      expect(kX1ReissueUsedServices.contains(ReissueItem.kisAppKey), isFalse);
    },
  );

  test('🆕 R377(미결 446) — 같은 항목 둘 = 마지막 값 · 같은 값 둘 · 확인만 둘 = 어긋난 기록', () {
    X1ReissueRecord r(ReissueItem i, String? fp) =>
        X1ReissueRecord(item: i, fingerprint: fp, atUtc: at);
    final ReissueChecklist c = reissueChecklistOf(<X1ReissueRecord>[
      r(ReissueItem.kisAppKey, '0123abcd'),
      r(ReissueItem.watchdogPingKey, '9999ffff'),
      r(ReissueItem.kisAppKey, '4567abcd'),
    ]);
    expect(c.entries[ReissueItem.kisAppKey]!.fingerprint, '4567abcd');
    expect(c.entries[ReissueItem.watchdogPingKey]!.fingerprint, '9999ffff');
    for (final X1ReissueRecord one in <X1ReissueRecord>[
      r(ReissueItem.kisAppKey, '0123abcd'),
      r(ReissueItem.supabaseSession, null),
    ]) {
      expect(
        () => reissueChecklistOf(<X1ReissueRecord>[one, one]),
        throwsFormatException,
        reason: one.item.wire,
      );
    }
  });

  test('저장 차례로 다시 세운다 · 넷 다 받으면 끝', () {
    final ReissueChecklist one = reissueChecklistOf(<X1ReissueRecord>[
      X1ReissueRecord(
        item: ReissueItem.kisAppKey,
        fingerprint: '0123abcd',
        atUtc: at,
      ),
    ]);
    expect(one.entries.keys, <ReissueItem>[ReissueItem.kisAppKey]);
    expect(one.entries[ReissueItem.kisAppKey]!.fingerprint, '0123abcd');
    expect(one.remaining, <ReissueItem>[
      ReissueItem.watchdogPingKey,
      ReissueItem.githubPat,
      ReissueItem.supabaseSession,
    ]);
    final ReissueChecklist all = reissueChecklistOf(<X1ReissueRecord>[
      X1ReissueRecord(
        item: ReissueItem.supabaseSession,
        fingerprint: null,
        atUtc: at,
      ),
      X1ReissueRecord(
        item: ReissueItem.kisAppKey,
        fingerprint: '0123abcd',
        atUtc: at,
      ),
      X1ReissueRecord(
        item: ReissueItem.watchdogPingKey,
        fingerprint: '9999ffff',
        atUtc: at,
      ),
    ]);
    // 🆕 D9g2(R361 GH1) — GitHub 토큰이 남으면 끝이 아니다(비상 복원 `X1_REISSUE_INCOMPLETE`).
    expect(all.complete, isFalse);
    expect(all.remaining, <ReissueItem>[ReissueItem.githubPat]);
    final ReissueChecklist four = reissueChecklistOf(<X1ReissueRecord>[
      X1ReissueRecord(
        item: ReissueItem.supabaseSession,
        fingerprint: null,
        atUtc: at,
      ),
      X1ReissueRecord(
        item: ReissueItem.kisAppKey,
        fingerprint: '0123abcd',
        atUtc: at,
      ),
      X1ReissueRecord(
        item: ReissueItem.watchdogPingKey,
        fingerprint: '9999ffff',
        atUtc: at,
      ),
      X1ReissueRecord(
        item: ReissueItem.githubPat,
        fingerprint: 'abcd0123',
        atUtc: at,
      ),
    ]);
    expect(four.complete, isTrue);
    expect(four.entries[ReissueItem.githubPat]!.fingerprint, 'abcd0123');
  });

  test('🔴 어긋난 기록 = FormatException', () {
    for (final List<X1ReissueRecord> bad in <List<X1ReissueRecord>>[
      <X1ReissueRecord>[
        X1ReissueRecord(
          item: ReissueItem.kisAppKey,
          fingerprint: '0123abcd',
          atUtc: at,
        ),
        X1ReissueRecord(
          item: ReissueItem.kisAppKey,
          fingerprint: '0123abcd',
          atUtc: at,
        ),
      ],
      // 해당 없음(메신저 토큰 — 🆕 R361 뒤 GitHub 토큰은 적용 항목).
      <X1ReissueRecord>[
        X1ReissueRecord(
          item: ReissueItem.messengerToken,
          fingerprint: '0123abcd',
          atUtc: at,
        ),
      ],
      // GitHub 토큰 = 값이 있는 항목 — 지문 없음 = 어긋남.
      <X1ReissueRecord>[
        X1ReissueRecord(
          item: ReissueItem.githubPat,
          fingerprint: null,
          atUtc: at,
        ),
      ],
      <X1ReissueRecord>[
        X1ReissueRecord(
          item: ReissueItem.kisAppKey,
          fingerprint: 'XYZ',
          atUtc: at,
        ),
      ],
    ]) {
      expect(() => reissueChecklistOf(bad), throwsFormatException);
    }
  });
}
