// 🆕 R354(설계 13 §8 R354 · 01 §8 미결 400 ⓐ · 계약 v1.51 §59 K484 · K485 · K486) — 뷰어 명령 열기 판정: 운영 폰 «지금 실행 모드».
//
// 🔴 «안다» = 배치 D `operator_run_mode` 행 있음 ∧ 그 행 `lease_epoch` = `operator_lease.epoch` ∧ 화면 모드 = 그 행 `run_mode`(K485).
//    그 밖 = 계약 `ViewerCommandGateText` 다섯 가운데 하나(행 없음 · 세대 다름 · 다른 모드 · 못 읽음 · 서버 칸 없음) — 이 파일은
//    갈래만 고른다(문장을 짓지 않는다). 기각 = 가장 최근 push 된 모드 행 · 사람이 고르는 모드 · 빌드 값(R345 VA4).
// 🔴 이 판정은 뷰어 명령 단추를 열고 닫을 뿐이다 — 안전 = 소비기의 실행 모드 불일치 거부(`RUN_MODE_MISMATCH` · 킬스위치 포함) 그대로
//    (판정이 틀려도 다른 원장에 닿지 않는다).
// 🔴 읽는 차례 = 실행 모드 행 → 리스(`ViewerReadSource.watchCommandGate`). 리스 세대는 늘기만 하고 행 세대 ≤ 그 행을 쓸 때의 리스
//    세대다(서버 `op_push` 가 인자 세대를 넣는다) → 행을 먼저 읽고 **뒤에** 읽은 리스 세대가 같으면 행을 쓴 뒤 그 리스 읽기까지 리스가
//    옮겨 가지 않았다. 거꾸로 읽으면 그 사이 리스가 옮겨 가고 새 운영 폰이 아직 덮지 않은 옛 행이 «같음»으로 읽힌다(옛 운영 폰의
//    모드를 지금 모드로).
//    같은 리스 세대 안에서 운영 폰이 모드를 바꾸면(행만 다시 씀) 두 읽기 사이에 끼어도 «같음»이다 — 판정은 읽은 순간의 행이고
//    다음 주기에 바로잡힌다(두 번 읽기의 본성 · 그 사이 명령 = 소비기가 모드 불일치로 거부).
// 🔴 리스 행 없음(운영 폰이 아직 리스를 쥐지 않음) = 세대 다름 — 그 행을 쓴 운영 폰이 지금 운영 폰이 아니다.
// 🔴 서버 칸 없음 = 질의 오류 `schema`(표 · 열이 서버에 없다 — 이주 SQL 전) · 그 밖 실패(망 · 서버 · 세션 · 폐기 · 나눠 읽기 · 응답
//    꼴) = 못 읽음. 폐기 · 연결 없음의 까닭은 읽기 게이트(`ViewerGateText`)가 이미 그린다 — 여기는 «명령을 보낼 수 없다» 한 줄.
// 🔴 행 꼴이 아님(여럿 · 모르는 모드 글자 · 세대가 정수 아님) = 못 읽음(지어내지 않는다).
// 🆕 R357(01 §8 미결 413 ⓐ · 발주자 위임 — 권고대로) 판정 두 단 — ① 운영 폰 지금 실행 모드 읽기(`viewerRunModeReadOf` · 화면 모드와
//    견주기 전 · 안다 = 행 있음 ∧ 꼴 ∧ 세대 같음) ② 화면 모드와 견줌(`viewerCommandGateFor` · 같으면 열림 · 다르면 «다른 모드»).
//    뷰어 화면 모드 = ① 이 안다고 한 실행 모드(`viewerScreenModeAfter`) — 첫 앎 전 = 실전(지금까지와 같다) · 앎 뒤 모름 = 마지막으로
//    안 모드 그대로(망이 잠깐 끊길 때마다 화면을 실전으로 되돌려 다시 세우지 않는다 — 그동안 명령은 그 까닭으로 닫힌다 · 거짓 0).
//    기각(R345 VA4 그대로) = 가장 최근 push 된 읽기 모델 행의 모드 · 사람이 고르는 모드 · 빌드 값 — 화면 모드의 원천은 이 판정뿐이다.

import 'package:domain_contracts/domain_contracts.dart'
    show
        OperatorRunModeColumns,
        RunMode,
        ViewerCommandGateText,
        ViewerGateNotice;

import '../read_model_rows.dart' show ReadModelRow;
import '../read_model_source.dart'
    show ReadModelSourceFailure, ReadModelSourceFailureKind;

/// 리스 표 이름(배치 D `operator_lease` — 시험이 계약 DDL 과 대조).
const String viewerLeaseTable = 'operator_lease';

/// 리스 세대 열(배치 D `operator_lease.epoch`).
const String viewerLeaseEpochColumn = 'epoch';

/// 명령을 막은 까닭 — 계약 `ViewerCommandGateText` 다섯(차례 = 그 `all`).
enum ViewerCommandClosedReason {
  /// 행 없음 — 운영 폰이 아직 실행 모드를 올리지 않았다(또는 이 기기에 보이지 않는다).
  runModeNotPushed,

  /// 세대 다름 — 행의 리스 세대 ≠ 지금 리스 세대(리스 행 없음 포함).
  runModeStale,

  /// 화면 모드 ≠ 운영 폰 지금 실행 모드.
  otherRunMode,

  /// 못 읽음 — 망 · 서버 · 세션 · 폐기 · 응답 꼴.
  runModeUnreachable,

  /// 서버 칸 없음 — 서버가 그 물음을 받지 않았다(`schema`).
  serverNotReady;

  /// 계약 한 줄.
  ViewerGateNotice get notice => switch (this) {
    runModeNotPushed => ViewerCommandGateText.runModeNotPushed,
    runModeStale => ViewerCommandGateText.runModeStale,
    otherRunMode => ViewerCommandGateText.otherRunMode,
    runModeUnreachable => ViewerCommandGateText.runModeUnreachable,
    serverNotReady => ViewerCommandGateText.serverNotReady,
  };
}

/// 뷰어 명령 열기 판정 — [ViewerCommandOpen] 이거나 [ViewerCommandClosed].
sealed class ViewerCommandGate {
  const ViewerCommandGate();
}

/// «안다» — 운영 폰 지금 실행 모드 = 화면 모드 = [runMode].
final class ViewerCommandOpen extends ViewerCommandGate {
  /// 만든다.
  const ViewerCommandOpen(this.runMode);

  /// 운영 폰 지금 실행 모드(= 화면 모드).
  final RunMode runMode;

  @override
  bool operator ==(Object other) =>
      other is ViewerCommandOpen && other.runMode == runMode;

  @override
  int get hashCode => runMode.hashCode;

  @override
  String toString() => 'ViewerCommandOpen(${runMode.wire})';
}

/// 닫힘 — [reason] 한 줄을 명령 단추 자리에 그린다.
final class ViewerCommandClosed extends ViewerCommandGate {
  /// 만든다.
  const ViewerCommandClosed(this.reason);

  /// 까닭.
  final ViewerCommandClosedReason reason;

  /// 계약 한 줄.
  ViewerGateNotice get notice => reason.notice;

  @override
  bool operator ==(Object other) =>
      other is ViewerCommandClosed && other.reason == reason;

  @override
  int get hashCode => reason.hashCode;

  @override
  String toString() => 'ViewerCommandClosed(${reason.name})';
}

/// 🆕 R357 운영 폰 지금 실행 모드 읽기(화면 모드와 견주기 전) — [ViewerRunModeKnown] 이거나 [ViewerRunModeUnknown].
sealed class ViewerRunModeRead {
  const ViewerRunModeRead();
}

/// 안다 — 행 있음 ∧ 꼴 맞음 ∧ 그 행 세대 = 지금 리스 세대 → 운영 폰 지금 실행 모드 = [runMode].
final class ViewerRunModeKnown extends ViewerRunModeRead {
  /// 만든다.
  const ViewerRunModeKnown(this.runMode);

  /// 운영 폰 지금 실행 모드.
  final RunMode runMode;

  @override
  bool operator ==(Object other) =>
      other is ViewerRunModeKnown && other.runMode == runMode;

  @override
  int get hashCode => runMode.hashCode;

  @override
  String toString() => 'ViewerRunModeKnown(${runMode.wire})';
}

/// 모른다 — [reason] = 명령을 막을 까닭(행 없음 · 세대 다름 · 못 읽음 · 서버 칸 없음 — «다른 모드»는 화면 모드와 견준 뒤에만 선다).
final class ViewerRunModeUnknown extends ViewerRunModeRead {
  /// 만든다 — [reason] 이 «다른 모드»면 안 된다(견주기 전 판정).
  const ViewerRunModeUnknown(this.reason)
    : assert(reason != ViewerCommandClosedReason.otherRunMode);

  /// 까닭.
  final ViewerCommandClosedReason reason;

  @override
  bool operator ==(Object other) =>
      other is ViewerRunModeUnknown && other.reason == reason;

  @override
  int get hashCode => reason.hashCode;

  @override
  String toString() => 'ViewerRunModeUnknown(${reason.name})';
}

/// 🆕 R357 운영 폰 지금 실행 모드 읽기(순수) — [runModeRows] = `operator_run_mode` 행 · [leaseRows] = 그 **뒤에** 읽은
/// `operator_lease` 행. 차례 = 행 없음 → 못 읽음(꼴 아님) → 세대 다름(리스 행 없음 포함) → 안다(R354 G4 그대로).
ViewerRunModeRead viewerRunModeReadOf({
  required List<ReadModelRow> runModeRows,
  required List<ReadModelRow> leaseRows,
}) {
  if (runModeRows.isEmpty) {
    return const ViewerRunModeUnknown(
      ViewerCommandClosedReason.runModeNotPushed,
    );
  }
  if (runModeRows.length != 1 || leaseRows.length > 1) return _unknown;
  final ReadModelRow row = runModeRows.single;
  final RunMode? running = _runModeOf(row[OperatorRunModeColumns.runMode]);
  final Object? written = row[OperatorRunModeColumns.leaseEpoch];
  final Object? current = leaseRows.isEmpty
      ? null
      : leaseRows.single[viewerLeaseEpochColumn];
  if (running == null ||
      written is! int ||
      (leaseRows.isNotEmpty && current is! int)) {
    return _unknown;
  }
  if (written != current) {
    return const ViewerRunModeUnknown(ViewerCommandClosedReason.runModeStale);
  }
  return ViewerRunModeKnown(running);
}

/// 🆕 R357 원천이 읽지 못한 까닭 → 모름 — 질의 오류 `schema` = 서버 칸 없음 · 그 밖(형 불문) = 못 읽음.
ViewerRunModeUnknown viewerRunModeUnknownOf(Object error) =>
    error is ReadModelSourceFailure &&
        error.kind == ReadModelSourceFailureKind.schema
    ? const ViewerRunModeUnknown(ViewerCommandClosedReason.serverNotReady)
    : _unknown;

/// 🆕 R357 화면 모드와 견줌 — 안다 ∧ 같은 모드 = 열림 · 안다 ∧ 다른 모드 = «다른 모드» · 모른다 = 그 까닭.
ViewerCommandGate viewerCommandGateFor(
  RunMode screenMode,
  ViewerRunModeRead read,
) => switch (read) {
  ViewerRunModeKnown(:final RunMode runMode) =>
    runMode == screenMode
        ? ViewerCommandOpen(runMode)
        : const ViewerCommandClosed(ViewerCommandClosedReason.otherRunMode),
  ViewerRunModeUnknown(:final ViewerCommandClosedReason reason) =>
    ViewerCommandClosed(reason),
};

/// «안다» 판정(순수) — [runModeRows] = `operator_run_mode` 행 · [leaseRows] = 그 **뒤에** 읽은 `operator_lease` 행
/// (🆕 R357 = [viewerRunModeReadOf] → [viewerCommandGateFor]).
ViewerCommandGate viewerCommandGateOf(
  RunMode screenMode, {
  required List<ReadModelRow> runModeRows,
  required List<ReadModelRow> leaseRows,
}) => viewerCommandGateFor(
  screenMode,
  viewerRunModeReadOf(runModeRows: runModeRows, leaseRows: leaseRows),
);

/// 원천이 읽지 못한 까닭 → 닫힘 — 질의 오류 `schema` = 서버 칸 없음 · 그 밖(형 불문) = 못 읽음.
ViewerCommandClosed viewerCommandClosedOf(Object error) =>
    ViewerCommandClosed(viewerRunModeUnknownOf(error).reason);

/// 🆕 R357 첫 앎 전 화면 모드 = 실전(R345 VA4 의 닫힌 쪽 — 모의 기간이면 게이트가 «올리기 전»을 그린다 · 사실 그대로).
const RunMode viewerScreenModeBeforeKnown = RunMode.live;

/// 🆕 R357 다음 화면 모드 — 안다 = 그 실행 모드 · 모른다 = [current] 그대로(첫 앎 전이면 [viewerScreenModeBeforeKnown] 을 넘긴다).
RunMode viewerScreenModeAfter(RunMode current, ViewerRunModeRead read) =>
    switch (read) {
      ViewerRunModeKnown(:final RunMode runMode) => runMode,
      ViewerRunModeUnknown() => current,
    };

const ViewerRunModeUnknown _unknown = ViewerRunModeUnknown(
  ViewerCommandClosedReason.runModeUnreachable,
);

RunMode? _runModeOf(Object? wire) {
  for (final RunMode m in RunMode.values) {
    if (m.wire == wire) return m;
  }
  return null;
}
