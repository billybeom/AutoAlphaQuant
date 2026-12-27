// 🆕 R446(01 §8 미결 579 · 13 §8 R431 OD3 · OD4) — 멈춤 표시가 서 있는 동안 다음 재개 회차가 이어받는 모드.
//
// 🔵 잡는 것: ① 안전 정지는 날이 바뀌어도 그대로 · 사람이 확인한 뒤에만 보수 ② 관찰은 끝난 하루 뒤 보수(그날 안 · 끊긴 회차 = 관찰)
//    ③ 보수는 평상으로 가벼워지지 않는다 ④ 오늘 잰 모드가 더 무거우면 그쪽 ⑤ 평상 = 오늘 잰 대로
import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show ResumeMode, ResumeReleaseResultCodes;
import 'package:test/test.dart';

ResumeMode _next(
  ResumeMode held,
  ResumeMode measured, {
  bool finished = true,
  bool sameDay = false,
  bool released = false,
}) => resumeCarriedModeOf(
  measured: measured,
  held: held,
  heldFinished: finished,
  sameDay: sameDay,
  released: released,
);

void main() {
  const ResumeMode normal = ResumeMode.normal;
  const ResumeMode conservative = ResumeMode.conservative;
  const ResumeMode dry = ResumeMode.recoveryDry;
  const ResumeMode full = ResumeMode.recoveryFull;

  test('🔴 안전 정지 — 오늘 잰 공백이 무엇이든 사람이 확인하기 전에는 안전 정지', () {
    for (final ResumeMode m in ResumeMode.values) {
      for (final bool same in <bool>[true, false]) {
        expect(_next(full, m, sameDay: same), full, reason: '$m · $same');
      }
    }
  });

  test('안전 정지 — 사람이 확인했으면 보수 · 그 뒤 다시 오래 쉬었으면 그 모드', () {
    expect(_next(full, normal, released: true), conservative);
    expect(_next(full, conservative, released: true), conservative);
    expect(_next(full, dry, released: true), dry);
    expect(_next(full, full, released: true), full);
  });

  test('관찰 — 끝난 하루 뒤 보수(평상이 아니다)', () {
    expect(_next(dry, normal), conservative);
    expect(_next(dry, conservative), conservative);
    expect(_next(dry, dry), dry);
    expect(_next(dry, full), full);
  });

  test('관찰 — 그날 안 · 끝나지 않은 회차는 아직 관찰', () {
    expect(_next(dry, normal, sameDay: true), dry);
    expect(_next(dry, normal, finished: false), dry);
    expect(_next(dry, full, sameDay: true), full);
  });

  test('보수 — 멈춤이 풀리기 전에는 평상으로 가벼워지지 않는다', () {
    expect(_next(conservative, normal), conservative);
    expect(_next(conservative, normal, sameDay: true), conservative);
    expect(_next(conservative, dry), dry);
  });

  test('평상 = 오늘 잰 대로', () {
    for (final ResumeMode m in ResumeMode.values) {
      expect(_next(normal, m), m);
    }
  });

  group('안전 정지 확인을 받을 수 있나', () {
    String? code({
      bool stopped = true,
      ResumeMode? mode = full,
      bool finished = true,
      bool released = false,
      int recon = 0,
      int unknown = 0,
      int residual = 0,
    }) => resumeReleaseRejectCode(
      stopped: stopped,
      mode: mode,
      finished: finished,
      released: released,
      preconditions: ResumePreconditions(
        reconMismatches: recon,
        unknownOrders: unknown,
        residualOrders: residual,
      ),
    );

    test('🔴 안전 정지로 끝난 회차 + 막는 것 0 = 받는다', () => expect(code(), isNull));

    test('안전 정지가 아니다 — 멈춤 표시 없음 · 다른 모드 · 회차 없음 · 아직 도는 회차', () {
      for (final String? c in <String?>[
        code(stopped: false),
        code(mode: null),
        for (final ResumeMode m in <ResumeMode>[normal, conservative, dry])
          code(mode: m),
        code(finished: false),
        // 확인했어도 안전 정지가 아니면 먼저 «아니다».
        code(stopped: false, released: true),
      ]) {
        expect(c, ResumeReleaseResultCodes.notStopped);
      }
    });

    test('이미 확인 · 막는 것(대사 → 결과 모르는 주문 → 처리 중 주문 차례)', () {
      expect(code(released: true, recon: 1), ResumeReleaseResultCodes.already);
      expect(
        code(recon: 1, unknown: 1, residual: 1),
        ResumeReasonCodes.reconMismatch,
      );
      expect(code(unknown: 1, residual: 1), ResumeReasonCodes.unknownOrders);
      expect(code(residual: 1), ResumeReasonCodes.residualOrders);
    });
  });
}
