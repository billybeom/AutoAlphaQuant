// 시크릿 값 넘김 · 클립보드 정리 · 붙여넣기 형식 판정(E11p3d-5b · 설계 13 §8 R115 · 06 M4-4 · 05 §4).
//
// 🔴 원칙 3(단일 저장 경로) — 붙여넣은 값은 **위젯 상태에만** 있다. 이 파일의 어떤 객체도 값을 복사해 두지 않는다:
//    [SecretHandoff] = 지금 붙어 있는 위젯을 가리킬 뿐(검증 직전에 위젯에게 묻는다) · [ClipboardJanitor] = 값의 지문만.
// 🔴 원칙 4(검증 전 저장 금지) — 금고 저장은 검증 동작(`credentialVerify` — operator `SettingsActions` 구현 · 다음 조각)이
//    통과한 뒤에만 · 이 조각에는 저장 호출이 없다.
// 🔴 원칙 1(붙여넣기 우선) — 클립보드는 붙여넣은 뒤 60초에 비운다(그 사이 다른 것을 복사했으면 두고 · 못 읽으면 비운다 ·
//    🆕 R483 앱이 뒤에 있으면 돌아왔을 때 — [ClipboardJanitor]).
// 🔴 원칙 6(형식 감지 거부) — 다른 서비스의 키 꼴 · 빈칸 · 줄바꿈 · 짧은 값은 입력 단계에서 거부(진짜 확인 = 검증 · 원칙 5).

import 'dart:async';

import 'package:broker_gateway/broker_gateway.dart'
    show KisCredentials, KisKeySet;
import 'package:core_engine/core_engine.dart' show secretFingerprint;
import 'package:domain_contracts/domain_contracts.dart'
    show OnboardingSlotIds, SettingsSlotIds;
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState, WidgetsBinding;

/// 🔴 슬롯 이름 → KIS 키 세트(엔진에 있는 세트만 · 없으면 null = 자리 부재) · 🆕 R196 실전 2(`SECRET_KIS_LIVE` · `SECRET_KIS_ISA`) ·
/// 🆕 R387 연금저축(`SECRET_KIS_PENSION`).
KisKeySet? kisKeySetOfSlot(String slotId) {
  if (slotId == OnboardingSlotIds.secretKisMock) return KisKeySet.paper;
  if (slotId == SettingsSlotIds.secretKisLive) return KisKeySet.live;
  if (slotId == SettingsSlotIds.secretKisIsa) return KisKeySet.isa;
  if (slotId == SettingsSlotIds.secretKisPension) return KisKeySet.pension;
  return null;
}

/// 붙여넣은 값의 원천 — 값은 이 원천(위젯 상태) 안에만 있다.
abstract interface class KisDraftSource {
  /// 지금 값 — 세 칸이 다 차고 엔진 형식(`KisCredentials`)을 지나면 · 아니면 null.
  KisCredentials? current();

  /// 값을 비운다(저장 뒤 · 취소).
  void clear();
}

/// 🆕 R464 — 칸을 채우기 시작했는지 아는 원천 — «하나도 안 붙임»(금고 키 다시 검증)과 «덜 붙임»(다 붙이라고 말한다)을 가른다.
abstract interface class KisDraftProgress {
  /// 붙여넣은 값이 하나라도 있나.
  bool get started;
}

/// 🆕 E11k-c(R206) — o_07 ② Supabase 연결 칸의 원천(값 = 위젯 상태에만 · 꼴 검사를 지난 값만 쥔다).
abstract interface class SupabaseDraftSource {
  /// 지금 값 — 빈 칸 = null.
  ({String? url, String? key}) current();

  /// 값을 비운다(저장 뒤 · 취소).
  void clear();
}

/// 🆕 E11k-d2(R216) — o_07 ③ 로그인 칸의 원천(🔴 비밀번호 = 위젯 상태에만 · 동작이 한 번 쓰고 칸을 비운다).
abstract interface class SupabaseLoginDraftSource {
  /// 지금 값 — 빈 칸 = null.
  ({String? email, String? password}) current();

  /// 값을 비운다(로그인 뒤 · 취소).
  void clear();
}

/// 🆕 R307 — o_10 healthchecks.io 연결 칸의 원천(값 = 위젯 상태에만 · 꼴 검사를 지난 값만 쥔다).
abstract interface class HealthchecksDraftSource {
  /// 지금 값 — 빈 칸 = null.
  ({String? apiKey, String? pingKey}) current();

  /// 값을 비운다(저장 뒤 · 취소).
  void clear();
}

/// 🆕 R308 — o_08 GitHub 데이터 저장소 칸의 원천(값 = 위젯 상태에만 · 꼴 검사를 지난 값만 쥔다).
abstract interface class GithubArchiveDraftSource {
  /// 지금 값 — 빈 칸 = null.
  ({String? repo, String? token}) current();

  /// 값을 비운다(저장 뒤 · 취소).
  void clear();
}

/// 🆕 E16t3c(R244) — X1 비상 복구 코드 칸의 원천(🔴 값 = 위젯 상태에만 · 동작이 한 번 쓰고 칸을 비운다).
abstract interface class X1SecretDraftSource {
  /// 지금 값 — 빈 칸 = null.
  String? current();

  /// 값을 비운다(동작 뒤 — 통과 · 거부 모두).
  void clear();
}

/// 🆕 R464(L2-02) — 같은 자리에 붙어 있는 칸들(나중 것이 이긴다 · 위 화면이 닫히면 아래 화면의 칸이 다시 이긴다).
class _Fields<S extends Object> {
  final List<S> _all = <S>[];

  /// 지금 화면의 칸(없음 = null).
  S? get top => _all.isEmpty ? null : _all.last;

  void attach(S source) {
    detach(source);
    _all.add(source);
  }

  void detach(S source) => _all.removeWhere((S s) => identical(s, source));

  /// 붙어 있는 칸 모두 — 비울 때 쓴다(가려진 화면에 값이 남으면 그 화면으로 돌아가 옛 값을 다시 저장할 수 있다).
  List<S> get all => List<S>.of(_all);
}

/// 🔴 위젯 ↔ 검증 동작 사이의 넘김(조립 앱 내부 · 계약 칸 0 · 01 §29 K5).
class SecretHandoff {
  final Map<KisKeySet, _Fields<KisDraftSource>> _live =
      <KisKeySet, _Fields<KisDraftSource>>{};
  final _Fields<SupabaseDraftSource> _supabase = _Fields<SupabaseDraftSource>();
  final _Fields<HealthchecksDraftSource> _healthchecks =
      _Fields<HealthchecksDraftSource>();
  final _Fields<GithubArchiveDraftSource> _github =
      _Fields<GithubArchiveDraftSource>();
  final _Fields<SupabaseLoginDraftSource> _login =
      _Fields<SupabaseLoginDraftSource>();
  final _Fields<X1SecretDraftSource> _x1Code = _Fields<X1SecretDraftSource>();

  /// 🆕 E16t3c — X1 비상 «옛 종이의 복구 코드» 칸이 설 때 붙는다(나중 것이 이긴다).
  void attachX1RecoveryCode(X1SecretDraftSource source) =>
      _x1Code.attach(source);

  /// 🆕 E16t3c — 그 칸이 내려갈 때 떨어진다(자기 자리일 때만).
  void detachX1RecoveryCode(X1SecretDraftSource source) =>
      _x1Code.detach(source);

  /// 🆕 E16t3c — 비상 시작 직전 — 지금 칸의 값(칸 없음 = null) · 🔴 복사해 두지 않는다.
  String? x1RecoveryCodeDraft() => _x1Code.top?.current();

  /// 🆕 E16t3c — 비상 시작 뒤 — 칸을 비운다(통과 · 거부 모두 — 평문을 오래 쥐지 않는다).
  void clearX1RecoveryCode() {
    for (final X1SecretDraftSource s in _x1Code.all) {
      s.clear();
    }
  }

  /// 🆕 R216 — 로그인 칸이 설 때 붙는다(나중 것이 이긴다).
  void attachSupabaseLogin(SupabaseLoginDraftSource source) =>
      _login.attach(source);

  /// 🆕 R216 — 로그인 칸이 내려갈 때 떨어진다(자기 자리일 때만).
  void detachSupabaseLogin(SupabaseLoginDraftSource source) =>
      _login.detach(source);

  /// 🆕 R216 — 로그인 직전 — 지금 칸의 값(칸 없음 = null) · 🔴 복사해 두지 않는다.
  ({String? email, String? password})? supabaseLoginDraft() =>
      _login.top?.current();

  /// 🆕 R216 — 로그인 뒤 — 칸을 비운다(통과 · 실패 모두 — 비밀번호를 오래 쥐지 않는다).
  void clearSupabaseLogin() {
    for (final SupabaseLoginDraftSource s in _login.all) {
      s.clear();
    }
  }

  /// 🆕 R307 — healthchecks 칸이 설 때 붙는다(나중 것이 이긴다).
  void attachHealthchecks(HealthchecksDraftSource source) =>
      _healthchecks.attach(source);

  /// 🆕 R307 — healthchecks 칸이 내려갈 때 떨어진다(자기 자리일 때만).
  void detachHealthchecks(HealthchecksDraftSource source) =>
      _healthchecks.detach(source);

  /// 🆕 R307 — 연결 확인 직전 — 지금 칸의 값(칸 없음 = null) · 🔴 복사해 두지 않는다.
  ({String? apiKey, String? pingKey})? healthchecksDraft() =>
      _healthchecks.top?.current();

  /// 🆕 R307 — 저장 뒤 — 칸을 비운다.
  void clearHealthchecksAfterSave() {
    for (final HealthchecksDraftSource s in _healthchecks.all) {
      s.clear();
    }
  }

  /// 🆕 R308 — GitHub 칸이 설 때 붙는다(나중 것이 이긴다).
  void attachGithubArchive(GithubArchiveDraftSource source) =>
      _github.attach(source);

  /// 🆕 R308 — GitHub 칸이 내려갈 때 떨어진다(자기 자리일 때만).
  void detachGithubArchive(GithubArchiveDraftSource source) =>
      _github.detach(source);

  /// 🆕 R308 — 연결 확인 직전 — 지금 칸의 값(칸 없음 = null) · 🔴 복사해 두지 않는다.
  ({String? repo, String? token})? githubArchiveDraft() =>
      _github.top?.current();

  /// 🆕 R308 — 저장 뒤 — 칸을 비운다.
  void clearGithubArchiveAfterSave() {
    for (final GithubArchiveDraftSource s in _github.all) {
      s.clear();
    }
  }

  /// 🆕 R206 — Supabase 칸이 설 때 붙는다(나중 것이 이긴다).
  void attachSupabase(SupabaseDraftSource source) => _supabase.attach(source);

  /// 🆕 R206 — Supabase 칸이 내려갈 때 떨어진다(자기 자리일 때만).
  void detachSupabase(SupabaseDraftSource source) => _supabase.detach(source);

  /// 🆕 R206 — 연결 확인 직전 — 지금 칸의 값(칸 없음 = null) · 🔴 복사해 두지 않는다.
  ({String? url, String? key})? supabaseDraft() => _supabase.top?.current();

  /// 🆕 R505(01 §8 미결 781) — 처음 설정 중에 «주소와 키 다시 넣기»를 눌렀나(값 0 · 이 프로세스에만 · 새 값이 저장되면 내려간다).
  final ValueNotifier<bool> supabaseReconnect = ValueNotifier<bool>(false);

  /// 🆕 R206 — 저장 뒤 — 칸을 비운다.
  void clearSupabaseAfterSave() {
    for (final SupabaseDraftSource s in _supabase.all) {
      s.clear();
    }
    supabaseReconnect.value = false;
  }

  /// 위젯이 설 때 붙는다(같은 세트 = 나중 것이 이긴다).
  void attach(KisKeySet set, KisDraftSource source) =>
      (_live[set] ??= _Fields<KisDraftSource>()).attach(source);

  /// 위젯이 내려갈 때 떨어진다(자기 자리일 때만).
  void detach(KisKeySet set, KisDraftSource source) =>
      _live[set]?.detach(source);

  /// 그 세트의 칸이 화면에 있나 — 검증 동작이 «칸 없음» 과 «덜 참» 을 다른 문구로 말하게(조치가 다르다).
  bool isOnScreen(KisKeySet set) => _live[set]?.top != null;

  /// 검증 직전 — 지금 붙어 있는 위젯의 값(없음 · 덜 참 = null) · 🔴 복사해 두지 않는다.
  KisCredentials? draftOf(KisKeySet set) => _live[set]?.top?.current();

  /// 🆕 R464 — 지금 칸을 채우다 말았나(붙여넣은 값이 있는데 [draftOf] 가 없다 — 금고의 키를 대신 검증하지 않게).
  bool isHalfFilled(KisKeySet set) {
    final KisDraftSource? s = _live[set]?.top;
    return s is KisDraftProgress &&
        (s! as KisDraftProgress).started &&
        s.current() == null;
  }

  /// 저장 뒤 — 위젯의 값을 비운다.
  void clearAfterSave(KisKeySet set) {
    for (final KisDraftSource s
        in _live[set]?.all ?? const <KisDraftSource>[]) {
      s.clear();
    }
  }
}

/// 🔴 클립보드 정리(원칙 1) — 붙여넣은 뒤 [after] 에 비운다 · 값 대신 지문만 쥔다.
///
/// 🔴 🆕 R483(미결 692 ⓒ) — 앱이 앞에 있을 때만 읽고 비운다. 안드로이드는 초점이 없는 앱에 클립보드를 읽혀 주지 않지만(빈 답) 쓰는
///    것은 받아 준다 → 앱키를 붙이고 브라우저에서 앱 시크릿을 복사하는 사이에 60초가 되면 «못 읽음 = 비움» 이 그 다음 값을 지웠다.
///    뒤에 있으면 지문만 쥔 채 기다렸다가 돌아오는 때 본다(그대로면 비운다 — 영영 남기지 않는다 · 다른 것이면 둔다).
class ClipboardJanitor {
  /// 만든다 — [read] · [write] = 플랫폼(시험 = 가짜).
  ClipboardJanitor({
    this.after = const Duration(seconds: 60),
    Future<String?> Function()? read,
    Future<void> Function(String text)? write,
  }) : _read = read ?? _readClipboard,
       _write = write ?? _writeClipboard;

  /// 비우기까지의 시간.
  final Duration after;

  final Future<String?> Function() _read;
  final Future<void> Function(String text) _write;
  Timer? _timer;
  String? _print;

  /// 앱이 돌아오기를 기다리는 귀(미룬 정리가 있을 때만).
  AppLifecycleListener? _return;

  static Future<String?> _readClipboard() async =>
      (await Clipboard.getData(Clipboard.kTextPlain))?.text;

  static Future<void> _writeClipboard(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  /// 앱이 앞에 있고 초점이 있나(아직 아무 소식도 없음 = 앞) — Flutter 의 `resumed` = 화면에 떠 있고 창에 초점이 있음 = 읽히는 때.
  static bool get _inFront {
    final AppLifecycleState? s = WidgetsBinding.instance.lifecycleState;
    return s == null || s == AppLifecycleState.resumed;
  }

  /// 방금 붙여넣은 값 — [after] 뒤에 클립보드를 비운다(다시 붙여넣으면 다시 센다).
  void pasted(String value) {
    _stop();
    _print = secretFingerprint(value);
    _timer = Timer(after, () => unawaited(_sweep()));
  }

  Future<void> _sweep() async {
    _stop();
    final String? mine = _print;
    if (mine == null) return;
    if (!_inFront) return _wait();
    String? now;
    try {
      now = await _read();
    } on Object {
      now = null;
    }
    // 읽는 사이에 새로 붙였거나(그 값의 시계가 맡는다) 멈췄다.
    if (_timer != null || _print == null) return;
    // 읽는 사이에 뒤로 갔다 — 못 읽은 답일 수 있다.
    if (!_inFront) return _wait();
    _print = null;
    // 못 읽음 = 비운다(안전 쪽) · 그 사이 다른 것을 복사했으면 둔다.
    if (now == null || now.isEmpty || secretFingerprint(now) == mine) {
      await _write('');
    }
  }

  /// 돌아올 때 다시 본다.
  void _wait() =>
      _return ??= AppLifecycleListener(onResume: () => unawaited(_sweep()));

  void _stop() {
    _timer?.cancel();
    _timer = null;
    _return?.dispose();
    _return = null;
  }

  /// 대기 중인 정리를 지금 한다(뒤에 있으면 = 돌아올 때 · 시험).
  Future<void> flush() => _sweep();

  /// 멈춘다(정리하지 않는다).
  void dispose() {
    _stop();
    _print = null;
  }
}

/// KIS 키 세트의 붙여넣기 칸.
enum KisPasteField {
  /// 앱키.
  appKey,

  /// 앱 시크릿.
  appSecret,

  /// 계좌번호(종합계좌 8자리 · `-` 뒤 상품코드 2자리 선택).
  account,
}

/// 붙여넣기 거부 사유.
enum KisPasteProblem {
  /// 비었다.
  empty,

  /// 빈칸 · 줄바꿈 · 따옴표가 섞였다.
  whitespace,

  /// 다른 서비스의 키 꼴(JWT · GitHub · Google · 주소 등).
  foreignKey,

  /// 앱키 꼴이 아니다(영숫자 16자 이상 · 실험 5 와 같은 판정).
  notAppKey,

  /// 계좌번호 꼴이 아니다(숫자 8자리 · `-` 뒤 2자리 선택).
  notAccount,

  /// 🆕 R262(미결 233 ⓐ · 리뷰 3차 A-2) — 실전 칸(`KIS_LIVE`)의 상품코드가 위탁 `01` 이 아니다(연금저축 `22` 등) ·
  /// 🔵 R387 연금저축은 제 칸(`KIS_PENSION`)에 넣는다.
  notGeneralProduct,

  /// 🆕 R387(01 §66) — 연금저축 칸(`KIS_PENSION`)의 번호가 `8자리-22` 꼴이 아니다(끝자리를 안 붙인 번호 포함 — 짐작하지 않는다).
  notPensionProduct,
}

/// 🆕 R262(A-2) — 위탁 상품코드 — 실전 칸(`KIS_LIVE`)이 받는 유일한 값 · 연금저축 밖의 칸은 상품코드를 안 붙이면 이 값(`KisKeySetField` 기본).
const String kKisGeneralProductCode = '01';

/// 🆕 R387(01 §66) — 연금저축 상품코드 — 연금저축 칸(`KIS_PENSION`)이 받는 유일한 값(꼭 붙여야 한다).
const String kKisPensionProductCode = '22';

/// 🆕 R387 — [set] 칸이 받는 유일한 상품코드(모의 · ISA = 정해 두지 않음 = null).
String? kisOnlyProductOf(KisKeySet set) => switch (set) {
  KisKeySet.live => kKisGeneralProductCode,
  KisKeySet.pension => kKisPensionProductCode,
  KisKeySet.paper || KisKeySet.isa => null,
};

final RegExp _space = RegExp(r'''[\s"'`]''');
final RegExp _account = RegExp(r'^(\d{8})(?:-(\d{2}))?$');
const List<String> _foreign = <String>[
  'eyJ', // JWT(Supabase service_role · anon)
  'ghp_', 'gho_', 'ghu_', 'ghs_', 'github_pat_', // GitHub
  'ya29.', '1//', // Google OAuth
  'sb_secret_', 'sb_publishable_', // Supabase 새 키
  'xox', // 메신저 봇
  'http://', 'https://', 'postgres://', 'postgresql://', // 주소(ping URL 등)
];

/// 🔴 붙여넣기 판정(원칙 6) — 문제 없음 = null. [raw] 는 앞뒤 빈칸을 떼고 본다.
/// 🆕 R262(A-2) [set] = 그 칸의 세트 — 실전(`KIS_LIVE`) 계좌의 상품코드는 `01` 만(없음 = 01) · 모의 · ISA = 꼴만(그대로) ·
/// 🆕 R387 연금저축(`KIS_PENSION`) = `8자리-22` 만(🔴 없음 = 거부 — 01 로 두면 남의 계좌를 부른다).
KisPasteProblem? kisPasteProblem(
  KisPasteField field,
  String raw, {
  KisKeySet? set,
}) {
  final String v = raw.trim();
  if (v.isEmpty) return KisPasteProblem.empty;
  if (_space.hasMatch(v)) return KisPasteProblem.whitespace;
  for (final String p in _foreign) {
    if (v.startsWith(p)) return KisPasteProblem.foreignKey;
  }
  switch (field) {
    case KisPasteField.appKey:
    case KisPasteField.appSecret:
      final bool ascii = v.codeUnits.every((int c) => c > 32 && c < 127);
      return ascii && v.length >= 16 ? null : KisPasteProblem.notAppKey;
    case KisPasteField.account:
      final RegExpMatch? m = _account.firstMatch(v);
      if (set == KisKeySet.pension) {
        return m?.group(2) == kKisPensionProductCode
            ? null
            : KisPasteProblem.notPensionProduct;
      }
      if (m == null) return KisPasteProblem.notAccount;
      final String? product = m.group(2);
      return set == KisKeySet.live &&
              product != null &&
              product != kKisGeneralProductCode
          ? KisPasteProblem.notGeneralProduct
          : null;
  }
}

/// 계좌 붙여넣기 → (종합계좌 8자리, 상품코드 2자리 · 없으면 null). 판정을 지난 값만.
(String, String?) splitKisAccount(String raw) {
  final RegExpMatch m = _account.firstMatch(raw.trim())!;
  return (m.group(1)!, m.group(2));
}
