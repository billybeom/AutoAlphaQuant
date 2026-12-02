// 🆕 미결 275(설계 13 §8 R299 · R314) — 원장을 열지 못한 기동의 FGS 알림 — 모르는 것(모드 · 대사)을 짓지 않는다.

import 'package:core_engine/core_engine.dart' show kAdvisoryMarker, kSimMarker;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';
import 'package:trading_runtime/trading_runtime.dart';

const List<LedgerOpenGuide> _guides = <LedgerOpenGuide>[
  LedgerOpenRefusalText.appTooOld,
  LedgerOpenRefusalText.checkStorage,
  LedgerOpenRefusalText.askSupport,
  LedgerOpenRefusalText.damagedLedger,
];

FgsNotice _notice([
  LedgerOpenGuide guide = LedgerOpenRefusalText.askSupport,
  String code = 'LEDGER_NOT_OURS',
]) => buildFgsLedgerRefusedNotice(guide: guide, code: code);

void main() {
  test(
    '🔴 글자 = «모드 모름» · 머리 · «앱 데이터를 지우지 마세요» · 코드 — BLOCKED · ops_status',
    () {
      final FgsNotice n = _notice();
      expect(
        n.text,
        '모드 모름 · 장부를 열지 못해 멈춤 — 지원을 요청해 주세요 · '
        '앱을 지우거나 앱 데이터를 지우지 마세요 — 기록이 사라집니다 · LEDGER_NOT_OURS',
      );
      expect(n.level, UiLevel.blocked);
      expect(n.channel, FgsChannel.opsStatus);
      expect(n.link, AppRoutes.alertsInbox);
    },
  );

  test('🔴 할 일 넷 모두 같은 꼴 — 머리 그대로 · 꼬리 · 코드(앞뒤 빈칸은 다듬는다)', () {
    for (final LedgerOpenGuide g in _guides) {
      final FgsNotice n = _notice(g, '  DB_OPEN_FAILED\n');
      expect(
        n.text,
        '${ModeMarkerText.unknown} · ${g.headline} · '
        '${LedgerOpenRefusalText.keepData} · DB_OPEN_FAILED',
      );
      // 🔴 X1 로 보내지 않는다 — 복원 글자여도 탭은 알림 수신함.
      expect(n.link, AppRoutes.alertsInbox);
      expect(n.channel, FgsChannel.opsStatus);
    }
  });

  test('🔴 모의 · 안내 표지 · 대사 · 리밸런싱 · «정상» 0 — 원장이 없어 모른다', () {
    for (final LedgerOpenGuide g in _guides) {
      final String text = _notice(g).text;
      for (final String unknown in <String>[
        kSimMarker,
        kAdvisoryMarker,
        '대사',
        '리밸런싱',
        '정상',
      ]) {
        expect(text, isNot(contains(unknown)), reason: unknown);
      }
    }
  });

  test('🔴 빈 코드 = ArgumentError(까닭 없는 알림을 띄우지 않는다)', () {
    for (final String blank in <String>['', '   ', '\n']) {
      expect(
        () => _notice(LedgerOpenRefusalText.askSupport, blank),
        throwsArgumentError,
      );
    }
  });

  test('까닭이 바뀌면 다시 띄운다 · 같으면 띄우지 않는다 · 기동 거부 알림(모드를 아는 것)과 다르다', () {
    final FgsNotice refused = _notice();
    final FgsNotice known = buildFgsNotice(
      const FgsStatus(
        level: UiLevel.blocked,
        runMode: RunMode.live,
        operatingMode: OperatingMode.autoTrade,
        headline: 'LEDGER_NOT_OURS',
      ),
    );
    expect(shouldRepostFgs(known, refused), isTrue);
    expect(shouldRepostFgs(refused, refused), isFalse);
    expect(shouldRepostFgs(refused, _notice()), isFalse);
    expect(
      shouldRepostFgs(
        refused,
        _notice(LedgerOpenRefusalText.askSupport, 'LEDGER_BODY_MISMATCH'),
      ),
      isTrue,
      reason: '할 일이 같아도 까닭이 다르면 새 알림',
    );
    expect(
      shouldRepostFgs(refused, _notice(LedgerOpenRefusalText.checkStorage)),
      isTrue,
    );
  });
}
