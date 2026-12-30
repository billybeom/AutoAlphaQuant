// R476(설계 01 §8 미결 664 ⓐ) — 긴급(P0) 상시 알림이 «무엇 때문에 울리나»(`FgsNotice.rings`).
// 견주는 곳은 Kotlin(`OpsNotifications.alreadyUp` — 떠 있는 것이 새것을 모두 담고 있으면 조용히) · 여기는 그 재료가 맞나를 본다.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';
import 'package:trading_runtime/trading_runtime.dart';

FgsStatus _s({
  UiLevel level = UiLevel.act,
  RunMode run = RunMode.live,
  String? head = '주문 결과 모름',
  String? p0 = 'AL-1',
  List<String> open = const <String>['AL-1'],
  int hour = 0,
}) => FgsStatus(
  level: level,
  runMode: run,
  operatingMode: OperatingMode.autoTrade,
  headline: head,
  lastReconAtUtc: DateTime.utc(2026, 12, 30, hour, 12),
  p0AlertId: p0,
  openP0Ids: open,
);

/// Kotlin 과 같은 규칙 — 떠 있는 것([up])이 [next] 의 까닭을 모두 담고 있지 않으면 울린다(까닭을 모르면 울린다).
bool _rings(FgsNotice? up, FgsNotice next) =>
    next.rings.isEmpty ||
    up == null ||
    !up.rings.toSet().containsAll(next.rings);

void main() {
  final FgsNotice a = buildFgsNotice(_s());

  test('상시 채널 = 까닭 0(정상 · 긴급 없는 이상)', () {
    expect(
      buildFgsNotice(
        _s(level: UiLevel.ok, head: null, p0: null, open: const <String>[]),
      ).rings,
      isEmpty,
    );
    expect(buildFgsNotice(_s(p0: null, open: const <String>[])).rings, isEmpty);
    expect(buildFgsWakeStaleNotice().rings, isEmpty);
    expect(buildFgsAlarmNotice().rings, isEmpty);
  });

  test('🔴 대조 시각만 바뀐 같은 긴급 = 다시 올리되 울리지 않는다', () {
    final FgsNotice later = buildFgsNotice(_s(hour: 6));
    expect(later.text, isNot(a.text));
    expect(shouldRepostFgs(a, later), isTrue);
    expect(later.rings, a.rings);
    expect(_rings(a, later), isFalse);
  });

  test('🔴 상시 → 긴급 · 처음 = 울린다', () {
    expect(_rings(null, a), isTrue);
    expect(
      _rings(buildFgsNotice(_s(p0: null, open: const <String>[])), a),
      isTrue,
    );
  });

  test('🔴 내용이 바뀐 긴급(문구 · 레벨 · 뜬 알림 · 모드) = 울린다', () {
    for (final FgsStatus s in <FgsStatus>[
      _s(head: '킬스위치 작동 중'),
      _s(level: UiLevel.blocked),
      _s(p0: 'AL-2', open: const <String>['AL-2']),
      _s(run: RunMode.simInternal),
    ]) {
      expect(_rings(a, buildFgsNotice(s)), isTrue, reason: '$s');
    }
  });

  test('🔴 뜬 긴급을 확인하기 전에 생긴 새 긴급 = 글은 같아도 다시 올리고 울린다 · 뒤엣것만 확인하면 조용하다', () {
    final FgsNotice two = buildFgsNotice(
      _s(open: const <String>['AL-1', 'AL-2']),
    );
    expect(two.text, a.text);
    expect(two.link, a.link);
    expect(two, isNot(a));
    expect(two.hashCode, isNot(a.hashCode));
    expect(shouldRepostFgs(a, two), isTrue);
    expect(_rings(a, two), isTrue);
    expect(_rings(two, a), isFalse);
  });

  test('차례가 달라도 같다 · 뜬 긴급은 목록에 없어도 까닭에 든다', () {
    expect(
      buildFgsNotice(_s(open: const <String>['AL-2', 'AL-1'])),
      buildFgsNotice(_s(open: const <String>['AL-1', 'AL-2'])),
    );
    expect(buildFgsNotice(_s(open: const <String>[])).rings, a.rings);
    expect(a.rings, contains('AL-1'));
  });
}
