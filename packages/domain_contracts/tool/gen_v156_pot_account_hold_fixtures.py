#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 v1.56(실전 POT 계좌 확인 안 됨 = 주문 hold 표시 · 01 §64 · 13 §8 R378 · 미결 377) 픽스처 생성 스크립트 — 손 계산 금지.

자리: packages/domain_contracts/tool/gen_v156_pot_account_hold_fixtures.py (M2 소유 · 화면 담당은 고치지 않는다).
픽스처는 이 스크립트 옆 폴더(../fixtures)에서 찾는다 — 어느 폴더에서 불러도 같다.
관례는 gen_v155_device_list_notice_fixtures.py 를 본떴다(그 스크립트는 그 판 재현용으로 그대로 둔다).

하는 일(01 §64 · 420 그대로 = 신설 0 · 개정 1 · 나머지 버전 줄만)
  (a) 전 봉투의 "contract_version": "1.55.0" → "1.56.0" 한 줄 치환(다른 글자 불변).
  (b) 개정 1 — safety_states_holds 에 셋째 행(둘째 행에서 `holds` · `hold_labels` 두 줄만 다르다).
      글자 = core `kSafetyHoldLabels` 그대로(core 시험이 대조한다).

멱등: 언제나 **기준 커밋(BASE)의 원문**에서 다시 만든다(`git cat-file --batch`).
몇 번을 돌려도 결과가 같다 — 돌린 뒤 `git status` 에 fixtures 변경이 없어야 한다.

쓰는 법(저장소 루트에서):
    PYTHONDONTWRITEBYTECODE=1 python packages/domain_contracts/tool/gen_v156_pot_account_hold_fixtures.py
"""
import io
import json
import os
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8')

HERE = os.path.dirname(os.path.abspath(__file__))
FX = os.path.normpath(os.path.join(HERE, '..', 'fixtures')).replace(os.sep, '/')
ROOT = os.path.normpath(os.path.join(HERE, '..', '..', '..')).replace(os.sep, '/')
FX_REL = os.path.relpath(FX, ROOT).replace(os.sep, '/')
# 계약 1.55.0 · 픽스처 420 의 기준 커밋(origin/main a5356c41 = #451).
BASE = 'a5356c41'

OLD_VER = '"contract_version": "1.55.0"'
NEW_VER = '"contract_version": "1.56.0"'
FILES = 420

HOLDS = 'safety_states_holds.json'
OLD_HOLD = '      "holds": ["MIGRATION_IN_PROGRESS"],\n'
NEW_HOLD = '      "holds": ["POT_ACCOUNT_UNCONFIRMED"],\n'
OLD_LABEL = ('      "hold_labels": ["기기 이전 중입니다 — 새 주문을 멈췄습니다. '
             '이전을 마치거나 그만두면 다시 돕니다."],\n')
NEW_LABEL = ('      "hold_labels": ["POT 계좌가 절세계좌로 확인되지 않아 새 주문을 멈췄습니다. '
             '계좌 대응표를 고친 앱이 필요합니다."],\n')
ROW_OPEN = '\n    {\n'
TAIL = '\n    }\n  ]\n}\n'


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
    assert len(rels) == FILES, len(rels)
    return rels


def bump(s, rel):
    assert s.count(OLD_VER) == 1, rel
    return s.replace(OLD_VER, NEW_VER, 1)


def once(s, old, new, rel):
    assert s.count(old) == 1, (rel, s.count(old))
    return s.replace(old, new, 1)


def with_pot_row(s):
    assert s.endswith(TAIL), HOLDS
    row = s[s.rindex(ROW_OPEN) + 1:-len('\n  ]\n}\n')]      # 마지막 행(둘째) 글자 그대로
    added = once(once(row, OLD_HOLD, NEW_HOLD, HOLDS), OLD_LABEL, NEW_LABEL, HOLDS)
    return s[:-len('\n  ]\n}\n')] + ',\n' + added + '\n  ]\n}\n'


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
    preload(rels)
    out = {rel: bump(_BASE_CACHE[rel], rel) for rel in rels}
    out[HOLDS] = with_pot_row(out[HOLDS])

    # ── 자가 검사(쓰기 전) ──
    for rel in rels:
        a, b = _BASE_CACHE[rel], out[rel]
        if rel != HOLDS:
            assert len(a) == len(b) and a.replace(OLD_VER, NEW_VER, 1) == b, rel      # 버전 줄 한 곳만
    was, now = json.loads(_BASE_CACHE[HOLDS]), json.loads(out[HOLDS])
    assert len(was['rows']) == 2 and len(now['rows']) == 3
    added = now['rows'].pop()
    assert len(added['holds']) == len(added['hold_labels']) == 1
    now['meta']['contract_version'] = was['meta']['contract_version']
    assert was == now, HOLDS      # 앞 두 행 · 봉투 그대로
    twin = dict(was['rows'][1], holds=added['holds'], hold_labels=added['hold_labels'])
    assert added == twin, HOLDS      # 둘째 행에서 두 칸만 다르다

    # ── 쓰기 ──
    for rel, text in sorted(out.items()):
        io.open(FX + '/' + rel, 'w', encoding='utf-8', newline='').write(text)
    on_disk = sum(1 for _b, _d, ns in os.walk(FX) for n in ns if n.endswith('.json'))
    assert len(out) == FILES == on_disk, (len(out), on_disk)
    print('gen_v156_pot_account_hold_fixtures: %d files (신설 0 · 개정 1 · 버전 줄만 %d) · contract 1.56.0'
          % (len(out), FILES - 1))


if __name__ == '__main__':
    main()
