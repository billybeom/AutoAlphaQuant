// 셸이 없을 때의 빈 화면(E11p3d-1 · R104) — 🆕 미결 275(설계 13 §8 R299) 원장을 열지 못했으면 그 까닭을 말한다.
//
// 🔴 사용자에게 보이는 한국어 문구를 여기서 만들지 않는다(금지 2항) — 타깃 식별용 ASCII + 🆕 R314 계약 글자(`LedgerOpenRefusalText` —
//    제목 · «앱 데이터를 지우지 마세요» · 종류별 할 일 · 까닭 코드)뿐.
// 🔴 경로 · SQL · 값 0 — 거부의 본문([LedgerOpenRefused.cause])의 글을 읽지 않는다. 버튼 · 링크 0 — 여는 길 · 지우는 길을 만들지 않는다 ·
//    🆕 R367(미결 439) 하나뿐인 예외 = 할 일 아래 비상 링크([OperatorStub.onEmergency] — 그리는 조건 = 앱 루트 `x1EmergencyLinkShown` ·
//    글자 = 계약 `LedgerOpenRefusalText.x1EmergencyLink` · 문이 닫힌 지금 = 그리지 않는다).
// 🔴 «앱 데이터를 지우지 마세요»가 할 일보다 앞이다 — 장부가 정본이라 지우면 돌이킬 수 없다(R299 LR1).

import 'package:domain_contracts/domain_contracts.dart'
    show LedgerOpenRefusalText;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../engine/ledger_files.dart' show LedgerOpenRefused;

/// 빈 화면.
class OperatorStub extends StatelessWidget {
  /// 만든다.
  const OperatorStub({super.key, this.refused, this.onEmergency});

  /// 원장을 열지 못한 까닭(열렸으면 null).
  final LedgerOpenRefused? refused;

  /// 🆕 R367 — 비상 화면 열기(없음 = 링크 0).
  final VoidCallback? onEmergency;

  @override
  Widget build(BuildContext context) {
    final LedgerOpenRefused? refused = this.refused;
    return Scaffold(
      // AppBar 가 없는 화면 — 위 상태 바 · 아래 내비게이션 바 둘 다 피한다(Android 15+ edge-to-edge).
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text('AutoAlphaQuant / operator'),
                if (refused != null) ...<Widget>[
                  for (final String line in <String>[
                    LedgerOpenRefusalText.title,
                    LedgerOpenRefusalText.keepData,
                    refused.guide.todo,
                  ])
                    _line(line),
                  if (onEmergency != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: TextButton(
                        key: const Key('stub-x1-emergency'),
                        onPressed: onEmergency,
                        child: const Text(
                          LedgerOpenRefusalText.x1EmergencyLink,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  _line(refused.code),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget _line(String line) => Padding(
  padding: const EdgeInsets.only(top: 16),
  child: Text(line, textAlign: TextAlign.center),
);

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
          OperatorStub(refused: refused),
    );
  }
}
