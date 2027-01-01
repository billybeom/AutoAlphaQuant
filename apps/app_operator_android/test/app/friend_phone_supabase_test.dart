// R505(설계 13 §8 R505 · 01 §8 미결 781 · 783 ⓐ) — 새로 깐 폰의 Supabase 단계를 앱의 진짜 조립으로 따라간다.
//
// 🔵 잡는 것: ① 다른 프로젝트의 주소 · 키를 붙인 사람이 그 화면에서 고쳐 끝낸다(껐다 켜도) ② 공개 키를 새로 만든 사람 = 주소 · 키
//    칸이 저절로 다시 선다 ③ 끝나면 끝났다고 말하고 빈칸 · «남았습니다»가 사라진다 ④ 끝난 뒤 다른 주소를 넣으면 «완료»로 남지 않는다.
// 🔴 시험 값은 이어 붙여 만든다(실 Supabase 호출 0).

import 'package:domain_contracts/domain_contracts.dart' show StepState;
import 'package:flutter_test/flutter_test.dart';

import 'friend_phone.dart';

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> connect(FriendPhone p, String host, String key) async {
    await p.paste('m4-supabase-url', 'https://$host');
    await p.paste('m4-supabase-key', key);
    await p.run();
  }

  Future<void> login(FriendPhone p, World w) async {
    await p.paste('m4-supabase-login-email', 'friend@example.com');
    await p.paste('m4-supabase-login-password', w.password);
    await p.run();
  }

  bool shown(FriendPhone p, String key) => p.k(key).evaluate().isNotEmpty;

  Future<void> finished(FriendPhone p) async {
    await p.until(() => p.state('o_07') == StepState.verified, why: '왕복');
    await p.settle(600);
    expect(p.has('Supabase 연결을 마쳤습니다.'), isTrue);
    expect(shown(p, 'm4-supabase-url'), isFalse, reason: '빈 주소 칸');
    expect(shown(p, 'm4-supabase-login'), isFalse, reason: '빈 로그인 칸');
    expect(shown(p, 'o03-run'), isFalse, reason: '누를 것이 없다');
    expect(p.has('SQL 단계가 남았습니다'), isFalse);
    expect(shown(p, 'm4-supabase-reconnect'), isTrue, reason: '고칠 길');
  }

  friendTest('🔴 다른 프로젝트의 주소와 키를 붙인 사람 = 그 화면에서 고쳐 끝낸다', (
    FriendPhone p,
    World w,
  ) async {
    await p.boot();
    await p.toSteps(1);
    await p.open('Supabase 연결');
    await connect(p, kOtherHost, kOtherPub);
    await login(p, w);
    expect(p.has('이메일 또는 비밀번호가 맞지 않습니다'), isTrue);
    expect(shown(p, 'm4-supabase-url'), isFalse);
    // 되돌아가면 앞의 로그인 실패 글이 «연결 확인» 아래에 남지 않는다.
    await p.tapKey('m4-supabase-reconnect');
    expect(shown(p, 'm4-supabase-url'), isTrue);
    expect(p.has('이메일 또는 비밀번호가 맞지 않습니다'), isFalse);
    // 껐다 켜도 길이 있다.
    await p.restart();
    await p.toSteps(1);
    await p.open('Supabase 연결');
    await p.tapKey('m4-supabase-reconnect');
    expect(shown(p, 'm4-supabase-url'), isTrue);
    expect(shown(p, 'm4-supabase-login'), isFalse);
    await connect(p, kHost, kPub);
    expect(shown(p, 'm4-supabase-login'), isTrue);
    await login(p, w);
    await finished(p);
    expect(w.vault['supabase.project_url'], 'https://$kHost');
  });

  friendTest('🔴 연결 뒤 공개 키를 새로 만든 사람 = 주소와 키 칸이 다시 선다', (
    FriendPhone p,
    World w,
  ) async {
    await p.boot();
    await p.toSteps(1);
    await p.open('Supabase 연결');
    await connect(p, kHost, kPub);
    // 금고의 공개 키가 서버에서 지워진 것과 같다.
    w.vault['supabase.publishable_key'] = kOtherPub;
    await login(p, w);
    expect(p.has('연결 키가 거절되었습니다'), isTrue);
    expect(p.state('o_07'), StepState.failed);
    expect(shown(p, 'm4-supabase-url'), isTrue);
    await connect(p, kHost, kPub);
    await login(p, w);
    await finished(p);
  });

  friendTest('🔴 끝난 뒤 다시 넣기 = 그만둘 수 있고, 다른 주소면 «완료»로 남지 않는다', (
    FriendPhone p,
    World w,
  ) async {
    await p.boot();
    await p.toSteps(1);
    await p.open('Supabase 연결');
    await connect(p, kHost, kPub);
    await login(p, w);
    await finished(p);
    // 눌러 봤다가 그만둔다.
    await p.tapKey('m4-supabase-reconnect');
    expect(shown(p, 'm4-supabase-url'), isTrue);
    await p.tapKey('m4-supabase-reconnect-cancel');
    await finished(p);
    // 다른 프로젝트 값을 넣는다 → 로그인부터 다시.
    await p.tapKey('m4-supabase-reconnect');
    await connect(p, kOtherHost, kOtherPub);
    expect(p.state('o_07'), StepState.inProgress);
    expect(shown(p, 'm4-supabase-login'), isTrue);
    // 제 프로젝트로 돌아온다.
    await p.tapKey('m4-supabase-reconnect');
    await connect(p, kHost, kPub);
    await login(p, w);
    await finished(p);
  });
}
