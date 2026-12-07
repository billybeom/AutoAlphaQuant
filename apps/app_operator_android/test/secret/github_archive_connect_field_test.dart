// 🆕 R308 — o_08 GitHub 데이터 저장소 칸(설계 13 §8 R308 · 계약 v1.48 01 §56 K451 · 05 §4 6원칙). 값 = 이어 붙인 연습 값만.
//
// 🔵 잡는 것: ① 붙여넣기 → 토큰 = 엔진 마스킹(«앞4…뒤4») · 저장소 이름 = 그대로(사람이 고른 저장소 확인) · 토큰 전체 값은 화면 0
//    ② 넘김 = 지금 값(앞뒤 빈칸 뗌) ③ 🔴 꼴 틀림(주소 · 빈칸 · Classic 토큰 · 짧은 값) = 쥐지 않는다 + 엔진 글자 알림(앞 값 그대로)
//    ④ 클립보드 비었음 · 못 읽음 알림 ⑤ 저장 뒤 비움 · 내려가면 넘김에서 떨어진다 · 넘김이 바뀌면 옮겨 붙는다 · 캡처 막기 ⑥ 60초 정리
//    ⑦ 슬롯 빌더 = 이 칸(실행 묶음의 넘김 · 클립보드 · 캡처 막기).

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart'
    show operatorSlotBuilder;
import 'package:app_operator_android/app/secure_screen.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/secret/github_archive_connect_field.dart';
import 'package:app_operator_android/secret/secret_handoff.dart';
import 'package:core_engine/core_engine.dart' show maskSecret;
import 'package:data_sync/data_sync.dart' show GithubArchiveOnboardingText;
import 'package:domain_contracts/domain_contracts.dart'
    show GithubInputResultCodes, OnboardingSlotIds;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/support.dart';

const String _repo = 'aaq-owner/aaq-archive';
final String _token = 'github_pat_${'R' * 22}_${'3' * 59}';

void main() {
  tearDownAll(deleteTempDirs);

  late String? board;
  late bool boardThrows;
  late List<String> writes;
  late List<bool> secureCalls;
  late SecretHandoff handoff;
  late ClipboardJanitor janitor;

  setUp(() {
    board = null;
    boardThrows = false;
    writes = <String>[];
    secureCalls = <bool>[];
    handoff = SecretHandoff();
    janitor = ClipboardJanitor(
      after: const Duration(seconds: 60),
      read: () async => board,
      write: (String t) async {
        writes.add(t);
        board = t;
      },
    );
  });

  Widget field(SecretHandoff h) => GithubArchiveConnectField(
    handoff: h,
    janitor: janitor,
    secure: SecureScreen((bool on) async => secureCalls.add(on)),
    readClipboard: () async =>
        boardThrows ? throw StateError('클립보드 못 읽음') : board,
  );

  Future<void> pump(WidgetTester tester, {Widget? other}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: other ?? field(handoff)),
        ),
      ),
    );
  }

  Future<void> paste(
    WidgetTester tester,
    GithubArchivePasteField f,
    String? value,
  ) async {
    board = value;
    await tester.tap(find.byKey(Key('m4-github-${f.name}-paste')));
    await tester.pump();
  }

  String shown(WidgetTester tester, GithubArchivePasteField f) =>
      tester.widget<Text>(find.byKey(Key('m4-github-${f.name}-shown'))).data!;

  String? note(WidgetTester tester, GithubArchivePasteField f) {
    final Finder n = find.byKey(Key('m4-github-${f.name}-note'));
    return n.evaluate().isEmpty ? null : tester.widget<Text>(n).data;
  }

  Future<void> drain(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 61));

  String allText(WidgetTester tester) => tester
      .widgetList<Text>(find.byType(Text))
      .map((Text t) => t.data ?? '')
      .join('\n');

  testWidgets(
    '🔴 붙여넣기 → 토큰 = 마스킹 · 저장소 이름 = 그대로 · 넘김 = 지금 값(빈칸 뗌) · 토큰 전체 값은 화면 0',
    (WidgetTester tester) async {
      await pump(tester);
      expect(
        shown(tester, GithubArchivePasteField.repo),
        GithubArchiveFieldLabels.empty,
      );
      expect(
        shown(tester, GithubArchivePasteField.token),
        GithubArchiveFieldLabels.empty,
      );
      expect(handoff.githubArchiveDraft(), (repo: null, token: null));
      await paste(tester, GithubArchivePasteField.repo, '  $_repo ');
      await paste(tester, GithubArchivePasteField.token, '$_token\n');
      expect(shown(tester, GithubArchivePasteField.repo), _repo);
      expect(shown(tester, GithubArchivePasteField.token), maskSecret(_token));
      expect(shown(tester, GithubArchivePasteField.token), 'gith…3333');
      expect(handoff.githubArchiveDraft(), (repo: _repo, token: _token));
      final String all = allText(tester);
      expect(all, contains(GithubArchiveFieldLabels.guide));
      expect(all, contains(GithubArchiveFieldLabels.repo));
      expect(all, contains(GithubArchiveFieldLabels.token));
      expect(all, isNot(contains(_token)));
      expect(find.byType(TextField), findsNothing);
      await drain(tester);
    },
  );

  testWidgets('🔴 꼴 틀림 = 쥐지 않는다 · 엔진 글자 알림 · 앞 값 그대로 · 맞는 값 = 알림 사라짐', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    await paste(tester, GithubArchivePasteField.repo, _repo);
    await paste(
      tester,
      GithubArchivePasteField.repo,
      'https://github.com/$_repo',
    );
    expect(
      note(tester, GithubArchivePasteField.repo),
      GithubArchiveOnboardingText.input(GithubInputResultCodes.repoInvalid),
    );
    expect(handoff.githubArchiveDraft()!.repo, _repo);
    await paste(tester, GithubArchivePasteField.token, 'ghp_${'a' * 36}');
    expect(
      note(tester, GithubArchivePasteField.token),
      GithubArchiveOnboardingText.input(GithubInputResultCodes.classicToken),
    );
    expect(handoff.githubArchiveDraft()!.token, isNull);
    await paste(tester, GithubArchivePasteField.token, 'github_pat_ x');
    expect(
      note(tester, GithubArchivePasteField.token),
      GithubArchiveOnboardingText.input(GithubInputResultCodes.whitespace),
    );
    await paste(tester, GithubArchivePasteField.token, 'github_pat_short');
    expect(
      note(tester, GithubArchivePasteField.token),
      GithubArchiveOnboardingText.input(GithubInputResultCodes.tokenInvalid),
    );
    expect(handoff.githubArchiveDraft()!.token, isNull);
    await paste(tester, GithubArchivePasteField.token, _token);
    expect(note(tester, GithubArchivePasteField.token), isNull);
    expect(note(tester, GithubArchivePasteField.repo), isNotNull);
    await paste(tester, GithubArchivePasteField.repo, _repo);
    expect(note(tester, GithubArchivePasteField.repo), isNull);
    expect(handoff.githubArchiveDraft(), (repo: _repo, token: _token));
    await drain(tester);
  });

  testWidgets('클립보드 비었음 · 못 읽음 = 알림 · 값 0', (WidgetTester tester) async {
    await pump(tester);
    await paste(tester, GithubArchivePasteField.repo, null);
    expect(
      note(tester, GithubArchivePasteField.repo),
      GithubArchiveFieldLabels.clipboardEmpty,
    );
    await paste(tester, GithubArchivePasteField.token, '');
    expect(
      note(tester, GithubArchivePasteField.token),
      GithubArchiveFieldLabels.clipboardEmpty,
    );
    boardThrows = true;
    await paste(tester, GithubArchivePasteField.repo, _repo);
    expect(
      note(tester, GithubArchivePasteField.repo),
      GithubArchiveFieldLabels.clipboardEmpty,
    );
    expect(handoff.githubArchiveDraft(), (repo: null, token: null));
    expect(writes, isEmpty);
  });

  testWidgets('🔴 저장 뒤 비움 · 내려가면 넘김에서 떨어진다 · 캡처 막기 켬/끔 · 60초 정리', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    expect(secureCalls, <bool>[true]);
    await paste(tester, GithubArchivePasteField.repo, _repo);
    await paste(tester, GithubArchivePasteField.token, _token);
    handoff.clearGithubArchiveAfterSave();
    await tester.pump();
    expect(handoff.githubArchiveDraft(), (repo: null, token: null));
    expect(
      shown(tester, GithubArchivePasteField.token),
      GithubArchiveFieldLabels.empty,
    );
    expect(
      shown(tester, GithubArchivePasteField.repo),
      GithubArchiveFieldLabels.empty,
    );
    await tester.pump(const Duration(seconds: 61));
    await tester.pump();
    expect(writes, <String>['']);
    await pump(tester, other: const SizedBox.shrink());
    expect(handoff.githubArchiveDraft(), isNull);
    expect(secureCalls, <bool>[true, false]);
  });

  testWidgets('🔴 넘김이 바뀌면 = 옛 넘김에서 떨어지고 값 비움 · 새 넘김에 붙는다', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    await paste(tester, GithubArchivePasteField.repo, _repo);
    final SecretHandoff other = SecretHandoff();
    await pump(tester, other: field(other));
    expect(handoff.githubArchiveDraft(), isNull);
    expect(other.githubArchiveDraft(), (repo: null, token: null));
    await drain(tester);
  });

  test('🔴 넘김 — 나중에 붙은 칸이 이긴다 · 떨어짐은 자기 자리일 때만(옛 칸이 내려가도 새 칸 그대로)', () {
    final _Draft a = _Draft('a');
    final _Draft b = _Draft('b');
    handoff.attachGithubArchive(a);
    handoff.attachGithubArchive(b);
    handoff.detachGithubArchive(a);
    expect(handoff.githubArchiveDraft(), (repo: 'b', token: 'b'));
    handoff.clearGithubArchiveAfterSave();
    expect(b.cleared, 1);
    expect(a.cleared, 0);
    handoff.detachGithubArchive(b);
    expect(handoff.githubArchiveDraft(), isNull);
    handoff.clearGithubArchiveAfterSave();
    expect(b.cleared, 1);
  });

  test('슬롯 빌더 — SECRET_GITHUB_ARCHIVE = 이 칸(실행 묶음의 넘김 · 클립보드 · 캡처 막기)', () {
    final LedgerFiles f = openFiles(
      tempLedgerDir(),
      FakeClock(DateTime.utc(2026, 12, 8)),
    );
    addTearDown(f.close);
    final OperatorRuntime rt = OperatorRuntime(
      files: f,
      clock: FakeClock(DateTime.utc(2026, 12, 8)),
    );
    final Widget w = operatorSlotBuilder(rt)(OnboardingSlotIds.githubArchive);
    expect(w, isA<GithubArchiveConnectField>());
    final GithubArchiveConnectField g = w as GithubArchiveConnectField;
    expect(identical(g.handoff, rt.secrets), isTrue);
    expect(identical(g.janitor, rt.clipboard), isTrue);
    expect(identical(g.secure, rt.secure), isTrue);
  });
}

final class _Draft implements GithubArchiveDraftSource {
  _Draft(this.v);

  final String v;
  int cleared = 0;

  @override
  ({String? repo, String? token}) current() => (repo: v, token: v);

  @override
  void clear() => cleared++;
}
