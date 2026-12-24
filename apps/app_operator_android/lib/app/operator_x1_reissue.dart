// 🆕 R367 — X1 비상 재발급 칸의 동작(설계 13 §8 R367 · 01 §8 미결 439 · 플랫폼 몫 = 받기 스캔 칸 `OperatorX1ReceiveScan` 선례).
//
// 🔴 왜 = 새 값을 지문만 기록하면 이 폰 금고에는 회수 앞 옛 값이 남아 430 확인(`X1_REISSUE_NOT_IN_VAULT`)이 복원을 막는다 · 손상된 폰은
//    셸(키 화면 · 온보딩)이 서지 않아 새 값을 넣을 다른 자리도 없다 → 칸이 확인을 통과한 값을 금고에 먼저 넣고, 기록은 금고 값의
//    지문으로 한다(`x1StoredFingerprint` — 붙여넣기 한 번 · 기록한 값이 금고에 없을 수 없다).
// 🔴 차례 = 빈 칸(망 0) → 회수 앞 지문 스냅숏이 없으면 금고를 바꾸기 앞에 둔다(없는 채 바꾸면 새 값이 «옛 값»이 된다 · R361 GH5) →
//    옛 값과 같음 = `KEY_REUSED` 글자(망 0 · 저장 0) → 확인 → 저장(통과 뒤에만).
// 🔴 확인 = 이미 있는 길: KIS = 설정 동작 `credentialVerify{KIS_LIVE}` · GitHub = `connectionTest{GITHUB_ARCHIVE}`(o_08 · 토큰 만료일도 새로
//    적힌다) · 감시 = o_10 연결 확인의 시험 체크만(모의 잡 체크 · 온보딩 진척 0 — 운영 방식을 고르기 전인 새 폰에서도 된다).
// 🔴 값 = 칸(위젯 상태) → 금고만 · 이 파일의 결과 · 로그 · `toString` 에 값 0.

import 'package:broker_gateway/broker_gateway.dart' show KisKeySet;
import 'package:core_engine/core_engine.dart'
    show ReissueItem, X1ScreenTexts, onboardingTestCheckSpec, secretFingerprint;
import 'package:data_sync/data_sync.dart'
    show
        HealthchecksOnboarding,
        HealthchecksOnboardingOutcome,
        SqliteOnboardingStore,
        SqliteX1EmergencyStore,
        storeHealthchecksKeys;
import 'package:domain_contracts/domain_contracts.dart'
    show
        ActionResult,
        ConnectionTargetCodes,
        OnboardingSlotIds,
        OperatingMode,
        RunMode,
        SettingsActionId,
        SettingsActions,
        SettingsSlotIds,
        UiLevel,
        X1ReissueResultCodes;

import 'operator_migration.dart'
    show
        x1EmergencyPriorOf,
        x1PriorFingerprints,
        x1SnapshotPrior,
        x1StoredFingerprint;
import 'operator_runtime.dart' show OperatorRuntime;
import 'operator_settings_actions.dart' show CredentialVerifyText;
import 'operator_x1_scan.dart' show X1ScanOutcome;

/// 그 항목의 새 값을 붙여 넣는 칸(온보딩 · 설정과 같은 칸 — 두 벌 금지) · 값 칸이 없는 항목 = null.
String? x1ReissueFieldSlotOf(ReissueItem item) => switch (item) {
  ReissueItem.kisAppKey => SettingsSlotIds.secretKisLive,
  ReissueItem.watchdogPingKey => OnboardingSlotIds.healthchecksConnect,
  ReissueItem.githubPat => OnboardingSlotIds.githubArchive,
  ReissueItem.messengerToken ||
  ReissueItem.supabaseSession ||
  ReissueItem.googleAccess => null,
};

/// 재발급 칸 동작.
class OperatorX1Reissue {
  /// 만든다 — [settings] = 설정 동작(KIS · GitHub 확인과 저장 · 셸과 한 인스턴스).
  OperatorX1Reissue(this._rt, {required this.settings});

  final OperatorRuntime _rt;

  /// 설정 동작.
  final SettingsActions settings;

  /// 지금 차례(화면 행과 같은 규칙 · 🆕 R377 기록한 뒤 금고 값이 바뀐 항목 포함 · 회수 판 없음 · 다 기록함 = null).
  ReissueItem? turn() =>
      SqliteX1EmergencyStore(_rt.files.sim)
          .facts(stale: _rt.x1ReissueStale.value)
          ?.checklist
          .secretTurn;

  /// 새 값이 이미 금고에 있나(지금 값이 회수 앞 값이 아니다) · 금고 못 읽음 = 던진다.
  Future<bool> held(ReissueItem item) async {
    final String? fp = await x1StoredFingerprint(_rt, item);
    return fp != null && !(await x1PriorFingerprints(_rt, item)).contains(fp);
  }

  /// 🔴 확인하고 저장(머리 차례) · 결과 = 엔진 · 설정 동작 글자.
  Future<X1ScanOutcome> save(ReissueItem item) async {
    final String? draft = _draftOf(item);
    if (draft == null) {
      return (level: UiLevel.act, text: X1ScreenTexts.reissueIncomplete);
    }
    final String? decision = SqliteX1EmergencyStore(_rt.files.sim)
        .openRun()
        ?.decisionId;
    if (decision == null) throw StateError('X1 재발급: 회수 판 없음');
    if (_snapshotMissing(decision)) {
      await x1SnapshotPrior(_rt, decision);
      // 표식 폴더가 없으면 두지 못한다 — 금고를 바꾸지 않는다.
      if (_snapshotMissing(decision)) {
        throw StateError('X1 재발급: 회수 앞 지문 스냅숏을 두지 못했다');
      }
    }
    if ((await x1PriorFingerprints(
      _rt,
      item,
    )).contains(secretFingerprint(draft.trim()))) {
      return (
        level: UiLevel.blocked,
        text: X1ScreenTexts.rejected(X1ReissueResultCodes.keyReused),
      );
    }
    return switch (item) {
      ReissueItem.kisAppKey => _run(
        SettingsActionId.credentialVerify,
        <String, String>{'kind': KisKeySet.live.wire},
      ),
      ReissueItem.githubPat => _run(
        SettingsActionId.connectionTest,
        const <String, String>{'target': ConnectionTargetCodes.githubArchive},
      ),
      ReissueItem.watchdogPingKey => _healthchecks(),
      ReissueItem.messengerToken ||
      ReissueItem.supabaseSession ||
      ReissueItem.googleAccess => throw StateError('X1 재발급: 값 칸이 없는 항목'),
    };
  }

  bool _snapshotMissing(String decision) =>
      x1EmergencyPriorOf(_rt.files.markerDirectory, decision) == null;

  /// 칸이 쥔 새 값(기록될 값 하나 · 🔴 칸이 하나라도 비면 null — KIS 확인은 칸이 비면 금고의 옛 키를 다시 확인한다).
  String? _draftOf(ReissueItem item) => switch (item) {
    ReissueItem.kisAppKey => _rt.secrets.draftOf(KisKeySet.live)?.appKey,
    ReissueItem.watchdogPingKey => _pingKeyOf(_rt.secrets.healthchecksDraft()),
    ReissueItem.githubPat => _tokenOf(_rt.secrets.githubArchiveDraft()),
    ReissueItem.messengerToken ||
    ReissueItem.supabaseSession ||
    ReissueItem.googleAccess => null,
  };

  static String? _pingKeyOf(({String? apiKey, String? pingKey})? d) =>
      d?.apiKey == null ? null : d?.pingKey;

  static String? _tokenOf(({String? repo, String? token})? d) =>
      d?.repo == null ? null : d?.token;

  Future<X1ScanOutcome> _run(
    SettingsActionId id,
    Map<String, String> args,
  ) async {
    final ActionResult r = await settings.run(id, args: args);
    return (level: r.level, text: r.headline);
  }

  Future<X1ScanOutcome> _healthchecks() async {
    final HealthchecksOnboarding? hc = _rt.healthchecksOnboarding;
    final vault = _rt.vault;
    if (hc == null || vault == null) {
      throw UnsupportedError('X1 재발급: 감시 연결 확인 원천 없음');
    }
    final ({String? apiKey, String? pingKey})? draft = _rt.secrets
        .healthchecksDraft();
    final HealthchecksOnboardingOutcome o = await hc.connect(
      apiKey: draft?.apiKey,
      pingKey: draft?.pingKey,
      testCheck: onboardingTestCheckSpec(
        RunMode.simInternal,
        SqliteOnboardingStore(
              _rt.files.sim,
              clock: _rt.clock,
            ).choice()?.operatingMode ??
            OperatingMode.autoTrade,
      ),
      checks: const [],
    );
    if (o.level != UiLevel.ok) return (level: o.level, text: o.headline);
    try {
      await storeHealthchecksKeys(
        vault,
        apiKey: draft!.apiKey!,
        pingKey: draft.pingKey!,
      );
    } on Object {
      return (level: UiLevel.blocked, text: CredentialVerifyText.saveFailed);
    }
    _rt.secrets.clearHealthchecksAfterSave();
    return (level: o.level, text: o.headline);
  }

  @override
  String toString() => 'OperatorX1Reissue';
}
