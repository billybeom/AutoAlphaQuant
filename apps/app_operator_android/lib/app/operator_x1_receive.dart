// 🆕 D9f2a — X1 계획 이전 새 폰 받기 운영 앱 몫(설계 13 §8 R344 · 01 §8 미결 374 ⓒ · 228 ⓒ).
//
// 🔴 몸통 = data_sync `SqliteX1PlanReceiver`(D9f1 · R341 — 클레임 앞에서 다 확인 → 논스 클레임 → 놓기 → 복구 저널 시작). 앱은 잇기만:
//    원장 폴더 = 엔진 원장 폴더(`LedgerFiles.directory` — 받은 live 를 엔진이 그 자리에서 연다) · 받기 자리 · 검증 사본 = 그 아래 두 폴더
//    (끝나면 비운다 — 다시 하면 다시 받는다) · 포트 = 조립(`operatorX1ReceivePorts` — 리스 RPC = 첫 클레임과 같은 것 · 원격 = o_08 저장소
//    이름 파일 + 금고 토큰 · 둘 중 하나라도 없으면 null).
// 🔴 포트 없음(GitHub 저장소 연결 전) = 오류(막힘 · 지어내지 않는다) — 새 폰 GitHub 입구 = 미결 307(D9f2b 스캔 칸과 함께).
// 🔴 결과 글자 = 엔진 `x1ActionResultOf`(id = `x1RecoveryStep` — 복원 단계) · 접수 = 받은 뒤 [received] 가 한 번 오른다(화면 다시 읽기).
// 🔴 겹쳐 누름 = 같은 Future(받기는 한 번에 하나).
// 🔵 스캔 칸(카메라) · 받기 준비 화면을 여는 일 = D9f2b — 그 전까지 이 객체를 부르는 화면 길은 없다(`planReceiveScanSlot` 꺼짐).

import 'dart:async';
import 'dart:io';

import 'package:core_engine/core_engine.dart'
    show SecretVault, TrustedClock, x1ActionResultOf;
import 'package:data_sync/data_sync.dart'
    show
        GithubArchiveRemote,
        GithubArchiveRepoFile,
        SqliteX1PlanReceiver,
        SupabaseLeaseRpc,
        X1PlanReceivePorts,
        X1PlanReceiveResult;
import 'package:domain_contracts/domain_contracts.dart'
    show Clock, OperatingMode, SafetyActionId, SafetyActionResult;
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:http/http.dart' as http;

/// 받은 원격 지점을 내려받는 자리(원장 폴더 아래).
const String kX1ReceiveInboxDir = 'x1_receive_inbox';

/// 받은 지점 검증 사본 자리(원장 폴더 아래 · 끝나면 비운다).
const String kX1ReceiveScratchDir = 'x1_receive_scratch';

/// 거부 · 접수 결과의 실행 id(복구 run 이 아직 없을 때).
const String kX1ReceiveActionRun = 'x1-receive';

/// 받기 포트 원천(null = 이 폰에 아직 원격 저장소 연결이 없다).
typedef X1ReceivePortsOf = Future<X1PlanReceivePorts?> Function();

/// 받기 몸통(운영 = [SqliteX1PlanReceiver.receive] · 시험 = 성공 · 실패를 갈아 끼운다 — 몸통 시험 = data_sync).
typedef X1ReceiveBody = Future<X1PlanReceiveResult> Function(
  SqliteX1PlanReceiver receiver,
  String payload,
  OperatingMode operatingMode,
);

Future<X1PlanReceiveResult> _receiveBody(
  SqliteX1PlanReceiver receiver,
  String payload,
  OperatingMode operatingMode,
) => receiver.receive(payload, operatingMode: operatingMode);

/// 조립 — 리스 RPC([rpc] · 첫 클레임과 같은 것) + 원격(o_08 저장소 이름 파일 [repo] · 금고 [vault] 토큰) · 이름 · 토큰 하나라도 없으면 null.
X1ReceivePortsOf operatorX1ReceivePorts({
  required SupabaseLeaseRpc rpc,
  required GithubArchiveRepoFile repo,
  required SecretVault vault,
  required http.Client Function() http,
}) => () async {
  final String? name = await repo.read();
  if (name == null) return null;
  final String? token = await vault.read(GithubArchiveRemote.tokenId);
  if (token == null || token.trim().isEmpty) return null;
  return X1PlanReceivePorts.supabase(
    rpc,
    remote: GithubArchiveRemote(http(), vault, repo: name),
  );
};

/// X1 계획 이전 새 폰 받기(운영 앱).
class OperatorX1PlanReceive {
  /// 만든다 — [ledgerDir] = 엔진 원장 폴더 · [ports] = 받을 때마다 다시 읽는다(연결이 뒤에 생길 수 있다) · [body] = 시험만(갈아 끼운 몸통).
  OperatorX1PlanReceive({
    required this.deviceId,
    required this.ledgerDir,
    required this._trusted,
    required this._clock,
    required this._ports,
    this._body = _receiveBody,
  });

  /// 이 기기 id.
  final String deviceId;

  /// 엔진 원장 폴더.
  final String ledgerDir;

  final TrustedClock _trusted;
  final Clock _clock;
  final X1ReceivePortsOf _ports;
  final X1ReceiveBody _body;
  Future<SafetyActionResult>? _inFlight;

  /// 받기가 접수될 때마다 하나 오른다(화면이 live 원장을 다시 찾는 신호).
  final ValueNotifier<int> received = ValueNotifier<int>(0);

  /// 받기 자리.
  Directory get inbox => Directory('$ledgerDir/$kX1ReceiveInboxDir');

  /// 검증 사본 자리.
  Directory get scratch => Directory('$ledgerDir/$kX1ReceiveScratchDir');

  /// 🔴 QR 글자 [payload] 로 받는다 — [operatingMode] = 이 폰 화면 상태의 운영 모드(없으면 자동 매매 — 복구 화면과 같은 관례) ·
  /// 결과 글자 = 엔진 · 포트 없음 = [UnsupportedError](막힘).
  Future<SafetyActionResult> receive(
    String payload, {
    required OperatingMode operatingMode,
  }) => _inFlight ??= _receive(
    payload,
    operatingMode,
  ).whenComplete(() => _inFlight = null);

  Future<SafetyActionResult> _receive(
    String payload,
    OperatingMode operatingMode,
  ) async {
    final X1PlanReceivePorts? ports = await _ports();
    if (ports == null) {
      throw UnsupportedError(
        'X1 받기(이 폰에 GitHub 저장소 연결 없음 — 미결 307): 이 앱에서 아직 열리지 않았다',
      );
    }
    final X1PlanReceiveResult r;
    try {
      r = await _body(
        SqliteX1PlanReceiver(
          deviceId: deviceId,
          ledgerDir: ledgerDir,
          inbox: inbox,
          scratch: scratch,
          trusted: _trusted,
          clock: _clock,
          ports: ports,
        ),
        payload,
        operatingMode,
      );
    } finally {
      _wipe(inbox);
      _wipe(scratch);
    }
    if (r.code == null) received.value++;
    return x1ActionResultOf(
      id: SafetyActionId.x1RecoveryStep,
      actionRunId: r.runId ?? kX1ReceiveActionRun,
      code: r.code,
    );
  }

  static void _wipe(Directory d) {
    if (d.existsSync()) d.deleteSync(recursive: true);
  }

  @override
  String toString() => 'OperatorX1PlanReceive($deviceId)';
}
