#!/usr/bin/env python3
"""korean_copy.py — 새로 넣은 한글 문구를 Humanize korean 으로 다듬었는지 지킨다(규칙 글 = docs/COPY_STYLE.md).

무엇을 하나:
  python tool/korean_copy.py                      main 에 없던 한글 문구 가운데 아직 다듬지 않은 것을 보여 준다
  python tool/korean_copy.py list --out 01.txt    그 문구를 한 줄에 하나씩 파일로 쓴다(플러그인에 넣을 글)
  python tool/korean_copy.py done final.md        플러그인이 낸 글(final.md)과 코드의 문구를 맞대고 «다듬음»으로 적는다
      … --by-hand "이유"                          플러그인 글과 다르게 고친 문구가 있을 때. 이유를 같이 적는다
  python tool/korean_copy.py hook                 Claude Code 훅: git commit · git push 앞에서 불린다

보는 것 = packages/*/lib · apps/*/{lib,android,ios,assets} 의 문자열(주석 · 시험 · 픽스처 · 생성 코드 · 개발용 오류는 뺀다).
견주는 자리 = origin/main 과 갈라진 커밋. 합치는 중이면 합치는 쪽의 문구도 «있던 것»으로 본다.
다듬음 기록 = 그 작업 폴더의 git 자리(korean_copy_done.jsonl). 커밋되지 않는다.
자가 시험 = python tool/korean_copy_selftest.py

🔴 통과시키려고 다듬지 않은 문구를 «다듬음»으로 적지 말 것.
"""
import json
import os
import re
import subprocess
import sys

HANGUL = re.compile('[가-힣]')
WANTED = re.compile(r'^(packages/[^/]+/lib|apps/[^/]+/(lib|android|ios|assets))/.*\.(dart|arb|kt|swift|xml|plist|strings)$')
SKIPPED = re.compile(r'\.(g|freezed|mocks)\.dart$|/generated/|/app_localizations')
DEV_ONLY = re.compile(r'(throw |Error\(|Exception\(|assert\(|debugPrint\(|_log|\.log\(|reason:|developer)[^;]*$')
RECORD = 'korean_copy_done.jsonl'
SHOWN = 40


class CannotCheck(Exception):
    pass


# ── 문자열 뽑기 ─────────────────────────────────────────────────────────────
def lex(src):
    """Dart · Kotlin · Swift 원문에서 한글이 든 문자열을 (줄, 글, 앞 코드)로 낸다. 붙여 쓴 문자열은 한 글로 잇는다."""
    found, inner, n = [], [], len(src)

    def skip(i):
        while i < n:
            if src[i].isspace():
                i += 1
            elif src.startswith('//', i):
                j = src.find('\n', i)
                i = n if j < 0 else j
            elif src.startswith('/*', i):
                j = src.find('*/', i)
                i = n if j < 0 else j + 2
            else:
                break
        return i

    def read(i, raw):
        q = src[i]
        end = q * 3 if src.startswith(q * 3, i) else q
        i += len(end)
        out = []
        while i < n:
            if src.startswith(end, i):
                return i + len(end), ''.join(out)
            c = src[i]
            if len(end) == 1 and c == '\n':  # 닫히지 않은 따옴표 — 다음 줄까지 삼키지 않는다
                return i, ''.join(out)
            if c == '\\' and not raw and i + 1 < n:
                out.append('\n' if src[i + 1] == 'n' else src[i + 1])
                i += 2
                continue
            if c == '$' and not raw and i + 1 < n:
                if src[i + 1] == '{':
                    depth, j = 1, i + 2
                    while j < n and depth:
                        if src[j] in '\'"':
                            k, text = read(j, src[j - 1] == 'r' and not src[j - 2].isalnum())
                            if HANGUL.search(text):
                                inner.append((src.count('\n', 0, j) + 1, text, src[max(0, j - 60):j]))
                            j = max(k, j + 1)
                            continue
                        depth += {'{': 1, '}': -1}.get(src[j], 0)
                        j += 1
                    out.append('{' + re.sub(r'\s+', ' ', src[i + 2:j - 1])[:30] + '}')
                    i = j
                    continue
                m = re.match(r'\$[A-Za-z_][A-Za-z0-9_]*', src[i:i + 80])  # \w 는 한글도 이름으로 삼킨다
                if m:
                    out.append('{' + m.group()[1:] + '}')
                    i += m.end()
                    continue
            out.append(c)
            i += 1
        return n, ''.join(out)

    def opens(i):
        """i 에서 문자열이 열리면 (따옴표 자리, raw), 아니면 None."""
        if i < n and src[i] in '\'"':
            return i, False
        if i + 1 < n and src[i] == 'r' and src[i + 1] in '\'"' and not (i and (src[i - 1].isalnum() or src[i - 1] == '_')):
            return i + 1, True
        return None

    i = 0
    while i < n:
        i = skip(i)
        at = opens(i)
        if at is None:
            i += 1
            continue
        start, parts = i, []
        while at is not None:
            i, text = read(*at)
            parts.append(text)
            at = opens(skip(i))
        text = ''.join(parts)
        if HANGUL.search(text):
            found.append((src.count('\n', 0, start) + 1, text, src[max(0, start - 90):start]))
    return found + inner


def strings_of(path, src):
    if not HANGUL.search(src):
        return []
    if path.endswith('.arb'):
        try:
            return [(0, v, '') for k, v in json.loads(src).items() if isinstance(v, str) and k[:1] != '@' and HANGUL.search(v)]
        except ValueError:
            return []
    if path.endswith(('.xml', '.plist')):
        src = re.sub(r'<!--.*?-->', lambda m: re.sub(r'[^\n]', ' ', m.group()), src, flags=re.S)
        return [(src.count('\n', 0, m.start(1)) + 1, m.group(1).strip(), '') for m in re.finditer(r'>([^<]*[가-힣][^<]*)<', src)]
    return lex(src)


def key(text):
    """견줄 때 쓰는 꼴 — 끼워 넣는 값의 이름과 빈칸 수는 보지 않는다."""
    return re.sub(r'\s+', ' ', re.sub(r'\{[^{}]*\}', '{}', text)).strip()


def one_line(text):
    return re.sub(r'\s+', ' ', text).strip()


# ── git ─────────────────────────────────────────────────────────────────────
def git(root, *args, ok=(0,)):
    p = subprocess.run(['git', '-C', root, *args], capture_output=True)
    if p.returncode not in ok:
        raise CannotCheck('git ' + ' '.join(args[:3]) + ': ' + p.stderr.decode('utf-8', 'replace').strip()[:200])
    return p.stdout.decode('utf-8', 'replace')


def read_blobs(root, ref, paths):
    p = subprocess.run(['git', '-C', root, 'cat-file', '--batch'], capture_output=True,
                       input=''.join(f'{ref}:{f}\n' for f in paths).encode())
    data, pos, out = p.stdout, 0, {}
    for f in paths:
        nl = data.index(b'\n', pos)
        head = data[pos:nl].split()
        pos = nl + 1
        if head[-1] == b'missing':
            continue
        size = int(head[-1])
        out[f] = data[pos:pos + size].decode('utf-8', 'replace')
        pos += size + 1
    return out


def in_git_dir(root, name):
    """그 작업 폴더의 git 자리에 있는 파일(워크트리마다 다르다)."""
    at = os.path.join(root, '.git')
    if os.path.isfile(at):
        with open(at, encoding='utf-8') as f:
            at = os.path.join(root, f.read().split('gitdir:', 1)[1].strip())
    return os.path.join(at, name)


def lines_of(path):
    try:
        with open(path, encoding='utf-8') as f:
            return [line for line in f.read().splitlines() if line.strip()]
    except FileNotFoundError:
        return []


def polished(root):
    return {key(json.loads(line)['text']) for line in lines_of(in_git_dir(root, RECORD))}


def new_strings(root):
    """작업 폴더에 있고 갈라진 자리에는 없던 문구 [(파일, 줄, 글)]."""
    base = git(root, 'merge-base', 'HEAD', 'origin/main').strip()
    refs = [base] + lines_of(in_git_dir(root, 'MERGE_HEAD'))
    changed = git(root, 'diff', '--name-only', '--no-renames', '-z', base).split('\0')
    added = git(root, 'ls-files', '--others', '--exclude-standard', '-z').split('\0')
    paths = sorted({f for f in changed + added if WANTED.search(f) and not SKIPPED.search(f)})
    if not paths:
        return []
    fresh = {}
    for f in paths:
        try:
            with open(os.path.join(root, f), encoding='utf-8', errors='replace') as h:
                src = h.read()
        except FileNotFoundError:
            continue
        for line, text, before in strings_of(f, src):
            if not DEV_ONLY.search(before):
                fresh.setdefault(key(text), (f, line, text))
    for ref in refs:
        for f, src in read_blobs(root, ref, paths).items():
            for _, text, _ in strings_of(f, src):
                fresh.pop(key(text), None)
    # 고치지 않은 다른 파일에서 그대로 가져온 문구는 새 문구가 아니다.
    for ref in refs if fresh else []:
        words = {k: re.findall('[가-힣]+', k) for k in fresh}
        longest = sorted({max(w, key=len) for w in words.values() if w})
        if not longest:
            break
        hits = git(root, 'grep', '-l', '-z', '-F', *(a for w in longest for a in ('-e', w)), ref, '--', 'packages', 'apps', ok=(0, 1))
        others = [h.split(':', 1)[1] for h in hits.split('\0') if ':' in h]
        others = [f for f in others if WANTED.search(f) and not SKIPPED.search(f) and f not in paths]
        for f, src in read_blobs(root, ref, others).items():
            if any(all(w in src for w in words[k]) for k in fresh):
                for _, text, _ in strings_of(f, src):
                    fresh.pop(key(text), None)
    return sorted(fresh.values())


def pending(root):
    done = polished(root)
    return [s for s in new_strings(root) if key(s[2]) not in done]


# ── 명령 ────────────────────────────────────────────────────────────────────
def show(items):
    lines = [f'{f}:{line}  {one_line(text)}' for f, line, text in items[:SHOWN]]
    if len(items) > SHOWN:
        lines.append(f'… 그 밖에 {len(items) - SHOWN}개(전부 = python tool/korean_copy.py list --out 파일)')
    return '\n'.join(lines)


def cmd_list(root, args):
    items = pending(root)
    if args[:1] == ['--out'] and len(args) == 2:
        with open(args[1], 'w', encoding='utf-8', newline='\n') as f:
            f.write(''.join(one_line(t) + '\n' for _, _, t in items))
        print(f'다듬을 문구 {len(items)}개 → {args[1]}')
    elif args:
        raise SystemExit('쓰는 법: python tool/korean_copy.py list [--out 파일]')
    else:
        print(show(items) if items else '다듬을 새 한글 문구가 없다.')
    return 0


def cmd_done(root, args):
    if not args or (len(args) > 1 and (args[1] != '--by-hand' or len(args) != 3 or not args[2].strip())):
        raise SystemExit('쓰는 법: python tool/korean_copy.py done final.md [--by-hand "이유"]')
    with open(args[0], encoding='utf-8') as f:
        final = key(f.read().split('<!-- HUMANIZE-SUMMARY')[0])  # 요약에는 고치기 전 글도 있다
    items = pending(root)
    other = [s for s in items if key(s[2]) not in final]
    if other and len(args) == 1:
        print(f'🔴 플러그인이 낸 글에 없는 문구 {len(other)}개 — 플러그인 글대로 고치거나, 다르게 둘 이유가 있으면 --by-hand "이유" 를 붙인다.')
        print(show(other))
        return 1
    with open(in_git_dir(root, RECORD), 'a', encoding='utf-8', newline='\n') as f:
        for s in items:
            f.write(json.dumps({'text': s[2], 'by': args[2] if s in other else 'humanize-korean'}, ensure_ascii=False) + '\n')
    print(f'다듬음으로 적은 문구 {len(items)}개(그 가운데 손으로 정한 것 {len(other)}개)')
    return 0


ASK = '''새 한글 문구 {n}개를 아직 Humanize korean 으로 다듬지 않아 멈췄다(발주자 규칙 · docs/COPY_STYLE.md).

{shown}

할 일(폴더 = {root}):
1. python tool/korean_copy.py list --out <임시 폴더>/01_input.txt
2. humanize-korean:humanize-korean 스킬로 그 파일을 다듬는다(강도 = 보수 · 뜻 · 숫자 · {{…}} 자리는 그대로).
3. 나온 글대로 코드를 고친다. 같은 글을 대조하는 시험 · 픽스처 · 골든도 함께 고친다.
4. python tool/korean_copy.py done <final.md>
5. 같은 명령을 다시 부른다.'''


def to_path(word, cwd):
    """명령에 적힌 폴더를 절대 경로로. 값을 모르는 변수나 $(…) 가 들어 있으면 None — 모르는 폴더는 막지 않는다."""
    if not word or word == '-' or re.search(r'[$`(]', word):
        return None
    m = re.match(r'^/([A-Za-z])(/.*)?$', word)
    if m and os.name == 'nt':
        word = m.group(1) + ':' + (m.group(2) or '/')
    word = os.path.expanduser(word)
    if cwd is None and not os.path.isabs(word):
        return None
    return os.path.normpath(os.path.join(cwd or '', word))


WORD = r'''"[^"]*"|'[^']*'|[^\s;&|()'"]+'''
# 명령이 설 수 있는 자리(줄 머리 · ; & | ( { 뒤 · then/do 뒤)의 것만 본다. 맨 끝 갈래는 따옴표 속 글을 통째로 건너뛰는 몫이다.
STEP = re.compile(
    r'(?:^|[\n;&|({])\s*(?:(?:if|!|then|do|else|time|export)\s+)*(?:'
    r'(?:[A-Za-z_]\w*=(?:' + WORD + r')?\s+)*git(?P<opts>(?:\s+(?:-C\s+(?:' + WORD + r')|-c\s+\S+|--?[a-z][\w-]*(?:=\S+)?))*)\s+(?P<git>commit|push)\b'
    r'|(?:cd|pushd|Set-Location|sl)\s+(?:-(?:P|Path|LiteralPath)\s+)?(?P<dir>' + WORD + r')'
    r'|\$?(?P<name>[A-Za-z_]\w*)\s?=\s?(?P<value>\$\(|' + WORD + r'))'
    r'''|"(?:[^"\\]|\\.)*"|'[^']*\'''')
HERE_TEXT = re.compile(r'''<<-?\s*(['"]?)(\w+)\1([^\n]*)\n.*?^\s*\2$|@(['"])\n.*?^\4@''', re.S | re.M)


def git_targets(command, cwd):
    """명령 안의 git commit · git push 가 도는 폴더들. cd · git -C · 그 명령에서 정한 변수를 따라간다."""
    names, targets = {}, []

    def fill(s):
        return re.sub(r'\$\{?([A-Za-z0-9_]+)\}?', lambda m: names.get(m.group(1), m.group()), s.strip('\'"'))

    command = HERE_TEXT.sub(lambda m: (m.group(3) or '') + '\n', command.replace('\r\n', '\n'))
    for m in STEP.finditer(command):
        if m.group('git'):
            at = re.search(r'-C\s+(' + WORD + ')', m.group('opts') or '')
            targets.append(to_path(fill(at.group(1)), cwd) if at else cwd)
        elif m.group('dir'):
            cwd = to_path(fill(m.group('dir')), cwd)
        elif m.group('name'):
            names[m.group('name')] = fill(m.group('value'))
    return [t for t in dict.fromkeys(targets) if t]


def app_root(folder):
    """folder 를 품은 이 저장소의 작업 폴더(= 이 도구가 들어 있는 곳). 아니면 None."""
    while True:
        if os.path.isfile(os.path.join(folder, 'tool', 'korean_copy.py')) and os.path.exists(os.path.join(folder, '.git')):
            return folder
        up = os.path.dirname(folder)
        if up == folder:
            return None
        folder = up


def cmd_hook():
    try:
        event = json.loads(sys.stdin.buffer.read().decode('utf-8', 'replace'))
        command = (event.get('tool_input') or {}).get('command') or ''
        roots = {app_root(t) for t in git_targets(command, event.get('cwd') or os.getcwd())}
        for root in sorted(r for r in roots if r):
            items = pending(root)
            if items:
                print(json.dumps({'hookSpecificOutput': {
                    'hookEventName': 'PreToolUse', 'permissionDecision': 'deny',
                    'permissionDecisionReason': ASK.format(n=len(items), shown=show(items), root=root.replace('\\', '/')),
                }}, ensure_ascii=False))
                return 0
    except Exception as e:  # 검사가 돌지 못했다고 일을 막지는 않는다 — 대신 말한다.
        print(json.dumps({'systemMessage': f'새 한글 문구 검사(korean_copy.py)가 돌지 못했습니다: {e!r}'}, ensure_ascii=False))
    return 0


def main(argv):
    for s in (sys.stdout, sys.stderr):
        s.reconfigure(encoding='utf-8')
    if argv[:1] == ['hook']:
        return cmd_hook()
    root = git('.', 'rev-parse', '--show-toplevel').strip()
    if not argv or argv[0] == 'list':
        return cmd_list(root, argv[1:])
    if argv[0] == 'done':
        return cmd_done(root, argv[1:])
    print(__doc__)
    return 2


if __name__ == '__main__':
    try:
        sys.exit(main(sys.argv[1:]))
    except CannotCheck as e:
        sys.exit(f'🔴 검사하지 못했다: {e}')
