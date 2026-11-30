// 🆕 R280 — `M5-13` 원장 실사 «해소» 게이트 operator 조립(01 §8 미결 226 ⓖ · 계약 v1.37 §46 K318~K322 · 엔진 = core
// `ops/self_audit_resolve.dart` · 원장 = data_sync `SqliteSelfAuditResolveSource` · 설계 13 §8 R280).
//
// 🔴 읽기(`watchResolve`) = 부작용 0 · 원장 변경 · 주기마다 다시 낸다(두 카운터는 시간만 흘러도 바뀐다 · 같은 값 = 다시 내지 않음).
// 🔴 카운터 = 투자 안내 모드에서만 두 줄 · 오늘 = 신뢰 시각(모르면 «세지 않았습니다» — 기기 시계로 대신하지 않는다).
// 🔴 쓰기 = 일괄 확정 하나(`run(heldCommandsConfirm, {review_id})` — 엔진 판정 · 한 트랜잭션 · 버림 0) · 플래그 해제 동작 0
//    (해제 = 실사 기록 트랜잭션이 스스로 — `OperatorSelfReport.submit`).
// 🔴 확정 = 막아 둔다(01 §8 미결 258) — 생체 목적(K319)이 `BiometricPurpose` 에 없고 · 원문을 남기지 않는 종류는 확정 뒤 처리하는 곳이
//    없다 → VM 확정 버튼 0 · 막힘 문장 · 동작 = 거부 판정 뒤 `BIOMETRIC_UNAVAILABLE`(쓰기 0 · 보관 그대로).

import 'package:core_engine/core_engine.dart'
    show
        SelfAuditGap,
        StoredLedgerDiff,
        heldReviewResultOf,
        kstDateText,
        selfAuditCounterLinesOf,
        selfAuditGapOf,
        selfAuditLinksOf,
        selfAuditOpenDiffAccountsOf,
        selfAuditResolveVmOf,
        selfReportAccountsOf;
import 'package:data_sync/data_sync.dart'
    show SqliteSelfAuditResolveSource, watchLedgerQuery;
import 'package:domain_contracts/domain_contracts.dart'
    show
        SafetyActionResult,
        SelfAuditResolveRepository,
        SelfAuditResolveVm,
        SettingsResultCodes,
        TradeDate;

import 'operator_runtime.dart';
import 'operator_view.dart';
import 'view_stream.dart';

/// `M5-13` 읽기(operator).
class OperatorSelfAuditResolveRepository implements SelfAuditResolveRepository {
  /// 만든다 — [tick] = 시간만 흐를 때 다시 읽는 주기.
  OperatorSelfAuditResolveRepository(
    this._rt, {
    this.tick = const Duration(minutes: 1),
  });

  final OperatorRuntime _rt;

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
    return selfAuditResolveVmOf(
      flagSetAtUtc: flagAt,
      counterLines: selfAuditCounterLinesOf(
        operatingMode: v.flags.operatingMode,
        trustedKnown: trusted != null,
        unprocessed: unprocessed,
        auditGap: gap,
      ),
      openDiffs: open,
      auditLinks: selfAuditLinksOf(
        flagSetDay: flagAt == null ? null : TradeDate(kstDateText(flagAt)),
        accounts: accounts,
        latestZeroError: zero,
        lastVerified: last,
        openDiffAccounts: selfAuditOpenDiffAccountsOf(open),
        kr: _rt.calendars.kr,
      ),
      held: src.heldCommands(),
      integrityActive: src.integrityActive(),
      confirmReady: kHeldConfirmReady,
      nowUtc: _rt.clock.nowUtc(),
    );
  }

  @override
  Stream<SelfAuditResolveVm> watchResolve() => followView<SelfAuditResolveVm>(
    view: _rt.view,
    changes: (OperatorView v) => watchLedgerQuery<SelfAuditResolveVm>(
      v.db,
      SqliteSelfAuditResolveSource.watchedTables,
      () => resolveOf(v),
    ),
    now: resolveOf,
    tick: tick,
    noView: () => StateError('원장 실사 해소: 화면 상태 없음(온보딩 전)'),
  );
}

/// 🔴 보관 명령 일괄 확정이 열려 있나 — 거짓(01 §8 미결 258: 생체 목적 · 확정 뒤 처리 길이 서기 전 = 닫힌 쪽).
const bool kHeldConfirmReady = false;

/// 🔴 보관 명령 일괄 확정(K319) — 거부 판정(엔진 차례) 뒤 생체 목적이 없어 `BIOMETRIC_UNAVAILABLE` · 쓰기 0(보관 그대로) · 화면 상태
/// 없음 = 오류.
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
        SettingsResultCodes.biometricUnavailable,
  );
}
