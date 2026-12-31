// E11p3d-5f — M9 S07 연결 관리 VM(설계 13 §8 R140) · 표본 = domain_contracts `m9/connections*` · `m8/incident_token_expired`.

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

// 2026-12-01 09:00 KST.
final DateTime _now = DateTime.utc(2026, 12, 1);

bool _all(String _) => true;
bool _none(String _) => false;

const PaperCredentialFacts _verified = PaperCredentialFacts(
  stored: true,
  lastState: StepState.verified,
  lastAtUtc: null,
);

PaperCredentialFacts _kis({
  bool stored = true,
  StepState? state = StepState.verified,
  DateTime? at,
  String? code,
}) => PaperCredentialFacts(
  stored: stored,
  lastState: state,
  lastAtUtc: at ?? DateTime.utc(2026, 11, 30, 23, 42),
  lastFailureCode: code,
);

RemoteCheck _check(RemoteCheckStatus s, {DateTime? ping}) =>
    RemoteCheck(slug: 'sim-auto-recon', status: s, lastPingUtc: ping);

ConnectionsVm _vm({
  PaperCredentialFacts? kis,
  HealthchecksReach reach = HealthchecksReach.read,
  List<RemoteCheck>? checks,
  RunMode run = RunMode.simInternal,
  OperatingMode? op = OperatingMode.autoTrade,
  List<LiveCredentialFacts> live = const <LiveCredentialFacts>[],
  LinkCheckFacts supabase = const LinkCheckFacts(stored: false),
  LinkCheckFacts github = const LinkCheckFacts(stored: false),
  bool Function(String) hasBody = _all,
}) => connectionsVmOf(
  ConnectionsFacts(
    runMode: run,
    operatingMode: op,
    kis: kis ?? _kis(),
    live: live,
    supabase: supabase,
    github: github,
    healthchecks: reach,
    checks:
        checks ??
        <RemoteCheck>[
          _check(
            RemoteCheckStatus.up,
            ping: _now.subtract(const Duration(minutes: 2)),
          ),
        ],
    hasBody: hasBody,
  ),
  nowUtc: _now,
);

ConnectionRow _row(ConnectionsVm vm, String target) =>
    vm.rows.singleWhere((ConnectionRow r) => r.target == target);

Map<String, Object?> _fx(String path) {
  final Map<String, Object?> env = jsonDecode(
    File('../domain_contracts/fixtures/$path.json').readAsStringSync(),
  ) as Map<String, Object?>;
  return (env['rows']! as List<Object?>).first! as Map<String, Object?>;
}

void main() {
  test('🔴 행 = 증권사 → Supabase → GitHub → 생존 신호(표본 `incident_token_expired` 차례) · 알림 채널 · 캘린더 = 부재', () {
    final ConnectionsVm vm = _vm();
    expect(vm.rows.map((ConnectionRow r) => r.target).toList(), <String>[
      ConnectionTargetCodes.brokerKis,
      ConnectionTargetCodes.supabase,
      ConnectionTargetCodes.githubArchive,
      ConnectionTargetCodes.healthchecks,
    ]);
    // 받을 채널(정확히 1 선택)을 지어낼 수 없다 → 피커 0.
    expect(
      vm.rows.map((ConnectionRow r) => r.channelPicker),
      everyElement(isNull),
    );
    // operator 동작 전 = 누르면 실패하는 버튼 0.
    expect(vm.rows.expand((ConnectionRow r) => r.actions), isEmpty);
    expect(vm.lockedLabel, isNull);
  });

  test('🔴 증권사 — 저장 + 통과 = 정상 OK · 링크 = S02(본문 있을 때만)', () {
    final ConnectionRow r = _row(_vm(), ConnectionTargetCodes.brokerKis);
    expect(r.label, '증권사 연결(모의투자)');
    expect((r.statusCode, r.statusLabel, r.level), ('OK', '정상', UiLevel.ok));
    expect(r.lastOkText, '12-01 08:42 검증 통과');
    expect(r.detailLine, isNull);
    expect(r.route, AppRoutes.settingsCredentials);
    expect(
      _row(_vm(hasBody: _none), ConnectionTargetCodes.brokerKis).route,
      isNull,
    );
    expect(
      connectionKisRowOf(_verified, runMode: RunMode.simInternal).lastOkText,
      '검증 시각 모름',
    );
  });

  test('🔴 증권사 — 거절 = 검증 실패 ACT(상세 = 시각 · 코드) · 기록 없음 = WATCH · 미저장 = 모의 ACT / 실전 INFO', () {
    final ConnectionRow failed = connectionKisRowOf(
      _kis(state: StepState.failed, code: 'CREDENTIAL_REJECTED'),
      runMode: RunMode.simInternal,
    );
    expect(
      (failed.statusCode, failed.statusLabel, failed.level),
      ('FAILED', '검증 실패', UiLevel.act),
    );
    expect(failed.lastOkText, '최근 성공 기록 없음');
    expect(failed.detailLine, '12-01 08:42 키가 거절됨(CREDENTIAL_REJECTED)');
    // 저장 전에 거절돼도 실패(S02 와 같은 축).
    expect(
      connectionKisRowOf(
        _kis(stored: false, state: StepState.failed),
        runMode: RunMode.simInternal,
      ).detailLine,
      '12-01 08:42 키가 거절됨(코드 없음)',
    );
    final ConnectionRow unknown = connectionKisRowOf(
      _kis(state: null),
      runMode: RunMode.simInternal,
    );
    expect(
      (
        unknown.statusCode,
        unknown.statusLabel,
        unknown.level,
        unknown.lastOkText,
      ),
      ('UNVERIFIED', '검증 기록 없음', UiLevel.watch, '검증한 적 없음'),
    );
    final ConnectionRow none = connectionKisRowOf(
      _kis(stored: false, state: null),
      runMode: RunMode.simBroker,
    );
    expect(
      (none.statusCode, none.statusLabel, none.level, none.lastOkText),
      ('NOT_SET', '연결 안 됨', UiLevel.act, '연결한 적 없음'),
    );
    expect(
      connectionKisRowOf(
        _kis(stored: false, state: null),
        runMode: RunMode.live,
      ).level,
      UiLevel.info,
    );
    // 통과 기록이 있어도 금고에 키가 없으면 = 연결 안 됨(키를 지웠거나 기기를 옮겼다 — S02 와 같은 축).
    final ConnectionRow lost = connectionKisRowOf(
      _kis(stored: false),
      runMode: RunMode.simInternal,
    );
    expect(
      (lost.statusCode, lost.statusLabel, lost.level),
      ('NOT_SET', '연결 안 됨', UiLevel.act),
    );
  });

  test(
    '🔴 Supabase · GitHub = 연결 전 → «연결 안 됨» INFO(경보 아님) · 상세 한 줄 · 버튼 0',
    () {
      final ConnectionsVm vm = _vm();
      final ConnectionRow s = _row(vm, ConnectionTargetCodes.supabase);
      expect(
        (s.label, s.statusCode, s.statusLabel, s.lastOkText, s.level),
        ('원격 사본(Supabase)', 'NOT_SET', '연결 안 됨', '연결한 적 없음', UiLevel.info),
      );
      expect(s.detailLine, '프로젝트 연결 전입니다. 실전 투자 전에 필요합니다(운영 권한 · 조회용 사본)');
      final ConnectionRow g = _row(vm, ConnectionTargetCodes.githubArchive);
      expect((g.label, g.level), ('기록 저장소(GitHub)', UiLevel.info));
      expect(g.detailLine, '기록 저장소 · 접근 토큰 등록 전');
    },
  );

  // 🆕 R491(미결 743) — 처음 설정이 끝난 폰에서 다시 로그인하거나 새 토큰을 넣을 길 = 이 두 줄뿐이다.
  group('🔴 R491(미결 743) — 원격 사본 · 기록 저장소 줄 = 그 연결을 다시 하는 단계 화면을 연다', () {
    const List<StepState?> states = <StepState?>[null, ...StepState.values];

    test(
      '어느 상태에서나 길이 있다 — Supabase = o_07 · GitHub = o_08(끊긴 줄에서만 막히지 않게)',
      () {
        for (final StepState? st in states) {
          for (final bool stored in <bool>[true, false]) {
            final LinkCheckFacts f = LinkCheckFacts(
              stored: stored,
              lastState: st,
              lastAtUtc: st == null ? null : _now,
            );
            for (final RunMode run in RunMode.values) {
              final ConnectionsVm vm = _vm(run: run, supabase: f, github: f);
              final String why = '${st?.name} · 저장 $stored · ${run.name}';
              expect(
                _row(vm, ConnectionTargetCodes.supabase).route,
                'aaq://onboarding/o_07',
                reason: why,
              );
              expect(
                _row(vm, ConnectionTargetCodes.githubArchive).route,
                'aaq://onboarding/o_08',
                reason: why,
              );
            }
          }
        }
      },
    );

    test('단계 화면 본문이 없는 조립 = 길 없음(눌러도 안 열리는 줄을 만들지 않는다)', () {
      final ConnectionsVm vm = _vm(
        hasBody: (String r) => r != AppRoutes.onboardingStep,
      );
      expect(_row(vm, ConnectionTargetCodes.supabase).route, isNull);
      expect(_row(vm, ConnectionTargetCodes.githubArchive).route, isNull);
      expect(_row(vm, ConnectionTargetCodes.brokerKis).route, isNotNull);
    });

    test(
      '연결 값은 있는데 로그인만 없음 = «로그인 풀림» ACT · 할 일을 말한다(«연결 정보가 없다»고 하지 않는다)',
      () {
        // null = X1 로 넘겨받은 새 폰(이 폰의 처음 설정 기록이 없다).
        for (final StepState? st in <StepState?>[
          null,
          StepState.notStarted,
          StepState.inProgress,
          StepState.verified,
          StepState.expired,
        ]) {
          final ConnectionRow r = _row(
            _vm(
              run: RunMode.live,
              supabase: LinkCheckFacts(
                stored: false,
                signedOut: true,
                lastState: st,
                lastAtUtc: DateTime.utc(2026, 11, 30, 4, 10),
              ),
            ),
            ConnectionTargetCodes.supabase,
          );
          expect(
            (r.statusCode, r.statusLabel, r.level, r.detailLine),
            ('NOT_SET', '로그인 풀림', UiLevel.act, '이 폰의 로그인이 풀렸습니다. 다시 로그인하세요'),
            reason: '${st?.name}',
          );
          expect(
            r.lastOkText,
            st == StepState.verified || st == StepState.expired
                ? '11-30 13:10 확인됨'
                : '확인에 성공한 기록 없음',
            reason: '${st?.name}',
          );
        }
      },
    );
  });

  group('🔴 R423(미결 551 ⓑ) — 실전의 증권사 줄 = 실전 키 세 벌(모의 키를 보지 않는다)', () {
    LiveCredentialFacts key(
      String kind, {
      bool stored = true,
      String? health = CredentialHealthCodes.ok,
      DateTime? at,
    }) => LiveCredentialFacts(
      kind: kind,
      stored: stored,
      record: health == null
          ? null
          : CredentialHealthRecord(
              kind: kind,
              health: health,
              lastVerifiedAtUtc: at ?? DateTime.utc(2026, 11, 30, 23, 46),
            ),
    );
    ConnectionRow of(
      List<LiveCredentialFacts> live, {
      OperatingMode op = OperatingMode.autoTrade,
    }) => _row(
      _vm(run: RunMode.live, op: op, live: live),
      ConnectionTargetCodes.brokerKis,
    );
    const String a = CredentialKindCodes.kisLive;
    const String b = CredentialKindCodes.kisIsa;
    const String c = CredentialKindCodes.kisPension;

    test('셋 다 통과 = 정상 · 시각 = 가장 오래된 확인 · 한 줄(대상은 하나씩) · 모의 줄은 모의에서만', () {
      final List<LiveCredentialFacts> three = <LiveCredentialFacts>[
        key(a),
        key(b, at: DateTime.utc(2026, 11, 29, 23, 40)),
        key(c),
      ];
      final ConnectionRow r = of(three);
      expect(
        (r.label, r.statusCode, r.statusLabel, r.lastOkText, r.level, r.route),
        (
          '증권사 연결(실전)',
          'OK',
          '정상',
          '11-30 08:40 검증 통과',
          UiLevel.ok,
          AppRoutes.settingsCredentials,
        ),
      );
      expect(
        r.detailLine,
        '실전 키 3벌이 모두 검증을 통과했습니다. 표시한 시각은 그중 가장 오래된 검증 시각입니다',
      );
      final ConnectionRow sim = _row(
        _vm(live: three),
        ConnectionTargetCodes.brokerKis,
      );
      expect(
        (sim.label, sim.lastOkText),
        ('증권사 연결(모의투자)', '12-01 08:42 검증 통과'),
      );
    });

    test('하나라도 거절 = 검증 실패 ACT · 어느 키인지 · 시각', () {
      final ConnectionRow r = of(<LiveCredentialFacts>[
        key(a),
        key(b, health: CredentialHealthCodes.invalid),
        key(c, stored: false, health: null),
      ]);
      expect(
        (r.statusCode, r.statusLabel, r.lastOkText, r.level, r.detailLine),
        (
          'FAILED',
          '검증 실패',
          '실전 키 3벌 중 1벌 검증 통과',
          UiLevel.act,
          'ISA 중개형: 12-01 08:46 키가 거절됨',
        ),
      );
    });

    test(
      '빠진 키 = 미등록 ACT(투자 안내 = INFO) · 통과 기록만 남은 새 폰도 미등록 · 하나도 없음 = 연결 안 됨',
      () {
        final List<LiveCredentialFacts> some = <LiveCredentialFacts>[
          key(a),
          key(b, stored: false),
          key(c, stored: false, health: null),
        ];
        final ConnectionRow r = of(some);
        expect(
          (r.statusCode, r.statusLabel, r.lastOkText, r.level, r.detailLine),
          (
            'NOT_SET',
            '일부 미등록',
            '실전 키 3벌 중 1벌 검증 통과',
            UiLevel.act,
            '아직 등록하지 않은 키: ISA 중개형, 연금저축 22 · 개인연금',
          ),
        );
        expect(of(some, op: OperatingMode.advisory).level, UiLevel.info);
        final ConnectionRow none = of(<LiveCredentialFacts>[
          for (final String k in <String>[a, b, c])
            key(k, stored: false, health: null),
        ]);
        expect(
          (none.statusLabel, none.lastOkText, none.level),
          ('연결 안 됨', '이 폰에 실전 키 없음', UiLevel.act),
        );
        // 사실을 받지 못한 조립도 «정상»이 되지 않는다.
        expect(of(const <LiveCredentialFacts>[]).statusCode, 'NOT_SET');
      },
    );

    test('저장됐지만 기록 없음 = «검증 기록 없음» WATCH · 통과인데 시각 모름 = 시각만 모른다고', () {
      final ConnectionRow r = of(<LiveCredentialFacts>[
        key(a),
        key(b, health: null),
        key(c, health: CredentialHealthCodes.unknown),
      ]);
      expect(
        (r.statusCode, r.statusLabel, r.lastOkText, r.level, r.detailLine),
        (
          'UNVERIFIED',
          '검증 기록 없음',
          '실전 키 3벌 중 1벌 검증 통과',
          UiLevel.watch,
          '검증 기록이 없는 키: ISA 중개형, 연금저축 22 · 개인연금',
        ),
      );
      expect(
        of(<LiveCredentialFacts>[
          key(a),
          const LiveCredentialFacts(
            kind: b,
            stored: true,
            record: CredentialHealthRecord(
              kind: b,
              health: CredentialHealthCodes.ok,
              lastVerifiedAtUtc: null,
            ),
          ),
        ]).lastOkText,
        '검증 시각 모름',
      );
    });
  });

  group('🔴 R423(미결 551 ⓒ) — 원격 사본 · 기록 저장소 = 온보딩 확인 기록 + 이 폰의 저장 여부', () {
    final DateTime at = DateTime.utc(2026, 11, 30, 4, 10); // 11-30 13:10 KST
    LinkCheckFacts link({
      bool stored = true,
      StepState? state = StepState.verified,
      String? code,
      DateTime? until,
    }) => LinkCheckFacts(
      stored: stored,
      lastState: state,
      lastAtUtc: state == null ? null : at,
      lastFailureCode: code,
      validUntilUtc: until,
    );
    (ConnectionRow, ConnectionRow) both(LinkCheckFacts f) {
      final ConnectionsVm vm = _vm(supabase: f, github: f);
      return (
        _row(vm, ConnectionTargetCodes.supabase),
        _row(vm, ConnectionTargetCodes.githubArchive),
      );
    }

    test('확인 통과 + 저장 = «연결됨» · 확인한 시각(«지금 정상»이라 하지 않는다) · 모의 · 실전 같음', () {
      final (ConnectionRow s, ConnectionRow g) = both(link());
      for (final ConnectionRow r in <ConnectionRow>[s, g]) {
        expect(
          (r.statusCode, r.statusLabel, r.lastOkText, r.detailLine, r.level),
          ('OK', '연결됨', '11-30 13:10 확인됨', null, UiLevel.ok),
          reason: r.label,
        );
      }
      expect((s.label, g.label), ('원격 사본(Supabase)', '기록 저장소(GitHub)'));
      expect(
        _row(
          _vm(run: RunMode.live, supabase: link()),
          ConnectionTargetCodes.supabase,
        ).statusLabel,
        '연결됨',
      );
    });

    test('토큰 만료일 = 상세 한 줄 · 지났으면 «토큰 만료» ACT(연결됨이라 하지 않는다)', () {
      final ConnectionRow ok = _row(
        _vm(github: link(until: DateTime.utc(2027, 2, 28, 3))),
        ConnectionTargetCodes.githubArchive,
      );
      expect((ok.statusLabel, ok.detailLine), ('연결됨', '토큰 만료일 2027-02-28'));
      // 만료 순간부터 만료다.
      final ConnectionRow over = _row(
        _vm(github: link(until: _now)),
        ConnectionTargetCodes.githubArchive,
      );
      expect(
        (over.statusCode, over.statusLabel, over.level, over.detailLine),
        ('FAILED', '토큰 만료', UiLevel.act, '토큰 만료일 2026-12-01'),
      );
    });

    test('저장됐지만 확인 기록 없음(새 폰) · 진행 중 = «확인 전» WATCH', () {
      for (final LinkCheckFacts f in <LinkCheckFacts>[
        link(state: null),
        link(state: StepState.inProgress),
        link(stored: false, state: StepState.inProgress),
      ]) {
        final (ConnectionRow s, ConnectionRow g) = both(f);
        for (final ConnectionRow r in <ConnectionRow>[s, g]) {
          expect(
            (r.statusCode, r.statusLabel, r.lastOkText, r.level),
            ('UNVERIFIED', '확인 전', '확인에 성공한 기록 없음', UiLevel.watch),
            reason: r.label,
          );
        }
      }
    });

    test('거절 기록 = «확인 실패» ACT · 시각 · 코드', () {
      final (ConnectionRow _, ConnectionRow g) = both(
        link(stored: false, state: StepState.failed, code: 'TOKEN_REJECTED'),
      );
      expect(
        (g.statusCode, g.statusLabel, g.lastOkText, g.level, g.detailLine),
        (
          'FAILED',
          '확인 실패',
          '확인에 성공한 기록 없음',
          UiLevel.act,
          '11-30 13:10 거절됨(TOKEN_REJECTED)',
        ),
      );
    });

    test('통과 기록은 있는데 이 폰에 저장된 값이 없음 = «연결 안 됨» WATCH(연결됨이라 하지 않는다)', () {
      final (ConnectionRow s, ConnectionRow g) = both(link(stored: false));
      for (final ConnectionRow r in <ConnectionRow>[s, g]) {
        expect(
          (r.statusCode, r.statusLabel, r.lastOkText, r.detailLine, r.level),
          (
            'NOT_SET',
            '연결 안 됨',
            '11-30 13:10 확인됨',
            '이 폰에 저장된 연결 정보가 없습니다',
            UiLevel.watch,
          ),
          reason: r.label,
        );
      }
    });
  });

  test('🔴 생존 신호 — 연결 전 INFO · 읽지 못함 WATCH · 체크 0 WATCH(조치가 다르면 다르게 말한다)', () {
    ConnectionRow at(HealthchecksReach r, [List<RemoteCheck>? c]) => _row(
      _vm(reach: r, checks: c ?? const <RemoteCheck>[]),
      ConnectionTargetCodes.healthchecks,
    );
    final ConnectionRow notSet = at(HealthchecksReach.notSet);
    expect(
      (notSet.statusCode, notSet.statusLabel, notSet.level),
      ('NOT_SET', '연결 안 됨', UiLevel.info),
    );
    expect(notSet.detailLine, '읽기 키를 넣으면 체크 상태를 여기서 봅니다');
    final ConnectionRow unreadable = at(HealthchecksReach.unreadable);
    expect(
      (unreadable.statusCode, unreadable.statusLabel, unreadable.level),
      ('UNREADABLE', '읽지 못했습니다', UiLevel.watch),
    );
    expect(unreadable.detailLine, '네트워크나 읽기 키를 확인하세요');
    final ConnectionRow empty = at(HealthchecksReach.read);
    expect(
      (empty.statusCode, empty.statusLabel, empty.level, empty.lastOkText),
      ('NO_CHECKS', '체크 없음', UiLevel.watch, '받은 적 없음'),
    );
    expect(notSet.route, AppRoutes.opsWatchdog);
    expect(
      _row(_vm(hasBody: _none), ConnectionTargetCodes.healthchecks).route,
      isNull,
    );
  });

  test('🔴 생존 신호 — 끊김(down) BLOCKED > 늦음(grace) WATCH > 첫 신호 대기 INFO > 정상 OK · 마지막 수신 = 가장 늦은 핑', () {
    final DateTime twoMin = _now.subtract(const Duration(minutes: 2));
    final DateTime threeH = _now.subtract(const Duration(hours: 3));
    ConnectionRow at(List<RemoteCheck> c) =>
        _row(_vm(checks: c), ConnectionTargetCodes.healthchecks);
    final ConnectionRow down = at(<RemoteCheck>[
      _check(RemoteCheckStatus.up, ping: threeH),
      _check(
        RemoteCheckStatus.down,
        ping: twoMin.subtract(const Duration(hours: 5)),
      ),
      _check(RemoteCheckStatus.grace),
    ]);
    expect(
      (down.statusCode, down.statusLabel, down.level),
      ('FAILED', '신호 끊김', UiLevel.blocked),
    );
    expect(down.detailLine, '감시 항목 3개 중 1개 신호 끊김');
    expect(down.lastOkText, '3시간 전에 마지막 수신');
    final ConnectionRow late = at(<RemoteCheck>[
      _check(RemoteCheckStatus.up, ping: twoMin),
      _check(RemoteCheckStatus.grace),
      _check(RemoteCheckStatus.fresh),
    ]);
    expect(
      (late.statusCode, late.statusLabel, late.level, late.detailLine),
      ('LATE', '늦음', UiLevel.watch, '감시 항목 3개 중 1개 기다리는 중'),
    );
    expect(late.lastOkText, '2분 전에 수신');
    final ConnectionRow waiting = at(<RemoteCheck>[
      _check(RemoteCheckStatus.fresh),
      _check(RemoteCheckStatus.fresh),
      _check(RemoteCheckStatus.up, ping: twoMin),
    ]);
    expect(
      (waiting.statusCode, waiting.statusLabel, waiting.level),
      ('WAITING', '첫 신호 대기', UiLevel.info),
    );
    expect(waiting.detailLine, '체크 3개 중 2개 첫 신호 전');
    final ConnectionRow ok = at(<RemoteCheck>[
      _check(RemoteCheckStatus.up, ping: twoMin),
      _check(RemoteCheckStatus.up, ping: threeH),
    ]);
    expect(
      (ok.statusCode, ok.statusLabel, ok.level, ok.detailLine),
      ('OK', '정상', UiLevel.ok, '체크 2개 모두 정상'),
    );
    // 멈춤 · 모르는 상태 · 지금 모드 거르기 = `connections_watch_truth_test`(R468).
    expect(
      at(<RemoteCheck>[_check(RemoteCheckStatus.fresh)]).lastOkText,
      '받은 적 없음',
    );
  });

  test('지난 시각 글자 — 방금 · 분 · 시간 · 일(미래 = 방금)', () {
    expect(connectionAgoText(_now, _now), '방금');
    expect(connectionAgoText(_now.add(const Duration(minutes: 5)), _now), '방금');
    expect(
      connectionAgoText(_now.subtract(const Duration(seconds: 59)), _now),
      '방금',
    );
    expect(
      connectionAgoText(_now.subtract(const Duration(minutes: 1)), _now),
      '1분 전',
    );
    expect(
      connectionAgoText(_now.subtract(const Duration(minutes: 59)), _now),
      '59분 전',
    );
    expect(
      connectionAgoText(_now.subtract(const Duration(hours: 1)), _now),
      '1시간 전',
    );
    expect(
      connectionAgoText(
        _now.subtract(const Duration(hours: 23, minutes: 59)),
        _now,
      ),
      '23시간 전',
    );
    expect(
      connectionAgoText(_now.subtract(const Duration(days: 1)), _now),
      '1일 전',
    );
    expect(
      connectionAgoText(_now.subtract(const Duration(days: 3)), _now),
      '3일 전',
    );
  });

  test('기준 = 지금 · 26시간 · KST 글자', () {
    final AsOf a = _vm().asOf;
    expect(a.observedAt, _now);
    expect(a.tradeDate, const TradeDate('2026-12-01'));
    expect(a.source, AsOfSource.localSqlite);
    expect(a.staleAfter, const Duration(seconds: 93600));
    expect(a.label, '연결 기준 2026-12-01 09:00');
  });

  test('표본과 같은 꼴 — VM · 행 JSON 키가 `m9/connections` 와 같다(글자는 엔진)', () {
    final Map<String, Object?> fx = _fx('m9/connections');
    final Map<String, Object?> ours =
        jsonDecode(jsonEncode(_vm().toJson())) as Map<String, Object?>;
    expect(ours.keys.toSet(), fx.keys.toSet());
    Map<String, Object?> first(Map<String, Object?> m) =>
        (m['rows']! as List<Object?>).first! as Map<String, Object?>;
    expect(first(ours).keys.toSet(), first(fx).keys.toSet());
    // 증권사 행 꼴 = `incident_token_expired` 의 BROKER_KIS 행(라벨만 «모의투자»를 덧붙였다).
    expect((first(ours)['label']! as String).startsWith('증권사 연결'), true);
  });
}
