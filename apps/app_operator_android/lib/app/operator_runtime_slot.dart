// 실행 묶음의 자리 — 프로세스에 하나(설계 13 §8 R375 · 01 §8 미결 294 ⓒ).
//
// 🔴 첫 열기(`main()`)가 실패해도 프로세스는 산다(FGS) — 깨어날 때마다 이 자리로 다시 연다. 여는 길 하나 = [OperatorRuntimeSlot.ensure]:
//    열려 있으면 그대로 · 아니면 한 번 연다(겹친 부름 = 같은 열기) → 원장 연결은 프로세스에 하나다.
// 🔴 붙이기(화면 · push · 플랫폼 창구)는 열렸을 때 한 번씩([OperatorRuntimeSlot.whenOpen]) — 처음 열렸든 뒤에 열렸든 같은 코드다.

import '../engine/ledger_files.dart' show LedgerOpenRefused;
import 'operator_runtime.dart' show OperatorRuntime;

/// 실행 묶음을 여는 함수(운영 = `openOperatorRuntime`) — 못 열면 null · 원장 거부면 그 까닭을 [onRefused] 로.
typedef OperatorRuntimeOpener = Future<OperatorRuntime?> Function({
  void Function(LedgerOpenRefused refused)? onRefused,
});

/// 실행 묶음의 자리.
class OperatorRuntimeSlot {
  /// 만든다 — 열지는 않는다([ensure] 가 연다).
  OperatorRuntimeSlot(OperatorRuntimeOpener this._opener);

  /// 이미 열린 묶음(다시 열 일이 없다).
  OperatorRuntimeSlot.opened(OperatorRuntime this._runtime) : _opener = null;

  final OperatorRuntimeOpener? _opener;
  final List<void Function(OperatorRuntime rt)> _hooks =
      <void Function(OperatorRuntime rt)>[];
  OperatorRuntime? _runtime;
  Future<OperatorRuntime>? _opening;

  /// 열린 묶음(아직 = null).
  OperatorRuntime? get runtime => _runtime;

  /// 열린 묶음 — 아직이면 연다 · 🔴 못 열면 던진다(원장 거부 = [LedgerOpenRefused] · 그 밖 = [StateError]) — 다음 부름이 다시 연다.
  Future<OperatorRuntime> ensure() async =>
      _runtime ??
      await (_opening ??= _open().whenComplete(() => _opening = null));

  /// 열리면 [attach] 를 한 번 부른다(이미 열려 있으면 바로).
  void whenOpen(void Function(OperatorRuntime rt) attach) {
    final OperatorRuntime? rt = _runtime;
    if (rt == null) {
      _hooks.add(attach);
    } else {
      attach(rt);
    }
  }

  Future<OperatorRuntime> _open() async {
    LedgerOpenRefused? refused;
    final OperatorRuntime? rt = await _opener!(
      onRefused: (LedgerOpenRefused r) => refused = r,
    );
    if (rt == null) {
      if (refused case final LedgerOpenRefused r) throw r;
      throw StateError('실행 묶음을 열지 못했다');
    }
    // 🔴 붙이기보다 먼저 — 붙이기가 던져도 원장을 다시 열지 않는다.
    _runtime = rt;
    for (final void Function(OperatorRuntime rt) attach in _hooks) {
      attach(rt);
    }
    _hooks.clear();
    return rt;
  }
}
