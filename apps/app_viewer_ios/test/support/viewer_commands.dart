// 🆕 R354 — 시험용 명령 한 벌: 창구(부른 것만 적고 던진다 · 망 0) · 판정(손으로 흘린다 · 흘리지 않으면 첫 값 전).

import 'dart:async';

import 'package:app_viewer_ios/viewer_commands.dart';
import 'package:domain_contracts/domain_contracts.dart' show CommandApi;
import 'package:read_model_client/read_model_client.dart'
    show ViewerCommandGate;

/// 부른 것을 적고 던진다 — 시험에서 명령이 실제로 나가지 않는다.
final class RecordingCommandApi implements CommandApi {
  /// 부른 멤버(차례).
  final List<Symbol> calls = <Symbol>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls.add(invocation.memberName);
    throw UnsupportedError('test command api');
  }
}

/// 판정을 손으로 흘린다(여러 번 들어도 된다 — 듣기 전 값은 버린다).
final class GateFeed {
  /// 만든다 — [api] = 같이 넣을 창구(기본 = 적기만 하는 창구).
  GateFeed([CommandApi? api]) : api = api ?? RecordingCommandApi();

  /// 같이 넣을 창구.
  final CommandApi api;

  // 🔵 동기 — 흘린 값이 곧바로 칸에 닿아 다음 `pump` 한 번에 그려진다(비동기면 프레임 예약 없이 한 박자 늦는다).
  final StreamController<ViewerCommandGate> _c =
      StreamController<ViewerCommandGate>.broadcast(sync: true);

  /// 판정 하나.
  void add(ViewerCommandGate g) => _c.add(g);

  /// 오류 하나(원천은 오류를 내지 않는다 — 칸이 닫힘으로 읽는지 본다).
  void addError(Object e) => _c.addError(e);

  /// 명령 한 벌.
  ViewerCommands get commands => (api: api, gate: () => _c.stream);

  /// 닫는다.
  Future<void> close() => _c.close();
}

/// 첫 값이 오지 않는 명령 한 벌(판정 = 도는 표시 · 킬스위치 칸 = 막힌 표지).
ViewerCommands stallCommands() => (
  api: RecordingCommandApi(),
  gate: () => StreamController<ViewerCommandGate>().stream,
);

/// 판정이 [gate] 하나로 서는 명령 한 벌(들을 때마다 그 값 하나).
ViewerCommands fixedCommands(ViewerCommandGate gate, [CommandApi? api]) => (
  api: api ?? RecordingCommandApi(),
  gate: () => Stream<ViewerCommandGate>.value(gate),
);
