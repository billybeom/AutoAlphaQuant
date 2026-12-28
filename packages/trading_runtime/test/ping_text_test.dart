// 🆕 R454 — 텔레그램 · 메일에 그대로 실리는 신호 메모(설계 13 §8 R454).

import 'package:core_engine/core_engine.dart'
    show EquitySnapshotError, ModeGuardRejected;
import 'package:test/test.dart';
import 'package:trading_runtime/src/jobs/ping_text.dart';

class _Unread implements Exception {
  @override
  String toString() => 'KisSessionUnavailable: 키 세트가 없다';
}

void main() {
  test('때 = 작업이 시작된 한국 시각 · 날이 넘어가도 맞다', () {
    expect(
      pingStamped(DateTime.utc(2026, 12, 28, 11, 30), PingText.done),
      '[12월 28일 20:30] 작업을 마쳤습니다.',
    );
    expect(
      pingStamped(DateTime.utc(2026, 12, 31, 22), PingText.started),
      '[1월 1일 07:00] 작업을 시작했습니다.',
    );
  });

  test('이유 = 한글이 든 까닭은 영어 껍데기를 벗긴다', () {
    expect(
      pingReasonOf(const EquitySnapshotError('체결을 아직 확인하지 못한 주문이 2건 있습니다.')),
      '체결을 아직 확인하지 못한 주문이 2건 있습니다.',
    );
    expect(pingReasonOf(_Unread()), '키 세트가 없다');
    expect(pingReasonOf(StateError('알람 설정')), '알람 설정');
    expect(pingReasonOf(ArgumentError('현금 계좌가 없다')), '현금 계좌가 없다');
    // 안쪽 괄호는 남는다.
    expect(
      pingReasonOf(const EquitySnapshotError('지난 주문이 있습니다. (2026-08-04)')),
      '지난 주문이 있습니다. (2026-08-04)',
    );
  });

  test('🔴 영어뿐인 오류 · 거부 코드는 원문 그대로(진단을 잃지 않는다) · 200자 상한', () {
    expect(
      pingReasonOf(const ModeGuardRejected('MODE_COMBO')),
      'ModeGuardRejected(MODE_COMBO)',
    );
    expect(pingReasonOf(StateError('boom')), 'Bad state: boom');
    final String long = pingReasonOf(StateError('가' * 300));
    expect(long.length, 201);
    expect(long, endsWith('…'));
  });

  test('실패 메모 = 한 문장 + 줄 바꿔 이유', () {
    expect(
      pingFailureText(PingText.failed, StateError('시세를 받지 못했습니다.')),
      '작업이 실패했습니다.\n이유: 시세를 받지 못했습니다.',
    );
  });
}
