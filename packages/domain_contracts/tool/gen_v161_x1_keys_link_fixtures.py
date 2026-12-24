#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 v1.61(X1 새 폰 복구의 «증권사 키» 링크 · 01 §69 · 13 §8 R412 · 미결 531) 픽스처 생성 스크립트 — 손 계산 금지.

자리: packages/domain_contracts/tool/gen_v161_x1_keys_link_fixtures.py (M2 소유 · 화면 담당은 고치지 않는다).
픽스처는 이 스크립트 옆 폴더(../fixtures)에서 찾는다 — 어느 폴더에서 불러도 같다.
관례는 gen_v155_device_list_notice_fixtures.py 를 본떴다(그 스크립트는 그 판 재현용으로 그대로 둔다).

하는 일(01 §69 · 425 → 426 = 신설 1 · 개정 8 · 나머지 버전 줄만)
  (a) 전 봉투의 "contract_version": "1.60.0" → "1.61.0" 한 줄 치환(다른 글자 불변).
  (b) 개정 8 — x1/recovery_* 의 `restart_link` 줄 뒤에 `keys_link` 한 줄. 복원이 끝나고 생체 전인 셋(gap_violation ·
      gate_observing · gate_biometric)만 링크 · 나머지 다섯 = null(K550).
  (c) 신설 1 — x1/recovery_keys_missing(기준 `x1/recovery_gap_violation` 에서 머리 · 2단계 줄 · 막힘 코드 null · K551).
      글자 = core `x1RecoveryVmOf` 그대로(core 시험이 대조한다).

멱등: 언제나 **기준 커밋(BASE)의 원문**에서 다시 만든다(`git cat-file --batch`).
몇 번을 돌려도 결과가 같다 — 돌린 뒤 `git status` 에 fixtures 변경이 없어야 한다.

쓰는 법(저장소 루트에서):
    PYTHONDONTWRITEBYTECODE=1 python packages/domain_contracts/tool/gen_v161_x1_keys_link_fixtures.py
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
# 계약 1.60.0 · 픽스처 425 의 기준 커밋(origin/main dfeac6ba = #484).
BASE = 'dfeac6ba'

OLD_VER = '"contract_version": "1.60.0"'
NEW_VER = '"contract_version": "1.61.0"'
BASE_FILES = 425
WANT_FILES = 426

GAP = 'x1/recovery_gap_violation.json'
LINKED = [GAP, 'x1/recovery_gate_biometric.json', 'x1/recovery_gate_observing.json']
PLAIN = ['x1/recovery_emergency_fencing.json', 'x1/recovery_emergency_start.json', 'x1/recovery_full.json',
         'x1/recovery_plan_scan.json', 'x1/recovery_restore_rejected.json']
REVISED = LINKED + PLAIN
KEYS_MISSING = 'x1/recovery_keys_missing.json'

RESTART_NULL = '      "restart_link": null,\n'
WINDOW = '      "window_text": '
KEYS_NULL = '      "keys_link": null,\n'
KEYS_LINK = ('      "keys_link": { "label": "(합성) 증권사 키 넣기 · 확인", "deep_link": "aaq://settings/credentials" },\n')
HEAD_OLD = '"headline": "(합성) 공백 동안의 체결이 맞지 않습니다"'
HEAD_NEW = '"headline": "(합성) 증권사 키를 먼저 넣어 주세요"'
ROW_OLD = '"lines": ["(합성) 069500: 가진 것보다 많이 판 기록이 있습니다"], "block_code": "GAP_OVERSOLD"'
ROW_NEW = ('"lines": ["(합성) 이 폰에 아직 없는 증권사 키: 실전 · 위탁 01, ISA 중개형, 연금저축 22 · 개인연금", '
           '"(합성) 위의 «증권사 키 넣기 · 확인»에서 넣고 확인까지 마치면 여기서 이어집니다."], "block_code": null')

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


def with_link(s, rel, line):
    assert s.count(WINDOW) == 1, (rel, s.count(WINDOW))
    return s.replace(WINDOW, line + WINDOW, 1)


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
    assert KEYS_MISSING not in rels
    assert sorted(REVISED) == [r for r in sorted(rels) if r.startswith('x1/recovery_')], REVISED
    preload(rels)
    out = {rel: bump(_BASE_CACHE[rel], rel) for rel in rels}
    for rel in LINKED:
        assert out[rel].count(RESTART_NULL) == 1, rel
        out[rel] = with_link(out[rel], rel, KEYS_LINK)
    for rel in PLAIN:
        out[rel] = with_link(out[rel], rel, KEYS_NULL)
    out[KEYS_MISSING] = once(once(out[GAP], HEAD_OLD, HEAD_NEW, KEYS_MISSING), ROW_OLD, ROW_NEW, KEYS_MISSING)

    # ── 자가 검사(쓰기 전) ──
    assert len(out) == WANT_FILES, len(out)
    for rel in rels:
        a, b = _BASE_CACHE[rel], out[rel]
        if rel not in REVISED:
            assert len(a) == len(b) and a.replace(OLD_VER, NEW_VER, 1) == b, rel      # 버전 줄 한 곳만
            continue
        was, now = json.loads(a), json.loads(b)
        link = now['rows'][0].pop('keys_link', 0)                                     # 칸 하나만 더해졌다
        assert (link is None) == (rel in PLAIN) and link != 0, rel
        now['meta']['contract_version'] = was['meta']['contract_version']
        assert was == now, rel
    was, now = json.loads(out[GAP]), json.loads(out[KEYS_MISSING])
    row, old = now['rows'][0], was['rows'][0]
    assert row['keys_link'] == old['keys_link'] and row['steps'][1]['block_code'] is None
    row['headline'] = old['headline']
    for k in ('lines', 'block_code'):
        row['steps'][1][k] = old['steps'][1][k]
    assert was == now, KEYS_MISSING

    # ── 쓰기 ──
    for rel, text in sorted(out.items()):
        path = FX + '/' + rel
        os.makedirs(os.path.dirname(path), exist_ok=True)
        io.open(path, 'w', encoding='utf-8', newline='').write(text)
    on_disk = sum(1 for _b, _d, ns in os.walk(FX) for n in ns if n.endswith('.json'))
    assert len(out) == WANT_FILES == on_disk, (len(out), on_disk)
    print('gen_v161_x1_keys_link_fixtures: %d files (기준 %d · 신설 1 · 개정 %d · 버전 줄만 %d) · contract 1.61.0'
          % (len(out), BASE_FILES, len(REVISED), len(rels) - len(REVISED)))


if __name__ == '__main__':
    main()
