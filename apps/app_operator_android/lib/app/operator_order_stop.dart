// 🆕 R484(설계 13 §8 · 01 §8 미결 693 ⓑ) — 안전 상태(`SafetyState`) 밖에서 모든 주문을 막는 까닭을 화면이 읽는 한 자리.
//
// 🔴 왜 있나: 기동 거부 · 리스 · 연결 풀림은 안전 상태에 칸이 없어, 넘기지 않으면 홈 큰 카드가 낙폭 단계 «정상»만 말한다.
// 🔴 말일 뿐이다 — 판정은 이미 난 것을 읽기만 한다(원격 물음 0 · 원장 쓰기 0 · 주문을 막는 정본 = 기동 판정 · 리스 · 명령 소비).
// 🔴 거짓 경보 0 — «모름»(확정 직후라 기록이 없음 · 망이 끊겨 오래 못 물음)은 말하지 않는다: 다음 회차가 다시 묻고, 그 회차가 실패하면
//    잡 기록 · 바깥 감시가 말한다. 모의투자(`simInternal`)는 리스를 보지 않는다(원장 봉인만 — 리스 판정과 같다).
// 🔵 차례 = 기동 거부(잡이 하나도 돌지 않아 뒤의 것은 묻지도 않는다) → 기기 id 없음 → 기록된 리스 거부 · 봉인 → 마지막 명령 확인.

import 'package:core_engine/core_engine.dart' show LeaseVerdict, OrderStop;
import 'package:data_sync/data_sync.dart' show MigrationBootCodes;

import '../engine/lease_wiring.dart' show leaseRemoteApplies, operatorLeaseGate;
import 'operator_runtime.dart';
import 'operator_view.dart';

/// 지금 모든 주문을 막고 있는, 안전 상태 밖의 까닭(없음 · 모름 · 화면 상태 없음 = null).
OrderStop? operatorOrderStopOf(OperatorRuntime rt) {
  final OperatorView? v = rt.view.value;
  if (v == null) return null;
  if (v.rejected.isNotEmpty) {
    return v.rejected.contains(MigrationBootCodes.demoted)
        ? OrderStop.deviceRetired
        : OrderStop.startupRejected;
  }
  final bool remote = leaseRemoteApplies(v.flags.runMode);
  if (remote && rt.deviceId == null) return OrderStop.deviceUnreadable;
  // S06 «이 폰의 운영 권한»과 같은 판정(기록만 · 원격 0) — 두 화면이 다른 말을 하지 않는다.
  final LeaseVerdict recorded = operatorLeaseGate(
    v.db,
    mode: v.flags.runMode,
    clock: rt.clock,
    remote: rt.leaseRemote,
  ).recorded();
  if (recorded == LeaseVerdict.invalid) return OrderStop.leaseRefused;
  return remote ? rt.commandStop.value : null;
}
