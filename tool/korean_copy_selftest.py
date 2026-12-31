#!/usr/bin/env python3
"""korean_copy.py(새 한글 문구를 다듬었는지 지키는 도구) 자가 시험 — 설계 13 §8 R492.

무엇을 하나: 작은 가짜 git 저장소를 임시 폴더에 만들고 도구를 그대로 부른다.
  새 문구만 골라내는가 · 다듬기 전에는 커밋과 푸시가 막히는가 · 다듬으면 지나가는가 · 상관없는 명령은 건드리지 않는가.
어떻게 부르나: python3 tool/korean_copy_selftest.py   (성공 = exit 0 · 저장소 파일은 건드리지 않는다)
"""
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

TOOL = Path(__file__).resolve().parent / 'korean_copy.py'
sys.stdout.reconfigure(encoding='utf-8')
bad = 0


def check(name, passed, detail=''):
    global bad
    print(('✓ ' if passed else '✗ ') + name + ('' if passed or not detail else f' — {detail}'))
    bad += not passed


work = Path(tempfile.mkdtemp())
repo = work / 'app'
lib = repo / 'packages/ui_x/lib'


def git(*args):
    subprocess.run(['git', '-C', str(repo), '-c', 'user.name=t', '-c', 'user.email=t@example.com', *args],
                   check=True, capture_output=True)


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding='utf-8', newline='\n')


def tool(*args, stdin=None):
    p = subprocess.run([sys.executable, str(repo / 'tool/korean_copy.py'), *args], cwd=repo,
                       capture_output=True, encoding='utf-8', input=stdin)
    return p.returncode, p.stdout + p.stderr


def listed():
    out = work / 'list.txt'
    tool('list', '--out', str(out))
    return out.read_text(encoding='utf-8').splitlines()


def hook(command):
    """막으면 그 까닭, 지나가면 '' · 말만 남기면 'message: …'."""
    _, out = tool('hook', stdin=json.dumps({'cwd': str(work), 'tool_input': {'command': command}}))
    if not out.strip():
        return ''
    reply = json.loads(out)
    return reply.get('hookSpecificOutput', {}).get('permissionDecisionReason') or 'message: ' + reply['systemMessage']


try:
    # ── main: 이미 있던 문구 ─────────────────────────────────────────────────
    write(repo / 'tool/korean_copy.py', TOOL.read_text(encoding='utf-8'))
    write(lib / 'a.dart', "const a = '있던 문구입니다.';\n")
    write(lib / 'b.dart', "const b = '다른 파일에 있던 문구입니다.';\n")
    git('init', '-q', '-b', 'main')
    git('add', '-A')
    git('commit', '-q', '-m', 'base')
    git('update-ref', 'refs/remotes/origin/main', 'HEAD')
    git('switch', '-q', '-c', 'work')
    got = listed()
    check('바뀐 것이 없으면 새 문구 0', got == [], got)

    # ── 새 문구 고르기 ───────────────────────────────────────────────────────
    write(lib / 'a.dart', '''\
// 주석의 '한글'은 보지 않는다.
const a = '있던 문구입니다.';
const copied = '다른 파일에 있던 문구입니다.';
final joined = '두 줄로 나눠 쓴 '
    // 사이의 주석
    '문구 $count개입니다.';
final nested = '바깥 ${ok ? '안쪽 문구' : ''} 글';
void f() => throw StateError('개발자만 보는 오류');
''')
    write(lib / 'a.g.dart', "const g = '생성된 코드';\n")
    write(repo / 'packages/ui_x/test/a_test.dart', "const t = '시험 이름';\n")
    write(repo / 'apps/x/android/app/src/main/res/values/strings.xml', '<resources><!-- 주석 --><string name="n">알림 채널</string></resources>\n')
    want = ['두 줄로 나눠 쓴 문구 {count}개입니다.', '바깥 {ok ? \'안쪽 문구\' : \'\'} 글', '안쪽 문구', '알림 채널']
    got = listed()
    check('새 문구만 · 붙여 쓴 글은 한 글로', sorted(got) == sorted(want), got)

    # ── 다듬기 전 ────────────────────────────────────────────────────────────
    path = repo.as_posix()
    commit = f"cd {path} && git add -A && git commit -q -F - <<'EOF'\n글\nEOF"
    got = hook(commit)
    check('다듬기 전에는 커밋이 막히고 할 일이 나온다', '4개를 아직' in got and 'done <final.md>' in got, got)

    # ── 어느 폴더의 커밋인가 ─────────────────────────────────────────────────
    spec = importlib.util.spec_from_file_location('korean_copy', TOOL)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    here, there = os.path.normpath(path), str(work)
    for name, command, cwd, targets in (
        ('cd 뒤 커밋', commit, there, [here]),
        ('따옴표 친 폴더', f'cd "{path}"; git commit -m x', there, [here]),
        ('변수로 정한 폴더', f'W={path}; cd "$W" && git commit -m x', there, [here]),
        ('git -C 푸시', f'git -C {path} push -u origin work', there, [here]),
        ('PowerShell', f"$w = '{path}'; Set-Location $w; git commit -m x", there, [here]),
        ('이미 그 폴더 안', 'git -c core.autocrlf=false commit -m x', here, [here]),
        ('커밋이 아닌 명령', f'cd {path} && git log --grep commit && git status', there, []),
        ('다른 폴더의 커밋', f'cd {path} && ls; cd {work.as_posix()} && git commit -m x', there, [there]),
        ('값을 모르는 폴더', 'T=$(mktemp -d); cd $T; git init; git commit -m x', here, []),
        ('모르는 폴더 뒤의 절대 경로', f'cd $T; ls\ncd {path}\ngit commit -m x', there, [here]),
        ('앞에 붙인 환경 변수', 'GIT_EDITOR=true LANG=C git commit --amend', here, [here]),
        ('글로만 든 커밋', "echo 'a; git commit'; cat > a.py <<'E'\nrun('x')\ngit commit\nE\nls", here, []),
        ('heredoc 뒤의 커밋', "cat > m <<'E' && git add m\ncd /tmp\nE\ngit commit -F m", here, [here]),
    ):
        got = module.git_targets(command, cwd)
        check(f'폴더 찾기: {name}', got == targets, got)
    check('이 도구가 없는 폴더는 건드리지 않는다', module.app_root(there) is None and module.app_root(str(lib)) == str(repo))

    # ── 다듬음으로 적기 ──────────────────────────────────────────────────────
    final = work / 'final.md'
    write(final, '\n'.join(want[:3]) + '\n<!-- HUMANIZE-SUMMARY\n  before: 알림 채널\n-->\n')
    code, out = tool('done', str(final))
    check('플러그인 글에 없는 문구가 있으면 적지 않는다(요약의 옛 글은 치지 않는다)', code == 1 and '없는 문구 1개' in out and len(listed()) == 4, out)
    code, out = tool('done', str(final), '--by-hand', '안드로이드 설정 화면의 이름')
    check('까닭을 적으면 손으로 정한 문구도 적는다', code == 0 and listed() == [], out)
    got = hook(commit)
    check('다듬은 뒤에는 커밋이 지나간다', got == '', got)
    write(lib / 'a.dart', "const a = '있던 문구입니다.';\nconst z = '그 뒤에 더한 문구';\n")
    check('그 뒤에 더한 문구는 다시 막는다', '1개를 아직' in hook(commit))

    # ── main 을 합치는 중 ────────────────────────────────────────────────────
    write(lib / 'a.dart', "const a = '있던 문구입니다.';\n")
    git('add', '-A')
    git('commit', '-q', '-m', 'work')
    git('switch', '-q', 'main')
    write(lib / 'c.dart', "const c = '남이 main 에 넣은 문구';\n")
    git('add', '-A')
    git('commit', '-q', '-m', 'other')
    git('switch', '-q', 'work')
    git('merge', '-q', '--no-commit', '--no-ff', 'main')
    got = hook(commit)
    check('합치는 쪽의 문구는 새 문구가 아니다', got == '', got)

    # ── 검사가 돌지 못할 때 ──────────────────────────────────────────────────
    git('update-ref', '-d', 'refs/remotes/origin/main')
    check('검사하지 못하면 막지 않고 말한다', hook(commit).startswith('message: 새 한글 문구 검사'))
finally:
    shutil.rmtree(work, ignore_errors=True)

print('✅ 자가 시험 통과' if not bad else f'❌ 자가 시험 실패 {bad}건')
sys.exit(1 if bad else 0)
