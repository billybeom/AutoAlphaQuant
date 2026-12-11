// 🆕 R308 — 온보딩 o_08 GitHub 데이터 저장소 연결(계약 v1.48 01 §56 K451 · K455 ~ K457 · 표본 `m8/onboarding_github_results` ·
// 설계 13 §8 R308 · 01 §8 미결 270 ⓔ · 362 ⓐ).
//
// 🔴 결과 글자 · 등급 · 재시도 = 엔진 몫(이 파일) — 조립 앱은 그대로 싣는다(`ActionResult.headline` · `reasonCode`) · 표본 글자 그대로.
// 🔴 붙여 넣은 두 값으로만 잰다(후보 금고 · 진짜 금고 · 저장소 이름 파일은 읽지도 쓰지도 않는다) — ① 꼴(망 0 · 🔴 Classic `ghp_` 거부)
//    ② 저장소 읽기 `probe()`(🔴 공개 = 거부 · 쓰기 0 · 커밋 0 = `GITHUB_REPO_EMPTY`) ③ 빈 커밋 1회 `commit({})`(바탕 = 지금 머리 ·
//    force 0 · 다시 비공개 확인) → 통과 = 부르는 쪽이 이 뒤에만 [storeGithubArchiveConnection] · 기한 = 토큰 만료일([githubTokenExpiryUtc]).
// 🔴 머리가 그사이 움직임(`nonFastForward`) = 처음부터 한 번 더(362 ⓐ) · 둘째도 그러면 🆕 v1.51 `GITHUB_HEAD_MOVING`(WATCH · 재시도 ·
//    «다른 곳에서 올리는 중» — 01 §59 · 미결 305 · 그 전 = 서버 글자).
// 🔴 저장소 이름 = **금고 밖 · 원장 밖**(362 ⓐ — 금고 값 = 백업 시크릿 스캔의 정확 값) → [GithubArchiveRepoFile](앱 `noBackup` 폴더의
//    작은 파일) · 토큰 = 금고 [GithubArchiveRemote.tokenId].
// 🔴 토큰 · 저장소 이름 값은 어떤 글자 · 결과 · 오류 · `toString` 에도 싣지 않는다(K456).

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart'
    show SecretId, SecretVault, SecretVaultError;
import 'package:domain_contracts/domain_contracts.dart'
    show GithubArchiveResultCodes, GithubInputResultCodes, UiLevel;
import 'package:http/http.dart' as http;

import 'github_archive_remote.dart';

/// 한 줄 결과(등급 · 글자 · 사유 코드 · 다시 해 볼 만한가) + 통과 때 토큰 만료 시각(UTC · 만료 없음 · 못 읽음 = null).
typedef GithubArchiveOnboardingOutcome = ({
  UiLevel level,
  String headline,
  String? reasonCode,
  bool retryable,
  DateTime? tokenExpiresUtc,
});

/// 연결 확인 빈 커밋의 메시지(🔴 저장소 · 토큰 값 0).
const String kGithubArchiveOnboardingCommitMessage =
    'AutoAlphaQuant o_08 연결 확인(빈 커밋)';

/// 🔴 결과 글자(표본 `m8/onboarding_github_results` 글자 그대로).
abstract final class GithubArchiveOnboardingText {
  /// 통과.
  static const String connected = '비공개 저장소에 빈 커밋을 올렸습니다. 토큰 만료일을 달력에 적어 두십시오.';

  /// 입력 문제 5(망 0).
  static String input(String code) => switch (code) {
    GithubInputResultCodes.empty => '저장소 이름과 토큰을 모두 붙여 넣으십시오.',
    GithubInputResultCodes.whitespace => '붙여 넣은 값에 빈칸이나 따옴표가 섞였습니다. 다시 복사하십시오.',
    GithubInputResultCodes.repoInvalid => '저장소 이름은 소유자/이름 꼴로 붙여 넣으십시오.',
    GithubInputResultCodes.classicToken =>
      'Classic 토큰은 받지 않습니다. 저장소 하나에만 권한을 준 Fine-grained 토큰을 만드십시오.',
    GithubInputResultCodes.tokenInvalid => '토큰 꼴이 아닙니다. 만든 토큰을 그대로 복사하십시오.',
    _ => throw ArgumentError.value(code, 'code', '입력 문제 코드가 아니다'),
  };

  /// 호출 실패 10(계약 `GithubArchiveResultCodes` 와 1:1 · 🆕 v1.51 머리 움직임 +1).
  static String failure(String code) => switch (code) {
    GithubArchiveResultCodes.unauthorized =>
      '토큰이 거절되었습니다. 만료되었거나 틀린 토큰입니다. 새로 만들어 붙여 넣으십시오.',
    GithubArchiveResultCodes.repoNotFound =>
      '저장소를 찾지 못했습니다. 이름과 토큰의 저장소 범위를 확인하십시오.',
    GithubArchiveResultCodes.repoPublic =>
      '공개 저장소에는 기록을 올리지 않습니다. 비공개 저장소를 고르십시오.',
    GithubArchiveResultCodes.repoEmpty =>
      '저장소가 비어 있습니다. README 하나로 첫 커밋을 만든 뒤 다시 확인하십시오.',
    GithubArchiveResultCodes.noWriteAccess =>
      '토큰에 쓰기 권한이 없습니다. Contents 권한을 Read and write 로 주십시오.',
    GithubArchiveResultCodes.rateLimited => '시도가 너무 잦습니다. 잠시 뒤 다시 확인하십시오.',
    GithubArchiveResultCodes.serverError => '서버가 응답하지 못했습니다. 잠시 뒤 다시 확인하십시오.',
    GithubArchiveResultCodes.network => '연결되지 않았습니다. 망을 확인한 뒤 다시 확인하십시오.',
    GithubArchiveResultCodes.badResponse => '예상하지 못한 응답입니다. 잠시 뒤 다시 확인하십시오.',
    GithubArchiveResultCodes.headMoving =>
      '다른 곳에서 이 저장소에 올리는 중입니다. 잠시 뒤 다시 확인하십시오.',
    _ => throw ArgumentError.value(code, 'code', 'GitHub 결과 코드가 아니다'),
  };
}

/// 진척 FAILED 로 적는 o_08 사유 — 사람이 토큰 · 저장소를 고칠 것(엔진 카탈로그에 실패 문장이 있는 것)만 · 그 밖(입력 문제 = 망 0 ·
/// 망 · 서버 · 과속 · 응답 꼴) = 진척 그대로(결과 글자만) · 🔴 이미 VERIFIED 면 내리지 않는다(부르는 쪽).
const Set<String> kGithubArchiveConnectFailedCodes = <String>{
  GithubArchiveResultCodes.unauthorized,
  GithubArchiveResultCodes.repoNotFound,
  GithubArchiveResultCodes.repoPublic,
  GithubArchiveResultCodes.repoEmpty,
  GithubArchiveResultCodes.noWriteAccess,
};

/// 엔진 실패 종류 → 계약 코드(1:1) — 🔴 엔진만 하나: [GithubArchiveErrorKind.missingToken] = 입력 단계 몫(빈 칸) ·
/// 🆕 v1.51 [GithubArchiveErrorKind.nonFastForward](처음부터 한 번 더 한 뒤에도) = `GITHUB_HEAD_MOVING`(01 §59 · 미결 305).
String githubArchiveResultCodeOf(GithubArchiveErrorKind k) => switch (k) {
  GithubArchiveErrorKind.missingToken => GithubInputResultCodes.empty,
  GithubArchiveErrorKind.unauthorized => GithubArchiveResultCodes.unauthorized,
  GithubArchiveErrorKind.repoNotFound => GithubArchiveResultCodes.repoNotFound,
  GithubArchiveErrorKind.repoPublic => GithubArchiveResultCodes.repoPublic,
  GithubArchiveErrorKind.repoEmpty => GithubArchiveResultCodes.repoEmpty,
  GithubArchiveErrorKind.noWriteAccess =>
    GithubArchiveResultCodes.noWriteAccess,
  GithubArchiveErrorKind.rateLimited => GithubArchiveResultCodes.rateLimited,
  GithubArchiveErrorKind.serverError => GithubArchiveResultCodes.serverError,
  GithubArchiveErrorKind.network => GithubArchiveResultCodes.network,
  GithubArchiveErrorKind.badResponse => GithubArchiveResultCodes.badResponse,
  GithubArchiveErrorKind.nonFastForward => GithubArchiveResultCodes.headMoving,
};

/// 다시 해 볼 만한가 = 망 · 서버 · 과속 · 🆕 머리 움직임만(K457 — 그 밖 = 다시 눌러도 같다).
bool githubArchiveRetryable(String code) =>
    code == GithubArchiveResultCodes.rateLimited ||
    code == GithubArchiveResultCodes.serverError ||
    code == GithubArchiveResultCodes.network ||
    code == GithubArchiveResultCodes.headMoving;

/// 입력 문제 → 결과(망 0 · BLOCKED · 다시 붙여 넣어야 하므로 재시도 아님).
GithubArchiveOnboardingOutcome githubArchiveInputOutcome(String code) => (
  level: UiLevel.blocked,
  headline: GithubArchiveOnboardingText.input(code),
  reasonCode: code,
  retryable: false,
  tokenExpiresUtc: null,
);

/// 호출 실패 → 결과(망 · 서버 · 과속 = WATCH + 재시도 · 그 밖 = BLOCKED).
GithubArchiveOnboardingOutcome githubArchiveFailureOutcome(
  GithubArchiveErrorKind k,
) {
  final String code = githubArchiveResultCodeOf(k);
  if (GithubInputResultCodes.values.contains(code)) {
    return githubArchiveInputOutcome(code);
  }
  final bool retry = githubArchiveRetryable(code);
  return (
    level: retry ? UiLevel.watch : UiLevel.blocked,
    headline: GithubArchiveOnboardingText.failure(code),
    reasonCode: code,
    retryable: retry,
    tokenExpiresUtc: null,
  );
}

/// 통과(기한 = 토큰 만료 시각).
GithubArchiveOnboardingOutcome githubArchiveConnectedOutcome(
  DateTime? tokenExpiresUtc,
) => (
  level: UiLevel.ok,
  headline: GithubArchiveOnboardingText.connected,
  reasonCode: null,
  retryable: false,
  tokenExpiresUtc: tokenExpiresUtc,
);

// 🔵 꼴은 느슨하게(서버가 판정한다 — 꼴 검사는 빈칸 · 따옴표 · 주소 · 다른 종류 토큰 같은 «붙여넣기 실수»만 거른다).
final RegExp _blankOrQuote = RegExp('[\\s"\'`]');
// Fine-grained 토큰 = `github_pat_` + 영숫자 · 밑줄(지금 82자 — 길이는 느슨하게).
final RegExp _fineGrainedShape = RegExp(r'^github_pat_[A-Za-z0-9_]{30,240}$');
const String _classicPrefix = 'ghp_';

String? _tokenShape(String t) {
  if (t.startsWith(_classicPrefix)) return GithubInputResultCodes.classicToken;
  return _fineGrainedShape.hasMatch(t)
      ? null
      : GithubInputResultCodes.tokenInvalid;
}

/// 붙여 넣은 두 값의 첫 문제(`GithubInputResultCodes` · 없음 = null) — 빈 칸 → 빈칸 · 따옴표 → 저장소 꼴 → Classic → 토큰 꼴.
String? githubArchiveInputProblem({
  required String? repo,
  required String? token,
}) {
  final String r = repo?.trim() ?? '';
  final String t = token?.trim() ?? '';
  if (r.isEmpty || t.isEmpty) return GithubInputResultCodes.empty;
  if (_blankOrQuote.hasMatch(r) || _blankOrQuote.hasMatch(t)) {
    return GithubInputResultCodes.whitespace;
  }
  if (!isGithubRepoName(r)) return GithubInputResultCodes.repoInvalid;
  return _tokenShape(t);
}

/// 저장소 이름 칸 하나의 문제(붙여넣기 칸이 쓴다 · 없음 = null) — 빈 칸 → 빈칸 · 따옴표 → 꼴.
String? githubRepoProblem(String raw) {
  final String v = raw.trim();
  if (v.isEmpty) return GithubInputResultCodes.empty;
  if (_blankOrQuote.hasMatch(v)) return GithubInputResultCodes.whitespace;
  return isGithubRepoName(v) ? null : GithubInputResultCodes.repoInvalid;
}

/// 토큰 칸 하나의 문제(붙여넣기 칸이 쓴다 · 없음 = null) — 빈 칸 → 빈칸 · 따옴표 → Classic → 꼴.
String? githubTokenProblem(String raw) {
  final String v = raw.trim();
  if (v.isEmpty) return GithubInputResultCodes.empty;
  if (_blankOrQuote.hasMatch(v)) return GithubInputResultCodes.whitespace;
  return _tokenShape(v);
}

final RegExp _expiryShape = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2}):(\d{2})\s*(UTC|GMT|Z|[+-]\d{2}:?\d{2})$',
);

/// 응답 머리 `github-authentication-token-expiration` 날글자 → UTC 시각(만료 없음 · 꼴이 틀림 = null).
/// 꼴 = `2026-12-31 15:00:00 UTC` · `… +0900` · `… +09:00` · `…Z`(GitHub 은 날짜 · 시각 · 시간대를 준다 — 시간대 표기는 둘 다 받는다).
/// 🔵 못 읽음 = null(기한 없음으로 적는다 — 그래도 만료 뒤 401 은 일일 아카이브 실패 → `BACKUP_STALE` 로 드러난다).
DateTime? githubTokenExpiryUtc(String? raw) {
  if (raw == null) return null;
  final RegExpMatch? m = _expiryShape.firstMatch(raw.trim());
  if (m == null) return null;
  final List<int> f = <int>[for (int i = 1; i <= 6; i++) int.parse(m[i]!)];
  final DateTime local = DateTime.utc(f[0], f[1], f[2], f[3], f[4], f[5]);
  // 넘친 날짜(2월 30일 · 25시)는 받지 않는다.
  if (local.year != f[0] ||
      local.month != f[1] ||
      local.day != f[2] ||
      local.hour != f[3] ||
      local.minute != f[4] ||
      local.second != f[5]) {
    return null;
  }
  final String zone = m[7]!;
  if (zone == 'UTC' || zone == 'GMT' || zone == 'Z') return local;
  final String digits = zone.substring(1).replaceAll(':', '');
  final int hh = int.parse(digits.substring(0, 2));
  final int mm = int.parse(digits.substring(2));
  if (hh > 14 || mm > 59) return null;
  final Duration offset = Duration(hours: hh, minutes: mm);
  return zone.startsWith('-') ? local.add(offset) : local.subtract(offset);
}

/// 🔴 저장소 이름 자리 — 금고 밖 · 원장 밖(01 §8 362 ⓐ · 금고 값 = 백업 시크릿 스캔의 정확 값) · 앱 `noBackup` 폴더의 작은 JSON 파일
/// (`{"repo": "소유자/이름"}`) · 쓰기 = 임시 파일 → 이름 바꿈 · 읽기 = 없음 · 꼴 틀림 = null.
class GithubArchiveRepoFile {
  /// 만든다 — [path] = 파일 경로(폴더는 쓸 때 만든다).
  GithubArchiveRepoFile(this.path);

  /// 파일 경로.
  final String path;

  /// 저장된 저장소 이름(없음 · 꼴 틀림 = null).
  Future<String?> read() async {
    final File f = File(path);
    if (!f.existsSync()) return null;
    try {
      final Object? j = jsonDecode(await f.readAsString());
      final Object? repo = j is Map<String, Object?> ? j['repo'] : null;
      return repo is String && isGithubRepoName(repo) ? repo : null;
    } on FormatException {
      return null;
    }
  }

  /// [repo] 를 둔다 — 🔴 꼴이 아니면 [ArgumentError](쓰기 0 · 값 생략).
  Future<void> write(String repo) async {
    if (!isGithubRepoName(repo)) {
      throw ArgumentError.value(repo.length, 'repo', '`소유자/이름` 꼴이 아니다(길이)');
    }
    final File f = File(path);
    await f.parent.create(recursive: true);
    final File tmp = File('$path.tmp');
    await tmp.writeAsString(
      jsonEncode(<String, String>{'repo': repo}),
      flush: true,
    );
    await tmp.rename(path);
  }

  /// 지운다(없으면 그대로).
  Future<void> delete() async {
    final File f = File(path);
    if (f.existsSync()) await f.delete();
  }

  @override
  String toString() => 'GithubArchiveRepoFile';
}

/// 저장소 이름 · 토큰을 둔다(o_08 통과 뒤에만 부른다 · 앞뒤 빈칸 뗌) — 🔴 꼴이 아니면 [ArgumentError](쓰기 0) · 차례 = 이름 파일 →
/// 금고 · 금고 실패 = 이름 파일을 앞 값으로 되돌리고 그대로 던진다(옛 토큰 + 새 이름으로 남지 않게).
Future<void> storeGithubArchiveConnection(
  SecretVault vault,
  GithubArchiveRepoFile repoFile, {
  required String repo,
  required String token,
}) async {
  if (githubArchiveInputProblem(repo: repo, token: token) != null) {
    throw ArgumentError('GitHub 저장소 · 토큰 꼴이 아니다(값 생략)');
  }
  final String? before = await repoFile.read();
  await repoFile.write(repo.trim());
  try {
    await vault.write(GithubArchiveRemote.tokenId, token.trim());
  } on Object {
    try {
      if (before == null) {
        await repoFile.delete();
      } else {
        await repoFile.write(before);
      }
    } on Object {
      // 되돌리기 실패 = 원래 실패를 그대로 던진다(이름만 남아도 토큰이 없으면 원격은 `missingToken`).
    }
    rethrow;
  }
}

/// 후보 금고 — 붙여 넣은 토큰만 읽힌다(쓰기 · 지우기 = 거절 · 🔴 `toString` 에 값 0).
final class _CandidateVault implements SecretVault {
  _CandidateVault(this._token);

  final String _token;

  @override
  Future<String?> read(SecretId id) async =>
      id == GithubArchiveRemote.tokenId ? _token : null;

  @override
  Future<void> write(SecretId id, String value) async =>
      throw const SecretVaultError('후보 금고는 쓰지 않는다');

  @override
  Future<void> delete(SecretId id) async =>
      throw const SecretVaultError('후보 금고는 지우지 않는다');

  @override
  Future<Set<SecretId>> ids() async => <SecretId>{GithubArchiveRemote.tokenId};

  @override
  String toString() => '_CandidateVault(1)';
}

/// o_08 흐름(R308) — 어댑터 설정은 [GithubArchiveRemote] 와 같다.
class GithubArchiveOnboarding {
  /// 만든다.
  GithubArchiveOnboarding(
    this._http, {
    this.apiBase,
    this.timeout = const Duration(seconds: 30),
    this.backoff = const <Duration>[Duration(seconds: 1), Duration(seconds: 2)],
    this.sleep,
  });

  final http.Client _http;

  /// API 바탕(없음 = 기본).
  final Uri? apiBase;

  /// 시도 한 번의 상한.
  final Duration timeout;

  /// 재시도 전 기다림.
  final List<Duration> backoff;

  /// 기다리기(시험).
  final GithubArchiveSleep? sleep;

  /// o_08 연결 확인 — 통과 = [githubArchiveConnectedOutcome](🔴 저장 = 부르는 쪽이 이 뒤에만 [storeGithubArchiveConnection]).
  Future<GithubArchiveOnboardingOutcome> connect({
    required String? repo,
    required String? token,
  }) async {
    final String? input = githubArchiveInputProblem(repo: repo, token: token);
    if (input != null) return githubArchiveInputOutcome(input);
    final GithubArchiveRemote remote = GithubArchiveRemote(
      _http,
      _CandidateVault(token!.trim()),
      repo: repo!.trim(),
      apiBase: apiBase,
      timeout: timeout,
      backoff: backoff,
      sleep: sleep,
    );
    for (int attempt = 1; ; attempt++) {
      try {
        final GithubArchiveRepoInfo info = await remote.probe();
        // 🔴 공개 = 쓰기 0 · 커밋 0 = 얹을 머리 없음(쓰기 0).
        if (!info.private) {
          return githubArchiveFailureOutcome(GithubArchiveErrorKind.repoPublic);
        }
        if (info.headSha == null) {
          return githubArchiveFailureOutcome(GithubArchiveErrorKind.repoEmpty);
        }
        await remote.commit(
          const {},
          message: kGithubArchiveOnboardingCommitMessage,
        );
        return githubArchiveConnectedOutcome(
          githubTokenExpiryUtc(info.tokenExpiration),
        );
      } on GithubArchiveError catch (e) {
        // 머리가 그사이 움직였다 = 처음부터 한 번 더(빈 커밋 = 멱등 · 덮지 않는다).
        if (e.kind == GithubArchiveErrorKind.nonFastForward && attempt < 2) {
          continue;
        }
        return githubArchiveFailureOutcome(e.kind);
      }
    }
  }

  @override
  String toString() => 'GithubArchiveOnboarding';
}
