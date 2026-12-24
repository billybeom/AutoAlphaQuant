// 🆕 E16j-b — X1 기기 이전 operator 판: 읽기 창구(`MigrationRepository`) · 안전 동작 X1 id 6(`run` 화이트리스트 · 01 §42 K273 ·
// 미결 218 ⓐ ⓑ ⓘ).
//
// 🔴 옛 폰 = 화면 상태 원장(X1 = live 만 — 모의 = 엔진 `X1_LIVE_ONLY` 문장) · 새 폰 = live 원장(없으면 = 복구 없음 → 막힘 문장).
// 🔴 VM · 결과 글자 = 엔진(`x1PlanWizardVmOf` · `x1RecoveryVmOf` · `x1ActionResultOf`) — 앱은 잇기만.
// 🔴 진행기 = data_sync `SqliteX1PlanStepper`(엔진 깨어남 · `bootEngine` 밖 — 강등 뒤 기동 거부와 독립) · 열린 단계만 ·
//    `D-03` 확인 결정 id = `D03-<명령 id>`(이전 저널 `decision_id` · 🔴 `decision_log` 1행 = kind 결정 뒤 · 미결 218 ⓖ).
// 🆕 E16t3c(R244) — 비상 앞쪽이 열렸다: 비상 시작 = data_sync `SupabaseX1Emergency`(새 복구 카드 · 종이 확인 · 기기 행 ·
//    `lease_revoke` · sim `command_inbox` 회수 행 · 비상 선언 결정 id = `X1EMG-<명령 id>`) · 재발급 기록 = 지문만 · 옛 지문 =
//    이 폰 금고(KIS 앱키 넷 · 감시 핑 키 · GitHub 토큰 — 🔴 옛 폰 금고는 새 폰에 없다) · 판정 = core 체크리스트. 이 폰에 live 원장이
//    있으면 시작 0.
// 🆕 D9g2(R361 GH2 ~ GH6 · 01 §8 미결 428) — 옛 지문 = 회수 **앞** 금고: 비상 시작이 `lease_revoke` 를 부르기 앞에 재발급 칸 지문을
//    표식 폴더 파일 하나에 결정 id 와 함께 둔다(🔴 지문만 · 쓰지 못함 = 회수 0) → 회수 뒤 이은 값(새 폰 307 GitHub 토큰) = 새 값 ·
//    회수 앞부터 있던 값 = `KEY_REUSED` · 스냅숏이 없거나 다른 판 = 지금 금고(더 느슨해지는 길 0).
// 🆕 D9g3(설계 13 §8 R364 DG1 ~ DG13 · 01 §8 미결 429 · 322 · 430) — 비상 복원 조립: 마지막 비상 회수 판의 RESTORED 단계 = data_sync
//    `SqliteX1EmergencyRestorer`(문 → 430 금고 확인 → 복원기 · 재료 = 런타임 — `bootstrap.dart` 0줄) · 손상 live(`LedgerOpenRefused`)에서
//    던지지 않는다(화면 = 원장 0 + 손상 · 거부 사실 · 비상 시작 = 손상이면 문 열림일 때만 · 손상 아닌 거부 = `X1_LIVE_REFUSED`) · 🔴 live 를
//    쥔 채 복원기를 부르지 않는다(멀쩡한 live = `X1_LIVE_EXISTS` · 거부 cause 만 넘긴다) · 접수 = 런타임 알림 → 엔진 깨어남 · 화면 다시 읽기 ·
//    🔴 문 = core `kX1EmergencyRestoreOpen` 닫힘 그대로.
// 🆕 R367(01 §8 미결 439) — 같은 폰(손상 live) 길: 거부 화면 링크 판정([x1EmergencyLinkShown]) · 재발급 기록 = 재발급 칸이 확인하고 금고에
//    넣은 새 값의 지문(`operator_x1_reissue.dart` · 칸 → 지문만 남기던 길 0) · 문 = 셸이 한 원천으로 넘긴다(운영 = core 상수).
// 🆕 R377(01 §8 미결 446) — 재발급을 기록한 뒤 금고 값이 또 바뀌면 그 항목을 다시 «남음»으로 열고 다른 새 값을 다시 기록한다([x1StaleReissues] =
//    화면 행 · 재발급 칸 차례 · 430 금고 확인이 보는 규칙 하나 · 기록 = 덧붙이기만).
// 🆕 R407(미결 375 ⓐ) — 새 폰 갭 재구성 = 런타임 `gapRebuild`(`engine/gap_rebuild_wiring.dart` · 증권사 조회만 · 주문 0) · 어긋남 = 첫 글자 +
//    화면 종목 줄 · 조회 실패 = 던짐(끝 0) · 조립 없음 = 막힘 문장.
// 🆕 R412(미결 530) — 복원을 끝낸 회수 판 = 닫힘(`openRun` null): 같은 폰의 원장이 또 손상돼도 비상을 처음부터 다시 시작한다(새 카드 · 새
//    회수 앞 지문 · 새 재발급) · 끝 행 앞에서 꺼진 판 = 다음 복구 단계 앞에서 잇는다.
// 🆕 R412(01 §69 · 미결 531) — 새 폰 «빈 기간 다시 계산» 앞에 이 폰 금고의 실전 키(모드 세트 + 설정의 계좌별 세트)를 세어 없는 세트 이름을
//    화면에 넘긴다([x1MissingLiveKeys] · 읽을 때마다 뒤에서 · 키 저장 직후 · 금고 못 읽음 = 앞 판정 그대로 — 막지 않는다).
// 🔴 막힘(지어내지 않는다 — 오류): 새 폰 계획 복원(백업 바이트 D9) · 옛 폰 4단계 이후(core `kX1PlanOpenThrough`) ·
//    비상 흐름 조립 없음(기기 id · Supabase 없음).
// 🔴 생체 = 플랫폼(`biometricSign`) · 없음 = `BIOMETRIC_UNAVAILABLE` · 취소 = 쓰기 0(오류) · 골든 = E11o 실행기(없음 = 행 동작 부재).
// 🆕 D9f2c(R355 · 01 §8 미결 374 ⓐ ⓑ) — 옛 폰 4~9단계 = `OperatorX1Plan`(재료 · 티켓 보관 · 문 = 같은 값) · 재료 없음 = «아직 열리지 않았다» ·
//    🔴 문 = core `kX1PlanOpenThrough` 그대로(풀기 = 발주자 두 폰 실기기 시험 뒤 따로) · 화면 = 메모리 티켓이 바뀌면 다시 읽는다.

import 'dart:async';
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:math' show Random;

import 'package:broker_gateway/broker_gateway.dart'
    show
        KisCredentialSlots,
        KisCredentialsStored,
        KisKeySet,
        readKisCredentials;

import 'package:core_engine/core_engine.dart'
    show
        BiometricOutcome,
        FencingConfig,
        GapViolation,
        GoldenRunResult,
        GoldenSelfTest,
        MigrationGateCodes,
        MigrationKind,
        MigrationObservationConfig,
        MigrationStartCodes,
        PlanStep,
        RecoveryStep,
        ReissueItem,
        SecretId,
        SecretVault,
        X1EmergencyRestoreCodes,
        issueKillCommand,
        kX1EmergencyRestoreOpen,
        reissueChecklistOf,
        secretFingerprint,
        x1ActionResultOf,
        x1PlanStepOpen;
import 'package:data_sync/data_sync.dart'
    show
        ArchiveRemote,
        GapRebuildReport,
        GithubArchiveRemote,
        HealthchecksClient,
        LedgerOpenRefusal,
        OpsConfigRead,
        OpsConfigReady,
        SqliteRecoveryGate,
        SqliteX1EmergencyRestorer,
        SqliteX1EmergencyStore,
        SqliteX1PlanStepper,
        SqliteX1Screens,
        SupabaseX1Emergency,
        X1EmergencyRestoreResult,
        currentP0sOpsConfig,
        gapRebuildDoneOf,
        kX1WatchedTables,
        watchLedgerQuery;
import 'package:domain_contracts/domain_contracts.dart'
    show
        BiometricPurpose,
        LedgerFile,
        MigrationRepository,
        OperatingMode,
        RunMode,
        SafetyActionId,
        SafetyActionResult,
        SettingsResultCodes,
        X1PlanWizardVm,
        X1RecoveryVm,
        X1RestoreResultCodes;
import 'package:flutter/foundation.dart'
    show Listenable, ValueNotifier, setEquals;
import 'package:http/http.dart' as http;
import 'package:sqlite3/sqlite3.dart' show Database;

import '../engine/kis_sessions.dart' show liveAccountKeyOf;
import '../engine/ledger_files.dart' show LedgerOpenRefused;
import 'operator_archive.dart'
    show OperatorArchiveRemoteOf, operatorArchiveRemote;
import 'operator_runtime.dart';
import 'operator_view.dart';
import 'operator_x1_plan.dart' show OperatorX1Plan;
import 'operator_x1_receive.dart' show OperatorX1PlanReceive, x1ReceiveClaimed;
import 'view_stream.dart';

/// 🆕 E16t3c — 새 폰 비상 앞쪽 화면을 다시 낼 sim 표(회수 · 재발급 기록).
const Set<String> kX1EmergencyWatchedTables = <String>{'command_inbox'};

/// 🆕 D9g3(R364 DG9) — 비상 복원이 받은 원격 지점을 내려받는 자리(원장 폴더 아래 · 끝나면 비운다).
const String kX1EmergencyInboxDir = 'x1_emergency_inbox';

/// 🆕 D9g3(R364 DG9) — 비상 복원 검증 사본 자리(원장 폴더 아래 · 끝나면 비운다).
const String kX1EmergencyScratchDir = 'x1_emergency_scratch';

/// 🆕 D9g3(R364 DG4 · DG9) — 이 앱에 비상 복원 조립이 있나(기기 id · 펜싱 설정 · o_08 저장소 이름 자리 · 금고 — 망 0 · 연결 자체 =
/// 누를 때 이름 파일 + 금고 토큰으로 본다).
bool x1EmergencyRestoreAssembled(OperatorRuntime rt) =>
    rt.deviceId != null &&
    rt.operations?.fencing != null &&
    rt.githubArchiveRepo != null &&
    rt.vault != null;

/// 🆕 D9g3(R364 DG5) — 열지 못한 live 가 손상인가(여는 길이 붙인 이름표만 · 던진 글은 읽지 않는다).
bool _damagedLive(LedgerOpenRefused r) {
  final Object c = r.cause;
  return c is LedgerOpenRefusal && c.damaged;
}

/// 🆕 R367(미결 439 · 계약 `LedgerOpenRefusalText.x1EmergencyLink`) — 거부 화면에 비상 링크를 그리나 = 실계좌 장부 ∧ 손상 ∧ 비상 문
/// 열림([door]) · 손상 아닌 거부 = 앱 갱신이 답이라 그리지 않는다.
bool x1EmergencyLinkShown(LedgerOpenRefused? r, {required bool door}) =>
    door && r != null && r.file == LedgerFile.live && _damagedLive(r);

/// 🆕 D9g3(R364 DG9) — 비상 복원 몸통(운영 = [SqliteX1EmergencyRestorer.restore] · 시험 = 결과를 갈아 끼운다 — 몸통 시험 = data_sync).
typedef X1EmergencyRestoreBody = Future<X1EmergencyRestoreResult> Function(
  SqliteX1EmergencyRestorer restorer,
  OperatingMode operatingMode,
  LedgerOpenRefusal? liveRefusal,
);

Future<X1EmergencyRestoreResult> _restoreBody(
  SqliteX1EmergencyRestorer restorer,
  OperatingMode operatingMode,
  LedgerOpenRefusal? liveRefusal,
) => restorer.restore(operatingMode: operatingMode, liveRefusal: liveRefusal);

/// 🔴 X1 재발급 옛 값 지문을 셀 이 폰 금고 칸(KIS = 네 세트 앱키 · 감시 = 핑 키 · 🆕 R308(01 §8 362 ⓑ) GitHub = o_08 토큰
/// `github.archive_token`) · 값이 없는 항목 = 빈 목록.
///
/// 🆕 D9g2(R361 GH1 · 미결 306) — GitHub 토큰 항목이 core `kX1ReissueUsedServices` 안으로 들어왔다(재발급 «남음») · 옛 지문 =
/// 회수 앞 이 칸들의 스냅숏([kX1EmergencyPriorFile] · 미결 428).
List<SecretId> x1PriorSecretIdsOf(ReissueItem item) => switch (item) {
  ReissueItem.kisAppKey => <SecretId>[
    for (final KisKeySet s in KisKeySet.values) KisCredentialSlots.of(s).appKey,
  ],
  ReissueItem.watchdogPingKey => <SecretId>[HealthchecksClient.pingKeyId],
  ReissueItem.githubPat => <SecretId>[GithubArchiveRemote.tokenId],
  ReissueItem.messengerToken ||
  ReissueItem.supabaseSession ||
  ReissueItem.googleAccess => const <SecretId>[],
};

/// 🆕 R367(미결 439) — 재발급한 새 값이 들어갈 이 폰 금고 칸(기록 지문 = 이 칸의 지금 값) · 🔴 KIS = 실전 위탁 앱키 하나(되살리는
/// 원장 = 실계좌 · ISA · 연금저축 · 모의 키는 되살린 뒤 키 화면) · 값 칸이 없는 항목 = null.
SecretId? x1ReissueTargetIdOf(ReissueItem item) => switch (item) {
  ReissueItem.kisAppKey => KisCredentialSlots.of(KisKeySet.live).appKey,
  ReissueItem.watchdogPingKey => HealthchecksClient.pingKeyId,
  ReissueItem.githubPat => GithubArchiveRemote.tokenId,
  ReissueItem.messengerToken ||
  ReissueItem.supabaseSession ||
  ReissueItem.googleAccess => null,
};

/// 🆕 R367 — 그 칸의 지금 값 지문(금고 없음 · 빈 칸 = null · 못 읽음 = 던진다).
Future<String?> x1StoredFingerprint(
  OperatorRuntime rt,
  ReissueItem item,
) async {
  final SecretId? id = x1ReissueTargetIdOf(item);
  final String? v = id == null ? null : (await rt.vault?.read(id))?.trim();
  return v == null || v.isEmpty ? null : secretFingerprint(v);
}

/// 🔴 이 폰 금고의 같은 서비스 칸([x1PriorSecretIdsOf]) 지문 · 금고 없음 = 빈 집합 · 못 읽음 = 던진다(대조 없이 받지 않는다).
Future<Set<String>> x1VaultFingerprints(
  OperatorRuntime rt,
  ReissueItem item,
) async {
  final SecretVault? vault = rt.vault;
  if (vault == null) return const <String>{};
  final Set<String> out = <String>{};
  for (final SecretId i in x1PriorSecretIdsOf(item)) {
    final String? v = await vault.read(i);
    if (v != null && v.trim().isNotEmpty) out.add(secretFingerprint(v.trim()));
  }
  return out;
}

/// 🆕 R377(미결 446) — [runId] 판에서 기록한 뒤 이 폰 금고 값이 바뀐 항목(마지막 기록 지문 ≠ 지금 그 칸 값 · 칸 = [x1ReissueTargetIdOf]
/// 하나 — 기록할 때와 같은 칸) · 확인만 항목 = 둘 다 없음 = 바뀌지 않음 · 🔴 금고 못 읽음 = 던진다.
Future<Set<ReissueItem>> x1StaleReissues(
  OperatorRuntime rt,
  String runId,
) async {
  final Set<ReissueItem> out = <ReissueItem>{};
  final checklist = reissueChecklistOf(
    SqliteX1EmergencyStore(rt.files.sim).reissues(runId),
  );
  for (final e in checklist.entries.values) {
    if (await x1StoredFingerprint(rt, e.item) != e.fingerprint) out.add(e.item);
  }
  return out;
}

/// 🆕 R377 — 바뀐 항목을 화면에 알린다(같으면 알림 0).
void x1PutStaleReissues(OperatorRuntime rt, Set<ReissueItem> next) {
  if (!setEquals(rt.x1ReissueStale.value, next)) rt.x1ReissueStale.value = next;
}

/// 🆕 R412(01 §69 K551 · 미결 531) — 복원한 [live] 의 «빈 기간 다시 계산»이 쓰는 실전 키 세트 중 이 폰 금고에 온전히 없는 것(와이어
/// 이름 · 필요한 것 = 위탁(모드 세트) + 실전 개시 설정의 계좌별 세트 — 계좌 브로커 조립과 같은 [liveAccountKeyOf]).
/// 복구 없음 · 다시 계산을 끝냄 · 실행기 · 금고 · 기기 id 없음 · 설정 없음 = 빈 집합(금고를 읽지 않는다) · 🔴 금고 못 읽음 = 던진다.
Future<Set<String>> x1MissingLiveKeys(OperatorRuntime rt, Database live) async {
  final SecretVault? vault = rt.vault;
  final String? device = rt.deviceId;
  if (vault == null || device == null || rt.gapRebuild == null) {
    return const <String>{};
  }
  if (gapRebuildDoneOf(live, device)) return const <String>{};
  final OpsConfigRead cfg = currentP0sOpsConfig(live, RunMode.live);
  if (cfg is! OpsConfigReady) return const <String>{};
  final Set<KisKeySet> need = <KisKeySet>{
    KisKeySet.live,
    for (final String alias in cfg.config.human.accountByStrategy.values)
      ?liveAccountKeyOf(alias)?.set,
  };
  return <String>{
    for (final KisKeySet s in need)
      if (await readKisCredentials(vault, s) is! KisCredentialsStored) s.wire,
  };
}

/// 🆕 D9g2(R361 GH2 · GH4) — 지문 칸이 있는 재발급 항목 모두의 지금 금고 지문 → 스냅숏(표식 폴더 없음 = 두지 않는다 — 재발급 =
/// 지금 금고 · GH5).
Future<void> x1SnapshotPrior(OperatorRuntime rt, String decisionId) async {
  final String? markers = rt.files.markerDirectory;
  if (markers == null) return;
  final Map<ReissueItem, Set<String>> prior = <ReissueItem, Set<String>>{
    for (final ReissueItem i in ReissueItem.values)
      if (x1PriorSecretIdsOf(i).isNotEmpty) i: await x1VaultFingerprints(rt, i),
  };
  writeX1EmergencyPrior(markers, decisionId: decisionId, prior: prior);
}

/// 🔴 옛 값 지문 — 🆕 D9g2(R361 GH3 · 미결 428) 마지막 회수 판의 회수 앞 스냅숏(회수 뒤 이은 값 = 새 값 · 새 폰 = 빈 칸 → 꼴 ·
/// 신뢰 시각만 확인) · 스냅숏 없음 · 다른 판 = 지금 금고([x1VaultFingerprints] · GH5).
Future<Set<String>> x1PriorFingerprints(
  OperatorRuntime rt,
  ReissueItem item,
) async {
  final String? decision = SqliteX1EmergencyStore(rt.files.sim)
      .latest()
      ?.decisionId;
  final Map<ReissueItem, Set<String>>? atRevoke = decision == null
      ? null
      : x1EmergencyPriorOf(rt.files.markerDirectory, decision);
  if (atRevoke != null) return atRevoke[item] ?? const <String>{};
  return x1VaultFingerprints(rt, item);
}

/// 🆕 D9g2(R361 GH2 · 미결 428) — 회수 **앞** 이 폰 금고 지문 스냅숏 파일 이름(원장 밖 표식 폴더 안 — 운영 = `noBackupFilesDir` ·
/// 🔴 지문만 · 값 0).
const String kX1EmergencyPriorFile = 'aaq_x1_emergency_prior.json';

final RegExp _kFingerprint = RegExp(r'^[0-9a-f]{8}$');

/// 🆕 D9g2(R361 GH2 · GH6) — 회수 앞 지문 스냅숏을 둔다(결정 id + 항목별 지문 · tmp → rename · 🔴 값 0) · 쓰지 못함 = 던진다
/// (부르는 쪽은 회수를 부르지 않는다).
void writeX1EmergencyPrior(
  String markerDirectory, {
  required String decisionId,
  required Map<ReissueItem, Set<String>> prior,
}) {
  final File f = File('$markerDirectory/$kX1EmergencyPriorFile');
  f.parent.createSync(recursive: true);
  final File tmp = File('${f.path}.tmp');
  tmp.writeAsStringSync(
    jsonEncode(<String, Object?>{
      'decision_id': decisionId,
      'prior': <String, List<String>>{
        for (final MapEntry<ReissueItem, Set<String>> e in prior.entries)
          e.key.wire: e.value.toList()..sort(),
      },
    }),
    flush: true,
  );
  tmp.renameSync(f.path);
}

/// 🆕 D9g2(R361 GH3 · GH5) — [decisionId] 판의 회수 앞 지문(항목 → 지문) · 표식 폴더 없음 · 파일 없음 · 결정 id 다름 · 꼴 틀림 ·
/// 못 읽음 = null(부르는 쪽 = 지금 금고 — 더 느슨해지는 길 0).
Map<ReissueItem, Set<String>>? x1EmergencyPriorOf(
  String? markerDirectory,
  String decisionId,
) {
  if (markerDirectory == null) return null;
  try {
    final File f = File('$markerDirectory/$kX1EmergencyPriorFile');
    if (!f.existsSync()) return null;
    final Object? j = jsonDecode(f.readAsStringSync());
    if (j is! Map<String, Object?> || j['decision_id'] != decisionId) {
      return null;
    }
    final Object? p = j['prior'];
    if (p is! Map<String, Object?>) return null;
    final Map<ReissueItem, Set<String>> out = <ReissueItem, Set<String>>{};
    for (final MapEntry<String, Object?> e in p.entries) {
      final ReissueItem? item = ReissueItem.values
          .where((ReissueItem i) => i.wire == e.key)
          .firstOrNull;
      final Object? fps = e.value;
      if (item == null || fps is! List<Object?>) return null;
      final Set<String> set = <String>{};
      for (final Object? fp in fps) {
        if (fp is! String || !_kFingerprint.hasMatch(fp)) return null;
        set.add(fp);
      }
      out[item] = set;
    }
    return out;
  } on Object {
    return null;
  }
}

/// X1 동작 id 6(K273).
const Set<SafetyActionId> kX1ActionIds = <SafetyActionId>{
  SafetyActionId.x1PlanStart,
  SafetyActionId.x1PlanStep,
  SafetyActionId.x1PlanAbort,
  SafetyActionId.x1EmergencyStart,
  SafetyActionId.x1ReissueRecord,
  SafetyActionId.x1RecoveryStep,
};

/// X1 화면 읽기(operator).
class OperatorMigrationRepository implements MigrationRepository {
  /// 만든다 — [tick] = 시간만 흐를 때 다시 읽는 주기 · 🆕 D9f2a(R344) [planReceiveScanSlot] = 받기 스캔 칸(카메라)이 이 앱에 있다
  /// (기본 = 없음 — D9f2b 전 · 없으면 받기 흐름이 있어도 받기 준비 화면 0 · 막힘 문장 그대로).
  OperatorMigrationRepository(
    this._rt, {
    this.tick = const Duration(minutes: 1),
    this.planReceiveScanSlot = false,
    this.plan,
    this.emergencyRestoreOpen = kX1EmergencyRestoreOpen,
  });

  final OperatorRuntime _rt;

  /// 🆕 R367 — 비상 복원 문(운영 = core 닫힘 상수 · 시험만 true · 동작 · 거부 화면 링크와 같은 원천).
  final bool emergencyRestoreOpen;

  /// 🆕 D9f2c — 옛 폰 티켓 보관(메모리 티켓 = 카드 · QR 칸 재료 · 바뀌면 다시 읽는다 · 없음 = 저널 칸만).
  final OperatorX1Plan? plan;

  /// 다시 읽는 주기.
  final Duration tick;

  /// 받기 스캔 칸이 있다.
  final bool planReceiveScanSlot;

  SqliteX1Screens _screens(Database? db, OperatorView? v) => SqliteX1Screens(
    db,
    deviceId: _rt.deviceId,
    runMode: db == null ? RunMode.live : v?.flags.runMode ?? RunMode.live,
    operatingMode: v?.flags.operatingMode ?? OperatingMode.autoTrade,
    trusted: _rt.trusted,
    clock: _rt.clock,
  );

  X1PlanWizardVm _wizard(OperatorView v) =>
      _screens(v.db, v).planWizard(held: plan?.held.value);

  @override
  Stream<X1PlanWizardVm> watchPlanWizard() => followView<X1PlanWizardVm>(
    view: _rt.view,
    changes: (OperatorView v) => _withHeld(
      watchLedgerQuery<X1PlanWizardVm>(
        v.db,
        kX1WatchedTables,
        () => _wizard(v),
      ),
      () => _wizard(v),
    ),
    now: _wizard,
    tick: tick,
    noView: () => StateError('기기 이전: 화면 상태 없음(온보딩 전)'),
  );

  // 🆕 D9f2c — 원장 바뀜 + 메모리 티켓 바뀜(9단계 · 재발급 — 원장 쓰기 0)을 한 흐름으로.
  Stream<X1PlanWizardVm> _withHeld(
    Stream<X1PlanWizardVm> ledger,
    X1PlanWizardVm Function() read,
  ) {
    final Listenable? held = plan?.held;
    if (held == null) return ledger;
    late final StreamController<X1PlanWizardVm> c;
    StreamSubscription<X1PlanWizardVm>? sub;
    void reread() {
      if (c.isClosed) return;
      try {
        c.add(read());
      } on Object catch (e, st) {
        c.addError(e, st);
      }
    }

    c = StreamController<X1PlanWizardVm>(
      onListen: () {
        sub = ledger.listen(c.add, onError: c.addError);
        held.addListener(reread);
      },
      onCancel: () async {
        held.removeListener(reread);
        await sub?.cancel();
        await c.close();
      },
    );
    return c.stream;
  }

  // 🆕 D9f2a(R344) — live 원장은 읽을 때마다 다시 찾는다(받기 = 이 화면에 머문 채 live 가 생긴다) · 받기 접수 = 바뀜 원천을
  //    live 로 갈아 끼운다(새 원천이 곧바로 한 번 읽는다).
  Stream<X1RecoveryVm> _recovery(MigrationKind kind) {
    final OperatorX1PlanReceive? receive = _rt.x1PlanReceive;
    // 🆕 D9g3(R364 DG5) — 열지 못한 live = 원장 0 + 손상 · 거부 사실(던지지 않는다 · 쥔 연결 0).
    ({Database? db, LedgerOpenRefused? refused}) live() {
      try {
        return (db: _rt.files.liveIfExists(), refused: null);
      } on LedgerOpenRefused catch (e) {
        return (db: null, refused: e);
      }
    }

    // 🆕 R377(미결 446) — 복원 전 비상 화면만: 읽을 때마다 금고를 뒤에서 다시 대조하고, 달라졌을 때만 알린다(→ 다시 읽기).
    //    금고 못 읽음 · 어긋난 기록 = 앞 판정 그대로(복원은 430 이 같은 대조를 다시 하고 던진다).
    Future<void> restale() async {
      try {
        final String? run = SqliteX1EmergencyStore(_rt.files.sim)
            .openRun()
            ?.runId;
        if (run == null) return;
        x1PutStaleReissues(_rt, await x1StaleReissues(_rt, run));
      } on Object {
        return;
      }
    }

    // 🆕 R412(미결 531) — 복원 뒤 화면만: 읽을 때마다 금고의 실전 키를 뒤에서 다시 세고, 달라졌을 때만 알린다(→ 다시 읽기).
    //    금고 못 읽음 = 앞 판정 그대로(없다고 지어내지 않는다 — 단계는 제 조회에서 실패한다).
    Future<void> recount(Database db) async {
      try {
        final Set<String> next = await x1MissingLiveKeys(_rt, db);
        final ValueNotifier<Set<String>> v = _rt.x1KeysMissing;
        if (!setEquals(v.value, next)) v.value = next;
      } on Object {
        return;
      }
    }

    X1RecoveryVm read() {
      final ({Database? db, LedgerOpenRefused? refused}) l = live();
      if (kind == MigrationKind.emergency && l.db == null) unawaited(restale());
      if (l.db case final Database db) unawaited(recount(db));
      final LedgerOpenRefused? refused = l.refused;
      final bool damaged = refused != null && _damagedLive(refused);
      return SqliteX1Screens(
        l.db,
        deviceId: _rt.deviceId,
        runMode: RunMode.live,
        operatingMode:
            _rt.view.value?.flags.operatingMode ?? OperatingMode.autoTrade,
        trusted: _rt.trusted,
        clock: _rt.clock,
      ).recovery(
        kind,
        kr: _rt.calendars.kr,
        observation: _rt.operations?.migrationObservation,
        ladder: _rt.operations?.resumeLadder,
        // 🆕 R407(375 ⓐ) — 증권사 체결 조회 조립.
        gapRunnable: _rt.gapRebuild != null,
        // 🆕 R412(미결 531) — 이 폰에 없는 실전 키(세트 이름만).
        gapKeysMissing: _rt.x1KeysMissing.value,
        goldenRunnable: _rt.golden != null,
        biometricRunnable: _rt.biometricSign != null,
        // 🆕 E16t3c — 비상 앞쪽 기록(sim) · 펜싱 설정(운영 설정 잠정 값).
        sim: _rt.files.sim,
        fencing: _rt.operations?.fencing,
        emergencyRunnable: _rt.x1Emergency != null,
        // 🆕 D9f2a — 받기 준비 = 받기 흐름 + 스캔 칸(갈래 · 복구 없음 · live 없음 판정 = 엔진).
        planReceiveRunnable: planReceiveScanSlot && receive != null,
        // 🆕 D9f2b2a(R348 · 374 ⓔ) — 이 폰 받기가 클레임 앞까지 갔다(live 있음 ∧ 복구 없음 = 받다 꺼짐 안내 · 판정 = 엔진).
        planReceiveClaimed: x1ReceiveClaimed(_rt.files.markerDirectory),
        // 🆕 D9g3(R364 DG4 · DG5) — 복원 조립 · 손상 · 거부 · 🆕 R367 문 = 조립이 넘긴 것(기본 = core 상수).
        emergencyRestoreOpen: emergencyRestoreOpen,
        emergencyRestoreRunnable: x1EmergencyRestoreAssembled(_rt),
        // 🆕 R377 — 기록한 뒤 금고 값이 바뀐 항목.
        reissueStale: _rt.x1ReissueStale.value,
        liveDamaged: damaged,
        liveRefused: refused != null && !damaged,
      );
    }

    // 🆕 E16t3c — 복원 전 = sim 회수 · 재발급 기록이 바뀔 때 + [tick](펜싱 대기 끝은 시간만 흘러도 온다).
    Stream<X1RecoveryVm> changes() {
      final Database? db = live().db;
      return db == null
          ? watchLedgerQuery<X1RecoveryVm>(
              _rt.files.sim,
              kX1EmergencyWatchedTables,
              read,
            )
          : watchLedgerQuery<X1RecoveryVm>(db, kX1WatchedTables, read);
    }

    // 🆕 D9g3(R364 DG10) — 받기 접수 · 비상 복원 접수 = 바뀜 원천을 다시 연다(놓은 live).
    return _ticking(
      changes,
      read,
      reload: Listenable.merge(<Listenable?>[
        receive?.received,
        _rt.x1EmergencyRestored,
        _rt.x1ReissueStale,
        _rt.x1KeysMissing,
        _rt.kisKeysStored,
      ]),
    );
  }

  /// 바뀐 값 + [tick] 마다 다시 읽기(같은 값은 한 번만) · 🆕 D9f2a [reload] 가 울리면 바뀜 원천을 다시 연다(열자마자 한 번 읽는다).
  Stream<X1RecoveryVm> _ticking(
    Stream<X1RecoveryVm> Function() changes,
    X1RecoveryVm Function() read, {
    Listenable? reload,
  }) {
    late final StreamController<X1RecoveryVm> c;
    StreamSubscription<X1RecoveryVm>? sub;
    Timer? timer;
    X1RecoveryVm? last;
    void put(X1RecoveryVm v) {
      if (c.isClosed || v == last) return;
      last = v;
      c.add(v);
    }

    void reread() {
      try {
        put(read());
      } on Object catch (e, st) {
        if (!c.isClosed) c.addError(e, st);
      }
    }

    void listen() {
      try {
        sub = changes().listen(put, onError: c.addError);
      } on Object catch (e, st) {
        if (!c.isClosed) c.addError(e, st);
      }
    }

    void reopen() {
      final StreamSubscription<X1RecoveryVm>? old = sub;
      sub = null;
      unawaited(old?.cancel());
      if (c.isClosed) return;
      listen(); // 새 원천이 열자마자 한 번 읽는다(`watchLedgerQuery`).
    }

    c = StreamController<X1RecoveryVm>(
      onListen: () {
        listen();
        reload?.addListener(reopen);
        timer = Timer.periodic(tick, (_) => reread());
      },
      onCancel: () async {
        reload?.removeListener(reopen);
        timer?.cancel();
        await sub?.cancel();
        await c.close();
      },
    );
    return c.stream;
  }

  @override
  Stream<X1RecoveryVm> watchPlanRecovery() => _recovery(MigrationKind.plan);

  @override
  Stream<X1RecoveryVm> watchEmergencyRecovery() =>
      _recovery(MigrationKind.emergency);
}

/// 골든 자가검사 포트(E11o 기기 실행기 → X1-5 · 전량 통과 = true · 돌릴 수 없으면 던진다).
class _OperatorGoldenSelfTest implements GoldenSelfTest {
  _OperatorGoldenSelfTest(this._rt, this._db);

  final OperatorRuntime _rt;
  final Database _db;

  @override
  Future<bool> run() async {
    final GoldenRunResult r = await _rt.golden!.run(_db);
    return r.failures.isEmpty && r.passed == r.total;
  }
}

/// X1 안전 동작(operator · `OperatorSafetyActions.run` 이 X1 id 를 넘긴다).
class OperatorMigrationActions {
  /// 만든다 — [random] = 명령 id 원천(안전 동작과 같은 것) · 🆕 D9f2c [plan] = 옛 폰 4~9단계 재료 · 티켓 보관 · 문(없음 = core 문 ·
  /// 4단계부터 «아직 열리지 않았다») · 🆕 D9g3(R364 DG9) [restoreOpen] = 비상 복원 문(운영 = core 닫힘 상수 · 시험만 true) ·
  /// [restoreRemote] = 원격 원천(기본 = o_08 이름 파일 + 금고 토큰) · [restoreHttp] = 한 번마다 새 HTTP(끝나면 닫는다) ·
  /// [restoreBody] = 시험만(갈아 끼운 복원 몸통).
  OperatorMigrationActions(
    this._rt,
    this._random, {
    this.plan,
    this._restoreOpen = kX1EmergencyRestoreOpen,
    OperatorArchiveRemoteOf? restoreRemote,
    this._restoreHttp = http.Client.new,
    X1EmergencyRestoreBody restoreBody = _restoreBody,
  }) : _restoreRemote =
           restoreRemote ??
           operatorArchiveRemote(repo: _rt.githubArchiveRepo, vault: _rt.vault),
       _restore = restoreBody;

  final OperatorRuntime _rt;
  final Random _random;
  final bool _restoreOpen;
  final OperatorArchiveRemoteOf _restoreRemote;
  final http.Client Function() _restoreHttp;
  final X1EmergencyRestoreBody _restore;
  Future<SafetyActionResult>? _restoreInFlight;
  Future<SafetyActionResult>? _gapInFlight;

  /// 🆕 D9f2c — 옛 폰 4~9단계(같은 인스턴스가 티켓을 쥔다).
  final OperatorX1Plan? plan;

  bool _open(PlanStep step) => plan?.open(step) ?? x1PlanStepOpen(step);

  static Future<SafetyActionResult> _closed(String what) =>
      Future<SafetyActionResult>.error(
        UnsupportedError('$what: 이 앱에서 아직 열리지 않았다(미결 218)'),
      );

  String _commandId(Map<String, String> args) =>
      issueKillCommand(payload: args, random: _random).commandId;

  SafetyActionResult _result(SafetyActionId id, String run, String? code) =>
      x1ActionResultOf(id: id, actionRunId: run, code: code);

  /// 🔴 X1 동작 하나 — 결과 글자 = 엔진 · 막힌 동작 = 오류.
  Future<SafetyActionResult> run(
    SafetyActionId id,
    Map<String, String> args,
  ) async {
    if (id == SafetyActionId.x1PlanStart ||
        id == SafetyActionId.x1PlanStep ||
        id == SafetyActionId.x1PlanAbort) {
      return _plan(id, args);
    }
    if (id == SafetyActionId.x1RecoveryStep) return _recoveryStep(args);
    if (id == SafetyActionId.x1EmergencyStart) return _emergencyStart(args);
    if (id == SafetyActionId.x1ReissueRecord) return _reissueRecord(args);
    throw ArgumentError.value(id, 'id', 'X1 동작이 아니다');
  }

  /// 🆕 E16t3c — 비상 시작(옛 종이 코드 = 슬롯 칸 · 한 번 쓰고 비운다 · 새 카드 = 흐름 객체 · 결정 id = `X1EMG-<명령 id>`).
  Future<SafetyActionResult> _emergencyStart(Map<String, String> args) async {
    const SafetyActionId id = SafetyActionId.x1EmergencyStart;
    final SupabaseX1Emergency? flow = _rt.x1Emergency;
    if (flow == null) {
      return _closed('X1 비상 시작(기기 id · Supabase 조립 없음)');
    }
    final String run = _commandId(args);
    final String? code = _rt.secrets.x1RecoveryCodeDraft();
    // 🔴 평문은 이 한 번에만 — 통과 · 거부 모두 칸을 비운다.
    _rt.secrets.clearX1RecoveryCode();
    // 🆕 D9g3(R364 DG6 · 미결 322) — 열지 못한 live: 손상 아닌 거부 = `X1_LIVE_REFUSED`(회수 0 · 앱 갱신이 답) · 손상 = 문 열림일 때만
    //    시작(문 닫힘 = 회수 0 — 회수 뒤 받침 없는 막다른 길을 만들지 않는다 · R360 G11).
    try {
      if (_rt.files.liveIfExists() != null) {
        return _result(id, run, X1RestoreResultCodes.liveExists);
      }
    } on LedgerOpenRefused catch (e) {
      if (!_damagedLive(e)) {
        return _result(id, run, X1EmergencyRestoreCodes.liveRefused);
      }
      if (!_restoreOpen) {
        return _result(id, run, X1EmergencyRestoreCodes.closed);
      }
    }
    final String decisionId = 'X1EMG-$run';
    // 🆕 D9g2(R361 GH2) — 열린 회수 판이 없을 때만(있으면 흐름이 `X1_RUN_EXISTS` · 스냅숏을 덮지 않는다) 회수 **앞** 금고 지문을 둔다 ·
    // 🔴 금고 못 읽음 · 쓰지 못함 = 던진다(회수 부름 0 · 서버 · 원장 바뀐 것 0) · 🆕 R412(미결 530) 앞 판의 복원이 끝났으면 새 판 것으로 다시 둔다.
    if (SqliteX1EmergencyStore(_rt.files.sim).openRun() == null) {
      await x1SnapshotPrior(_rt, decisionId);
    }
    return _result(
      id,
      run,
      await flow.start(recoveryCode: code ?? '', decisionId: decisionId),
    );
  }

  /// 🆕 E16t3c — 재발급 항목 하나(옛 지문 = 🆕 R361 회수 앞 금고 스냅숏 · 판정 = core 체크리스트) · 🆕 R367(미결 439) 값 = 재발급 칸이
  /// 확인하고 금고에 넣은 값(여기는 금고를 읽어 지문만 남긴다 — 기록한 값이 금고에 없을 수 없다 · 430).
  Future<SafetyActionResult> _reissueRecord(Map<String, String> args) async {
    const SafetyActionId id = SafetyActionId.x1ReissueRecord;
    final String? runId = args['run_id'];
    final ReissueItem? item = ReissueItem.values
        .where((ReissueItem i) => i.wire == args['item'])
        .firstOrNull;
    if (runId == null || runId.trim().isEmpty || item == null) {
      throw ArgumentError.value(args, 'args', 'run_id · item 필요');
    }
    final String run = _commandId(args);
    final String? fp = await x1StoredFingerprint(_rt, item);
    final Set<String> prior = await x1PriorFingerprints(_rt, item);
    final String? code = SqliteX1EmergencyStore(_rt.files.sim).recordReissue(
      runId: runId,
      item: item,
      fingerprint: fp,
      priorFingerprints: prior,
      trustedNowUtc: _rt.trusted.trustedNowUtc(),
    );
    // 🆕 R377 — 다시 기록함 = 그 항목을 닫는다(화면이 금고를 다시 읽기 앞).
    if (code == null) {
      x1PutStaleReissues(
        _rt,
        _rt.x1ReissueStale.value.difference(<ReissueItem>{item}),
      );
    }
    return _result(id, run, code);
  }

  Future<SafetyActionResult> _plan(
    SafetyActionId id,
    Map<String, String> args,
  ) async {
    final OperatorView? v = _rt.view.value;
    if (v == null) throw StateError('기기 이전: 화면 상태 없음(온보딩 전)');
    final String? device = _rt.deviceId;
    if (device == null) throw StateError('기기 이전: 이 기기 id 없음');
    final String run = _commandId(args);
    final OperatorX1Plan? p = plan;
    final SqliteX1PlanStepper s =
        p?.stepper(v, device) ??
        SqliteX1PlanStepper(
          v.db,
          deviceId: device,
          runMode: v.flags.runMode,
          trusted: _rt.trusted,
          clock: _rt.clock,
          watchdog: _rt.watchdogRemote,
        );
    if (id == SafetyActionId.x1PlanStart) {
      if (v.flags.runMode != RunMode.live) {
        return _result(id, run, MigrationStartCodes.liveOnly);
      }
      final ({String? runId, String? code}) r = s.start(
        operatingMode: v.flags.operatingMode,
        decisionId: 'D03-$run',
      );
      return _result(id, run, r.code);
    }
    final String? runId = args['run_id'];
    final PlanStep? step = PlanStep.values
        .where((PlanStep p) => p.wire == args['step'])
        .firstOrNull;
    if (runId == null || runId.trim().isEmpty || step == null) {
      throw ArgumentError.value(args, 'args', 'run_id · step 필요');
    }
    if (id == SafetyActionId.x1PlanAbort) {
      return _result(id, run, s.abort(runId, step));
    }
    if (!_open(step)) return _closed('X1 ${step.wire}');
    if (step.index < PlanStep.backupChecksum.index) {
      return _result(
        id,
        run,
        await s.step(runId, step, operatingMode: v.flags.operatingMode),
      );
    }
    // 🆕 D9f2c — 4~9단계 = 재료가 모일 때만(없음 = 진행기 부름 0 · 쓰기 0).
    final ({String? code})? r = p == null
        ? null
        : await p.step(v, device, runId, step);
    if (r == null) {
      return _closed('X1 ${step.wire}(백업 원격 · 금고 · 은퇴 · TTL 재료 없음)');
    }
    return _result(id, run, r.code);
  }

  Future<SafetyActionResult> _recoveryStep(Map<String, String> args) async {
    const SafetyActionId id = SafetyActionId.x1RecoveryStep;
    final RecoveryStep? step = RecoveryStep.values
        .where((RecoveryStep s) => s.wire == args['step'])
        .firstOrNull;
    // 🆕 D9g3(R364 DG7) — 마지막 비상 회수 판의 RESTORED = 비상 복원(live 0 · 손상 — 🔴 live 를 쥐기 전에 가른다).
    if (step == RecoveryStep.restored) {
      final String? emergencyRun = SqliteX1EmergencyStore(_rt.files.sim)
          .latest()
          ?.runId;
      if (emergencyRun != null && args['run_id'] == emergencyRun) {
        return _restoreInFlight ??= _emergencyRestore(
          args,
          emergencyRun,
        ).whenComplete(() => _restoreInFlight = null);
      }
    }
    final String? device = _rt.deviceId;
    final Database? live = _rt.files.liveIfExists();
    if (device == null || live == null) {
      throw StateError('X1 복구: 이 기기 id · live 원장 없음');
    }
    if (step == null) throw ArgumentError.value(args, 'args', 'step 필요');
    // 🆕 R412(미결 530) — 비상 복원이 끝 행을 남기기 앞에서 꺼졌으면 여기서 잇는다(다음 비상이 막히지 않게 · 이미 있음 = 쓰기 0).
    SqliteX1EmergencyStore(_rt.files.sim)
        .settleRestored(live, deviceId: device);
    final String run = _commandId(args);
    final SqliteRecoveryGate gate = SqliteRecoveryGate(
      live,
      deviceId: device,
      trusted: _rt.trusted,
      clock: _rt.clock,
      kr: _rt.calendars.kr,
    );
    final MigrationObservationConfig? obs =
        _rt.operations?.migrationObservation;
    switch (step) {
      case RecoveryStep.restored:
        return _closed('X1 ${step.wire}(백업 바이트 D9)');
      case RecoveryStep.gapRebuilt:
        // 🆕 R407(미결 375 ⓐ) — 증권사 체결을 받아 다시 센다(겹쳐 누름 = 같은 Future · 던짐 = 끝 0 · 다시 누른다).
        final Future<GapRebuildReport> Function(Database live)? rebuild =
            _rt.gapRebuild;
        if (rebuild == null) return _closed('X1 ${step.wire}(증권사 체결 연결 없음)');
        return _gapInFlight ??= _gapRebuild(
          rebuild,
          live,
          run,
        ).whenComplete(() => _gapInFlight = null);
      case RecoveryStep.goldenSelfTest:
        if (_rt.golden == null) return _closed('X1 골든(실행기 없음)');
        final ({bool? passed, String? rejectCode}) g = await gate
            .runGoldenSelfTest(_OperatorGoldenSelfTest(_rt, live));
        return _result(
          id,
          run,
          g.rejectCode ??
              (g.passed == false ? MigrationGateCodes.goldenFailed : null),
        );
      case RecoveryStep.checklistConfirmed:
        if (obs == null) return _closed('X1 확인 목록(운영 설정 없음)');
        return _result(
          id,
          run,
          gate.confirmChecklist(decisionId: 'X1CL-$run', config: obs),
        );
      case RecoveryStep.biometricConfirmed:
        if (obs == null) return _closed('X1 생체(운영 설정 없음)');
        final BiometricAsk? sign = _rt.biometricSign;
        if (sign == null) {
          return _result(id, run, SettingsResultCodes.biometricUnavailable);
        }
        // 🆕 미결 243 ⓑ(R276) — 대화상자 = «이 폰에서 운영 이어받기» · 판정 = 결과뿐.
        final BiometricOutcome o = await sign(BiometricPurpose.x1Migration);
        if (o == BiometricOutcome.unavailable) {
          return _result(id, run, SettingsResultCodes.biometricUnavailable);
        }
        if (o != BiometricOutcome.ok) {
          throw StateError('X1 생체: 사람이 취소했다(쓰기 0)');
        }
        return _result(
          id,
          run,
          gate.confirmBiometric(decisionId: 'X1BIO-$run', config: obs),
        );
    }
  }

  // 🆕 R407 — 갭 재구성 한 번(거부 코드 · 첫 어긋남 글자 · 끝 = 접수).
  Future<SafetyActionResult> _gapRebuild(
    Future<GapRebuildReport> Function(Database live) rebuild,
    Database live,
    String run,
  ) async {
    final GapRebuildReport g = await rebuild(live);
    return _result(
      SafetyActionId.x1RecoveryStep,
      run,
      g.rejectCode ??
          g.violations.values
              .expand((List<GapViolation> v) => v)
              .firstOrNull
              ?.kind
              .wire,
    );
  }

  /// 🆕 D9g3(R364 DG7 · DG8 · DG9 · DG10) — 비상 복원 한 번(겹쳐 누름 = 같은 Future).
  ///
  /// 차례 = 문(닫힘 = 읽기 · 쓰기 · 망 0) → 이 폰 live(멀쩡 = `X1_LIVE_EXISTS` · 손상 아닌 거부 = `X1_LIVE_REFUSED` · 🔴 쥔 채 부르지 않음) →
  /// 조립(기기 id · 펜싱 설정 없음 = 막힘 오류) → 430 금고 확인(망 0) → 원격 연결(없음 = 막힘 오류) → 복원기 · 결과 글자 = 엔진 ·
  /// 접수 = 런타임 알림 한 번(엔진 깨어남 · 화면 다시 읽기).
  Future<SafetyActionResult> _emergencyRestore(
    Map<String, String> args,
    String emergencyRun,
  ) async {
    const SafetyActionId id = SafetyActionId.x1RecoveryStep;
    final String run = _commandId(args);
    if (!_restoreOpen) {
      return _result(id, run, X1EmergencyRestoreCodes.closed);
    }
    LedgerOpenRefused? refused;
    try {
      if (_rt.files.liveIfExists() != null) {
        return _result(id, run, X1RestoreResultCodes.liveExists);
      }
    } on LedgerOpenRefused catch (e) {
      refused = e;
    }
    if (refused != null && !_damagedLive(refused)) {
      return _result(id, run, X1EmergencyRestoreCodes.liveRefused);
    }
    final String? device = _rt.deviceId;
    final FencingConfig? fencing = _rt.operations?.fencing;
    if (device == null || fencing == null) {
      return _closed('X1 비상 복원(기기 id · 펜싱 설정 없음)');
    }
    final Set<ReissueItem> stale = await x1StaleReissues(_rt, emergencyRun);
    if (stale.isNotEmpty) {
      // 🆕 R377 — 화면이 그 항목을 곧바로 다시 연다(막힌 까닭 = 행에 보인다).
      x1PutStaleReissues(_rt, stale);
      return _result(id, run, X1EmergencyRestoreCodes.reissueNotInVault);
    }
    final String dir = _rt.files.directory;
    final Directory inbox = Directory('$dir/$kX1EmergencyInboxDir');
    final Directory scratch = Directory('$dir/$kX1EmergencyScratchDir');
    final Object? cause = refused?.cause;
    final http.Client client = _restoreHttp();
    final X1EmergencyRestoreResult r;
    try {
      final ArchiveRemote? remote = await _restoreRemote(client);
      if (remote == null) {
        throw UnsupportedError(
          'X1 비상 복원(이 폰에 GitHub 저장소 연결 없음 — 미결 307): 이 앱에서 아직 열리지 않았다',
        );
      }
      r = await _restore(
        SqliteX1EmergencyRestorer(
          deviceId: device,
          ledgerDir: dir,
          sim: _rt.files.sim,
          inbox: inbox,
          scratch: scratch,
          trusted: _rt.trusted,
          clock: _rt.clock,
          remote: remote,
          fencing: fencing,
          open: _restoreOpen,
        ),
        _rt.view.value?.flags.operatingMode ?? OperatingMode.autoTrade,
        cause is LedgerOpenRefusal ? cause : null,
      );
    } finally {
      client.close();
      _wipe(inbox);
      _wipe(scratch);
    }
    if (r.code == null) _rt.x1EmergencyRestored.value++;
    return _result(id, r.runId ?? run, r.code);
  }

  static void _wipe(Directory d) {
    if (d.existsSync()) d.deleteSync(recursive: true);
  }
}
