// R438(리뷰 4차 F4) 에뮬레이터 확인 — 다시 켜진 폰이 잠겨 있을 때의 알림이 기대는 표시와 문구가 기기 보호 저장소에 제대로 적히나.
//   켬 = 상시 알림을 띄웠다(`postFgs`) · 끔 = 온보딩 미완(`clearFgs`) · 은퇴(`stopService`).
//
// 🔴 로컬 실측용(CI 밖 — 기기가 있어야 돈다) · 키 · 계좌 · 원장 · 바깥 망 0.
// 실행: `flutter test integration_test/locked_boot_test.dart -d emulator-5554`.
// 🔵 알림이 정말 뜨는지는 이 시험이 볼 수 없다(폰을 껐다 켜야 한다) → 손으로: 화면 잠금(PIN)을 걸고 앱을 한 번 연 뒤 `adb reboot` →
//    잠금을 풀기 전에 `adb shell dumpsys notification --noredact` 에서 id=2 를 본다 → 풀면 사라진다(설계 13 §8 R438 실측).

import 'dart:io';

import 'package:app_operator_android/platform/platform.dart';
import 'package:domain_contracts/domain_contracts.dart' show UiLevel;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:trading_runtime/trading_runtime.dart'
    show FgsChannel, FgsNotice;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final AndroidOps ops = AndroidOps();
  late final File saved;

  /// 적힌 글자가 [want] 를 담을 때까지(적기는 조금 늦게 파일에 닿는다).
  Future<void> until(String want) async {
    String got = '';
    for (int i = 0; i < 50; i++) {
      got = saved.existsSync() ? saved.readAsStringSync() : '';
      if (got.contains(want)) break;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(got, contains(want));
  }

  const String on = 'name="on" value="true"';
  const String off = 'name="on" value="false"';
  const FgsNotice notice = FgsNotice(
    channel: FgsChannel.opsStatus,
    text: '시험 알림',
    level: UiLevel.ok,
    link: '/home',
  );

  setUpAll(() async {
    final String noBackup = (await ops.paths()).noBackup;
    expect(noBackup, startsWith('/data/user/'));
    saved = File(
      '${noBackup.replaceFirst('/data/user/', '/data/user_de/').replaceFirst(RegExp(r'/no_backup$'), '')}'
      '/shared_prefs/aaq_locked_boot.xml',
    );
  });

  test('문구 — 채널을 만들 때 고정 글자 그대로 적힌다', () async {
    await ops.ensureChannels(kOpsChannelNames);
    await until(kLockedBootNotice);
  });

  test('표시 — 상시 알림 = 켬 · 온보딩 미완 = 끔 · 은퇴 = 끔(문구는 그대로)', () async {
    await ops.postFgs(notice);
    await until(on);
    await ops.clearFgs();
    await until(off);
    await ops.postFgs(notice);
    await until(on);
    await ops.stopService();
    await until(off);
    await until(kLockedBootNotice);
  });
}
