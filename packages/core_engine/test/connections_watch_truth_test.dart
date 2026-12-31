// test/connections_watch_truth_test.dart — S07 생존 신호 줄이 멈춘 감시를 «정상»이라 하지 않는다(설계 13 §8 R468 · 미결 672 ⓑ · M3-N5).
//
// 🔴 지키는 것 둘: ① 지금 모드의 체크가 하나라도 멈췄으면 초록이 아니다 ② 일부러 멈춰 둔 것(옛 모드 · 온보딩 시험 체크 · 점검 창)과
//    확정 직후는 경보로 만들지 않는다 — 고칠 수 없는 주의색이 늘 켜져 있으면 진짜를 놓친다.
// 이미 있는 시험: `connections_test`(끊김 · 늦음 · 첫 신호 · 정상의 차례와 글자).

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

final DateTime _now = DateTime.utc(2027, 1, 25, 6);

const List<String> _jobs = <String>[
  'kr_quotes',
  'us_quotes',
  'regime',
  'plan',
  'kr_order',
  'recon',
  'equity_snapshot',
  'backup',
];

const RemoteCheckStatus _up = RemoteCheckStatus.up;
const RemoteCheckStatus _new = RemoteCheckStatus.fresh;
const RemoteCheckStatus _paused = RemoteCheckStatus.paused;

RemoteCheck _c(String slug, RemoteCheckStatus s) => RemoteCheck(
  slug: slug,
  status: s,
  lastPingUtc: s == _new ? null : _now.subtract(const Duration(minutes: 2)),
);

/// 여덟 체크 — [but] 에 적은 잡만 다른 상태.
List<RemoteCheck> _eight(
  String prefix,
  RemoteCheckStatus s, {
  Map<String, RemoteCheckStatus> but = const <String, RemoteCheckStatus>{},
}) => <RemoteCheck>[
  for (final String j in _jobs) _c('$prefix-$j', but[j] ?? s),
];

/// 실전 전환 뒤 늘 남아 있는 것 — 멈춘 모의 여덟 · 멈춘 온보딩 시험 체크 · 사이트가 처음 만들어 준 접두 없는 체크.
List<RemoteCheck> get _leftovers => <RemoteCheck>[
  ..._eight('sim-auto', _paused),
  _c('sim-auto-onboarding_test', _paused),
  _c('my-first-check', _new),
];

(String, String, UiLevel, String?) _say(
  List<RemoteCheck> checks, {
  RunMode run = RunMode.live,
  OperatingMode? op = OperatingMode.autoTrade,
  bool maintenanceOpen = false,
}) {
  final ConnectionRow r =
      connectionsVmOf(
        ConnectionsFacts(
          runMode: run,
          operatingMode: op,
          kis: const PaperCredentialFacts(stored: false),
          live: const <LiveCredentialFacts>[],
          supabase: const LinkCheckFacts(stored: false),
          github: const LinkCheckFacts(stored: false),
          healthchecks: HealthchecksReach.read,
          checks: checks,
          maintenanceOpen: maintenanceOpen,
          hasBody: (String _) => true,
        ),
        nowUtc: _now,
      ).rows.singleWhere(
        (ConnectionRow r) => r.target == ConnectionTargetCodes.healthchecks,
      );
  return (r.statusCode, r.statusLabel, r.level, r.detailLine);
}

void main() {
  const (String, String, UiLevel, String?) allFine = (
    'OK',
    '정상',
    UiLevel.ok,
    '체크 8개 모두 정상',
  );

  group('🔴 멈춘 감시는 «정상»이 아니다', () {
    test('실전 체크 하나가 멈춤 = 주의 «일부 멈춤» — 멈춰 둔 모의 체크가 섞여 있어도 수가 맞다', () {
      expect(
        _say(<RemoteCheck>[
          ..._leftovers,
          ..._eight(
            'live-auto',
            _up,
            but: const <String, RemoteCheckStatus>{'kr_order': _paused},
          ),
        ]),
        (
          'PAUSED',
          '일부 멈춤',
          UiLevel.watch,
          '감시 항목 8개 중 1개 멈춤: 감시하던 작업이 멈춰도 알림이 오지 않습니다',
        ),
      );
    });

    test('실전 체크가 모두 멈춤 = 주의 «감시 멈춤»(초록 «정상»이 아니다)', () {
      expect(
        _say(<RemoteCheck>[..._leftovers, ..._eight('live-auto', _paused)]),
        (
          'PAUSED',
          '감시 멈춤',
          UiLevel.watch,
          '감시 항목 8개 중 8개 멈춤: 감시하던 작업이 멈춰도 알림이 오지 않습니다',
        ),
      );
    });

    test('더 무거운 말(끊김 · 늦음)이 먼저이고, 멈춘 수는 그 줄에 남는다 · 첫 신호 전(안내)보다는 먼저다', () {
      List<RemoteCheck> withOther(RemoteCheckStatus s) => _eight(
        'live-auto',
        _up,
        but: <String, RemoteCheckStatus>{'plan': _paused, 'recon': s},
      );
      expect(_say(withOther(RemoteCheckStatus.down)), (
        'FAILED',
        '신호 끊김',
        UiLevel.blocked,
        '감시 항목 8개 중 1개 신호 끊김 · 1개 멈춤',
      ));
      expect(_say(withOther(RemoteCheckStatus.grace)), (
        'LATE',
        '늦음',
        UiLevel.watch,
        '감시 항목 8개 중 1개 기다리는 중 · 1개 멈춤',
      ));
      expect(_say(withOther(_new)).$2, '일부 멈춤');
    });
  });

  group('🔴 고칠 것이 없으면 경보로 만들지 않는다', () {
    test('실전 전환 뒤 평소 — 멈춰 둔 모의 여덟 · 온보딩 시험 체크 · 접두 없는 체크는 세지 않는다', () {
      expect(
        _say(<RemoteCheck>[..._leftovers, ..._eight('live-auto', _up)]),
        allFine,
      );
    });

    test('모의 평소 — 온보딩 시험 체크는 쓰고 나면 늘 멈춰 둔다(감시가 아니다)', () {
      expect(
        _say(<RemoteCheck>[
          ..._eight('sim-auto', _up),
          _c('sim-auto-onboarding_test', _paused),
        ], run: RunMode.simInternal),
        allFine,
      );
    });

    test('확정 직후 — 첫 핑이 간 체크는 정상 · 못 간 체크는 «첫 신호 대기»(안내 · 주의 아님)', () {
      expect(
        _say(<RemoteCheck>[
          ..._leftovers,
          ..._eight(
            'live-auto',
            _up,
            but: const <String, RemoteCheckStatus>{'us_quotes': _new},
          ),
        ]),
        ('WAITING', '첫 신호 대기', UiLevel.info, '체크 8개 중 1개 첫 신호 전'),
      );
      expect(
        _say(<RemoteCheck>[..._leftovers, ..._eight('live-auto', _new)]).$3,
        UiLevel.info,
      );
    });

    test('점검 창이 열려 있는 동안의 멈춤 = 안내 «유지보수로 일시정지» · 끊김은 그대로 끊김', () {
      expect(_say(_eight('live-auto', _paused), maintenanceOpen: true), (
        'PAUSED',
        '유지보수로 일시정지',
        UiLevel.info,
        '유지보수 시간이 끝나면 다시 봅니다',
      ));
      expect(
        _say(
          _eight(
            'live-auto',
            _paused,
            but: const <String, RemoteCheckStatus>{
              'backup': RemoteCheckStatus.down,
            },
          ),
          maintenanceOpen: true,
        ).$3,
        UiLevel.blocked,
      );
    });

    test('모드를 모르면(화면 상태 전) 거르지 않는다 — 시험 체크만 뺀다', () {
      expect(
        _say(
          <RemoteCheck>[
            ..._eight('sim-auto', _up),
            _c('sim-auto-onboarding_test', _paused),
          ],
          run: RunMode.simInternal,
          op: null,
        ),
        allFine,
      );
    });
  });

  test('🔴 지금 모드의 체크가 하나도 없으면 다른 모드의 정상을 빌리지 않는다', () {
    expect(_say(_eight('sim-auto', _up)), (
      'NO_CHECKS',
      '체크 없음',
      UiLevel.watch,
      'healthchecks.io에 지금 모드의 감시 항목이 없습니다',
    ));
    expect(
      _say(const <RemoteCheck>[]).$4,
      'healthchecks.io에 감시 항목을 아직 만들지 않았습니다',
    );
  });

  test('🔴 M3-N5 — 모르는 상태는 «첫 신호 전»이 아니라 «상태를 읽지 못함»(저절로 풀린다고 하지 않는다)', () {
    expect(
      _say(
        _eight(
          'live-auto',
          _up,
          but: const <String, RemoteCheckStatus>{
            'plan': RemoteCheckStatus.unknown,
            'recon': _new,
          },
        ),
      ),
      (
        'STATE_UNKNOWN',
        '상태를 읽지 못함',
        UiLevel.watch,
        '감시 항목 8개 중 1개의 상태를 이 앱에서는 알 수 없습니다. healthchecks.io에서 확인하세요',
      ),
    );
  });
}
