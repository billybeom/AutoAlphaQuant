import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 🆕 R493 — 안내에 기록하거나 건너뛴 횟수(이 앱이 켜져 있는 동안).
///
/// 안내 하나를 읽는 창구(`findById` · `fillsOfAdvice`)는 한 번 읽고 끝난다. 이것이 없으면 기록을 마치고 상세로 돌아왔을 때 화면이 여전히
/// «아직 기록이 없습니다»와 기록 버튼을 보인다.
final StateProvider<int> adviceRevisionProvider = StateProvider<int>(
  (Ref ref) => 0,
);
