// 🆕 미결 247 ⓑ — M9 `S06` 뷰어 페어링 동작 operator 판: QR 티켓 발급 · 뷰어 폐기(설계 13 §8 R323 · 05 S06 · 01 §29 K15 · K18 ·
// 계약 v1.41 §50 · v1.45 §53).
//
// 🔴 발급(`devicePairingTicketCreate{}`) 차례 = 인자 {} → 운영 설정 티켓 수명(미결 182 · 받는 범위 밖 = 못 읽음) → 기기 id · 쥔 리스 epoch
//    (0 = 리스를 쥔 적 없음 · 망 0) → 🔴 생체 확인(QR 하나가 모든 조회 권한을 준다 — 망 0 · 목적 글자 = 계약 창 · 01 §8 미결 341) →
//    옛 티켓을 먼저 버림(서버가 바꿔 넣었을 수 있다) → 클라이언트(논스 · 해시 · QR 한 벌 = data_sync) → 성공 = 티켓을 메모리에 쥔다.
// 🔴 티켓(QR 한 벌 · 논스)은 이 객체의 메모리에만 — VM · 결과 · 기록 · 원장 · 금고 0 · 읽는 쪽 = QR 슬롯 위젯(다음 조각) · 만료(신뢰 시각) ·
//    새 발급 · [clear] 에서 버린다.
// 🔴 폐기(`deviceTokenRevoke{device_id}`) = 생체 0(권한을 줄이는 쪽) · 답을 잃은 폐기 = «확인하지 못했다»(서버 멱등 — 다시 눌러도 안전).
// 🔴 같은 동작을 겹쳐 누르면 같은 결과를 기다린다(발급 = 하나 · 폐기 = 기기마다 하나).
// 🔴 결과 글자 · 등급 · 코드 = 엔진(`pairingIssueResultOf` · `pairingRevokeResultOf`).
// 🆕 미결 342 ⓐ(설계 13 §8 R358) — 조립 = [operatorPairingOf](실행 묶음 → 처리기 하나 · 셸 `operatorPairingProvider` 가 쥔다 — 설정 동작 ·
//    S06 VM · QR 슬롯이 같은 인스턴스): 클라이언트 = 실행 묶음 `pairingRpc` · 기기 id = 실행 묶음 · 쥔 epoch = 지금 화면 원장의
//    `SqliteLeaseGate.epoch`(화면 상태 없음 = 0 = 리스 쥔 적 없음) · 수명 = 운영 설정 X1 `migration.ticket_ttl_minutes`(182 발주자
//    «묶음» · 새 칸 0) · 생체 = 실행 묶음 `biometricSign`(`BiometricPurpose.viewerPairing` · 창구 없음 = 늘 거절 → 표본 ar_s06_03).
// 🆕 R358 — 만료 = [now](신뢰 시각 · 모르면 이 폰 시각 — 가리기만)가 서버 만료에 닿으면 티켓을 버린다(한 번 타이머 · [ticket] 을 듣는
//    S06 VM 이 곧바로 카드를 닫는다) · [dispose] = 타이머 · 알림 끝.
// 🆕 미결 423(설계 13 §8 R363 · 342 ⓒ 이어받음) — 조회 전용 기기 목록(원격 `app_device` role viewer · [PairingRpc.viewers]):
//    🔴 처리기 메모리만(원장 · `sync_state` · 금고 · 디스크 쓰기 0 — R267 되울림 교훈) · 읽는 때 = [ensureViewers](S06 VM 이 부른다 ·
//    기다리지 않는다 — VM 은 쥔 목록으로 곧바로) 첫 번 · 끊기 뒤(결과 무엇이든) · 티켓이 끝날 때(만료 · 버림 — 마지막 클레임을 줍는다) ·
//    티켓이 살아 있는 동안 · 읽기 실패 뒤 = [viewerRefresh] 마다(운영 설정 `devices.viewer_list_refresh_seconds` 잠정 · 없음 = 주기 0) ·
//    그 밖 = 다시 읽지 않는다(목록을 바꾸는 길 = 이 폰의 끊기 · QR 클레임 · S06 스트림은 프로세스 내내 산다 → 쉼 없는 읽기 0).
//    🔴 되울림 0: 다음 주기 = 읽기가 끝난 뒤에 거는 한 번 타이머 · 끝 알림 = 보이는 것(행 · 실패)이 바뀔 때만 · 알림은 읽기를 부르지 않는다.
//    겹침 = 읽기 하나 · 읽는 중 끊기 · 티켓 끝 = 끝난 뒤 한 번 더(앞선 답을 믿지 않는다) · 실패 = 앞 목록을 그대로 쥔다(캐시).
// 🆕 미결 438 ⓐ(설계 13 §8 R365) — 클레임 뒤 QR 닫기: 서버 `pairing_claim` 은 뷰어 행을 ACTIVE 로 넣고(`paired_at` = 서버 now())
//    그 소유자의 티켓을 지운다(한 번 쓰는 티켓) → 목록 읽기에 쥔 티켓의 발급 시각(서버 = 만료 − 수명 · `pairing_ticket_issue`
//    now() + 수명 — 기기 시계 0) 이후에 연결된 행(ACTIVE · 그 사이 끊겼으면 REVOKED)이 보이면 그 티켓은 이미 쓰였다 → 티켓을 버린다
//    (S06 카드가 닫히고 같은 읽기의 새 행이 «연결됨» 으로 보인다 · 그 버림은 다시 읽기를 부르지 않는다 — 방금 읽었다).
//    판정 = 성공한 읽기만 · 지금 쥔 티켓의 발급 시각으로만(발급 앞에 떠난 읽기의 답도 안전).
// 🆕 미결 438 ⓑ(계약 v1.54 · 01 §62 K507 · 설계 13 §8 R368) — 연결 결과 한 줄: 티켓을 쓴 행이 ACTIVE 면 그 기기 · 티켓의 원래 만료를
//    [claimed] 로 쥔다(S06 카드 머리 «연결됐습니다» · 글자 = 엔진) · 버림 = 원래 만료 · 새 발급 · [clear] · 성공한 읽기에 그 기기가 더는
//    ACTIVE 가 아님(끊김) · 끊긴 행만 있으면 쥐지 않는다(연결됐다고 말하지 않는다) · 메모리만 · 새 수치 0.
// 🆕 미결 436(계약 v1.55 · 01 §63 K513 · 설계 13 §8 R376) — 다시 읽기 [retryViewers] = S06 을 다시 들을 때(화면 «다시 시도») · 마지막
//    읽기가 실패였을 때만 한 번(그 밖 = 0 — 쉼 없는 읽기 0 그대로) · 읽는 중이면 그 읽기를 같이 기다린다.

import 'dart:async';

import 'package:core_engine/core_engine.dart'
    show
        BiometricOutcome,
        PairingCallFailure,
        pairingIssueResultOf,
        pairingRevokeResultOf;
import 'package:data_sync/data_sync.dart'
    show
        DeviceLedgerFailure,
        LeaseRpcFailure,
        PairingIssueOutcome,
        PairingRpc,
        PairingRpcResult,
        PairingTicket,
        SqliteLeaseGate,
        ViewerDevice,
        ViewerDevicesRead;
import 'package:domain_contracts/domain_contracts.dart'
    show ActionResult, BiometricPurpose, PairingTicketLimits;
import 'package:flutter/foundation.dart'
    show
        ChangeNotifier,
        ValueListenable,
        ValueNotifier,
        listEquals,
        visibleForTesting;

import 'operator_runtime.dart';
import 'operator_view.dart';

/// `deviceTokenRevoke` 인자 키(계약 `SettingsActions` 문서 — `{device_id}`).
const String kPairingRevokeDeviceArg = 'device_id';

/// 🆕 미결 423(R363) — 조회 전용 기기 목록의 마지막 상태(처리기 메모리) · `rows` = 마지막으로 읽은 행(원천 차례 · 아직 = null) ·
/// `readAtUtc` = 그 행을 읽은 시각 · `failure` = 마지막 읽기 실패(성공 = null · 실패해도 `rows` 는 앞 것 그대로).
typedef OperatorViewerList = ({
  List<ViewerDevice>? rows,
  DateTime? readAtUtc,
  PairingCallFailure? failure,
});

/// 🆕 미결 438 ⓑ(R368) — 방금 이 폰의 QR 로 연결된 조회 기기 · `untilUtc` = 쓰인 티켓의 원래 서버 만료(그때까지만 결과 글자).
typedef PairingClaim = ({String deviceId, DateTime untilUtc});

/// 🆕 S06 페어링 동작(operator).
class OperatorPairing {
  /// 만든다 — [rpc] = 페어링 클라이언트 · [deviceId] = 이 기기 id(없음 = null) · [epoch] = 쥔 원격 리스 epoch(0 = 없음) ·
  /// [ticketTtlMinutes] = 운영 설정 티켓 수명(미결 182 · 못 읽음 = null) · [confirm] = 발급 앞 생체 확인(참 = 통과) ·
  /// 🆕 R358 [now] = 만료를 가리는 지금(신뢰 시각 · 모르면 이 폰 시각 · 없음 = 만료 타이머 0 — 읽는 쪽이 [liveAt] 로 가린다) ·
  /// 🆕 R363 [viewerRefresh] = 조회 기기 목록 다시 읽기 간격(없음 = 주기 0 · 0 이하 = [ArgumentError]) · [viewerNow] = 읽은 시각
  /// (기준 고지와 같은 시계 · 없음 = 이 폰 시각).
  OperatorPairing({
    required this._rpc,
    required this._deviceId,
    required this._epoch,
    required int? ticketTtlMinutes,
    required this._confirm,
    this._now,
    this._viewerRefresh,
    this._viewerNow,
  }) : _ttl = ticketTtlMinutes {
    final Duration? every = _viewerRefresh;
    if (every != null && every <= Duration.zero) {
      throw ArgumentError.value(every, 'viewerRefresh', '0 보다 커야');
    }
    _ticket.addListener(_onTicket);
  }

  final PairingRpc _rpc;
  final String? Function() _deviceId;
  final int Function() _epoch;
  final int? _ttl;
  final Future<bool> Function() _confirm;
  final DateTime Function()? _now;
  final Duration? _viewerRefresh;
  final DateTime Function()? _viewerNow;
  Timer? _expiry;
  bool _disposed = false;

  // 🆕 R363 — 조회 기기 목록.
  final _ViewerList _viewers = _ViewerList();
  Future<void>? _reading;
  Timer? _cycle;
  bool _looked = false;
  bool _again = false;
  PairingTicket? _seen;

  // 🆕 R368 — 연결 결과(없음 = null) · 그 끝 타이머.
  final ValueNotifier<PairingClaim?> _claimed = ValueNotifier<PairingClaim?>(
    null,
  );
  Timer? _claimEnd;
  // 🆕 R365 — 쥔 티켓의 발급 시각(서버 시계 · 만료 − 수명) · 티켓 없음 = null.
  DateTime? _issuedAt;

  final ValueNotifier<PairingTicket?> _ticket = ValueNotifier<PairingTicket?>(
    null,
  );
  Future<ActionResult>? _issuing;
  final Map<String, Future<ActionResult>> _revoking =
      <String, Future<ActionResult>>{};

  /// 🔴 지금 쥔 티켓(QR 슬롯 위젯만 읽는다 · VM 은 만료 시각만).
  ValueListenable<PairingTicket?> get ticket => _ticket;

  /// [trustedNowUtc] 에 살아 있는 티켓 — 만료됐으면 버리고 null.
  PairingTicket? liveAt(DateTime trustedNowUtc) {
    final PairingTicket? t = _ticket.value;
    if (t == null) return null;
    if (t.liveAt(trustedNowUtc)) return t;
    _drop();
    return null;
  }

  /// 🆕 R368 — 방금 이 폰의 QR 로 연결된 기기(원래 QR 만료까지 · 없음 = null).
  ValueListenable<PairingClaim?> get claimed => _claimed;

  /// 쥔 티켓을 버린다(화면을 떠남 · 잠김) · 🆕 R368 연결 결과도.
  void clear() {
    _dropClaim();
    _drop();
  }

  /// 🆕 R358 — 끝(프로세스 · 셸이 내려갈 때) — 타이머 · 알림을 닫는다 · 🆕 R363 목록 주기 · 알림도.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _expiry?.cancel();
    _expiry = null;
    _cycle?.cancel();
    _cycle = null;
    _claimEnd?.cancel();
    _claimEnd = null;
    _claimed.dispose();
    _ticket.removeListener(_onTicket);
    _ticket.dispose();
    _viewers.dispose();
  }

  /// 🆕 R363 — 조회 전용 기기 목록의 마지막 상태(아직 = null · 알림 = 보이는 것이 바뀔 때만).
  ValueListenable<OperatorViewerList?> get viewers => _viewers;

  /// 🆕 R363 — S06 VM 이 부른다: 처음이면 읽기를 시작한다(🔴 부르는 쪽은 기다리지 않는다) · 읽는 중이면 그 읽기 · 그 밖 = 곧바로 끝.
  Future<void> ensureViewers() {
    if (_disposed) return Future<void>.value();
    if (!_looked) {
      _looked = true;
      _start();
    }
    return _reading ?? Future<void>.value();
  }

  /// 🆕 미결 436(R376) — 마지막 읽기가 실패였으면 지금 한 번 다시 읽고 끝까지 기다린다(읽는 중 = 그 읽기 · 실패 아님 · 아직 = 0).
  Future<void> retryViewers() {
    if (_disposed || _viewers.value?.failure == null) {
      return Future<void>.value();
    }
    if (_reading == null) _start();
    return _reading ?? Future<void>.value();
  }

  /// 🆕 R363 — 시험용: 읽는 중인 목록 읽기(끝난 뒤 한 번 더 포함)가 다 끝날 때까지.
  @visibleForTesting
  Future<void> viewersSettled() async {
    while (_reading != null) {
      await _reading;
    }
  }

  // 🆕 R363 — 티켓이 생기면 주기를 건다(클레임 기다림) · 끝나면(만료 · 버림 · 새 발급 앞) 한 번 다시 읽는다.
  void _onTicket() {
    final PairingTicket? t = _ticket.value;
    final PairingTicket? was = _seen;
    _seen = t;
    if (t != null && was == null) {
      _armCycle();
    } else if (t == null && was != null) {
      _kick();
    }
  }

  // 🆕 R363 — 다시 읽기(S06 을 본 적 없음 = 0 · 읽는 중 = 끝난 뒤 한 번 더).
  void _kick() {
    if (_disposed || !_looked) return;
    if (_reading != null) {
      _again = true;
      return;
    }
    _start();
  }

  void _start() {
    _cycle?.cancel();
    _cycle = null;
    _reading = _readViewers().whenComplete(() {
      _reading = null;
      if (_disposed) return;
      if (_again) {
        _again = false;
        _start();
        return;
      }
      _armCycle();
    });
  }

  // 🆕 R363 — 다음 주기(한 번 타이머 · 읽기가 끝난 뒤에만) = 간격이 있고 · 티켓이 살아 있거나 마지막 읽기가 실패했을 때.
  void _armCycle() {
    _cycle?.cancel();
    _cycle = null;
    final Duration? every = _viewerRefresh;
    if (_disposed || !_looked || _reading != null || every == null) return;
    if (_ticket.value == null && _viewers.value?.failure == null) return;
    _cycle = Timer(every, () {
      _cycle = null;
      _kick();
    });
  }

  Future<void> _readViewers() async {
    ViewerDevicesRead r;
    try {
      r = await _rpc.viewers();
    } on Exception {
      r = const ViewerDevicesRead.failed(DeviceLedgerFailure.badResponse);
    }
    // 🔴 끝난 뒤 늦게 온 답은 아무것도 쓰지 않는다.
    if (_disposed) return;
    final OperatorViewerList? was = _viewers.value;
    final List<ViewerDevice>? rows = r.devices;
    final DeviceLedgerFailure? f = r.failure;
    if (rows != null && f == null) {
      _viewers.put((
        rows: rows,
        readAtUtc: (_viewerNow?.call() ?? DateTime.now()).toUtc(),
        failure: null,
      ));
      // 🆕 R365 — 쥔 티켓이 이미 쓰였으면(발급 뒤 연결된 행) 버린다 · 이 버림은 다시 읽기를 부르지 않는다(방금 읽었다).
      final ViewerDevice? by = _claimedBy(rows);
      if (by != null) {
        // 🆕 R368 — 결과를 먼저 쥐고 티켓을 버린다(카드가 QR → 결과 글자로 바로 간다 · 사이에 보통 머리 0).
        _holdClaim(by, _ticket.value);
        _seen = null;
        _drop();
      }
      _dropClaimIfGone(rows);
      return;
    }
    _viewers.put((
      rows: was?.rows,
      readAtUtc: was?.readAtUtc,
      failure: _listFailureOf(f ?? DeviceLedgerFailure.badResponse),
    ));
  }

  static PairingCallFailure _listFailureOf(DeviceLedgerFailure f) =>
      switch (f) {
        DeviceLedgerFailure.config => PairingCallFailure.notConfigured,
        DeviceLedgerFailure.notSignedIn ||
        DeviceLedgerFailure.unauthorized => PairingCallFailure.notSignedIn,
        DeviceLedgerFailure.tokenRefresh ||
        DeviceLedgerFailure.network ||
        DeviceLedgerFailure.server => PairingCallFailure.unreachable,
        DeviceLedgerFailure.badResponse => PairingCallFailure.unreadable,
      };

  // 🆕 R365 — 클레임이 만드는 상태(ACTIVE) · 그 뒤 끊김(REVOKED) — PENDING · RETIRED 는 클레임 흔적이 아니다.
  static const Set<String> _claimedStatuses = <String>{'ACTIVE', 'REVOKED'};

  static const String _active = 'ACTIVE';

  // 🆕 R365 — 지금 쥔 티켓의 발급 시각 이후(같은 시각 포함 · 서버 시계끼리)에 연결된 조회 기기 행(쓰이지 않음 = null)
  //    (발급 시각은 [_hold] 가 티켓과 함께 쥐고 [_drop] 이 함께 버린다 — 없음 = 쥔 티켓 없음) · 🆕 R368 ACTIVE 가 먼저(결과 글자의 기기).
  ViewerDevice? _claimedBy(List<ViewerDevice> rows) {
    final DateTime? since = _issuedAt;
    if (since == null) return null;
    final List<ViewerDevice> hits = rows
        .where(
          (ViewerDevice d) =>
              _claimedStatuses.contains(d.status) &&
              !d.pairedAtUtc.isBefore(since),
        )
        .toList();
    return hits.where((ViewerDevice d) => d.status == _active).firstOrNull ??
        hits.firstOrNull;
  }

  // 🆕 R368 — 쓰인 티켓 [used] 의 연결 결과를 쥔다(끊긴 행 = 0 — 연결됐다고 말하지 않는다).
  void _holdClaim(ViewerDevice by, PairingTicket? used) {
    if (used == null || by.status != _active) return;
    _claimed.value = (deviceId: by.deviceId, untilUtc: used.expiresAtUtc);
    _armClaim();
  }

  // 🆕 R368 — 성공한 읽기에 그 기기가 더는 ACTIVE 가 아니면 결과를 버린다.
  void _dropClaimIfGone(List<ViewerDevice> rows) {
    final PairingClaim? c = _claimed.value;
    if (c == null) return;
    final bool still = rows.any(
      (ViewerDevice d) => d.deviceId == c.deviceId && d.status == _active,
    );
    if (!still) _dropClaim();
  }

  void _dropClaim() {
    _claimEnd?.cancel();
    _claimEnd = null;
    if (!_disposed) _claimed.value = null;
  }

  // 🆕 R368 — 원래 만료 순간에 깨어 버린다 · 지금 시계가 아직 앞이면 남은 만큼 다시(다시 걸 때 최소 1초 — [_arm] 과 같은 꼴) ·
  //    시계 없음 = 타이머 0(읽는 쪽이 만료로 가린다).
  void _armClaim({bool again = false}) {
    _claimEnd?.cancel();
    _claimEnd = null;
    final PairingClaim? c = _claimed.value;
    final DateTime Function()? now = _now;
    if (c == null || now == null) return;
    Duration left = c.untilUtc.difference(now().toUtc());
    if (left <= Duration.zero) {
      _dropClaim();
      return;
    }
    if (again && left < const Duration(seconds: 1)) {
      left = const Duration(seconds: 1);
    }
    _claimEnd = Timer(left, () => _armClaim(again: true));
  }

  // 🔴 끝난 뒤 늦게 온 답 · 타이머는 아무것도 쓰지 않는다.
  void _drop() {
    _expiry?.cancel();
    _expiry = null;
    _issuedAt = null;
    if (!_disposed) _ticket.value = null;
  }

  // 🆕 R365 [issuedAt] = 서버 발급 시각(만료 − 수명).
  void _hold(PairingTicket t, DateTime issuedAt) {
    if (_disposed) return;
    _issuedAt = issuedAt;
    _ticket.value = t;
    _arm(t);
  }

  // 🆕 R358 — 만료 순간에 한 번 깨어 버린다 · 지금 시계가 아직 앞이면 남은 만큼 다시(다시 걸 때 최소 1초 — 바쁜 되풀이 0) ·
  //    이미 지났으면 곧바로 버린다.
  void _arm(PairingTicket t, {bool again = false}) {
    _expiry?.cancel();
    _expiry = null;
    final DateTime Function()? now = _now;
    if (now == null) return;
    Duration left = t.expiresAtUtc.difference(now().toUtc());
    if (left <= Duration.zero) {
      liveAt(now());
      return;
    }
    if (again && left < const Duration(seconds: 1)) {
      left = const Duration(seconds: 1);
    }
    _expiry = Timer(left, () {
      _expiry = null;
      if (!identical(_ticket.value, t)) return;
      if (liveAt(now()) != null) _arm(t, again: true);
    });
  }

  /// 「QR 만들기」(args = {}) — 겹쳐 누르면 같은 결과.
  Future<ActionResult> issue(String actionRunId, Map<String, String> args) {
    if (args.isNotEmpty) {
      return Future<ActionResult>.error(
        ArgumentError('devicePairingTicketCreate args = {}'),
      );
    }
    return _issuing ??= _issue(actionRunId).whenComplete(() {
      _issuing = null;
    });
  }

  Future<ActionResult> _issue(String run) async {
    ActionResult failed(PairingCallFailure f, {String? input}) =>
        pairingIssueResultOf(actionRunId: run, failure: f, inputCode: input);
    final int? ttl = _ttl;
    if (ttl == null ||
        ttl < PairingTicketLimits.ttlMinutesMin ||
        ttl > PairingTicketLimits.ttlMinutesMax) {
      return failed(PairingCallFailure.noTicketTtl);
    }
    final String? device = _deviceId();
    final int epoch = device == null ? 0 : _epoch();
    if (device == null || epoch <= 0) {
      return failed(PairingCallFailure.noLease);
    }
    bool ok;
    try {
      ok = await _confirm();
    } on Object {
      ok = false;
    }
    if (!ok) return failed(PairingCallFailure.biometric);
    // 🔴 옛 QR 을 먼저 버린다 — 서버가 바꿔 넣었으면 옛 QR 은 이미 무효다 · 🆕 R368 앞 연결 결과도 걷는다.
    _dropClaim();
    _drop();
    final PairingIssueOutcome o = await _rpc.issueTicket(
      deviceId: device,
      epoch: epoch,
      ttlMinutes: ttl,
    );
    final PairingTicket? t = o.ticket;
    final PairingRpcResult r = o.result;
    if (t != null && r.ok) {
      // 🆕 R365 — 서버 만료 = 서버 now() + 수명 → 발급 시각 = 만료 − 수명(기기 시계 0).
      _hold(t, t.expiresAtUtc.subtract(Duration(minutes: ttl)));
      return pairingIssueResultOf(
        actionRunId: run,
        expiresAtUtc: t.expiresAtUtc,
      );
    }
    final String? code = r.code;
    if (code != null) {
      return pairingIssueResultOf(actionRunId: run, code: code);
    }
    return failed(_failureOf(r), input: r.inputCode);
  }

  /// 「연결 끊기」(args = `{device_id}` 하나) — 같은 기기를 겹쳐 누르면 같은 결과.
  Future<ActionResult> revoke(String actionRunId, Map<String, String> args) {
    final String? target = args[kPairingRevokeDeviceArg];
    if (args.length != 1 || target == null || target.trim().isEmpty) {
      return Future<ActionResult>.error(
        ArgumentError('deviceTokenRevoke args = {device_id} 하나'),
      );
    }
    return _revoking[target] ??= _revoke(actionRunId, target).whenComplete(() {
      _revoking.remove(target);
      // 🆕 R363 — 끊기 뒤(결과 무엇이든) 목록을 다시 읽는다(서버가 판정 — 답을 잃었어도 끊겼을 수 있다).
      _kick();
    });
  }

  Future<ActionResult> _revoke(String run, String target) async {
    final String? device = _deviceId();
    final int epoch = device == null ? 0 : _epoch();
    if (device == null || epoch <= 0) {
      return pairingRevokeResultOf(
        actionRunId: run,
        failure: PairingCallFailure.noLease,
      );
    }
    final PairingRpcResult r = await _rpc.revoke(
      deviceId: device,
      epoch: epoch,
      targetDeviceId: target,
    );
    if (r.ok) return pairingRevokeResultOf(actionRunId: run, ok: true);
    final String? code = r.code;
    if (code != null) {
      return pairingRevokeResultOf(actionRunId: run, code: code);
    }
    return pairingRevokeResultOf(actionRunId: run, failure: _failureOf(r));
  }

  static PairingCallFailure _failureOf(PairingRpcResult r) =>
      switch (r.failure!) {
        LeaseRpcFailure.config => PairingCallFailure.notConfigured,
        LeaseRpcFailure.notSignedIn ||
        LeaseRpcFailure.unauthorized => PairingCallFailure.notSignedIn,
        LeaseRpcFailure.network ||
        LeaseRpcFailure.server => PairingCallFailure.unreachable,
        LeaseRpcFailure.badResponse => PairingCallFailure.unreadable,
      };
}

/// 🆕 R358 — S06 페어링의 «지금»(신뢰 시각 · 모르면 이 폰 시각 — 🔴 가리기만 · 유효 판정 = 서버가 클레임 때).
DateTime operatorPairingNowUtc(OperatorRuntime rt) =>
    (rt.trusted.trustedNowUtc() ?? rt.clock.nowUtc()).toUtc();

/// 🆕 미결 342 ⓐ(R358) — 실행 묶음 → S06 페어링 처리기(클라이언트 없음 = null → 카드 · 발급 · 폐기 동작 부재).
/// 🔴 생체 = 필수 관문: 창구 없음 · 거절 · 던짐 = 발급 0 · 망 0(처리기가 지킨다) · 목적 = `BiometricPurpose.viewerPairing`.
OperatorPairing? operatorPairingOf(OperatorRuntime rt) {
  final PairingRpc? rpc = rt.pairingRpc;
  if (rpc == null) return null;
  return OperatorPairing(
    rpc: rpc,
    deviceId: () => rt.deviceId,
    epoch: () {
      final OperatorView? v = rt.view.value;
      if (v == null) return 0;
      return SqliteLeaseGate(
        v.db,
        mode: v.flags.runMode,
        clock: rt.clock,
      ).epoch();
    },
    ticketTtlMinutes: rt.operations?.ticketTtlMinutes,
    // 🆕 R363 — 조회 기기 목록 간격 = 운영 설정 잠정(없음 = 주기 0) · 읽은 시각 = 기준 고지와 같은 시계.
    viewerRefresh: rt.operations?.viewerListRefresh,
    viewerNow: rt.clock.nowUtc,
    confirm: () async {
      final BiometricAsk? ask = rt.biometricSign;
      if (ask == null) return false;
      return await ask(BiometricPurpose.viewerPairing) == BiometricOutcome.ok;
    },
    now: () => operatorPairingNowUtc(rt),
  );
}

/// 🆕 R363 — 목록 알림: 보이는 것(행 · 실패)이 같으면 값만 조용히 바꾼다(읽은 시각) — 같은 목록을 다시 읽어도 S06 은 다시 그리지 않는다.
final class _ViewerList extends ChangeNotifier
    implements ValueListenable<OperatorViewerList?> {
  OperatorViewerList? _value;

  @override
  OperatorViewerList? get value => _value;

  void put(OperatorViewerList next) {
    final OperatorViewerList? prev = _value;
    _value = next;
    if (prev != null &&
        prev.failure == next.failure &&
        listEquals(prev.rows, next.rows)) {
      return;
    }
    notifyListeners();
  }
}
