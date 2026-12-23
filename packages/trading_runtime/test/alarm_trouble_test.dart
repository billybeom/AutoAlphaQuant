// 🆕 미결 449 ⓐⓑ(설계 13 §8 R380) — 다음 알람이 걸리지 않았을 때의 상시 알림 · 감시 보드 행 · 달력이 끝난 뒤의 보드 재료.

import 'package:core_engine/core_engine.dart'
    show
        JobRunEntry,
        Market,
        RemoteCheck,
        frozenExchangeCalendar,
        kAdvisoryMarker,
        kSimMarker;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';
import 'package:trading_runtime/trading_runtime.dart';

DateTime _kst(int y, int m, int d, int h, int min) =>
    DateTime.utc(y, m, d, h, min).subtract(const Duration(hours: 9));

(String, String, UiLevel, String, String?) _cell(WatchdogCheck c) =>
    (c.label, c.stateLabel, c.level, c.lastPingText, c.graceText);

void main() {
  final JobCalendars cals = JobCalendars(
    kr: frozenExchangeCalendar(Market.kr),
    us: frozenExchangeCalendar(Market.us),
  );

  group('AlarmTrouble', () {
    test('없음 = 탈 없음 · 실패 · 못 정한 작업은 각각 탈이다 · 같은 내용 = 같은 값', () {
      expect(AlarmTrouble.none.any, isFalse);
      expect(const AlarmTrouble().any, isFalse);
      expect(const AlarmTrouble(notSet: true).any, isTrue);
      expect(const AlarmTrouble(unplanned: <String>['kr_order']).any, isTrue);
      expect(
        AlarmTrouble(unplanned: <String>['kr_order'].toList()),
        AlarmTrouble(unplanned: <String>['kr_order'].toList()),
      );
      expect(
        const AlarmTrouble(unplanned: <String>['kr_order']),
        isNot(const AlarmTrouble(unplanned: <String>['us_data'])),
      );
      expect(const AlarmTrouble(notSet: true), isNot(AlarmTrouble.none));
      expect(
        AlarmTrouble(unplanned: <String>['kr_order'].toList()).hashCode,
        AlarmTrouble(unplanned: <String>['kr_order'].toList()).hashCode,
      );
    });
  });

  group('상시 알림', () {
    test('🔴 모드 모름 · 계약 글자 그대로 · ACT · ops_status · 탭 = 감시 보드', () {
      final FgsNotice n = buildFgsAlarmNotice();
      expect(n.text, '모드 모름 · 다음 알람을 설정하지 못했습니다');
      expect(n.level, UiLevel.act);
      expect(n.channel, FgsChannel.opsStatus);
      expect(n.link, AppRoutes.opsWatchdog);
    });

    test('🔴 모드를 알면 그 표지(실전 × 자동 매매 = 표지 0) — 네 조합', () {
      String text(RunMode r, OperatingMode o) =>
          buildFgsAlarmNotice(mode: (run: r, op: o)).text;
      const String t = EngineWakeText.alarmNotSet;
      expect(text(RunMode.live, OperatingMode.autoTrade), t);
      expect(
        text(RunMode.simInternal, OperatingMode.autoTrade),
        '$kSimMarker 실행 중 · $t',
      );
      expect(
        text(RunMode.live, OperatingMode.advisory),
        '$kAdvisoryMarker 실행 중 · $t',
      );
      expect(
        text(RunMode.simInternal, OperatingMode.advisory),
        '$kSimMarker · $kAdvisoryMarker 실행 중 · $t',
      );
    });
  });

  group('감시 보드 행', () {
    test('탈 없음 = 행 0', () {
      expect(alarmBoardRowsFor(AlarmTrouble.none), isEmpty);
    });

    test('🔴 거는 일 실패 = 한 행 — 무엇 · 뜻 · 할 일(앱 열기)', () {
      final WatchdogCheck r = alarmBoardRowsFor(
        const AlarmTrouble(notSet: true),
      ).single;
      expect(_cell(r), (
        '다음 알람',
        '다음 알람을 설정하지 못했습니다',
        UiLevel.act,
        '이대로면 정해진 시각에 작업이 시작되지 않습니다.',
        '운영 폰에서 앱을 열면 다시 설정합니다. 그래도 이 표시가 남으면 폰을 다시 켜 주세요.',
      ));
      expect(r.stateCode, 'ALARM_NOT_SET');
      expect(r.route, isNull);
    });

    test('🔴 시각을 못 정한 작업 = 이름을 보인다(잡 표 순 · 겹침 0) · 할 일(앱 새 판)', () {
      final WatchdogCheck r = alarmBoardRowsFor(
        const AlarmTrouble(
          unplanned: <String>['seasonal_a', 'daily_reconcile', 'seasonal_a'],
        ),
      ).single;
      expect(_cell(r), (
        '다음 알람',
        '다음 알람을 설정하지 못했습니다',
        UiLevel.act,
        '다음 시각을 정하지 못한 작업: 잔고 대조 작업 · 계절 판정',
        '앱을 새 버전으로 올려 주세요.',
      ));
      expect(r.stateCode, 'ALARM_UNPLANNED');
      // 잡 이름(영문)은 화면에 나가지 않는다.
      expect(r.lastPingText, isNot(matches(RegExp('[A-Za-z_]'))));
    });

    test('🔴 이름표에 없는 작업도 조용히 빠지지 않는다', () {
      final WatchdogCheck r = alarmBoardRowsFor(
        const AlarmTrouble(unplanned: <String>['new_job', 'kr_order']),
      ).single;
      expect(r.lastPingText, '다음 시각을 정하지 못한 작업: 주문 작업 · new_job');
    });

    test('둘 다 = 두 행(할 일이 달라 가른다) · 식별자는 서로 다르고 잡 이름이 없다', () {
      final List<WatchdogCheck> rs = alarmBoardRowsFor(
        const AlarmTrouble(notSet: true, unplanned: <String>['kr_order']),
      );
      expect(rs.map((WatchdogCheck r) => r.stateCode), <String>[
        'ALARM_NOT_SET',
        'ALARM_UNPLANNED',
      ]);
      expect(rs.map((WatchdogCheck r) => r.checkId).toSet(), hasLength(2));
      for (final WatchdogCheck r in rs) {
        expect(r.checkId, startsWith('wd_alarm'));
        expect(r.checkId, isNot(contains('kr_order')));
      }
    });

    test('🔴 보드 = 알람 행이 맨 앞 · 잡 행은 그대로(식별자 · 차례) · 행이 있으면 빈 보드 글자 0', () {
      final DateTime now = _kst(2026, 12, 22, 21, 0);
      final List<WatchdogBoardInput> jobs = watchdogBoardInputsFor(
        run: RunMode.simInternal,
        op: OperatingMode.autoTrade,
        calendars: cals,
        nowUtc: now,
        entriesOf: (_) => const <JobRunEntry>[],
      );
      WatchdogBoardVm board(
        List<WatchdogBoardInput> rows,
        List<WatchdogCheck> alarms,
      ) => buildWatchdogBoard(
        rows: rows,
        alarmRows: alarms,
        nowUtc: now,
        holiday: false,
        remote: const <RemoteCheck>[],
      );
      final List<WatchdogCheck> alarms = alarmBoardRowsFor(
        const AlarmTrouble(notSet: true),
      );
      final WatchdogBoardVm plain = board(jobs, const <WatchdogCheck>[]);
      final WatchdogBoardVm got = board(jobs, alarms);
      expect(got.rows, <WatchdogCheck>[...alarms, ...plain.rows]);
      expect(plain.rows, isNotEmpty);
      final WatchdogBoardVm only = board(const <WatchdogBoardInput>[], alarms);
      expect(only.rows, alarms);
      expect(only.emptyLabel, isNull);
    });
  });

  group('🔴 달력이 끝날 때의 보드 재료', () {
    // 달력 끝 = 2027-12-31 — 마지막 세션 뒤에는 다음 회차를 정할 수 없다.
    final DateTime last = _kst(2027, 12, 31, 23, 30);

    List<WatchdogBoardInput> rows(
      DateTime now, {
      void Function(String job)? onUnplannable,
    }) => watchdogBoardInputsFor(
      run: RunMode.simInternal,
      op: OperatingMode.autoTrade,
      calendars: cals,
      nowUtc: now,
      entriesOf: (_) => const <JobRunEntry>[],
      onUnplannable: onUnplannable,
    );

    test('받는 곳이 없으면 지금처럼 던진다(조용히 줄이지 않는다)', () {
      expect(() => rows(last), throwsStateError);
    });

    test('🔴 받는 곳이 있으면 못 정한 작업을 넘기고 이미 온 회차의 행은 남긴다', () {
      final List<String> missing = <String>[];
      final List<WatchdogBoardInput> rs = rows(
        last,
        onUnplannable: missing.add,
      );
      expect(missing, contains('kr_order'));
      expect(missing.toSet(), hasLength(missing.length));
      // 12-31 이 휴장이어도 14일 안의 마지막 회차 판정은 그대로다.
      expect(
        rs.map((WatchdogBoardInput r) => r.label),
        contains(kJobWatchdogLabels['kr_order']),
      );
    });

    test('🔴 달력 끝 앞뒤 어느 날에도 던지지 않는다 · 넘긴 작업 = 다음 회차를 못 정하는 작업(계획과 같은 판정)', () {
      bool plannable(JobSpec s, DateTime at) {
        try {
          nextOccurrence(s, cals, at);
          return true;
        } on StateError {
          return false;
        }
      }

      final Set<String> board = <String>{
        for (final s in watchdogCheckSpecsFor(
          RunMode.simInternal,
          OperatingMode.autoTrade,
        ))
          s.slug,
      };
      bool seen = false;
      for (
        DateTime d = _kst(2027, 11, 25, 12, 0);
        d.isBefore(_kst(2028, 3, 1, 0, 0));
        d = d.add(const Duration(days: 1))
      ) {
        final List<String> missing = <String>[];
        rows(d, onUnplannable: missing.add);
        final Set<String> want = <String>{
          for (final JobSpec s in kJobTable)
            if (board.contains(
                  watchdogCheckName(
                    RunMode.simInternal,
                    OperatingMode.autoTrade,
                    s.job,
                  ),
                ) &&
                !plannable(s, d))
              s.job,
        };
        expect(missing.toSet(), want, reason: '$d');
        seen = seen || want.isNotEmpty;
      }
      expect(seen, isTrue, reason: '공허 방지');
    });

    test('달력 안이면 부르지 않는다', () {
      final List<String> missing = <String>[];
      rows(_kst(2026, 12, 22, 21, 0), onUnplannable: missing.add);
      expect(missing, isEmpty);
    });
  });
}
