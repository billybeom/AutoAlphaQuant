// X1-3 재발급 칸 — 슬롯 `SECRET_X1_REISSUE` 에 조립 앱이 끼운다(E16t3c · 설계 13 §8 R244 · 01 §42 K274 · 06 X1-3 ·
// 🆕 R367 01 §8 미결 439 — 값 = 확인을 통과한 뒤 이 폰 금고에 넣고, 기록 = 금고 값의 지문).
//
// 🔴 엔진은 남은 시크릿 항목 가운데 한 행에만 이 자리를 준다(같은 슬롯 이름) · 기록 버튼 = 그 행의 `recordAction`(화면 것).
// 🔴 새 값이 아직 금고에 없음 = 안내 한 줄 + 그 서비스의 칸([field] — 온보딩 · 설정과 같은 칸 · 붙여넣기만 · 캡처 막기) + «확인하고 저장» +
//    결과 한 줄 · 새 값이 금고에 있음 = «기록할 차례» 한 줄(칸 0) · 글자 = 엔진 · 🔴 값 = 화면 0.
// 🔴 누르는 동안 버튼 잠금(겹쳐 누름 0) · 동작이 던지면 «확인을 끝내지 못했습니다»(저장은 통과 뒤에만).

import 'package:core_engine/core_engine.dart' show ReissueItem, X1ScreenTexts;
import 'package:domain_contracts/domain_contracts.dart' show UiLevel;
import 'package:flutter/material.dart';

import '../app/operator_x1_scan.dart' show X1ScanOutcome;

/// 재발급 칸.
class X1ReissueField extends StatefulWidget {
  /// 만든다 — 🔴 [item] 이 바뀌면 부르는 쪽이 새 칸을 세운다(`ValueKey(item)`).
  const X1ReissueField({
    super.key,
    required this.item,
    required this.held,
    required this.save,
    required this.field,
  });

  /// 지금 차례.
  final ReissueItem item;

  /// 새 값이 이미 금고에 있나.
  final Future<bool> Function(ReissueItem item) held;

  /// 확인하고 저장.
  final Future<X1ScanOutcome> Function(ReissueItem item) save;

  /// 그 서비스의 붙여넣기 칸.
  final Widget field;

  @override
  State<X1ReissueField> createState() => _X1ReissueFieldState();
}

class _X1ReissueFieldState extends State<X1ReissueField> {
  bool _held = false;
  bool _busy = false;
  X1ScanOutcome? _result;

  @override
  void initState() {
    super.initState();
    _check();
  }

  // 금고 못 읽음 = 칸을 그대로 둔다(«있다»고 지어내지 않는다 — 저장 · 기록이 같은 오류를 낸다).
  Future<bool> _heldNow() async {
    try {
      return await widget.held(widget.item);
    } on Object {
      return false;
    }
  }

  Future<void> _check() async {
    final bool h = await _heldNow();
    if (mounted) setState(() => _held = h);
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    X1ScanOutcome r;
    try {
      r = await widget.save(widget.item);
    } on Object {
      r = (level: UiLevel.blocked, text: X1ScreenTexts.reissueUnfinished);
    }
    final bool h = await _heldNow();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = r;
      _held = h;
    });
  }

  @override
  Widget build(BuildContext context) {
    final X1ScanOutcome? r = _result;
    return Column(
      key: const Key('x1-reissue'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (_held)
          const Text(X1ScreenTexts.reissueStored, key: Key('x1-reissue-stored'))
        else ...<Widget>[
          Text(
            X1ScreenTexts.reissueStoreGuide(widget.item),
            key: const Key('x1-reissue-guide'),
          ),
          widget.field,
          FilledButton(
            key: const Key('x1-reissue-save'),
            onPressed: _busy ? null : _save,
            child: const Text(X1ScreenTexts.reissueStoreButton),
          ),
        ],
        if (r != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(r.text, key: const Key('x1-reissue-result')),
          ),
      ],
    );
  }
}
