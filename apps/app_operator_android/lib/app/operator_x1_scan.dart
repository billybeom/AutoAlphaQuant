// 🆕 D9f2b2b — X1 새 폰 받기 스캔 칸의 동작(설계 13 §8 R349 · 01 §8 미결 374 ⓒ · 307).
//
// 🔴 차례 = 이 폰에 GitHub 저장소 연결이 있나(o_08 이름 파일 + 금고 토큰 — 받기 포트와 같은 판정 · 망 0) → 없으면 307 입구(o_08 과
//    같은 연결 확인 — 비공개 · 커밋 있음 · 빈 커밋 1회 → 같은 파일 · 금고에 저장 → 칸 비움 · 🔴 온보딩 진척 기록 0 — 받은 원장이 옛 폰
//    o_08 기록을 가져온다) → 있으면 넘김 QR 읽기 → 읽은 글자 = 곧바로 받기(`OperatorX1PlanReceive.receive` · 운영 모드 = 화면 상태 ·
//    없으면 자동 매매 — 복구 화면과 같은 관례) → 결과 글자 = 엔진.
// 🔴 읽은 글자(넘김 티켓 · 논스) = 이 호출 안에서만(화면 · 결과 · 로그 · `toString` 0).
// 🔴 오류 = 막힘 글자(엔진 `X1ScreenTexts`) · 던지지 않는다: 표식 못 씀([X1ReceiveMarkerError] — 클레임 0) · 저장소 연결 없음
//    ([UnsupportedError] — 포트 0) · 그 밖 = 끝나지 않음(클레임 뒤일 수 있다 — 같은 QR = 서버 «같은 기기» 갈래로 이어진다 · R341).
// 🔴 빈 커밋은 받기의 «같음만»(원격 파일 내용 대조)을 바꾸지 않는다 — 머리만 한 칸 오른다.

import 'package:core_engine/core_engine.dart' show SecretVault, X1ScreenTexts;
import 'package:data_sync/data_sync.dart'
    show
        GithubArchiveErrorKind,
        GithubArchiveOnboarding,
        GithubArchiveOnboardingOutcome,
        GithubArchiveRepoFile,
        githubArchiveFailureOutcome,
        storeGithubArchiveConnection;
import 'package:domain_contracts/domain_contracts.dart'
    show OperatingMode, SafetyActionResult, UiLevel;

import '../platform/android_ops.dart' show QrScanResult, QrScanStatus;
import '../secret/secret_handoff.dart' show SecretHandoff;
import 'operator_runtime.dart' show OperatorRuntime;
import 'operator_settings_actions.dart' show CredentialVerifyText;
import 'operator_x1_receive.dart'
    show
        OperatorX1PlanReceive,
        X1ReceiveMarkerError,
        operatorX1ReceiveConnected;

/// 칸 한 동작의 결과(단계 · 글자 — 🔴 읽은 QR 글자 0).
typedef X1ScanOutcome = ({UiLevel level, String text});

/// 🔴 307 — 새 폰 GitHub 저장소 연결 확인(o_08 과 같은 흐름 · 통과 = 저장 → 칸 비움 · 진척 기록 0) · 던지지 않는다.
Future<X1ScanOutcome> operatorX1ReceiveConnect({
  required GithubArchiveOnboarding gh,
  required GithubArchiveRepoFile repoFile,
  required SecretVault vault,
  required SecretHandoff secrets,
}) async {
  final ({String? repo, String? token})? draft = secrets.githubArchiveDraft();
  GithubArchiveOnboardingOutcome o;
  try {
    o = await gh.connect(repo: draft?.repo, token: draft?.token);
  } on Object {
    // 연결 흐름이 오류를 종류로 바꾸지 못했다(전송) — 바뀐 것 0 · 다시.
    o = githubArchiveFailureOutcome(GithubArchiveErrorKind.network);
  }
  if (o.level != UiLevel.ok) return (level: o.level, text: o.headline);
  try {
    await storeGithubArchiveConnection(
      vault,
      repoFile,
      repo: draft!.repo!,
      token: draft.token!,
    );
  } on Object {
    return (level: UiLevel.blocked, text: CredentialVerifyText.saveFailed);
  }
  secrets.clearGithubArchiveAfterSave();
  return (level: o.level, text: o.headline);
}

/// 조립 — 받기 흐름 · 플랫폼 스캐너 하나라도 없으면 null(칸 부재 — 받기 준비 화면도 켜지 않는다) · 연결 판정 = 런타임 이름 파일 + 금고
/// (하나라도 없으면 «연결 없음») · 307 입구 = 연결 확인 원천(o_08 흐름 · 이름 파일 · 금고) 셋 다 있을 때만.
OperatorX1ReceiveScan? operatorX1ReceiveScanOf(OperatorRuntime rt) {
  final OperatorX1PlanReceive? receive = rt.x1PlanReceive;
  final Future<QrScanResult> Function()? scan = rt.qrScan;
  if (receive == null || scan == null) return null;
  final GithubArchiveRepoFile? repo = rt.githubArchiveRepo;
  final SecretVault? vault = rt.vault;
  final GithubArchiveOnboarding? gh = rt.githubArchiveOnboarding;
  return OperatorX1ReceiveScan(
    receive: receive,
    scan: scan,
    operatingMode: () =>
        rt.view.value?.flags.operatingMode ?? OperatingMode.autoTrade,
    connected: repo == null || vault == null
        ? () async => false
        : () => operatorX1ReceiveConnected(repo: repo, vault: vault),
    connect: repo == null || vault == null || gh == null
        ? null
        : () => operatorX1ReceiveConnect(
            gh: gh,
            repoFile: repo,
            vault: vault,
            secrets: rt.secrets,
          ),
  );
}

/// X1 새 폰 받기 스캔 칸 동작.
class OperatorX1ReceiveScan {
  /// 만든다 — [connect] null = 이 폰에 연결 확인 원천이 없다(307 입구 0 · 연결 없음 = 막힘 글자).
  OperatorX1ReceiveScan({
    required this.receive,
    required this.scan,
    required this.operatingMode,
    required this.connected,
    this.connect,
  });

  /// 받기 흐름.
  final OperatorX1PlanReceive receive;

  /// 넘김 QR 읽기(플랫폼).
  final Future<QrScanResult> Function() scan;

  /// 이어받을 운영 모드(화면 상태 · 없으면 자동 매매).
  final OperatingMode Function() operatingMode;

  /// 이 폰에 받기 원격 연결이 있나.
  final Future<bool> Function() connected;

  /// 307 연결 확인(없음 = 입구 0).
  final Future<X1ScanOutcome> Function()? connect;

  /// 🔴 읽고 곧바로 받는다 — 결과 = 엔진 글자 · 던지지 않는다.
  Future<X1ScanOutcome> scanAndReceive() async {
    QrScanResult s;
    try {
      s = await scan();
    } on Object {
      s = const QrScanResult(QrScanStatus.unavailable);
    }
    switch (s.status) {
      case QrScanStatus.canceled:
        return (level: UiLevel.info, text: X1ScreenTexts.scanCanceled);
      case QrScanStatus.unavailable:
        return (level: UiLevel.blocked, text: X1ScreenTexts.scanUnavailable);
      case QrScanStatus.ok:
        break;
    }
    try {
      final SafetyActionResult r = await receive.receive(
        s.text ?? '',
        operatingMode: operatingMode(),
      );
      return (level: r.level, text: r.headline);
    } on X1ReceiveMarkerError {
      return (level: UiLevel.blocked, text: X1ScreenTexts.receiveMarkerFailed);
    } on UnsupportedError {
      return (level: UiLevel.blocked, text: X1ScreenTexts.receiveNoGithub);
    } on Object {
      return (level: UiLevel.blocked, text: X1ScreenTexts.receiveUnfinished);
    }
  }

  @override
  String toString() => 'OperatorX1ReceiveScan(${receive.deviceId})';
}
