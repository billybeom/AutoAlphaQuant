// o_07 ④ Supabase 쓰기-읽기 왕복(설계 13 §8 R287 · 01 §8 미결 250 · 270 · 04 §9-4 «Supabase 쓰기-읽기 왕복» · 01 §39 · §40 «VERIFIED = 왕복 뒤»).
//
// 🔵 새 호출 0 — 있는 셋을 잇는다: ① 공개 가입 확인(`SupabaseAuth.readSignup` · K349 ④) → ② 기기 원장 읽기(`SupabaseDeviceLedger.read` —
//    `app_device` · `operator_lease`) → ③ 이 폰의 행이 없을 때만 한 번 쓰기(`SupabaseLeaseRpc.registerDevice` — viewer · PENDING ·
//    ⑤ 첫 클레임이 쓰는 그 행) → ④ 다시 읽어 그 행이 되읽히면 통과.
// 🔴 가입이 닫혀 있다고 읽혔을 때만 쓰고 통과한다(열림 · 모름 = 쓰기 0 · 통과 아님 — 250).
// 🔴 표가 없다(404) = SQL 을 아직 안 돌렸다 — 쓰기 0. 묶음은 한 트랜잭션이라 표가 있으면 나머지도 있다(부분 적용 0).
// 🔴 이 폰의 행이 이미 있으면 다시 쓰지 않는다(주기마다 부르는 자리 — 쓰기는 한 번) · RETIRED · REVOKED = 통과 아님.
// 🔴 리스 · 복구 코드 · 승격 0 — 리스는 O-04 ⑤ 첫 클레임만 쥔다.
// 🔴 던지지 않는다 · 토큰 · 주소 · 키는 어떤 글자에도 없다.

import 'package:core_engine/core_engine.dart'
    show RestartDevice, RestartLedger, kOperatorDeviceLabel;

import 'supabase_auth.dart';
import 'supabase_device_ledger.dart';
import 'supabase_lease.dart';

/// 왕복 한 번의 결과.
enum SupabaseRoundTripState {
  /// 통과 — 가입 닫힘 ∧ 이 폰의 행이 되읽혔다.
  passed,

  /// 공개 가입이 열려 있다(쓰기 0).
  signupOpen,

  /// 표가 없다 — SQL 을 아직 안 돌렸다(쓰기 0).
  sqlMissing,

  /// 이 폰의 행이 은퇴 · 회수 상태다(쓰기 0).
  deviceBlocked,

  /// 연결 칸 · 로그인 세션이 없다.
  notSignedIn,

  /// 망 · 서버 · 토큰 새로고침 — 잠시 뒤 다시.
  unreachable,

  /// 거절 · 예상 못 한 응답 · 쓴 행이 되읽히지 않음.
  rejected,
}

/// o_07 ④ 왕복.
class SupabaseRoundTrip {
  /// 만든다 — 셋 다 같은 로그인 세션 · [deviceId] = 이 폰(`app_device.device_id`).
  SupabaseRoundTrip({
    required this._auth,
    required this._ledger,
    required this._rpc,
    required this._deviceId,
    this._platform = 'android',
  });

  final SupabaseAuth _auth;
  final SupabaseDeviceLedger _ledger;
  final SupabaseLeaseRpc _rpc;
  final String _deviceId;
  final String _platform;

  /// 🔴 한 번 확인한다(던지지 않는다).
  Future<SupabaseRoundTripState> check() async {
    try {
      return await _check();
    } on Object {
      return SupabaseRoundTripState.rejected;
    }
  }

  Future<SupabaseRoundTripState> _check() async {
    final SupabaseSignupRead signup = await _auth.readSignup();
    final SupabaseAuthFailure? f = signup.failure;
    if (f != null) return _signup(f);
    if (signup.signupOpen!) return SupabaseRoundTripState.signupOpen;

    final (SupabaseRoundTripState? first, bool found) = await _read();
    if (first != null) return first;
    if (found) return SupabaseRoundTripState.passed;

    final LeaseRpcFailure? w = await _rpc.registerDevice(
      deviceId: _deviceId,
      label: kOperatorDeviceLabel,
      platform: _platform,
    );
    if (w != null) return _write(w);

    final (SupabaseRoundTripState? again, bool back) = await _read();
    if (again != null) return again;
    return back
        ? SupabaseRoundTripState.passed
        : SupabaseRoundTripState.rejected;
  }

  /// 기기 원장 → (끝난 결과 | null, 이 폰의 행이 있나).
  Future<(SupabaseRoundTripState?, bool)> _read() async {
    final DeviceLedgerRead r = await _ledger.read();
    final RestartLedger? led = r.ledger;
    if (led == null) return (_readFailure(r), false);
    for (final RestartDevice d in led.devices) {
      if (d.deviceId != _deviceId) continue;
      return d.status == 'RETIRED' || d.status == 'REVOKED'
          ? (SupabaseRoundTripState.deviceBlocked, false)
          : (null, true);
    }
    return (null, false);
  }

  static SupabaseRoundTripState _readFailure(DeviceLedgerRead r) =>
      switch (r.failure!) {
        DeviceLedgerFailure.config ||
        DeviceLedgerFailure.notSignedIn => SupabaseRoundTripState.notSignedIn,
        DeviceLedgerFailure.tokenRefresh ||
        DeviceLedgerFailure.server ||
        DeviceLedgerFailure.network => SupabaseRoundTripState.unreachable,
        // PostgREST — 없는 표 = 404.
        DeviceLedgerFailure.badResponse when r.statusCode == 404 =>
          SupabaseRoundTripState.sqlMissing,
        DeviceLedgerFailure.badResponse ||
        DeviceLedgerFailure.unauthorized => SupabaseRoundTripState.rejected,
      };

  static SupabaseRoundTripState _write(LeaseRpcFailure f) => switch (f) {
    LeaseRpcFailure.config ||
    LeaseRpcFailure.notSignedIn => SupabaseRoundTripState.notSignedIn,
    LeaseRpcFailure.server ||
    LeaseRpcFailure.network => SupabaseRoundTripState.unreachable,
    LeaseRpcFailure.unauthorized ||
    LeaseRpcFailure.badResponse => SupabaseRoundTripState.rejected,
  };

  static SupabaseRoundTripState _signup(SupabaseAuthFailure f) => switch (f) {
    SupabaseAuthFailure.notConfigured ||
    SupabaseAuthFailure.badConfig ||
    SupabaseAuthFailure.notSignedIn ||
    SupabaseAuthFailure.sessionLost => SupabaseRoundTripState.notSignedIn,
    SupabaseAuthFailure.server ||
    SupabaseAuthFailure.rateLimited ||
    SupabaseAuthFailure.network => SupabaseRoundTripState.unreachable,
    SupabaseAuthFailure.unauthorized ||
    SupabaseAuthFailure.badInput ||
    SupabaseAuthFailure.invalidCredentials ||
    SupabaseAuthFailure.badResponse ||
    SupabaseAuthFailure.vault => SupabaseRoundTripState.rejected,
  };
}
