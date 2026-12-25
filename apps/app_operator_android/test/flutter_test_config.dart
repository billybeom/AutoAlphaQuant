// 운영 앱 시험 공통 설정 — `flutter test` 가 이 폴더 아래 시험 파일마다 `testExecutable` 을 먼저 부른다(Flutter 규약).
//
// 🆕 R422 — 시험이 만든 임시 원장 폴더(`aaq_*`)를 시험 파일의 맨 끝에서 지운다. 시험마다 `tearDownAll(deleteTempDirs)` 를 적는 데
// 기대면 잊은 파일이 폴더를 조용히 쌓는다(2026-12-25 = 4,700개 · 6GB). 🔵 먼저 적은 `tearDownAll` 이 나중에 돈다 → 여기서 적은 것이
// 시험 파일의 정리가 다 끝난 뒤에 돈다.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'engine/support.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  tearDownAll(deleteTempDirsAtEnd);
  await testMain();
}
