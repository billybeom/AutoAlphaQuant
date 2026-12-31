// 🆕 R280 — `M5-13` 원장 실사 «해소» 게이트 operator 조립(01 §8 미결 226 ⓖ · 계약 v1.37 §46 K318~K322 · 엔진 = core
// `ops/self_audit_resolve.dart` · 원장 = data_sync `SqliteSelfAuditResolveSource` · 설계 13 §8 R280).
//
// 🔴 읽기(`watchResolve`) = 부작용 0 · 원장 변경 · 주기마다 다시 낸다(두 카운터는 시간만 흘러도 바뀐다 · 같은 값 = 다시 내지 않음).
// 🔴 카운터 = 투자 안내 모드에서만 두 줄 · 오늘 = 신뢰 시각(모르면 «세지 않았습니다» — 기기 시계로 대신하지 않는다).
// 🔴 쓰기 = 일괄 확정 하나(`run(heldCommandsConfirm, {review_id})` — 엔진 판정 · 한 트랜잭션 · 버림 0) · 플래그 해제 동작 0
//    (해제 = 실사 기록 트랜잭션이 스스로 — `OperatorSelfReport.submit`).
// 🔴 확정 = 막아 둔다 — 묶음 전부를 다시 처리할 수 있을 때만(계약 v1.43 K382) · 이 앱은 아직 원문을 내구 큐 ⓐ 에 두지 않고 그 판정도 없다
//    (01 §8 미결 267) → VM 확정 버튼 0 · 막힘 문장 · 동작 = 거부 차례 뒤 `HELD_REVIEW_NOT_REPLAYABLE`(쓰기 0 · 생체를 묻지 않음 · 보관 그대로).

import 'package:core_engine/core_engine.dart'
    show
        SelfAuditGap,
        StoredLedgerDiff,
        heldReviewResultOf,
        kstDateText,
        ledgerCheckModeOf,
        maskedLedgerDiffRowOf,
        selfAuditCounterLinesOf,
        selfAuditGapOf,
        selfAuditLinksOf,
        selfAuditOpenDiffAccountsOf,
        selfAuditResolveVmOf,
        selfReportAccountsOf,
        selfReportLeftoverAccountsOf;
import 'package:data_sync/data_sync.dart'
    show SqliteSelfAuditResolveSource, watchLedgerQuery;
import 'package:domain_contracts/domain_contracts.dart'
    show
        HeldReviewResultCodes,
        LedgerDiffRow,
        SafetyActionResult,
        SelfAuditResolveRepository,
        SelfAuditResolveVm,
        TradeDate;

import 'operator_runtime.dart';
import 'operator_self_report.dart' show OperatorSelfReportSessions, mergeKicks;
import 'operator_view.dart';
import 'view_stream.dart';

/// `M5-13` 읽기(operator).
class OperatorSelfAuditResolveRepository implements SelfAuditResolveRepository {
  /// 만든다 — [selfReportSessions] = 실사 세션 장부(필수 — 빠뜨리면 조용히 새므로) · [tick] = 시간만 흐를 때 다시 읽는 주기.
  OperatorSelfAuditResolveRepository(
    this._rt, {
    required this.selfReportSessions,
    this.tick = const Duration(minutes: 1),
  });

  final OperatorRuntime _rt;

  /// 🆕 R385(01 §21-4 · §8 미결 281) — `L-3` 실사 세션 장부(열린 동안 차이 행의 수량 글자 = «숨김» · 바뀌면 곧바로 다시 낸다).
  final OperatorSelfReportSessions selfReportSessions;

  /// 다시 읽는 주기.
  final Duration tick;

  /// 지금 VM — 부작용 0.
  SelfAuditResolveVm resolveOf(OperatorView v) {
    final SqliteSelfAuditResolveSource src = SqliteSelfAuditResolveSource(v.db);
    final List<String> accounts = selfReportAccountsOf(
      _rt.humanDecision?.inputs.accountByStrategy ?? const <String, String>{},
    );
    final DateTime? trusted = _rt.trusted.trustedNowUtc();
    final Map<String, TradeDate> zero = src.latestZeroError();
    final Map<String, TradeDate> last = src.lastVerifiedByAccount();
    int? unprocessed;
    SelfAuditGap? gap;
    if (trusted != null) {
      final TradeDate today = TradeDate(kstDateText(trusted));
      unprocessed = src.unprocessedGap(
        accounts: accounts,
        today: today,
        kr: _rt.calendars.kr,
      );
      gap = selfAuditGapOf(
        accounts: accounts,
        lastVerified: last,
        today: today,
      );
    }
    final DateTime? flagAt = src.unverifiedSetAt();
    final List<StoredLedgerDiff> open = src.openSelfReportDiffs();
    final Set<String> openAccounts = selfAuditOpenDiffAccountsOf(open);
    final SelfAuditResolveVm vm = selfAuditResolveVmOf(
      flagSetAtUtc: flagAt,
      counterLines: selfAuditCounterLinesOf(
        operatingMode: ledgerCheckModeOf(
          v.flags.runMode,
          v.flags.operatingMode,
        ),
        trustedKnown: trusted != null,
        unprocessed: unprocessed,
        auditGap: gap,
      ),
      openDiffs: open,
      leftoverAccounts: selfReportLeftoverAccountsOf(
        accounts: accounts,
        openDiffAccounts: openAccounts,
      ),
      auditLinks: selfAuditLinksOf(
        flagSetAtUtc: flagAt,
        accounts: accounts,
        latestZeroError: zero,
        zeroErrorFiledAtUtc: src.zeroErrorFiledAt(),
        lastVerified: last,
        openDiffAccounts: openAccounts,
        trustedNowUtc: trusted,
        kr: _rt.calendars.kr,
      ),
      held: src.heldCommands(),
      integrityActive: src.integrityActive(),
      confirmReady: kHeldConfirmReady,
      nowUtc: _rt.clock.nowUtc(),
    );
    return !selfReportSessions.anyOpen()
        ? vm
        : vm.copyWith(
            diffs: <LedgerDiffRow>[
              for (final LedgerDiffRow r in vm.diffs) maskedLedgerDiffRowOf(r),
            ],
          );
  }

  @override
  Stream<SelfAuditResolveVm> watchResolve() => followView<SelfAuditResolveVm>(
    view: _rt.view,
    changes: (OperatorView v) => mergeKicks<SelfAuditResolveVm>(
      watchLedgerQuery<SelfAuditResolveVm>(
        v.db,
        SqliteSelfAuditResolveSource.watchedTables,
        () => resolveOf(v),
      ),
      selfReportSessions.changes,
      () => resolveOf(v),
    ),
    now: resolveOf,
    tick: tick,
    noView: () => StateError('원장 실사 해소: 화면 상태 없음(온보딩 전)'),
  );
}

/// 🔴 보관 명령 일괄 확정이 열려 있나 — 거짓(01 §8 미결 267: 내구 큐 ⓐ 연결 · 다시 처리 판정 · 생체 배선이 서기 전 = 닫힌 쪽).
const bool kHeldConfirmReady = false;

/// 🔴 보관 명령 일괄 확정(K319 · K383) — 거부 판정(인자 → 무결성 → 묶음) 뒤 `HELD_REVIEW_NOT_REPLAYABLE` · 쓰기 0(보관 그대로) · 화면
/// 상태 없음 = 오류.
SafetyActionResult operatorHeldCommandsConfirm(
  OperatorRuntime rt,
  String actionRunId,
  Map<String, String> args,
) {
  final OperatorView? v = rt.view.value;
  if (v == null) throw StateError('보관 확정: 화면 상태 없음(온보딩 전)');
  return heldReviewResultOf(
    actionRunId: actionRunId,
    code:
        SqliteSelfAuditResolveSource(v.db).judgeHeld(args) ??
        HeldReviewResultCodes.notReplayable,
  );
}
