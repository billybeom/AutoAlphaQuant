// 🆕 D9f2b2b — X1 새 폰 받기 스캔 칸 — 슬롯 `X1_TICKET_QR_SCAN` 에 조립 앱이 끼운다(설계 13 §8 R349 · 01 §8 미결 374 ⓒ · 307 ·
// 플랫폼 몫 = 생체 서명 칸 `BiometricSignField` 선례 · 계약 0줄).
//
// 🔴 연결 판정 중 = 진행 표시 · 연결 없음 = 안내 한 줄 + o_08 칸(`GithubArchiveConnectField` 그대로 — 붙여넣기만 · 캡처 막기) +
//    «연결 확인» + 결과 한 줄 · 통과 = 다시 판정 → 연결 있음 = «넘김 QR 읽기» + 결과 한 줄 · 글자 = 엔진 · 🔴 읽은 QR 글자 = 화면 0.
// 🔴 받기 접수 = 화면이 live 를 다시 찾아 복구 화면으로 바뀌고 이 칸은 사라진다(슬롯 = 받기 준비만).
// 🔴 누르는 동안 버튼 잠금(겹쳐 누름 0) · 동작은 던지지 않는다(`OperatorX1ReceiveScan` · 그래도 던지면 «끝나지 않음»).

import 'package:core_engine/core_engine.dart' show X1ScreenTexts;
import 'package:domain_contracts/domain_contracts.dart' show UiLevel;
import 'package:flutter/material.dart';

import '../app/operator_x1_scan.dart' show OperatorX1ReceiveScan, X1ScanOutcome;
import '../app/secure_screen.dart' show SecureScreen;
import '../secret/github_archive_connect_field.dart'
    show GithubArchiveConnectField;
import '../secret/secret_handoff.dart' show ClipboardJanitor, SecretHandoff;

/// 받기 스캔 칸.
class X1ReceiveScanField extends StatefulWidget {
  /// 만든다.
  const X1ReceiveScanField({
    super.key,
    required this.scan,
    required this.handoff,
    required this.janitor,
    required this.secure,
  });

  /// 칸 동작.
  final OperatorX1ReceiveScan scan;

  /// o_08 칸 값 넘김.
  final SecretHandoff handoff;

  /// 클립보드 정리.
  final ClipboardJanitor janitor;

  /// 캡처 막기.
  final SecureScreen secure;

  @override
  State<X1ReceiveScanField> createState() => _X1ReceiveScanFieldState();
}

class _X1ReceiveScanFieldState extends State<X1ReceiveScanField> {
  bool? _connected;
  bool _busy = false;
  X1ScanOutcome? _result;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<bool> _connectedNow() async {
    try {
      return await widget.scan.connected();
    } on Object {
      return false;
    }
  }

  Future<void> _check() async {
    final bool c = await _connectedNow();
    if (!mounted) return;
    setState(() => _connected = c);
  }

  Future<void> _run(
    Future<X1ScanOutcome> Function() action, {
    bool recheck = false,
  }) async {
    setState(() => _busy = true);
    X1ScanOutcome r;
    try {
      r = await action();
    } on Object {
      r = (level: UiLevel.blocked, text: X1ScreenTexts.receiveUnfinished);
    }
    bool? c = _connected;
    if (recheck && r.level == UiLevel.ok) c = await _connectedNow();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = r;
      _connected = c;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool? c = _connected;
    if (c == null) {
      return const Center(
        child: CircularProgressIndicator(key: Key('x1-scan-checking')),
      );
    }
    final Future<X1ScanOutcome> Function()? connect = widget.scan.connect;
    final X1ScanOutcome? r = _result;
    return Column(
      key: const Key('x1-scan'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (!c) ...<Widget>[
          const Text(
            X1ScreenTexts.receiveGithubFirst,
            key: Key('x1-scan-github-guide'),
          ),
          if (connect != null) ...<Widget>[
            GithubArchiveConnectField(
              key: const Key('x1-scan-github-field'),
              handoff: widget.handoff,
              janitor: widget.janitor,
              secure: widget.secure,
            ),
            FilledButton(
              key: const Key('x1-scan-github-connect'),
              onPressed: _busy ? null : () => _run(connect, recheck: true),
              child: const Text(X1ScreenTexts.receiveGithubConnectButton),
            ),
          ],
        ] else
          FilledButton(
            key: const Key('x1-scan-read'),
            onPressed: _busy ? null : () => _run(widget.scan.scanAndReceive),
            child: const Text(X1ScreenTexts.scanButton),
          ),
        if (r != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(r.text, key: const Key('x1-scan-result')),
          ),
      ],
    );
  }
}
