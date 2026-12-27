// 🆕 R441(미결 603) — 확정 앞에 위저드 화면을 여는 시험 도우미 — 사람이 계좌별 예수금을 보고 «확정하기»를 누르는 것과 같은 차례.

import 'package:app_operator_android/app/operator_handover.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:core_engine/core_engine.dart' show handoverWizardOffersCommit;
import 'package:domain_contracts/domain_contracts.dart' show HandoverWizardVm;

/// 화면을 열고 계좌별 예수금을 다 읽을 때까지 기다린다(확정할 수 없는 화면 = 첫 화면 그대로).
Future<HandoverWizardVm> openHandoverScreen(
  OperatorRuntime rt,
  OperatorHandover handover, {
  void Function(HandoverWizardVm vm)? onVm,
}) => OperatorHandoverRepository(rt, handover, canAct: true)
    .watchWizard()
    .map((HandoverWizardVm vm) {
      onVm?.call(vm);
      return vm;
    })
    .firstWhere(
      (HandoverWizardVm vm) =>
          vm.reasonCode != null ||
          vm.doneLabel != null ||
          handoverWizardOffersCommit(vm),
    )
    .timeout(const Duration(seconds: 20));
