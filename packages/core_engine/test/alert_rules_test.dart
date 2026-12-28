// E13h1 — 알림 등급 · 묶음 키 · P0 ack 사다리 · 확인 판정(설계 13 §8 R68 H2~H5).
//
// 🔵 잡는 것: ① 등급 표 = 04 §5-3 표 그대로(P0 7 · P1 12 · P2 5) + 계약 잠정 1 + 제안 6(🆕 E14b 재개 3) · 계약 코드 전부 덮음
//    ② 모르는 코드 = 오류 ③ 사다리 = P0 ∧ 손절 안내 아님 ④ 묶음 키 · id = 한국 날(15:00Z 경계)
//    ⑤ 사다리 경계(15분 · 60분) · 건너뛰기 0 · 확인 = 멈춤 ⑥ 확인 판정.
import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show AlertCodes, AlertLevel;
import 'package:test/test.dart';

final DateTime _t0 = DateTime.utc(2026, 11, 5, 1);

List<int> _due(
  Duration elapsed, {
  Set<int> done = const <int>{},
  bool acked = false,
}) => dueEscalationSteps(
  raisedAtUtc: _t0,
  nowUtc: _t0.add(elapsed),
  acked: acked,
  done: done,
);

void main() {
  test(
    '🔴 등급 표 = 04 §5-3 그대로 + 계약 잠정 1 + 제안 6 + 🆕 v1.27 등재 5(파생 FORK 1 · E3d 4)',
    () {
      List<String> of(AlertLevel l) =>
          (kAlertLevels.entries
              .where((MapEntry<String, AlertLevel> e) => e.value == l)
              .map((MapEntry<String, AlertLevel> e) => e.key)
              .toList()
            ..sort());
      expect(of(AlertLevel.p0), <String>[
        'ADVICE_EXIT_URGENT',
        'ADVICE_REVOKED',
        'ADVICE_SUPPRESSED',
        'BREAKER_STOPPED',
        'BROKER_AUTH_FAILED',
        'DERIVED_FORK',
        'KILL_SWITCH_ACK_MISMATCH',
        'KILL_SWITCH_CANCEL_INCOMPLETE',
        'LEDGER_INTEGRITY_BROKEN',
        'MAINTENANCE_RESUME_FAILED',
        'ORDER_OUTCOME_UNKNOWN',
        'RECON_MISMATCH',
        'RESUME_TRADING_HALTED',
      ]);
      expect(of(AlertLevel.p1), <String>[
        'ADVICE_DUE_SOON',
        'ADVICE_ISSUED',
        'BACKUP_STALE',
        // 🆕 미결 409(계약 v1.52 · 01 §60) — 바깥 백업 올리기 거부 3(잠정 P1).
        'BACKUP_UPLOAD_CONFLICT',
        'BACKUP_UPLOAD_SECRET_BLOCKED',
        'BACKUP_UPLOAD_TOO_LARGE',
        'DATA_SOURCE_DOWN',
        'DEFENSIVE_FLOOR_BREACHED',
        'FINANCIAL_INCOME_CAP_EXCEEDED',
        'GOLD_SHARE_HIGH',
        'HANDOVER_COMMITTED',
        'HANDOVER_COOLING_ACTIVE',
        'LEDGER_TRUST_DOWNGRADE',
        'MAINTENANCE_WINDOW_OVERDUE',
        'MANUAL_FILL_REJECTED',
        // 🆕 미결 644 ⓐ(계약 v1.66 · 01 §74) — 운영 권한 없음(잠정 P1).
        'OPERATOR_LEASE_REFUSED',
        'ORDER_REJECTED',
        // 🆕 R417(계약 v1.62 · 01 §70) — 계획한 주문이 끝내 나가지 못함(03 §5-4 «버리고 P1»).
        'PLANNED_ORDERS_MISSED',
        'READ_MODEL_PUSH_REJECTED',
        'READ_MODEL_PUSH_SECRET_BLOCKED',
        'REBALANCE_D1',
        'RESUME_COMPLETED',
        'STALE_ORDERS_HELD',
        'STOPPED_RELEASE_ELIGIBLE',
        // 🆕 미결 433(계약 v1.53 · 01 §61) — 뷰어 명령 받지 못함(잠정 P1).
        'VIEWER_COMMAND_PULL_BLOCKED',
        'WATCHDOG_LATE',
      ]);
      expect(of(AlertLevel.p2), <String>[
        'ADVICE_EXPIRED',
        'CONTRIBUTION_CHANGED',
        'DEPOSIT_REMINDER',
        'KRW_LIQUIDITY_LOW',
        'MONTHLY_REPORT_PUBLISHED',
        'MONTHLY_REPORT_REVIEW_PENDING',
        'REBALANCE_D7',
        'RESUME_DATA_GAP',
        'SELF_AUDIT_DUE',
        // 🆕 미결 433(계약 v1.53 · 01 §61) — 뷰어 명령 처리 못 함(잠정 P2).
        'VIEWER_COMMAND_HANDLER_FAILED',
      ]);
      // 계약 코드 전부 등급이 있다 · 🆕 v1.18(앱 01 §27 · K-z) — 제안 6 = 계약 등재 → 표 밖 0.
      // 🆕 E16f3a — 등재 대기 제안 1 = `DERIVED_FORK`(R130 L6) · E3d 제안 4(R177) — 🆕 계약 v1.27(01 §36 K188) 등재 → 표 밖 0.
      // 🆕 계약 v1.39(앱 01 §48 K344 · K348) — 계약 먼저 등재한 묶음 2(킬스위치 확인 · push) = 엔진 등급 · 글자 대기(미결 243).
      // 🆕 미결 243 ⓒ(R273) — push 2 = 등급 · 글자 실림 → 예외 = 킬스위치 확인 1만(B-03 · 실전 커밋 창 전).
      // 🆕 미결 243 ⓒ(R276) — 킬스위치 확인 1 = 등급(P0) · 글자 실림 → 예외 0(계약 코드 전부 등급이 있다).
      expect(AlertCodes.values.every(kAlertLevels.containsKey), isTrue);
      expect(AlertCodes.readModelPush.every(kAlertLevels.containsKey), isTrue);
      expect(alertLevelOf(AlertCodes.killSwitchAckMismatch), AlertLevel.p0);
      expect(
        alertLevelOf(AlertCodes.killSwitchCancelIncomplete),
        AlertLevel.p0,
      );
      // 🆕 미결 321(계약 v1.51 · 01 §59) — 월간 리포트 발행 2 = P2.
      expect(
        <AlertLevel>[
          for (final String c in AlertCodes.monthlyReport) alertLevelOf(c),
        ],
        <AlertLevel>[AlertLevel.p2, AlertLevel.p2],
      );
      // 🆕 미결 409(계약 v1.52 · 01 §60) — 바깥 백업 올리기 거부 3 = 잠정 P1(`BACKUP_STALE` 과 같은 층 · 사다리 없음).
      expect(AlertCodes.backupUpload, hasLength(3));
      for (final String c in AlertCodes.backupUpload) {
        expect(alertLevelOf(c), AlertLevel.p1, reason: c);
        expect(alertHasLadder(c), isFalse, reason: c);
      }
      expect(alertLevelOf(AlertCodes.backupStale), AlertLevel.p1);
      // 🆕 미결 433(계약 v1.53 · 01 §61) — 뷰어 명령 소비 2 = 받지 못함 P1(그 깨어남 주문 잡 막음) · 처리 못 함 P2 · 사다리 없음.
      expect(AlertCodes.viewerCommand, hasLength(2));
      expect(alertLevelOf(AlertCodes.viewerCommandPullBlocked), AlertLevel.p1);
      expect(
        alertLevelOf(AlertCodes.viewerCommandHandlerFailed),
        AlertLevel.p2,
      );
      for (final String c in AlertCodes.viewerCommand) {
        expect(alertHasLadder(c), isFalse, reason: c);
      }
      expect(
        kAlertLevels.keys.where((String c) => !AlertCodes.values.contains(c)),
        isEmpty,
      );
      // 엔진 상수 = 계약 상수 글자(K190 — 엔진은 제 상수를 그대로 둔다).
      expect(kDerivedForkAlertCode, AlertCodes.derivedFork);
      expect(kDefensiveFloorAlertCode, AlertCodes.defensiveFloorBreached);
      expect(kGoldShareAlertCode, AlertCodes.goldShareHigh);
      expect(kFinancialIncomeAlertCode, AlertCodes.financialIncomeCapExceeded);
      expect(kKrwLiquidityAlertCode, AlertCodes.krwLiquidityLow);
    },
  );

  test('🔴 모르는 코드 = 오류(등급을 지어내지 않는다)', () {
    expect(alertLevelOf('ORDER_REJECTED'), AlertLevel.p1);
    expect(() => alertLevelOf('SOMETHING_NEW'), throwsArgumentError);
    expect(() => alertHasLadder('SOMETHING_NEW'), throwsArgumentError);
  });

  test('사다리 = P0 ∧ 손절 안내 아님', () {
    expect(alertHasLadder('ORDER_OUTCOME_UNKNOWN'), isTrue);
    expect(alertHasLadder('BREAKER_STOPPED'), isTrue);
    expect(alertHasLadder('RESUME_TRADING_HALTED'), isTrue);
    expect(alertHasLadder('KILL_SWITCH_ACK_MISMATCH'), isTrue);
    // 🆕 R325(미결 310) — 실계좌 취소 못 끝냄 = 남은 주문이 체결될 수 있다 → 사다리.
    expect(alertHasLadder('KILL_SWITCH_CANCEL_INCOMPLETE'), isTrue);
    expect(alertHasLadder('RESUME_COMPLETED'), isFalse);
    expect(alertHasLadder('ADVICE_EXIT_URGENT'), isFalse);
    expect(alertHasLadder('ORDER_REJECTED'), isFalse);
    expect(alertHasLadder('PLANNED_ORDERS_MISSED'), isFalse);
    expect(alertHasLadder('OPERATOR_LEASE_REFUSED'), isFalse);
    expect(alertHasLadder('ADVICE_EXPIRED'), isFalse);
    expect(alertHasLadder('MONTHLY_REPORT_REVIEW_PENDING'), isFalse);
  });

  test('묶음 키 · id = 한국 날 · 낸 곳 · 코드(15:00Z 경계)', () {
    final DateTime before = DateTime.utc(2026, 11, 5, 14, 59);
    final DateTime after = DateTime.utc(2026, 11, 5, 15);
    expect(
      alertDedupeKey(
        code: 'WATCHDOG_LATE',
        source: 'kr_order',
        raisedAtUtc: before,
      ),
      '2026-11-05|kr_order|WATCHDOG_LATE',
    );
    expect(
      alertDedupeKey(
        code: 'WATCHDOG_LATE',
        source: 'kr_order',
        raisedAtUtc: after,
      ),
      '2026-11-06|kr_order|WATCHDOG_LATE',
    );
    expect(
      alertIdOf(code: 'WATCHDOG_LATE', source: 'kr_order', raisedAtUtc: before),
      'AL-2026-11-05-kr_order-WATCHDOG_LATE',
    );
    expect(
      alertIdOf(code: 'WATCHDOG_LATE', source: 'kr_order', raisedAtUtc: after),
      'AL-2026-11-06-kr_order-WATCHDOG_LATE',
    );
  });

  test('🔴 사다리 경계 · 건너뛰기 0 · 확인 = 멈춤', () {
    const Duration ms = Duration(milliseconds: 1);
    expect(_due(const Duration(minutes: 15) - ms), isEmpty);
    expect(_due(const Duration(minutes: 15)), <int>[1]);
    expect(_due(const Duration(minutes: 60) - ms), <int>[1]);
    expect(_due(const Duration(minutes: 60)), <int>[1, 2]);
    expect(_due(const Duration(hours: 9)), <int>[1, 2]);
    expect(_due(const Duration(minutes: 60), done: <int>{1}), <int>[2]);
    expect(_due(const Duration(minutes: 60), done: <int>{1, 2}), isEmpty);
    expect(_due(const Duration(minutes: 30), done: <int>{1}), isEmpty);
    expect(_due(const Duration(hours: 9), acked: true), isEmpty);
    // 시계가 뒤로 가도(음수 경과) 오르지 않는다.
    expect(_due(const Duration(minutes: -5)), isEmpty);
    expect(kAckLadder, <Duration>[
      const Duration(minutes: 15),
      const Duration(minutes: 60),
    ]);
  });

  test('확인 판정 = 사다리가 걸린 알림만 · 아니면 INPUT_INVALID', () {
    expect(alertAckRejectCode(code: 'RECON_MISMATCH'), isNull);
    for (final String? c in <String?>[
      null,
      'ADVICE_EXIT_URGENT',
      'ORDER_REJECTED',
      'REBALANCE_D7',
    ]) {
      expect(alertAckRejectCode(code: c), 'INPUT_INVALID', reason: c);
    }
  });
}
