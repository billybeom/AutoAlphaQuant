// E11p3d-5b 시크릿 넘김 · 클립보드 정리 · 붙여넣기 판정(설계 13 §8 R115 · 05 §4 6원칙). 값 = 연습 값만(실키 0).

import 'package:app_operator_android/secret/secret_handoff.dart';
import 'package:broker_gateway/broker_gateway.dart'
    show KisCredentials, KisEnvironment, KisKeySet;
import 'package:domain_contracts/domain_contracts.dart'
    show OnboardingSlotIds, SettingsSlotIds;
import 'package:flutter_test/flutter_test.dart';

const String _key = 'PSTESTAPPKEY0000000000001';

class _Src implements KisDraftSource {
  KisCredentials? value;
  int cleared = 0;
  @override
  KisCredentials? current() => value;
  @override
  void clear() => cleared++;
}

void main() {
  group('🔴 붙여넣기 판정(원칙 6)', () {
    test('앱키 · 시크릿 = 영숫자 16자 이상 · 앞뒤 빈칸은 뗀다', () {
      expect(kisPasteProblem(KisPasteField.appKey, _key), isNull);
      expect(kisPasteProblem(KisPasteField.appSecret, '  $_key\n'), isNull);
      expect(
        kisPasteProblem(KisPasteField.appKey, 'PSSHORT123'),
        KisPasteProblem.notAppKey,
      );
      expect(
        kisPasteProblem(KisPasteField.appKey, 'PS키값TEST0000000000000'),
        KisPasteProblem.notAppKey,
      );
    });

    test('빈 값 · 빈칸 · 줄바꿈 · 따옴표 = 거부', () {
      expect(
        kisPasteProblem(KisPasteField.appKey, '   '),
        KisPasteProblem.empty,
      );
      for (final String v in <String>[
        'PSTEST APPKEY000000001',
        'PSTEST\nAPPKEY00000001',
        '"PSTESTAPPKEY00000001"',
        "PSTESTAPPKEY0000001'",
      ]) {
        expect(
          kisPasteProblem(KisPasteField.appKey, v),
          KisPasteProblem.whitespace,
          reason: v,
        );
      }
    });

    test('다른 서비스의 키 꼴 = 거부(세 칸 모두)', () {
      for (final String v in <String>[
        'eyJhbGciOiJIUzI1NiJ9.service_role.sig',
        'ghp_0000000000000000000000000000',
        'github_pat_00000000000000000000',
        'ya29.a0AfH6SMB000000000000',
        '1//0gTESTTOKEN000000000',
        'sb_secret_0000000000000000',
        'xoxb-000000000000-000000',
        'https://hc-ping.com/00000000',
      ]) {
        for (final KisPasteField f in KisPasteField.values) {
          expect(
            kisPasteProblem(f, v),
            KisPasteProblem.foreignKey,
            reason: '$f $v',
          );
        }
      }
    });

    test('계좌 = 숫자 8자리 · `-` 뒤 2자리 선택 · 상품코드를 가른다', () {
      expect(kisPasteProblem(KisPasteField.account, '12345678'), isNull);
      expect(kisPasteProblem(KisPasteField.account, '12345678-02'), isNull);
      for (final String v in <String>[
        '1234567',
        '123456789',
        '12345678-1',
        '1234567a',
        '12345678-01-1',
      ]) {
        expect(
          kisPasteProblem(KisPasteField.account, v),
          KisPasteProblem.notAccount,
          reason: v,
        );
      }
      expect(splitKisAccount('12345678'), ('12345678', null));
      expect(splitKisAccount(' 12345678-02 '), ('12345678', '02'));
    });

    test('🆕 R262 A-2(미결 233 ⓐ) — 실전 칸(KIS_LIVE) 상품코드 = 위탁 01 만(없음 = 01) · 모의 · ISA · 세트 모름 = 꼴만', () {
      KisPasteProblem? live(String v) =>
          kisPasteProblem(KisPasteField.account, v, set: KisKeySet.live);
      expect(live('12345678'), isNull);
      expect(live(' 12345678-01 '), isNull);
      for (final String v in <String>[
        '12345678-22',
        '12345678-29',
        '12345678-02',
      ]) {
        expect(live(v), KisPasteProblem.notGeneralProduct, reason: v);
      }
      // 꼴 틀림이 먼저(상품코드 판정은 꼴을 지난 값만).
      expect(live('1234567-22'), KisPasteProblem.notAccount);
      for (final KisKeySet? set in <KisKeySet?>[
        KisKeySet.paper,
        KisKeySet.isa,
        null,
      ]) {
        expect(
          kisPasteProblem(KisPasteField.account, '12345678-22', set: set),
          isNull,
          reason: '$set',
        );
      }
      // 앱키 · 시크릿 칸은 세트와 무관.
      expect(
        kisPasteProblem(KisPasteField.appKey, _key, set: KisKeySet.live),
        isNull,
      );
      expect(kKisGeneralProductCode, '01');
    });
  });

  test('🔴 R387(01 §66) — 연금저축 칸 = `8자리-22` 만 · 끝자리 없음 = 거부(01 로 짐작하지 않는다) · 앱키 칸은 세트와 무관', () {
    KisPasteProblem? of(String v) =>
        kisPasteProblem(KisPasteField.account, v, set: KisKeySet.pension);
    expect(of('65432109-22'), isNull);
    expect(of(' 65432109-22 '), isNull);
    for (final String v in <String>[
      '65432109',
      '65432109-01',
      '65432109-29',
      '6543210-22',
      '6543210922',
    ]) {
      expect(of(v), KisPasteProblem.notPensionProduct, reason: v);
    }
    // 빈칸 · 다른 서비스 키 판정이 먼저.
    expect(of(''), KisPasteProblem.empty);
    expect(of('65432109 -22'), KisPasteProblem.whitespace);
    expect(of('eyJabc'), KisPasteProblem.foreignKey);
    expect(
      kisPasteProblem(KisPasteField.appKey, _key, set: KisKeySet.pension),
      isNull,
    );
    expect(
      <String?>[
        for (final KisKeySet s in KisKeySet.values) kisOnlyProductOf(s),
      ],
      <String?>[null, '01', null, '22'],
    );
  });

  test('🔴 슬롯 이름 → 키 세트 = 엔진에 있는 세트만', () {
    expect(kisKeySetOfSlot(OnboardingSlotIds.secretKisMock), KisKeySet.paper);
    for (final String s in OnboardingSlotIds.values) {
      if (s == OnboardingSlotIds.secretKisMock) continue;
      expect(kisKeySetOfSlot(s), isNull, reason: s);
    }
    // 🆕 R196 — 실전 2 세트 칸 · 대사 전용 = 아직 없음.
    expect(kisKeySetOfSlot(SettingsSlotIds.secretKisLive), KisKeySet.live);
    expect(kisKeySetOfSlot(SettingsSlotIds.secretKisIsa), KisKeySet.isa);
    expect(
      kisKeySetOfSlot(SettingsSlotIds.secretKisPension),
      KisKeySet.pension,
    ); // 🆕 R387
    expect(kisKeySetOfSlot(SettingsSlotIds.secretKisReconcile), isNull);
  });

  group('🔴 넘김(원칙 3 — 값을 복사해 두지 않는다)', () {
    test('붙은 위젯에게 묻는다 · 떨어지면 없음 · 다른 위젯은 떼지 못한다', () {
      final SecretHandoff h = SecretHandoff();
      final _Src a = _Src(), b = _Src();
      expect(h.draftOf(KisKeySet.paper), isNull);
      h.attach(KisKeySet.paper, a);
      expect(h.draftOf(KisKeySet.paper), isNull);
      final KisCredentials c = KisCredentials(
        environment: KisEnvironment.mock,
        appKey: _key,
        appSecret: _key,
        accountNo: '12345678',
      );
      a.value = c;
      expect(identical(h.draftOf(KisKeySet.paper), c), true);
      a.value = null;
      expect(h.draftOf(KisKeySet.paper), isNull);
      h.detach(KisKeySet.paper, b);
      expect(h.isOnScreen(KisKeySet.paper), true);
      a.value = c;
      expect(h.draftOf(KisKeySet.paper), isNotNull);
      h.clearAfterSave(KisKeySet.paper);
      expect(a.cleared, 1);
      h.detach(KisKeySet.paper, a);
      expect(h.isOnScreen(KisKeySet.paper), false);
      expect(h.draftOf(KisKeySet.paper), isNull);
      h.clearAfterSave(KisKeySet.paper);
      expect(a.cleared, 1);
    });
  });

  // 🔴 가짜 시간(testWidgets · tester.pump) — 실제 60초 그대로 · CI 의 시간 흔들림에 흔들리지 않는다.
  group('🔴 클립보드 정리(원칙 1)', () {
    late String? board;
    late List<String> writes;
    ClipboardJanitor janitor() => ClipboardJanitor(
      read: () async => board,
      write: (String t) async {
        writes.add(t);
        board = t;
      },
    );

    setUp(() {
      board = _key;
      writes = <String>[];
    });

    testWidgets('그대로면 60초 뒤 비운다 · 그 전에는 두지 않는다', (WidgetTester tester) async {
      janitor().pasted(_key);
      await tester.pump(const Duration(seconds: 59));
      expect(writes, isEmpty);
      await tester.pump(const Duration(seconds: 2));
      expect(writes, <String>['']);
    });

    testWidgets('그 사이 다른 것을 복사했으면 둔다', (WidgetTester tester) async {
      janitor().pasted(_key);
      board = '다른 메모';
      await tester.pump(const Duration(seconds: 61));
      expect(writes, isEmpty);
    });

    testWidgets('못 읽으면 비운다(안전 쪽)', (WidgetTester tester) async {
      board = null;
      janitor().pasted(_key);
      await tester.pump(const Duration(seconds: 61));
      expect(writes, <String>['']);
    });

    testWidgets('다시 붙여넣으면 다시 센다 · flush = 지금 · dispose = 정리 안 함', (
      WidgetTester tester,
    ) async {
      final ClipboardJanitor j = janitor()..pasted(_key);
      await tester.pump(const Duration(seconds: 40));
      j.pasted(_key);
      await tester.pump(const Duration(seconds: 40));
      expect(writes, isEmpty);
      await tester.pump(const Duration(seconds: 21));
      expect(writes, <String>['']);
      writes.clear();
      board = _key;
      j.pasted(_key);
      await j.flush();
      expect(writes, <String>['']);
      writes.clear();
      board = _key;
      j
        ..pasted(_key)
        ..dispose();
      await tester.pump(const Duration(seconds: 61));
      expect(writes, isEmpty);
    });
  });

  group('🔴 🆕 R464(L2-02) — 같은 화면이 두 장 겹쳤다가 위 장이 닫히면 아래 장의 칸이 다시 이어진다', () {
    test('KIS 키 칸 — 위 장이 이긴다 → 닫히면 아래 장 · 저장 뒤 = 두 장 다 비운다', () {
      final SecretHandoff h = SecretHandoff();
      final KisCredentials a = _creds('12345678'), b = _creds('87654321');
      final _Src below = _Src()..value = a, above = _Src()..value = b;
      h.attach(KisKeySet.isa, below);
      h.attach(KisKeySet.isa, above);
      expect(h.draftOf(KisKeySet.isa), same(b));
      h.detach(KisKeySet.isa, above);
      expect(h.isOnScreen(KisKeySet.isa), isTrue);
      expect(h.draftOf(KisKeySet.isa), same(a));
      h.attach(KisKeySet.isa, above);
      h.clearAfterSave(KisKeySet.isa);
      expect((below.cleared, above.cleared), (1, 1));
      h.detach(KisKeySet.isa, above);
      h.detach(KisKeySet.isa, below);
      expect(h.isOnScreen(KisKeySet.isa), isFalse);
      expect(h.draftOf(KisKeySet.isa), isNull);
    });

    test('나머지 칸 다섯도 같다', () {
      final SecretHandoff h = SecretHandoff();
      final _Other below = _Other('아래'), above = _Other('위');
      h.attachSupabase(below.supabase);
      h.attachSupabase(above.supabase);
      h.detachSupabase(above.supabase);
      expect(h.supabaseDraft()?.url, '아래');
      h.attachSupabaseLogin(below.login);
      h.attachSupabaseLogin(above.login);
      h.detachSupabaseLogin(above.login);
      expect(h.supabaseLoginDraft()?.email, '아래');
      h.attachHealthchecks(below.healthchecks);
      h.attachHealthchecks(above.healthchecks);
      h.detachHealthchecks(above.healthchecks);
      expect(h.healthchecksDraft()?.apiKey, '아래');
      h.attachGithubArchive(below.github);
      h.attachGithubArchive(above.github);
      h.detachGithubArchive(above.github);
      expect(h.githubArchiveDraft()?.repo, '아래');
      h.attachX1RecoveryCode(below.x1);
      h.attachX1RecoveryCode(above.x1);
      h.detachX1RecoveryCode(above.x1);
      expect(h.x1RecoveryCodeDraft(), '아래');
    });
  });
}

KisCredentials _creds(String account) => KisCredentials(
  environment: KisEnvironment.live,
  appKey: _key,
  appSecret: 'TESTSECRETVALUEabcdefghijklmnop9876',
  accountNo: account,
);

/// 칸 다섯의 흉내 — 값 = 어느 장인지 말하는 글자.
class _Other {
  _Other(String who)
    : supabase = _Supabase(who),
      login = _Login(who),
      healthchecks = _Healthchecks(who),
      github = _Github(who),
      x1 = _X1(who);
  final _Supabase supabase;
  final _Login login;
  final _Healthchecks healthchecks;
  final _Github github;
  final _X1 x1;
}

class _Supabase implements SupabaseDraftSource {
  _Supabase(this.who);
  final String who;
  @override
  ({String? key, String? url}) current() => (key: null, url: who);
  @override
  void clear() {}
}

class _Login implements SupabaseLoginDraftSource {
  _Login(this.who);
  final String who;
  @override
  ({String? email, String? password}) current() => (email: who, password: null);
  @override
  void clear() {}
}

class _Healthchecks implements HealthchecksDraftSource {
  _Healthchecks(this.who);
  final String who;
  @override
  ({String? apiKey, String? pingKey}) current() => (apiKey: who, pingKey: null);
  @override
  void clear() {}
}

class _Github implements GithubArchiveDraftSource {
  _Github(this.who);
  final String who;
  @override
  ({String? repo, String? token}) current() => (repo: who, token: null);
  @override
  void clear() {}
}

class _X1 implements X1SecretDraftSource {
  _X1(this.who);
  final String who;
  @override
  String? current() => who;
  @override
  void clear() {}
}
