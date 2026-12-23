// 🆕 미결 294 ⓐ(설계 13 §8 R369) — 깨어남이 끝까지 가지 못했을 때의 FGS 알림 · 서 있는 알림을 덮어도 되나.

import 'package:core_engine/core_engine.dart' show kAdvisoryMarker, kSimMarker;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';
import 'package:trading_runtime/trading_runtime.dart';

FgsNotice _at(UiLevel level, {FgsChannel channel = FgsChannel.opsStatus}) =>
    FgsNotice(
      channel: channel,
      text: '모의투자 실행 중 · x',
      level: level,
      link: AppRoutes.alertsInbox,
    );

void main() {
  group('글자', () {
    test('🔴 모드를 모르면 «모드 모름» · 계약 글자 그대로 · ACT · ops_status · 탭 = 감시 보드', () {
      final FgsNotice n = buildFgsWakeStaleNotice();
      expect(n.text, '모드 모름 · 최신 상태를 저장하지 못했습니다');
      expect(n.level, UiLevel.act);
      expect(n.channel, FgsChannel.opsStatus);
      expect(n.link, AppRoutes.opsWatchdog);
    });

    test('🔴 모드를 알면 그 표지(실전 × 자동 매매 = 표지 0) — 네 조합', () {
      String text(RunMode r, OperatingMode o) =>
          buildFgsWakeStaleNotice(mode: (run: r, op: o)).text;
      const String stale = EngineWakeText.stale;
      expect(text(RunMode.live, OperatingMode.autoTrade), stale);
      expect(
        text(RunMode.simInternal, OperatingMode.autoTrade),
        '$kSimMarker 실행 중 · $stale',
      );
      expect(
        text(RunMode.live, OperatingMode.advisory),
        '$kAdvisoryMarker 실행 중 · $stale',
      );
      expect(
        text(RunMode.simInternal, OperatingMode.advisory),
        '$kSimMarker · $kAdvisoryMarker 실행 중 · $stale',
      );
    });

    test('🔴 «정상» · 대사 · 리밸런싱 0 — 이번 깨어남이 확인하지 못한 것을 말하지 않는다', () {
      for (final FgsNotice n in <FgsNotice>[
        buildFgsWakeStaleNotice(),
        buildFgsWakeStaleNotice(
          mode: (run: RunMode.live, op: OperatingMode.autoTrade),
        ),
      ]) {
        for (final String w in <String>['정상', '잔고 대조', '리밸런싱']) {
          expect(n.text, isNot(contains(w)));
        }
      }
    });
  });

  group('덮어도 되나', () {
    test('서 있는 것이 없으면 띄운다', () {
      expect(staleMayReplace(null, ledgerOpened: false), isTrue);
      expect(staleMayReplace(null, ledgerOpened: true), isTrue);
    });

    test('🔴 «정상» · 주의 · 조치 = 덮는다 · 멈춤(BLOCKED) = 덮지 않는다(등급을 낮추지 않는다)', () {
      for (final bool opened in <bool>[false, true]) {
        for (final UiLevel l in UiLevel.values) {
          expect(
            staleMayReplace(_at(l), ledgerOpened: opened),
            l != UiLevel.blocked,
            reason: '${l.wire} opened=$opened',
          );
        }
      }
    });

    test('🔴 P0 채널 = 등급과 무관하게 덮지 않는다(다시 울리지 않게 · 알림으로 가는 탭을 잃지 않게)', () {
      for (final bool opened in <bool>[false, true]) {
        for (final UiLevel l in UiLevel.values) {
          expect(
            staleMayReplace(
              _at(l, channel: FgsChannel.opsP0),
              ledgerOpened: opened,
            ),
            isFalse,
            reason: l.wire,
          );
        }
      }
    });

    test('🔴 원장 거부 = 이번 깨어남이 원장을 못 열었으면 그대로 · 열었으면(풀린 거부) 덮는다', () {
      for (final LedgerOpenGuide g in <LedgerOpenGuide>[
        LedgerOpenRefusalText.appTooOld,
        LedgerOpenRefusalText.checkStorage,
        LedgerOpenRefusalText.askSupport,
        LedgerOpenRefusalText.damagedLedger,
      ]) {
        final FgsNotice refused = buildFgsLedgerRefusedNotice(
          guide: g,
          code: 'LEDGER_NOT_OURS',
        );
        expect(staleMayReplace(refused, ledgerOpened: false), isFalse);
        expect(staleMayReplace(refused, ledgerOpened: true), isTrue);
      }
    });
  });
}
