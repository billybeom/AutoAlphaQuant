// 🆕 계약 v1.51(01 §59 · K484 · K485 · 01 §8 미결 252 ⓐ · 13 §8 R345 VA4 · R350) — 운영 폰 «지금 실행 모드» 한 행 push.
//
// 🔵 한 번 = `op_push(operator_run_mode, [{run_mode}])` 한 호출 — `id` · `lease_epoch` · `updated_at` 은 서버가 넣는다(행은 실행 모드 하나).
// 🔵 시점 = 운영 앱이 깨어날 때마다(공유 표 push 칸 · 미러 앞) — 실행 모드가 바뀐 뒤 첫 깨어남이 덮는다. 그 사이(바꾼 뒤 · 첫 깨어남 전)
//    뷰어는 옛 모드를 «안다»로 읽을 수 있다 → 🔴 안전은 소비기 몫 그대로(맥락 실행 모드 ≠ 지금 = `RUN_MODE_MISMATCH` 거부 · 집행 0) —
//    이 칸은 뷰어가 버튼을 열고 닫는 데만 쓴다(K485).
// 🔴 리스가 없으면(기기 id 없음 · epoch 0 = 모의 내부 · 첫 클레임 전) 보내지 않는다(null) — 서버 행이 남아도 세대가 다르면 뷰어는 «모름».
// 🔴 갈래 = `sendOpsRows` 그대로 + 하나: 서버가 이 표를 모른다(`OPS_PUSH_TABLE_UNKNOWN` = 이주 SQL 을 붙이기 전) = 다음에 다시(lag · 경보 0) —
//    조치 = 발주자 이주 SQL 붙여 넣기 · K344 P1 글자(«앱을 최신 판으로»)는 조치가 다르다(경보 피로 규칙) · 뷰어가 그 자리에서
//    `ViewerCommandGateText.serverNotReady` 로 말한다. 그 밖 거부 · 응답 꼴 = 공용 갈래(failed → K344 P1).

import 'package:domain_contracts/domain_contracts.dart'
    show OperatorRunModeColumns, OpsPushResultCodes, OpsPushTables, RunMode;

import '../supabase/supabase_ops_push.dart';
import 'ops_push_send.dart';

/// 🆕 push 행 하나(열 = 실행 모드 하나 · 🔴 세대 · 시각 = 서버).
Map<String, Object?> runModePushRowOf(RunMode mode) => <String, Object?>{
  OperatorRunModeColumns.runMode: mode.wire,
};

/// 🆕 운영 폰 «지금 실행 모드» push 일.
class RunModePushJob {
  /// 만든다.
  const RunModePushJob({required this.pusher});

  /// push 포트.
  final OpsPusher pusher;

  /// 한 번 돈다 — 이 기기 [deviceId] · 쥔 리스 [epoch] · 지금 실행 모드 [mode]. 리스 없음 = null(보내지 않음).
  Future<OpsTablePush?> run({
    required String? deviceId,
    required int epoch,
    required RunMode mode,
  }) async {
    if (deviceId == null || deviceId.isEmpty || epoch <= 0) return null;
    final OpsTablePush r = await sendOpsRows(
      pusher,
      deviceId: deviceId,
      epoch: epoch,
      table: OpsPushTables.operatorRunMode,
      rows: <Map<String, Object?>>[runModePushRowOf(mode)],
    );
    if (r.reason == OpsPushResultCodes.tableUnknown) {
      return OpsTablePush(
        r.table,
        OpsPushOutcome.lag,
        rows: r.rows,
        reason: r.reason,
      );
    }
    return r;
  }
}
