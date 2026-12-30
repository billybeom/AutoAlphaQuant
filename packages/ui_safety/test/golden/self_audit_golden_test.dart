// test/golden/self_audit_golden_test.dart — M5-13 잔고 점검 해결 골든(이름 2 × 밝음 · 어둠 = 4장).
//
// 🔴 최초 베이스라인만 이 파일 하나로 찍는다:
//      flutter test --update-goldens test/golden/self_audit_golden_test.dart
// 🔴 렌더 입력 = 계약 픽스처(`m5/self_audit_resolve_*`) — 값을 고치지 않는다.
// 🔴 프레임이 지키는 것: 글자 = VM 그대로 · 손으로 푸는 단추 0 · 확인 대화 0.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_safety/ui_safety.dart';

import 'golden_support.dart';

class _Repo implements SelfAuditResolveRepository {
  const _Repo(this.vm);

  final SelfAuditResolveVm vm;

  @override
  Stream<SelfAuditResolveVm> watchResolve() =>
      Stream<SelfAuditResolveVm>.value(vm);
}

void main() {
  for (final Brightness b in Brightness.values) {
    for (final String f in <String>['open', 'held_blocked']) {
      testWidgets('M5-13 $f · ${brightnessSuffix(b)}', (WidgetTester t) async {
        await pumpForGolden(
          t,
          ProviderScope(
            overrides: <Override>[
              safetySelfAuditResolveRepositoryProvider.overrideWithValue(
                _Repo(
                  singleFixture(
                    'm5/self_audit_resolve_$f.json',
                    SelfAuditResolveVm.fromJson,
                  ),
                ),
              ),
              safetyActionsProvider.overrideWithValue(
                UnimplementedSafetyActions(),
              ),
            ],
            child: const SelfAuditResolveScreen(),
          ),
          brightness: b,
          logicalSize: const Size(390, 1200),
        );
        await t.pump();
        expect(find.byType(Dialog), findsNothing);
        expect(t.takeException(), isNull);
        await expectGolden('m513_self_audit_$f', b);
      });
    }
  }
}
