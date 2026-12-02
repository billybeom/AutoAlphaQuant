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
// 🔵 조립(부트스트랩 · VM 카드 · QR 슬롯 · 뷰어 목록)은 다음 조각 — 이 파일은 처리기만(13 §8 R323 착수 판단).

import 'dart:async';

import 'package:core_engine/core_engine.dart'
    show PairingCallFailure, pairingIssueResultOf, pairingRevokeResultOf;
import 'package:data_sync/data_sync.dart'
    show
        LeaseRpcFailure,
        PairingIssueOutcome,
        PairingRpc,
        PairingRpcResult,
        PairingTicket;
import 'package:domain_contracts/domain_contracts.dart'
    show ActionResult, PairingTicketLimits;
import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;

/// `deviceTokenRevoke` 인자 키(계약 `SettingsActions` 문서 — `{device_id}`).
const String kPairingRevokeDeviceArg = 'device_id';

/// 🆕 S06 페어링 동작(operator).
class OperatorPairing {
  /// 만든다 — [rpc] = 페어링 클라이언트 · [deviceId] = 이 기기 id(없음 = null) · [epoch] = 쥔 원격 리스 epoch(0 = 없음) ·
  /// [ticketTtlMinutes] = 운영 설정 티켓 수명(미결 182 · 못 읽음 = null) · [confirm] = 발급 앞 생체 확인(참 = 통과).
  OperatorPairing({
    required this._rpc,
    required this._deviceId,
    required this._epoch,
    required int? ticketTtlMinutes,
    required this._confirm,
  }) : _ttl = ticketTtlMinutes;

  final PairingRpc _rpc;
  final String? Function() _deviceId;
  final int Function() _epoch;
  final int? _ttl;
  final Future<bool> Function() _confirm;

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
    _ticket.value = null;
    return null;
  }

  /// 쥔 티켓을 버린다(화면을 떠남 · 잠김).
  void clear() => _ticket.value = null;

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
    // 🔴 옛 QR 을 먼저 버린다 — 서버가 바꿔 넣었으면 옛 QR 은 이미 무효다.
    _ticket.value = null;
    final PairingIssueOutcome o = await _rpc.issueTicket(
      deviceId: device,
      epoch: epoch,
      ttlMinutes: ttl,
    );
    final PairingTicket? t = o.ticket;
    final PairingRpcResult r = o.result;
    if (t != null && r.ok) {
      _ticket.value = t;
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
