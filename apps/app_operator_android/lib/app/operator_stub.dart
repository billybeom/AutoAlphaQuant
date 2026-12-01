// 셸이 없을 때의 빈 화면(E11p3d-1 · R104) — 🆕 미결 275(설계 13 §8 R299) 원장을 열지 못했으면 그 까닭을 한 줄로 말한다.
//
// 🔴 사용자에게 보이는 한국어 문구를 여기서 만들지 않는다(금지 2항) — 타깃 식별용 ASCII + 엔진 글자(`OperationsTexts.rejected` —
//    `S05` 엔진 제어 줄과 같은 문장) + 엔진 거부 코드(FGS 알림과 같은 것)뿐.
// 🔴 경로 · SQL · 값 0 — 거부의 본문([LedgerOpenRefused.cause])을 읽지 않는다. 버튼 · 링크 0 — 여는 길 · 지우는 길을 만들지 않는다.

import 'package:core_engine/core_engine.dart' show OperationsTexts;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../engine/fgs_status_source.dart' show kLedgerRefusedCodes;
import '../engine/ledger_files.dart' show LedgerOpenRefused;

/// 빈 화면.
class OperatorStub extends StatelessWidget {
  /// 만든다.
  const OperatorStub({super.key, this.ledgerRefused = false});

  /// 원장을 열지 못했나.
  final bool ledgerRefused;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text('AutoAlphaQuant / operator'),
            if (ledgerRefused) ...<Widget>[
              const SizedBox(height: 16),
              Text(
                OperationsTexts.rejected(kLedgerRefusedCodes),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// 실행 묶음이 없을 때의 빈 화면(Android 가 아님 · 폴더를 못 얻음 · 원장을 열지 못함 — 엔진은 깨어날 때 다시 시도한다) —
/// [refusal] 이 바뀌면 다시 그린다(다음 깨어남이 원장을 열면 까닭을 걷는다).
class OperatorStubOf extends StatelessWidget {
  /// 만든다.
  const OperatorStubOf({super.key, this.refusal});

  /// 원장을 열지 못했나(없음 = 늘 열렸다고 본다).
  final ValueListenable<LedgerOpenRefused?>? refusal;

  @override
  Widget build(BuildContext context) {
    final ValueListenable<LedgerOpenRefused?>? refusal = this.refusal;
    if (refusal == null) return const OperatorStub();
    return ValueListenableBuilder<LedgerOpenRefused?>(
      valueListenable: refusal,
      builder: (BuildContext _, LedgerOpenRefused? refused, Widget? _) =>
          OperatorStub(ledgerRefused: refused != null),
    );
  }
}
