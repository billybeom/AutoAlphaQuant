// 🆕 R308 — o_08 GitHub 데이터 저장소 칸 — 저장소 이름(`소유자/이름`) + Fine-grained 토큰 붙여넣기(설계 13 §8 R308 · 계약 v1.48
// 01 §56 K451 · 슬롯 `SECRET_GITHUB_ARCHIVE` · 05 §4 6원칙 — healthchecks 칸 `healthchecks_connect_field.dart` 와 같은 꼴).
//
// 🔴 원칙 1 붙여넣기만(글자 입력 칸 0) · 클립보드 60초 정리 · 원칙 2 표시 = 토큰은 엔진 마스킹(«앞4…뒤4») · 저장소 이름은 그대로
//    (비밀이 아니고 사람이 고른 저장소를 눈으로 확인해야 한다 — 이 칸 밖(결과 · 기록 · 로그)에는 싣지 않는다 · K456).
// 🔴 원칙 3 값 = 이 위젯 상태에만([SecretHandoff] 는 가리킬 뿐) · 원칙 4 저장 = «연결 확인» 통과 뒤(이 위젯은 저장하지 않는다).
// 🔴 원칙 6 형식 감지 거부 — 꼴이 틀린 값(주소 · 빈칸 · Classic 토큰)은 쥐지 않는다(붙여넣는 순간 버리고 엔진 글자로 알림).
// 🔴 이 칸이 서 있는 동안 캡처 막기(FLAG_SECURE · `SecureScope`).

import 'package:core_engine/core_engine.dart' show maskSecret;
import 'package:data_sync/data_sync.dart'
    show GithubArchiveOnboardingText, githubRepoProblem, githubTokenProblem;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard;

import '../app/secure_screen.dart' show SecureScope, SecureScreen;
import 'secret_handoff.dart';

/// 🔴 이 위젯의 글자(조립 앱 몫 — 계약 VM 밖의 플랫폼 칸).
abstract final class GithubArchiveFieldLabels {
  /// 저장소 이름.
  static const String repo = '저장소 이름(소유자/이름)';

  /// 토큰.
  static const String token = 'Fine-grained 토큰';

  /// 빈 칸.
  static const String empty = '비어 있음';

  /// 붙여넣기 버튼.
  static const String paste = '붙여넣기';

  /// 클립보드 비었음.
  static const String clipboardEmpty = '클립보드가 비어 있습니다. 값을 복사한 뒤 다시 누르세요.';

  /// 안내(늘).
  static const String guide =
      '값은 붙여넣기로만 입력할 수 있습니다. 복사한 값은 60초 뒤 클립보드에서 지웁니다. «연결 확인»에 성공해야 저장됩니다.';
}

/// 칸 둘.
enum GithubArchivePasteField {
  /// 저장소 이름(`소유자/이름`).
  repo,

  /// Fine-grained 토큰.
  token,
}

/// o_08 GitHub 데이터 저장소 칸.
class GithubArchiveConnectField extends StatefulWidget {
  /// 만든다.
  const GithubArchiveConnectField({
    super.key,
    required this.handoff,
    required this.janitor,
    required this.secure,
    this.readClipboard = _readClipboard,
  });

  /// 연결 확인 동작으로의 넘김.
  final SecretHandoff handoff;

  /// 클립보드 정리.
  final ClipboardJanitor janitor;

  /// 캡처 막기.
  final SecureScreen secure;

  /// 클립보드 읽기(시험 = 가짜).
  final Future<String?> Function() readClipboard;

  static Future<String?> _readClipboard() async =>
      (await Clipboard.getData(Clipboard.kTextPlain))?.text;

  @override
  State<GithubArchiveConnectField> createState() =>
      _GithubArchiveConnectFieldState();
}

class _GithubArchiveConnectFieldState extends State<GithubArchiveConnectField>
    implements GithubArchiveDraftSource {
  String? _repo;
  String? _token;
  final Map<GithubArchivePasteField, String> _notes =
      <GithubArchivePasteField, String>{};

  @override
  void initState() {
    super.initState();
    widget.handoff.attachGithubArchive(this);
  }

  @override
  void didUpdateWidget(GithubArchiveConnectField old) {
    super.didUpdateWidget(old);
    if (!identical(old.handoff, widget.handoff)) {
      old.handoff.detachGithubArchive(this);
      _wipe();
      widget.handoff.attachGithubArchive(this);
    }
  }

  @override
  void dispose() {
    widget.handoff.detachGithubArchive(this);
    _wipe();
    super.dispose();
  }

  void _wipe() {
    _repo = null;
    _token = null;
    _notes.clear();
  }

  @override
  ({String? repo, String? token}) current() => (repo: _repo, token: _token);

  @override
  void clear() {
    if (!mounted) return;
    setState(_wipe);
  }

  static String? _problem(GithubArchivePasteField f, String raw) => switch (f) {
    GithubArchivePasteField.repo => githubRepoProblem(raw),
    GithubArchivePasteField.token => githubTokenProblem(raw),
  };

  Future<void> _paste(GithubArchivePasteField field) async {
    String? raw;
    try {
      raw = await widget.readClipboard();
    } on Object {
      raw = null;
    }
    if (!mounted) return;
    if (raw == null || raw.isEmpty) {
      setState(() => _notes[field] = GithubArchiveFieldLabels.clipboardEmpty);
      return;
    }
    widget.janitor.pasted(raw);
    final String? p = _problem(field, raw);
    setState(() {
      if (p != null) {
        // 🔴 틀린 값은 쥐지 않는다(앞에 쥔 값도 그대로 둔다 — 그 칸만 알림).
        _notes[field] = GithubArchiveOnboardingText.input(p);
        return;
      }
      _notes.remove(field);
      final String v = raw!.trim();
      switch (field) {
        case GithubArchivePasteField.repo:
          _repo = v;
        case GithubArchivePasteField.token:
          _token = v;
      }
    });
  }

  String _shown(GithubArchivePasteField f) => switch (f) {
    GithubArchivePasteField.repo => _repo ?? GithubArchiveFieldLabels.empty,
    GithubArchivePasteField.token =>
      _token == null ? GithubArchiveFieldLabels.empty : maskSecret(_token!),
  };

  static String _label(GithubArchivePasteField f) => switch (f) {
    GithubArchivePasteField.repo => GithubArchiveFieldLabels.repo,
    GithubArchivePasteField.token => GithubArchiveFieldLabels.token,
  };

  Widget _row(BuildContext context, GithubArchivePasteField f) {
    final String? note = _notes[f];
    return Padding(
      key: Key('m4-github-${f.name}'),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(_label(f)),
                    Text(
                      _shown(f),
                      key: Key('m4-github-${f.name}-shown'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              TextButton(
                key: Key('m4-github-${f.name}-paste'),
                onPressed: () => _paste(f),
                child: const Text(GithubArchiveFieldLabels.paste),
              ),
            ],
          ),
          if (note != null)
            Text(
              note,
              key: Key('m4-github-${f.name}-note'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SecureScope(
    screen: widget.secure,
    child: Column(
      key: const Key('m4-github-connect'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final GithubArchivePasteField f in GithubArchivePasteField.values)
          _row(context, f),
        const Text(GithubArchiveFieldLabels.guide),
      ],
    ),
  );
}
