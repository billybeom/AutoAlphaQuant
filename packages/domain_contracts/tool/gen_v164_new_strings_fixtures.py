#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 v1.64(그 뒤에 더해진 글자를 쉬운 말로 · 01 §72) 픽스처 판 올림 · 대조 스크립트.

자리: packages/domain_contracts/tool/gen_v164_new_strings_fixtures.py (M2 소유 · 화면 담당은 고치지 않는다).
픽스처는 이 스크립트 옆 폴더(../fixtures)에서 찾는다 — 어느 폴더에서 불러도 같다.

gen_v160_plain_korean_fixtures.py 와 같은 방식이다: 이 판은 표본의 **글자**만 바꾼다. 글자의 정본은 엔진이고(각 패키지의 «표본 = 엔진» 시험이 대조한다)
표본에는 그 글자가 이미 들어 있으므로, 이 스크립트는 글자를 만들지 않고 두 가지만 한다.
  (a) 전 봉투의 "contract_version": "1.63.0" → "1.64.0" 한 줄 치환(이미 1.64.0 이면 그대로 = 멱등).
  (b) 기준 커밋(BASE)과 견줘 **한글이 든 글자 값** 말고는 아무것도 바뀌지 않았는지 확인한다
      (키 · 줄 수 · 숫자 · 참거짓 · 코드 · 링크 · 날짜가 하나라도 다르면 멈춘다).

쓰는 법(저장소 루트에서):
    PYTHONDONTWRITEBYTECODE=1 python packages/domain_contracts/tool/gen_v164_new_strings_fixtures.py
"""
import io
import json
import os
import re
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8')

HERE = os.path.dirname(os.path.abspath(__file__))
FX = os.path.normpath(os.path.join(HERE, '..', 'fixtures')).replace(os.sep, '/')
ROOT = os.path.normpath(os.path.join(HERE, '..', '..', '..')).replace(os.sep, '/')
FX_REL = os.path.relpath(FX, ROOT).replace(os.sep, '/')
# 계약 1.63.0 · 픽스처 427 의 기준 커밋(origin/main cc58c618 = #503).
BASE = 'cc58c618'

OLD_VER = '"contract_version": "1.63.0"'
NEW_VER = '"contract_version": "1.64.0"'
FILES = 427
HANGUL = re.compile('[가-힣]')


def git(*args):
    return subprocess.check_output(['git', '-C', ROOT] + list(args)).decode('utf-8')


def load_base():
    out = git('ls-tree', '-r', '--name-only', BASE, FX_REL + '/')
    rels = [p[len(FX_REL) + 1:] for p in out.split('\n') if p.endswith('.json')]
    assert len(rels) == FILES, len(rels)
    req = ''.join('%s:%s/%s\n' % (BASE, FX_REL, rel) for rel in rels).encode('utf-8')
    raw = subprocess.run(['git', '-C', ROOT, 'cat-file', '--batch'], input=req, stdout=subprocess.PIPE,
                         check=True).stdout
    base, pos = {}, 0
    for rel in rels:
        nl = raw.index(b'\n', pos)
        size = int(raw[pos:nl].split(b' ')[2])
        base[rel] = raw[nl + 1:nl + 1 + size].decode('utf-8')
        pos = nl + 1 + size + 1
    assert pos == len(raw), (pos, len(raw))
    return base


def diff(a, b, where, out):
    """한글이 든 글자 값의 차이만 허용하고 그 수를 센다."""
    if type(a) is not type(b):
        raise AssertionError('%s — 꼴이 다르다: %r → %r' % (where, a, b))
    if isinstance(a, dict):
        assert list(a) == list(b), '%s — 키가 다르다' % where
        for k in a:
            diff(a[k], b[k], '%s.%s' % (where, k), out)
    elif isinstance(a, list):
        assert len(a) == len(b), '%s — 줄 수가 다르다' % where
        for i, (x, y) in enumerate(zip(a, b)):
            diff(x, y, '%s[%d]' % (where, i), out)
    elif a != b:
        assert isinstance(a, str) and HANGUL.search(a) and HANGUL.search(b), '%s — 글자가 아닌 값이 다르다: %r → %r' % (
            where, a, b)
        out.append(where)


def main():
    base = load_base()
    on_disk = sorted(os.path.relpath(os.path.join(d, n), FX).replace(os.sep, '/')
                     for d, _s, ns in os.walk(FX) for n in ns if n.endswith('.json'))
    assert on_disk == sorted(base), '파일 목록이 기준과 다르다'
    revised, values = 0, 0
    for rel in on_disk:
        s = io.open(FX + '/' + rel, encoding='utf-8', newline='').read()
        assert '\r' not in s, rel
        s = s.replace(OLD_VER, NEW_VER, 1)
        assert s.count(NEW_VER) == 1 and OLD_VER not in s, rel
        a, b = json.loads(base[rel]), json.loads(s)
        a['meta']['contract_version'] = '1.64.0'
        out = []
        diff(a, b, rel, out)
        revised += bool(out)
        values += len(out)
        io.open(FX + '/' + rel, 'w', encoding='utf-8', newline='').write(s)
    print('gen_v164_new_strings_fixtures: %d files (신설 0 · 글자 개정 %d파일 %d곳 · 버전 줄만 %d) · contract 1.64.0'
          % (len(on_disk), revised, values, len(on_disk) - revised))


if __name__ == '__main__':
    main()
