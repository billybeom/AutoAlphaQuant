// E11p3d-5h — M9 S06 기기 · 접근 관리 VM(설계 13 §8 R146) · 표본 = domain_contracts `m9/device_access*`.

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

// 2026-12-01 09:00 KST.
final DateTime _now = DateTime.utc(2026, 12, 1);
const String _id = '3f2b8c1e-9a4d-4b6f-8e2a-1c5d7f9b0a3e';

bool _none(String _) => false;

DeviceAccessVm _vm({
  LeaseVerdict lease = LeaseVerdict.valid,
  RunMode run = RunMode.simInternal,
  bool Function(String) hasBody = _none,
  DevicePairingFacts? pairing,
  _Viewers? viewers,
  DateTime? now,
}) => deviceAccessVmOf(
  DeviceAccessFacts(
    deviceId: _id,
    runMode: run,
    lease: lease,
    hasBody: hasBody,
    pairing: pairing,
    viewers: viewers,
  ),
  nowUtc: now ?? _now,
);

// 🆕 미결 423(R363) — 조회 기기 목록 사실 꼴(레코드 — 이름 있는 형 = 배럴 몫).
typedef _Row = ({
  String deviceId,
  String label,
  String status,
  DateTime pairedAtUtc,
  DateTime? lastSeenAtUtc,
});
typedef _Viewers = ({
  List<_Row>? rows,
  DateTime? readAtUtc,
  PairingCallFailure? failure,
});

_Row _row(
  String id,
  String status, {
  String label = '태블릿',
  DateTime? paired,
  DateTime? seen,
}) => (
  deviceId: id,
  label: label,
  status: status,
  pairedAtUtc: paired ?? DateTime.utc(2026, 11, 30, 22, 55),
  lastSeenAtUtc: seen,
);

Map<String, Object?> _fx(String name) {
  final Map<String, Object?> env = jsonDecode(
    File('../domain_contracts/fixtures/m9/$name.json').readAsStringSync(),
  ) as Map<String, Object?>;
  return (env['rows']! as List<Object?>).first! as Map<String, Object?>;
}

void main() {
  test(
    '🔴 기기 = 이 폰(운영) 한 행 · 조회 전용 0대 = 표본 빈 줄 · 폐기 버튼 0 · 기기 id = 그대로(화면 미참조)',
    () {
      final DeviceAccessVm vm = _vm();
      expect(vm.devices, hasLength(1));
      final DeviceRow phone = vm.devices.single;
      expect(phone.deviceId, _id);
      expect(
        (phone.label, phone.roleLabel, phone.lastSeenText),
        ('이 폰(운영)', '운영 기기', '지금'),
      );
      expect(phone.revokeAction, isNull);
      expect(phone.revokeConfirmText, isNull);
      expect(vm.emptyLabel, _fx('device_access_no_viewers')['empty_label']);
    },
  );

  test('🔴 리스 유효(모의 = 이 폰 단독) = OK · 이 폰 «사용 중» · 다른 모드 유효 = «유효»', () {
    final DeviceAccessVm vm = _vm();
    expect(
      (vm.leaseHolderLabel, vm.leaseStateLabel, vm.leaseLevel),
      ('이 폰(운영)', '유효 — 이 폰 단독 리스(모의)', UiLevel.ok),
    );
    expect(
      (vm.devices.single.statusLabel, vm.devices.single.level),
      ('사용 중', UiLevel.ok),
    );
    expect(_vm(run: RunMode.live).leaseStateLabel, '유효');
    expect(_vm(run: RunMode.simBroker).leaseStateLabel, '유효');
  });

  test(
    '🔴 리스 무효(봉인) · 모름(서버 연결 전) = BLOCKED · 이 폰 = 주문 멈춤/대기 WATCH(주문을 막는 그 판정)',
    () {
      final DeviceAccessVm sealed = _vm(lease: LeaseVerdict.invalid);
      expect(
        (sealed.leaseHolderLabel, sealed.leaseStateLabel, sealed.leaseLevel),
        ('없음 — 리스가 봉인됐습니다', '무효 — 주문이 멈춰 있습니다', UiLevel.blocked),
      );
      expect(
        (sealed.devices.single.statusLabel, sealed.devices.single.level),
        ('주문 멈춤 — 리스 없음', UiLevel.watch),
      );
      final DeviceAccessVm unknown = _vm(
        lease: LeaseVerdict.unknown,
        run: RunMode.live,
      );
      expect(
        (unknown.leaseHolderLabel, unknown.leaseStateLabel, unknown.leaseLevel),
        (
          '확인할 수 없음',
          '확인 대기 — 최근 리스 확인 기록이 없습니다 · 주문 직전에 다시 확인하고, 확인되지 않으면 주문이 막힙니다',
          UiLevel.blocked,
        ),
      );
      expect(
        (unknown.devices.single.statusLabel, unknown.devices.single.level),
        ('주문 대기 — 리스를 확인할 수 없음', UiLevel.watch),
      );
    },
  );

  test('🔴 원천 전 칸 = 없음(세대 · 남은 시간 · QR 페어링 · 잠김) · 기기 이전 링크 = 본문 있을 때만', () {
    final DeviceAccessVm vm = _vm();
    expect(vm.leaseEpochText, isNull);
    expect(vm.leaseEtaText, isNull);
    expect(vm.pairing, isNull);
    expect(vm.lockedLabel, isNull);
    expect(vm.migrationLink, isNull);
    expect(
      _vm(hasBody: (String r) => r == AppRoutes.x1Migration).migrationLink,
      const LinkAction(
        label: '기기 이전 · 강등 · 비상 복구',
        deepLink: AppRoutes.x1Migration,
      ),
    );
    expect(
      _vm(hasBody: (String r) => r != AppRoutes.x1Migration).migrationLink,
      isNull,
    );
  });

  test('기준 = 지금 · 26시간 · KST 글자', () {
    final AsOf a = _vm().asOf;
    expect(a.observedAt, _now);
    expect(a.tradeDate, const TradeDate('2026-12-01'));
    expect(a.source, AsOfSource.localSqlite);
    expect(a.staleAfter, const Duration(seconds: 93600));
    expect(a.label, '기기 기준 2026-12-01 09:00');
  });

  test('표본과 같은 꼴 — VM · 기기 행 JSON 키가 `device_access` 와 같다(값 없는 선택 칸 제외)', () {
    final Map<String, Object?> fx = _fx('device_access');
    final Map<String, Object?> ours = jsonDecode(
      jsonEncode(
        _vm(hasBody: (String r) => r == AppRoutes.x1Migration).toJson(),
      ),
    ) as Map<String, Object?>;
    expect(ours.keys.toSet(), fx.keys.toSet());
    Map<String, Object?> first(Map<String, Object?> m) =>
        (m['devices']! as List<Object?>).first! as Map<String, Object?>;
    expect(first(ours).keys.toSet(), first(fx).keys.toSet());
    // 표본의 이 폰 행 글자와 같다(조회 전용 · 리스 글자는 엔진 상황에 따라 다르다).
    expect(first(ours)['label'], first(fx)['label']);
    expect(first(ours)['role_label'], first(fx)['role_label']);
    expect(ours['migration_link'], fx['migration_link']);
  });

  // 🆕 R358(미결 342 ⓑ) — QR 카드 = 발급 처리기가 있을 때만(사실 없음 = 부재 그대로).
  test(
    '🔴 QR 카드 — 사실 없음 = 부재 · 있음 = 엔진 카드(티켓 없음 = 발급 버튼 · 살아 있음 = QR 자리 + 만료)',
    () {
      expect(_vm().pairing, isNull);
      final PairingTicketCard none = _vm(
        pairing: DevicePairingFacts(nowUtc: _now),
      ).pairing!;
      expect(none.issueAction, kPairingIssueAction);
      expect(none.qrSlotId, isNull);
      final PairingTicketCard live = _vm(
        pairing: DevicePairingFacts(
          nowUtc: _now,
          ticketExpiresAtUtc: _now.add(const Duration(minutes: 15)),
        ),
      ).pairing!;
      expect(live.issueAction, isNull);
      expect(live.qrSlotId, SettingsSlotIds.pairingQrDisplay);
      expect(live.expiresText, '09:15 까지 유효');
      // 표본 JSON 키 꼴 그대로(카드가 있어도 VM 키 = 표본 키).
      final Map<String, Object?> ours = jsonDecode(
        jsonEncode(_vm(pairing: DevicePairingFacts(nowUtc: _now)).toJson()),
      ) as Map<String, Object?>;
      expect(ours['pairing'], _fx('device_access')['pairing']);
    },
  );

  // 🆕 미결 423(R363) — 조회 전용 기기 행 · 0대 줄 · 읽기 실패 꼬리.
  Map<String, Object?> fxRow(String id) =>
      (_fx('device_access')['devices']! as List<Object?>).firstWhere(
            (Object? r) => (r! as Map<String, Object?>)['device_id'] == id,
          )!
          as Map<String, Object?>;

  test('🔴 읽은 목록 = 이 폰 → ACTIVE → REVOKED(원천 차례) · PENDING · RETIRED 행 0 · ACTIVE 만 끊기 버튼 · 글자 = 표본 꼴', () {
    final DeviceAccessVm vm = _vm(
      viewers: (
        rows: <_Row>[
          _row('vw-gone', 'REVOKED', label: '예전 휴대폰'),
          _row('vw-a', 'ACTIVE'),
          _row('vw-p', 'PENDING', label: '자기 행'),
          _row('vw-b', 'ACTIVE', label: '  업무용 노트북(웹) '),
          _row('vw-r', 'RETIRED'),
        ],
        readAtUtc: _now,
        failure: null,
      ),
    );
    expect(vm.devices.map((DeviceRow r) => r.deviceId), <String>[
      _id,
      'vw-a',
      'vw-b',
      'vw-gone',
    ]);
    final DeviceRow a = vm.devices[1];
    final Map<String, Object?> fa = fxRow('dev_vw_01');
    expect(a.label, '태블릿');
    expect(a.roleLabel, fa['role_label']);
    expect(a.statusLabel, fa['status_label']);
    expect(a.level, UiLevel.ok);
    final SettingsActionCall act = a.revokeAction!;
    final Map<String, Object?> fAct =
        fa['revoke_action']! as Map<String, Object?>;
    expect(act.id, SettingsActionId.deviceTokenRevoke);
    expect(act.id.wire, fAct['id']);
    expect(act.args, <String, String>{'device_id': 'vw-a'});
    expect(act.label, fAct['label']);
    expect(a.revokeConfirmText, fa['revoke_confirm_text']);
    // 라벨 앞뒤 공백 = 걷음 · 확인 글자에 그 이름.
    expect(vm.devices[2].label, '업무용 노트북(웹)');
    expect(
      vm.devices[2].revokeConfirmText,
      startsWith('업무용 노트북(웹)의 조회 연결을 지금 끊습니다.'),
    );
    final DeviceRow gone = vm.devices[3];
    final Map<String, Object?> fg = fxRow('dev_vw_03');
    expect(gone.statusLabel, fg['status_label']);
    expect(gone.roleLabel, fg['role_label']);
    expect(gone.level, UiLevel.info);
    expect(gone.revokeAction, isNull);
    expect(gone.revokeConfirmText, isNull);
    // ACTIVE 가 있으면 0대 줄 0 · 실패 아님 = 읽기 실패 칸 0.
    expect(vm.listNotice, isNull);
    expect(vm.emptyLabel, isNull);
    expect(vm.asOf.label, '기기 기준 2026-12-01 09:00');
    // 계약 꼴(JSON 왕복 · 행 키 = 표본 키).
    final Map<String, Object?> j =
        jsonDecode(jsonEncode(vm.toJson())) as Map<String, Object?>;
    expect(DeviceAccessVm.fromJson(j), vm);
    final List<Object?> rows = j['devices']! as List<Object?>;
    expect((rows[1]! as Map<String, Object?>).keys.toSet(), fa.keys.toSet());
  });

  test('🔴 접속 글자 = 서버 접속 시각(표본 꼴) · 없으면 «연결 시각 …» · 해가 다르면 연도 · 빈 이름 = 이름 없는 조회 기기', () {
    final DeviceAccessVm vm = _vm(
      viewers: (
        rows: <_Row>[
          _row('s', 'ACTIVE', seen: DateTime.utc(2026, 11, 30, 22, 55)),
          _row('p', 'ACTIVE'),
          _row(
            'y',
            'REVOKED',
            label: '   ',
            paired: DateTime.utc(2025, 12, 31, 14, 59),
          ),
        ],
        readAtUtc: _now,
        failure: null,
      ),
    );
    expect(vm.devices[1].lastSeenText, '12-01 07:55');
    expect(vm.devices[2].lastSeenText, '연결 시각 12-01 07:55');
    expect(vm.devices[3].lastSeenText, '연결 시각 2025-12-31 23:59');
    expect(vm.devices[3].label, '이름 없는 조회 기기');
    expect(vm.devices[3].statusLabel, '연결 끊김');
  });

  test('🔴 0대 줄 — 원천 없음 = 그대로 · 읽은 목록에 ACTIVE 0 = 줄 · 아직 못 읽음 = 닫음', () {
    final String? noViewers =
        _fx('device_access_no_viewers')['empty_label'] as String?;
    expect(noViewers, kDeviceAccessNoViewers);
    expect(_vm().emptyLabel, noViewers);
    expect(
      _vm(viewers: (rows: <_Row>[], readAtUtc: _now, failure: null)).emptyLabel,
      noViewers,
    );
    final DeviceAccessVm onlyGone = _vm(
      viewers: (
        rows: <_Row>[_row('g', 'REVOKED')],
        readAtUtc: _now,
        failure: null,
      ),
    );
    expect(onlyGone.devices, hasLength(2));
    expect(onlyGone.emptyLabel, noViewers);
    final DeviceAccessVm pending = _vm(
      viewers: (rows: null, readAtUtc: null, failure: null),
    );
    expect(pending.devices, hasLength(1));
    expect(pending.emptyLabel, isNull);
    expect(pending.asOf.label, '기기 기준 2026-12-01 09:00');
    expect(pending.listNotice, isNull);
    expect(_vm().listNotice, isNull);
  });

  test('🔴 읽기 실패(미결 436) — 캐시 있음 = 행 그대로(끊기 = 서버 판정) + 칸(읽은 시각) · 캐시 없음 = 행 · 줄 0 + 칸 · 조치가 다르면 글자 · 등급이 다르다 · 기준 고지 = 기준 시각만', () {
    const String network = '네트워크를 확인하세요. 잠시 뒤 다시 읽습니다.';
    const String login = '설정에서 Supabase 연결과 로그인을 확인하세요.';
    const String stamp = '기기 기준 2026-12-01 09:00';
    final DeviceAccessVm held = _vm(
      viewers: (
        rows: <_Row>[_row('vw-a', 'ACTIVE')],
        readAtUtc: _now.subtract(const Duration(minutes: 5)),
        failure: PairingCallFailure.unreachable,
      ),
    );
    expect(held.devices, hasLength(2));
    expect(held.devices[1].revokeAction, isNotNull);
    expect(held.emptyLabel, isNull);
    expect(
      held.listNotice,
      const DeviceListNotice(
        text: '조회 기기 목록은 12-01 08:55 에 읽은 것입니다. 지금은 읽지 못했습니다. $network',
        level: UiLevel.watch,
      ),
    );
    expect(held.asOf.label, stamp);
    final DeviceAccessVm heldEmpty = _vm(
      viewers: (
        rows: <_Row>[],
        readAtUtc: _now,
        failure: PairingCallFailure.unreadable,
      ),
    );
    expect(heldEmpty.emptyLabel, kDeviceAccessNoViewers);
    expect(heldEmpty.listNotice!.text, contains('12-01 09:00 에 읽은 것입니다'));
    for (final (PairingCallFailure f, String says, UiLevel level)
        in <(PairingCallFailure, String, UiLevel)>[
          (PairingCallFailure.unreachable, network, UiLevel.watch),
          (PairingCallFailure.unreadable, network, UiLevel.watch),
          (PairingCallFailure.notSignedIn, login, UiLevel.act),
          (PairingCallFailure.notConfigured, login, UiLevel.act),
        ]) {
      final DeviceAccessVm vm = _vm(
        viewers: (rows: null, readAtUtc: null, failure: f),
      );
      expect(vm.devices, hasLength(1), reason: f.name);
      expect(vm.emptyLabel, isNull, reason: f.name);
      expect(
        vm.listNotice,
        DeviceListNotice(text: '조회 기기 목록을 읽지 못했습니다. $says', level: level),
        reason: f.name,
      );
      expect(vm.asOf.label, stamp, reason: f.name);
    }
    // 읽은 시각이 없으면 «읽은 것» 꼴을 짓지 않는다.
    expect(
      _vm(
        viewers: (
          rows: <_Row>[],
          readAtUtc: null,
          failure: PairingCallFailure.unreachable,
        ),
      ).listNotice!.text,
      startsWith('조회 기기 목록을 읽지 못했습니다.'),
    );
  });

  test('🔴 표본 대조(계약 v1.55 · 01 §63 K512) — 읽기 실패 칸 둘 = 이 엔진 글자 · 등급 그대로', () {
    // 표본의 지금 = 2026-08-31 09:00 KST.
    final DateTime at = DateTime.utc(2026, 8, 31);
    Object? notice(_Viewers v) =>
        jsonDecode(jsonEncode(_vm(viewers: v, now: at).listNotice!.toJson()));
    expect(
      notice((
        rows: null,
        readAtUtc: null,
        failure: PairingCallFailure.unreachable,
      )),
      _fx('device_access_list_failed')['list_notice'],
    );
    expect(
      notice((
        rows: <_Row>[_row('vw-a', 'ACTIVE')],
        readAtUtc: at.subtract(const Duration(minutes: 5)),
        failure: PairingCallFailure.notSignedIn,
      )),
      _fx('device_access_list_held')['list_notice'],
    );
  });
}
