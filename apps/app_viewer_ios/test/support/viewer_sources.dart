// 🆕 R347 — 시험용 읽기 원천 둘: 멈춤(값 · 오류 0 = 화면이 «불러오는 중») · 실패(모든 읽기 = 망 실패).

import 'dart:async';

import 'package:read_model_client/read_model_client.dart';

/// 읽기가 끝나지 않는다 — 화면이 불러오는 중에 머문다. [calls] = 부른 수.
final class StallSource implements ReadModelSource {
  /// 부른 수.
  int calls = 0;

  @override
  Future<List<ReadModelRow>> select(ReadModelQuery query) {
    calls++;
    return Completer<List<ReadModelRow>>().future;
  }

  @override
  Stream<List<ReadModelRow>> watch(ReadModelQuery query) {
    calls++;
    return StreamController<List<ReadModelRow>>().stream;
  }

  @override
  Stream<ReadModelPair> watchPair(
    ReadModelQuery rows,
    ReadModelQuery envelope,
  ) {
    calls++;
    return StreamController<ReadModelPair>().stream;
  }

  @override
  Future<ReadModelPair> selectPair(
    ReadModelQuery rows,
    ReadModelQuery envelope,
  ) {
    calls++;
    return Completer<ReadModelPair>().future;
  }
}

/// 모든 읽기 = [failure] — 화면이 오류 갈래를 그린다.
final class FailSource implements ReadModelSource {
  /// 만든다.
  FailSource([
    this.failure = const ReadModelSourceFailure(
      ReadModelSourceFailureKind.network,
    ),
  ]);

  /// 낼 실패.
  final ReadModelSourceFailure failure;

  @override
  Future<List<ReadModelRow>> select(ReadModelQuery query) =>
      Future<List<ReadModelRow>>.error(failure);

  @override
  Stream<List<ReadModelRow>> watch(ReadModelQuery query) =>
      Stream<List<ReadModelRow>>.error(failure);

  @override
  Stream<ReadModelPair> watchPair(
    ReadModelQuery rows,
    ReadModelQuery envelope,
  ) => Stream<ReadModelPair>.error(failure);

  @override
  Future<ReadModelPair> selectPair(
    ReadModelQuery rows,
    ReadModelQuery envelope,
  ) => Future<ReadModelPair>.error(failure);
}
