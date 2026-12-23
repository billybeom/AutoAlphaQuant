// E11p3d-5h — M9 `S06` 기기 · 접근 관리 VM 짓기(설계 13 §8 R146 · 앱 05 S06 · 01 §29 K10~K35).
//
// 🔴 글자 = 엔진(표본 `m9/device_access*` 꼴) — 화면은 거르지도 · 세지도 않는다.
// 🔴 기기 = 이 폰(운영) 한 행 — 조회 전용 기기는 페어링(Supabase)으로만 생기는데 그 원천이 없다 → 0대 = 표본 빈 줄.
// 🔴 리스 = 로컬 판정(주문을 막는 그 판정의 «기록된 사실» 판 — data_sync `SqliteLeaseGate.recorded` · 🆕 리뷰 3차 C-3 · 01 §8 미결 236 ⓒ ·
//    R267 · 화면 읽기가 원격 RPC 를 부르지 않는다) 그대로 · 모름 = «확인 대기»(원격 실물 전 · 최근 원격 성공 기록 없음 — 주문 직전 잡이
//    다시 판정) · 세대 · 남은 시간 = Supabase 리스 · 신뢰 시각 전 → 없음.
// 🔴 QR 페어링 카드 = 조립에 발급 처리기가 있을 때만([DeviceAccessFacts.pairing] · 없음 = 부재 — «발급 버튼 XOR QR 자리»를 지어내지
//    않는다 · 🆕 R358 짓기 = `device_pairing.dart` [pairingTicketCardOf]) · 기기 이전 링크 = 본문이 있을 때만 · 잠김 = 생체 가드 전 → 없음.
// 🆕 미결 423(설계 13 §8 R363 · 342 ⓒ 이어받음) — 조회 전용 기기 행 = [DeviceAccessFacts.viewers](원격 `app_device` role viewer ·
//    조립 처리기가 쥔 마지막 목록): ACTIVE = «연결됨» OK + 「연결 끊기」(`deviceTokenRevoke{device_id}` · 확인 글자 = 표본 꼴) ·
//    REVOKED = «연결 끊김» INFO · 버튼 0 · PENDING · RETIRED = 행 0(페어링된 뷰어가 아니다 — 첫 클레임 전 자기 행 · X1) ·
//    차례 = 이 폰 → ACTIVE → REVOKED(각각 원천 차례 = 연결 시각 새것 먼저) · 접속 글자 = 서버 `last_seen_at` 이 있으면 그 시각(표본 꼴) ·
//    없으면 «연결 시각 …»(뷰어 쪽에서 `last_seen_at` 을 적는 곳 0 · 미결 437 — «30일째 접속 없음» 경고 = 원천 전 닫음).
//    0대 줄 = 읽은 목록(지금 · 캐시)에 ACTIVE 0 · 모름(아직 · 실패 + 캐시 0) = 줄 닫음 · 원천 없음 = 줄 그대로(R358 전과 같다).
//    🔴 이름 있는 새 형 = core 배럴 몫(R361 병합 뒤) → 칸 꼴 = 레코드 · 실패 갈래 = [PairingCallFailure] 재사용.
// 🆕 미결 436(계약 v1.55 · 01 §63 · 설계 13 §8 R376) — 읽기 실패 = [DeviceAccessVm.listNotice](글자 + 등급 · 조치가 다르면 다르게 —
//    연결 · 로그인 = ACT / 네트워크 = WATCH) · 기준 고지([AsOf.label])는 기준 시각만 말한다(R363 꼬리 걷음 — 같은 말 두 번 0).

import 'package:domain_contracts/domain_contracts.dart'
    show
        AppRoutes,
        AsOf,
        AsOfSource,
        DeviceAccessVm,
        DeviceListNotice,
        DeviceRow,
        LinkAction,
        RunMode,
        SettingsActionCall,
        SettingsActionId,
        TradeDate,
        UiLevel;

import 'device_pairing.dart'
    show DevicePairingFacts, PairingCallFailure, pairingTicketCardOf;
import 'lease_gate.dart' show LeaseVerdict;
import 'ledger_views.dart' show kstDateText;

/// 기기 화면 신선도(표본 93600초 = 26시간).
const Duration kDeviceAccessStaleAfter = Duration(hours: 26);

/// 조회 전용 기기가 0대일 때(표본 문장).
const String kDeviceAccessNoViewers = '연결된 조회 전용 기기가 없습니다.';

/// 기기 이전 링크 글자(표본).
const String kDeviceAccessMigrationLabel = '기기 이전 · 비상 복구';

/// 기기 화면 사실.
class DeviceAccessFacts {
  /// 사실을 만든다.
  const DeviceAccessFacts({
    required this.deviceId,
    required this.runMode,
    required this.lease,
    required this.hasBody,
    this.pairing,
    this.viewers,
  });

  /// 🆕 R358 — QR 페어링 카드 사실(없음 = 발급 처리기 없음 → 카드 부재).
  final DevicePairingFacts? pairing;

  /// 🆕 미결 423(R363) — 조회 전용 기기 목록 사실(없음 = 원천 없음 → 0대 줄 그대로 · R358 전과 같다).
  /// `rows` = 마지막으로 읽은 행(차례 = 원천 · 아직 못 읽음 = null) · `readAtUtc` = 그 행을 읽은 시각 · `failure` = 마지막 읽기 실패
  /// (성공 · 아직 = null — 실패해도 앞 행을 그대로 쥔다 = 캐시). 행 `status` = 서버 원문(PENDING · ACTIVE · RETIRED · REVOKED).
  final ({
    List<
      ({
        String deviceId,
        String label,
        String status,
        DateTime pairedAtUtc,
        DateTime? lastSeenAtUtc,
      })
    >?
    rows,
    DateTime? readAtUtc,
    PairingCallFailure? failure,
  })?
  viewers;

  /// 이 기기 id(백업 제외 자리 · 화면 미참조).
  final String deviceId;

  /// 지금 실행 모드.
  final RunMode runMode;

  /// 지금 리스 판정(주문을 막는 그 판정의 기록된 사실 판 — 원격 RPC 0).
  final LeaseVerdict lease;

  /// 조립 앱에 이 라우트의 본문이 있나(없으면 링크를 싣지 않는다).
  final bool Function(String route) hasBody;
}

String _two(int n) => n.toString().padLeft(2, '0');

// 🆕 R363 — 조회 전용 기기 행 글자(엔진 · 표본 `m9/device_access` 꼴).
const String _viewerRole = '조회 전용';
const String _viewerActive = '연결됨';
const String _viewerRevoked = '연결 끊김';
const String _viewerUnnamed = '이름 없는 조회 기기';
const String _viewerRevokeLabel = '연결 끊기';
const String _viewerRevokeArg = 'device_id';
const String _statusActive = 'ACTIVE';
const String _statusRevoked = 'REVOKED';

String _viewerRevokeConfirm(String label) =>
    '$label의 조회 연결을 지금 끊습니다. 즉시 조회가 차단되고, 다시 쓰려면 QR로 새로 연결해야 합니다.';

/// 한국 시각 «MM-DD HH:MM»(해가 다르면 «YYYY-MM-DD HH:MM»).
String _kstStamp(DateTime atUtc, DateTime nowUtc) {
  final DateTime k = atUtc.toUtc().add(const Duration(hours: 9));
  final DateTime n = nowUtc.toUtc().add(const Duration(hours: 9));
  final String day = '${_two(k.month)}-${_two(k.day)}';
  final String clock = '${_two(k.hour)}:${_two(k.minute)}';
  return k.year == n.year ? '$day $clock' : '${k.year}-$day $clock';
}

/// 읽기 실패 한 줄 · 등급(조치가 다르면 다르게).
(String, UiLevel) _viewerFailOf(PairingCallFailure f) => switch (f) {
  PairingCallFailure.notConfigured || PairingCallFailure.notSignedIn => (
    '설정에서 Supabase 연결과 로그인을 확인하세요.',
    UiLevel.act,
  ),
  PairingCallFailure.unreachable ||
  PairingCallFailure.unreadable ||
  PairingCallFailure.noLease ||
  PairingCallFailure.noTicketTtl ||
  PairingCallFailure.biometric => ('네트워크를 확인하세요. 잠시 뒤 다시 읽습니다.', UiLevel.watch),
};

/// 🆕 미결 436 — 목록 읽기 실패 칸(실패만 · 성공 · 아직 = null) · [heldAtUtc] = 쥔 행을 읽은 시각(행 없음 = null).
DeviceListNotice? _viewerListNotice(
  PairingCallFailure? f,
  DateTime? heldAtUtc,
  DateTime nowUtc,
) {
  if (f == null) return null;
  final (String todo, UiLevel level) = _viewerFailOf(f);
  final String head = heldAtUtc != null
      ? '조회 기기 목록은 ${_kstStamp(heldAtUtc, nowUtc)}에 읽은 것입니다. 지금은 읽지 못했습니다.'
      : '조회 기기 목록을 읽지 못했습니다.';
  return DeviceListNotice(text: '$head $todo', level: level);
}

/// 리스 칸 셋(누가 · 상태 · 색) + 이 폰 행 상태(글자 · 색).
(String, String, UiLevel, String, UiLevel) _leaseOf(
  LeaseVerdict v,
  RunMode run,
) => switch (v) {
  LeaseVerdict.valid => (
    '이 폰(운영)',
    run == RunMode.simInternal ? '유효 · 이 폰이 혼자 운영(모의)' : '유효',
    UiLevel.ok,
    '사용 중',
    UiLevel.ok,
  ),
  LeaseVerdict.invalid => (
    '없음 · 운영 권한이 잠겼습니다',
    '무효 · 주문이 멈춰 있습니다',
    UiLevel.blocked,
    '주문 멈춤 · 운영 권한 없음',
    UiLevel.watch,
  ),
  LeaseVerdict.unknown => (
    '확인할 수 없음',
    '확인 대기: 최근에 운영 권한을 확인한 기록이 없습니다. 주문 직전에 다시 확인하고, 확인되지 않으면 주문을 막습니다.',
    UiLevel.blocked,
    '주문 대기 · 운영 권한을 확인할 수 없음',
    UiLevel.watch,
  ),
};

/// 🔴 `S06` 기기 · 접근 관리.
DeviceAccessVm deviceAccessVmOf(
  DeviceAccessFacts f, {
  required DateTime nowUtc,
}) {
  final (
    String holder,
    String state,
    UiLevel leaseLevel,
    String phoneStatus,
    UiLevel phoneLevel,
  ) = _leaseOf(
    f.lease,
    f.runMode,
  );
  final DateTime k = nowUtc.toUtc().add(const Duration(hours: 9));
  // 🆕 R363 — 조회 전용 기기 행(ACTIVE → REVOKED · 그 밖 상태 = 행 0).
  final List<DeviceRow> active = <DeviceRow>[];
  final List<DeviceRow> revoked = <DeviceRow>[];
  for (final (
        :String deviceId,
        :String label,
        :String status,
        :DateTime pairedAtUtc,
        :DateTime? lastSeenAtUtc,
      )
      in f.viewers?.rows ?? const <Never>[]) {
    final String name = label.trim().isEmpty ? _viewerUnnamed : label.trim();
    final String seen = lastSeenAtUtc != null
        ? _kstStamp(lastSeenAtUtc, nowUtc)
        : '연결 시각 ${_kstStamp(pairedAtUtc, nowUtc)}';
    if (status == _statusActive) {
      active.add(
        DeviceRow(
          deviceId: deviceId,
          label: name,
          roleLabel: _viewerRole,
          statusLabel: _viewerActive,
          lastSeenText: seen,
          level: UiLevel.ok,
          revokeAction: SettingsActionCall(
            id: SettingsActionId.deviceTokenRevoke,
            args: <String, String>{_viewerRevokeArg: deviceId},
            label: _viewerRevokeLabel,
          ),
          revokeConfirmText: _viewerRevokeConfirm(name),
        ),
      );
    } else if (status == _statusRevoked) {
      revoked.add(
        DeviceRow(
          deviceId: deviceId,
          label: name,
          roleLabel: _viewerRole,
          statusLabel: _viewerRevoked,
          lastSeenText: seen,
          level: UiLevel.info,
        ),
      );
    }
  }
  // 0대 줄: 원천 없음 = 그대로 · 읽은 목록(지금 · 캐시) = ACTIVE 0 일 때만 · 모름 = 닫음.
  final bool known = f.viewers == null || f.viewers!.rows != null;
  return DeviceAccessVm(
    devices: <DeviceRow>[
      DeviceRow(
        deviceId: f.deviceId,
        label: '이 폰(운영)',
        roleLabel: '운영 기기',
        statusLabel: phoneStatus,
        lastSeenText: '지금',
        level: phoneLevel,
      ),
      ...active,
      ...revoked,
    ],
    leaseHolderLabel: holder,
    leaseStateLabel: state,
    leaseLevel: leaseLevel,
    migrationLink: f.hasBody(AppRoutes.x1Migration)
        ? const LinkAction(
            label: kDeviceAccessMigrationLabel,
            deepLink: AppRoutes.x1Migration,
          )
        : null,
    pairing: switch (f.pairing) {
      final DevicePairingFacts p => pairingTicketCardOf(p),
      null => null,
    },
    emptyLabel: known && active.isEmpty ? kDeviceAccessNoViewers : null,
    listNotice: _viewerListNotice(
      f.viewers?.failure,
      f.viewers?.rows == null ? null : f.viewers?.readAtUtc,
      nowUtc,
    ),
    asOf: AsOf(
      observedAt: nowUtc.toUtc(),
      tradeDate: TradeDate(kstDateText(nowUtc)),
      source: AsOfSource.localSqlite,
      staleAfter: kDeviceAccessStaleAfter,
      label: '기기 기준 ${kstDateText(nowUtc)} ${_two(k.hour)}:${_two(k.minute)}',
    ),
  );
}
