#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 v1.55(S06 조회 기기 목록 읽기 실패 칸 · 01 §63 · 13 §8 R376 · 미결 436) 픽스처 생성 스크립트 — 손 계산 금지.

자리: packages/domain_contracts/tool/gen_v155_device_list_notice_fixtures.py (M2 소유 · 화면 담당은 고치지 않는다).
픽스처는 이 스크립트 옆 폴더(../fixtures)에서 찾는다 — 어느 폴더에서 불러도 같다.
관례는 gen_v154_x1_emergency_restore_fixtures.py 를 본떴다(그 스크립트는 그 판 재현용으로 그대로 둔다).

하는 일(01 §63 · 418 → 420 = 신설 2 · 개정 6 · 나머지 버전 줄만)
  (a) 전 봉투의 "contract_version": "1.54.0" → "1.55.0" 한 줄 치환(다른 글자 불변).
  (b) 개정 6 — m9/device_access · _claimed · _locked · _no_viewers · _stale · _ticket 의 VM 끝에 `"list_notice": null` 한 줄(K511).
  (c) 신설 1 — m9/device_access_list_failed(기준 `m9/device_access_no_viewers` 에서 `empty_label` null + `list_notice` WATCH · K512).
  (d) 신설 1 — m9/device_access_list_held(기준 `m9/device_access` 에서 `list_notice` 만 ACT · 행 그대로 · K512).
      글자 = core `deviceAccessVmOf` 그대로(core 시험이 대조한다).

멱등: 언제나 **기준 커밋(BASE)의 원문**에서 다시 만든다(`git cat-file --batch`).
몇 번을 돌려도 결과가 같다 — 돌린 뒤 `git status` 에 fixtures 변경이 없어야 한다.

쓰는 법(저장소 루트에서):
    PYTHONDONTWRITEBYTECODE=1 python packages/domain_contracts/tool/gen_v155_device_list_notice_fixtures.py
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
# 계약 1.54.0 · 픽스처 418 의 기준 커밋(origin/main 690c831b = #445).
BASE = '690c831b'

OLD_VER = '"contract_version": "1.54.0"'
NEW_VER = '"contract_version": "1.55.0"'
BASE_FILES = 418
WANT_FILES = 420

SRC_ACCESS = 'm9/device_access.json'
SRC_NO_VIEWERS = 'm9/device_access_no_viewers.json'
REVISED = [SRC_ACCESS, 'm9/device_access_claimed.json', 'm9/device_access_locked.json', SRC_NO_VIEWERS,
           'm9/device_access_stale.json', 'm9/device_access_ticket.json']
LIST_FAILED = 'm9/device_access_list_failed.json'
LIST_HELD = 'm9/device_access_list_held.json'

# VM 의 마지막 칸 줄(`locked_label`) 뒤에 한 줄을 더한다.
LOCKED_LINE = re.compile(r'^(      "locked_label": (?:null|"[^"\n]*"))\n(?=    \}\n  \]\n\}\n)', re.M)
NOTICE_NULL = '      "list_notice": null\n'
EMPTY_LINE = '      "empty_label": "연결된 조회 전용 기기가 없습니다.",\n'
EMPTY_NULL = '      "empty_label": null,\n'
NOTICE_FAILED = ('      "list_notice": { "text": "조회 기기 목록을 읽지 못했습니다. 네트워크를 확인하세요. 잠시 뒤 다시 읽습니다.", '
                 '"level": "WATCH" }\n')
NOTICE_HELD = ('      "list_notice": { "text": "조회 기기 목록은 08-31 08:55 에 읽은 것입니다. 지금은 읽지 못했습니다. '
               '설정에서 Supabase 연결과 로그인을 확인하세요.", "level": "ACT" }\n')


def git(*args):
    return subprocess.check_output(['git', '-C', ROOT] + list(args)).decode('utf-8')


_BASE_CACHE = {}


def preload(rels):
    req = ''.join('%s:%s/%s\n' % (BASE, FX_REL, rel) for rel in rels).encode('utf-8')
    raw = subprocess.run(['git', '-C', ROOT, 'cat-file', '--batch'], input=req, stdout=subprocess.PIPE,
                         check=True).stdout
    pos = 0
    for rel in rels:
        nl = raw.index(b'\n', pos)
        head = raw[pos:nl].decode('utf-8').split(' ')
        assert len(head) == 3 and head[1] == 'blob', (rel, head)
        size = int(head[2])
        s = raw[nl + 1:nl + 1 + size].decode('utf-8')
        assert '\r' not in s, rel
        _BASE_CACHE[rel] = s
        pos = nl + 1 + size + 1
    assert pos == len(raw), (pos, len(raw))


def base_files():
    out = git('ls-tree', '-r', '--name-only', BASE, FX_REL + '/')
    rels = [p[len(FX_REL) + 1:] for p in out.split('\n') if p.endswith('.json')]
    assert len(rels) == BASE_FILES, len(rels)
    return rels


def bump(s, rel):
    assert s.count(OLD_VER) == 1, rel
    return s.replace(OLD_VER, NEW_VER, 1)


def with_notice(s, rel):
    out, n = LOCKED_LINE.subn(lambda m: m.group(1) + ',\n' + NOTICE_NULL, s)
    assert n == 1, (rel, n)
    return out


def once(s, old, new, rel):
    assert s.count(old) == 1, (rel, s.count(old))
    return s.replace(old, new, 1)


def check_base_fresh():
    """rebase 뒤 밑동(merge-base HEAD origin/main)의 픽스처 트리가 BASE 와 다르면 멈춘다."""
    try:
        mb = git('merge-base', 'HEAD', 'origin/main').strip()
    except subprocess.CalledProcessError:
        return
    want = git('rev-parse', '%s:%s' % (BASE, FX_REL)).strip()
    got = git('rev-parse', '%s:%s' % (mb, FX_REL)).strip()
    assert want == got, ('BASE 가 낡았다 — 밑동 %s 의 픽스처 트리가 BASE %s 와 다르다(BASE 상수 갱신)'
                         % (mb[:8], BASE[:8]))


def main():
    check_base_fresh()
    rels = base_files()
    for rel in (LIST_FAILED, LIST_HELD):
        assert rel not in rels, rel
    preload(rels)
    out = {rel: bump(_BASE_CACHE[rel], rel) for rel in rels}
    for rel in REVISED:
        out[rel] = with_notice(out[rel], rel)
    out[LIST_FAILED] = once(once(out[SRC_NO_VIEWERS], EMPTY_LINE, EMPTY_NULL, LIST_FAILED),
                            NOTICE_NULL, NOTICE_FAILED, LIST_FAILED)
    out[LIST_HELD] = once(out[SRC_ACCESS], NOTICE_NULL, NOTICE_HELD, LIST_HELD)

    # ── 자가 검사(쓰기 전) ──
    assert len(out) == WANT_FILES, len(out)
    for rel in rels:
        a, b = _BASE_CACHE[rel], out[rel]
        if rel not in REVISED:
            assert len(a) == len(b) and a.replace(OLD_VER, NEW_VER, 1) == b, rel      # 버전 줄 한 곳만
            continue
        was, now = json.loads(a), json.loads(b)
        assert now['rows'][0].pop('list_notice', 0) is None, rel      # 칸 하나(null)만 더해졌다
        now['meta']['contract_version'] = was['meta']['contract_version']
        assert was == now, rel
    for rel, src in ((LIST_FAILED, SRC_NO_VIEWERS), (LIST_HELD, SRC_ACCESS)):
        was, now = json.loads(out[src]), json.loads(out[rel])
        note = now['rows'][0]['list_notice']
        assert set(note) == {'text', 'level'} and note['text'].endswith('.'), rel
        now['rows'][0]['list_notice'] = None
        if rel == LIST_FAILED:
            assert now['rows'][0]['empty_label'] is None, rel
            now['rows'][0]['empty_label'] = was['rows'][0]['empty_label']
        assert was == now, rel

    # ── 쓰기 ──
    for rel, text in sorted(out.items()):
        path = FX + '/' + rel
        os.makedirs(os.path.dirname(path), exist_ok=True)
        io.open(path, 'w', encoding='utf-8', newline='').write(text)
    on_disk = sum(1 for _b, _d, ns in os.walk(FX) for n in ns if n.endswith('.json'))
    assert len(out) == WANT_FILES == on_disk, (len(out), on_disk)
    print('gen_v155_device_list_notice_fixtures: %d files (기준 %d · 신설 2 · 개정 %d · 버전 줄만 %d) · contract 1.55.0'
          % (len(out), BASE_FILES, len(REVISED), len(rels) - len(REVISED)))


if __name__ == '__main__':
    main()
