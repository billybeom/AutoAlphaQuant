// E8b1 — 동결 거래소 캘린더 lib 자산(설계 13 §8 R23 D14 · R24 B2).
//
// 🔵 잡는 것: ① lib 상수 = 원천 JSON(세션 전부 · 범위 · 출처 · 덮어쓰기) ② 생성 파일 머리의 sha256 = 지금 JSON —
//    JSON 을 다시 만들고 lib 를 안 만들면 실패한다 ③ 범위 밖은 «모름»(StateError) ④ 덮어쓰기 휴장일(R15)이 실제로 빠졌다.

import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:crypto/crypto.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'golden/golden_vectors.dart';

void main() {
  for (final Market m in Market.values) {
    final String file = 'sessions_${m.mic.toLowerCase()}.json';
    group('${m.mic} 동결 표', () {
      final Map<String, Object?> doc = loadVector(file);
      final Map<String, Object?> meta = asObject(doc['meta']);
      final List<String> sessions = asStringList(doc['sessions']);
      final ExchangeCalendar cal = frozenExchangeCalendar(m);
      final FrozenCalendarInfo info = frozenCalendarInfo(m);

      test('lib 세션 = 원천 JSON 세션(전부 · 순서 그대로)', () {
        final List<String> range = asStringList(meta['requested_range']);
        expect(cal.coverageStart, TradeDate(range[0]));
        expect(cal.coverageEnd, TradeDate(range[1]));
        expect(info.sessionCount, sessions.length);
        expect(info.sessionCount, meta['count']);
        // 범위 안 모든 날: lib 판정 = JSON 에 있는가.
        final Set<String> set = sessions.toSet();
        String d = range[0];
        int n = 0;
        while (d.compareTo(range[1]) <= 0) {
          expect(cal.isSession(TradeDate(d)), set.contains(d), reason: d);
          if (set.contains(d)) n++;
          d = plusDays(d, 1);
        }
        expect(n, sessions.length);
      });

      test('출처 · 덮어쓰기 = 원천 JSON', () {
        expect(info.source, meta['source']);
        expect(
          info.closedOverrides,
          asObject(meta['closed_overrides'] ?? <String, Object?>{}),
        );
      });
    });
  }

  test('생성 파일 머리의 sha256 = 지금 원천 JSON(다시 만들지 않으면 실패)', () {
    final String head = File('lib/src/calendar/frozen_sessions.dart')
        .readAsLinesSync()
        .take(6)
        .join('\n');
    for (final String mic in <String>['xkrx', 'xnys']) {
      final String sha = sha256
          .convert(File('$kVectorsDir/sessions_$mic.json').readAsBytesSync())
          .toString();
      expect(head, contains('sessions_$mic.json` sha256 `$sha`'), reason: mic);
    }
  });

  test('범위 밖은 «모름» · 덮어쓰기 휴장일은 세션이 아니다(R15)', () {
    final ExchangeCalendar kr = frozenExchangeCalendar(Market.kr);
    expect(() => kr.isSession(const TradeDate('2028-01-03')), throwsStateError);
    expect(() => kr.isSession(const TradeDate('1999-11-30')), throwsStateError);
    expect(kr.isSession(const TradeDate('2026-06-03')), isFalse);
    expect(kr.isSession(const TradeDate('2026-07-17')), isFalse);
    expect(kr.isSession(const TradeDate('2026-06-02')), isTrue);
    expect(
      frozenCalendarInfo(Market.kr).closedOverrides.keys,
      containsAll(<String>['2026-06-03', '2026-07-17']),
    );
    expect(identical(frozenExchangeCalendar(Market.kr), kr), isTrue);
  });

  test('🔴 2027년 한국 평일 휴장일 = 월력요항의 평일 공휴일 전부 + 연말 휴장일(미결 491 · R388)', () {
    // 우주항공청 «2027년 월력요항»(2026-06-29)의 평일 공휴일 · 대체공휴일 + 거래소 연말 휴장일(12-31).
    // 표를 다시 만들 때 라이브러리가 빠뜨리거나 잘못 넣은 날이 있으면 여기서 실패한다.
    const List<String> official = <String>[
      '2027-01-01',
      '2027-02-08',
      '2027-02-09', // 설날 대체
      '2027-03-01',
      '2027-05-03', // 노동절 대체
      '2027-05-05',
      '2027-05-13',
      '2027-07-19', // 제헌절 대체
      '2027-08-16', // 광복절 대체
      '2027-09-14',
      '2027-09-15',
      '2027-09-16',
      '2027-10-04', // 개천절 대체
      '2027-10-11', // 한글날 대체
      '2027-12-27', // 기독탄신일 대체
      '2027-12-31', // 연말 휴장일
    ];
    final ExchangeCalendar kr = frozenExchangeCalendar(Market.kr);
    final List<String> closed = <String>[
      for (
        DateTime d = DateTime.utc(2027);
        d.year == 2027;
        d = d.add(const Duration(days: 1))
      )
        if (d.weekday <= DateTime.friday) d.toIso8601String().substring(0, 10),
    ].where((String d) => !kr.isSession(TradeDate(d))).toList();
    expect(closed, official);
    // 4월 월말 계획의 다음 세션(계획을 세우고 처음 주문하는 날)은 쉬는 월요일이 아니라 화요일이다.
    expect(
      kr.nextSession(const TradeDate('2027-04-30')),
      const TradeDate('2027-05-04'),
    );
    expect(
      frozenCalendarInfo(Market.kr).closedOverrides.keys,
      containsAll(<String>['2027-05-03', '2027-07-19']),
    );
  });
}
