// 🆕 미결 275(설계 13 §8 R299) — 원장을 열지 못한 기동의 FGS 알림 — 모르는 것(모드 · 대사)을 짓지 않는다.

import 'package:core_engine/core_engine.dart' show kAdvisoryMarker, kSimMarker;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';
import 'package:trading_runtime/trading_runtime.dart';

void main() {
  test('🔴 글자 = 받은 것 그대로 · BLOCKED · ops_status · 탭 = 알림 수신함', () {
    final FgsNotice n = buildFgsLedgerRefusedNotice('DB_OPEN_FAILED');
    expect(n.text, 'DB_OPEN_FAILED');
    expect(n.level, UiLevel.blocked);
    expect(n.channel, FgsChannel.opsStatus);
    expect(n.link, AppRoutes.alertsInbox);
  });

  test('🔴 모드 표지 · 대사 · 리밸런싱 · 손익 0 — 원장이 없어 모른다', () {
    final String text = buildFgsLedgerRefusedNotice('  X · Y  ').text;
    expect(text, 'X · Y');
    for (final String unknown in <String>[
      kSimMarker,
      kAdvisoryMarker,
      '대사',
      '리밸런싱',
      '정상',
    ]) {
      expect(text, isNot(contains(unknown)), reason: unknown);
    }
  });

  test('🔴 빈 글자 = ArgumentError(까닭 없는 알림을 띄우지 않는다)', () {
    for (final String blank in <String>['', '   ', '\n']) {
      expect(() => buildFgsLedgerRefusedNotice(blank), throwsArgumentError);
    }
  });

  test('기동 거부 알림(모드를 아는 것)과 글자가 다르다 → 전이로 다시 띄운다', () {
    final FgsNotice refused = buildFgsLedgerRefusedNotice('DB_OPEN_FAILED');
    final FgsNotice known = buildFgsNotice(
      const FgsStatus(
        level: UiLevel.blocked,
        runMode: RunMode.live,
        operatingMode: OperatingMode.autoTrade,
        headline: 'DB_OPEN_FAILED',
      ),
    );
    expect(shouldRepostFgs(known, refused), isTrue);
    expect(shouldRepostFgs(refused, refused), isFalse);
    expect(
      shouldRepostFgs(refused, buildFgsLedgerRefusedNotice('DB_OPEN_FAILED')),
      isFalse,
    );
  });
}
