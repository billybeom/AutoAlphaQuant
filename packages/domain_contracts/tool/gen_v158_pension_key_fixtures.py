#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 v1.58(연금저축 전용 실전 앱키 · 01 §66 · 13 §8 R387) 픽스처 생성 스크립트 — 손 계산 금지.

자리: packages/domain_contracts/tool/gen_v158_pension_key_fixtures.py (M2 소유 · 화면 담당은 고치지 않는다).
픽스처는 이 스크립트 옆 폴더(../fixtures)에서 찾는다 — 어느 폴더에서 불러도 같다.
관례는 gen_v156_pot_account_hold_fixtures.py 를 본떴다(그 스크립트는 그 판 재현용으로 그대로 둔다).

하는 일(01 §66 · 420 → 421 = 신설 1 · 개정 5 · 나머지 버전 줄만)
  (a) 전 봉투의 "contract_version": "1.57.0" → "1.58.0" 한 줄 치환(다른 글자 불변).
  (b) 개정 5 — `m9/credentials*` 의 실전 카드 이름 한 곳(«실전 · 위탁 01 + 연금저축 22» → «실전 · 위탁 01»).
  (c) 신설 1 — `m9/credentials_sim_pension` = `credentials_sim_sealed` 에 연금저축 카드 한 줄(미등록 · 칸 · 검증)을 ISA 뒤에 끼운 판.
      그 줄 = `credentials_sim_unregistered` 의 실전 미등록 줄에서 별칭 · 세트 · 이름 · 자리만 다르다.

멱등: 언제나 **기준 커밋(BASE)의 원문**에서 다시 만든다(`git cat-file --batch`).
몇 번을 돌려도 결과가 같다 — 돌린 뒤 `git status` 에 fixtures 변경이 없어야 한다.

쓰는 법(저장소 루트에서):
    PYTHONDONTWRITEBYTECODE=1 python packages/domain_contracts/tool/gen_v158_pension_key_fixtures.py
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
# 계약 1.57.0 · 픽스처 420 의 기준 커밋(origin/main f0ffac61 = #461).
BASE = 'f0ffac61'

OLD_VER = '"contract_version": "1.57.0"'
NEW_VER = '"contract_version": "1.58.0"'
FILES = 420

SEALED = 'm9/credentials_sim_sealed.json'
UNREG = 'm9/credentials_sim_unregistered.json'
NEW = 'm9/credentials_sim_pension.json'
RELABEL = ('m9/credentials.json', 'm9/credentials_advisory.json', 'm9/credentials_locked.json', SEALED, UNREG)
OLD_LABEL = '"kind_label": "실전 · 위탁 01 + 연금저축 22"'
NEW_LABEL = '"kind_label": "실전 · 위탁 01"'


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


def line_of(s, alias, rel):
    """카드 한 줄(`{ "alias": "…" … },`) — 한 줄로 적힌 카드만."""
    hit = [ln for ln in s.split('\n') if ln.lstrip().startswith('{ "alias": "%s"' % alias)]
    assert len(hit) == 1 and hit[0].endswith(' },'), (rel, alias, len(hit))
    return hit[0]


def with_pension(sealed, unreg):
    """봉인 판 + 연금저축 미등록 줄(ISA 줄 바로 뒤)."""
    card = line_of(unreg, 'kis_live', UNREG)
    for old, new in (('"alias": "kis_live"', '"alias": "kis_pension"'),
                     (NEW_LABEL, '"kind_label": "연금저축 22 · 개인연금"'),
                     ('"credential_slot_id": "SECRET_KIS_LIVE"', '"credential_slot_id": "SECRET_KIS_PENSION"')):
        card = once(card, old, new, NEW)
    assert card.count('"kind": "KIS_LIVE"') == 2      # 카드 세트 · 검증 args
    card = card.replace('"kind": "KIS_LIVE"', '"kind": "KIS_PENSION"')
    isa = line_of(sealed, 'kis_isa', SEALED)
    s = once(sealed, isa + '\n', isa + '\n' + card + '\n', NEW)
    was = json.loads(sealed)['meta']
    s = once(s, '"generated_at": "%s"' % was['generated_at'], '"generated_at": "2026-12-23T00:00:00Z"', NEW)
    return once(s, '"seed": %d' % was['seed'], '"seed": 20261223', NEW)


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
    for rel in RELABEL:
        out[rel] = once(out[rel], OLD_LABEL, NEW_LABEL, rel)
    out[NEW] = with_pension(out[SEALED], out[UNREG])

    # ── 자가 검사(쓰기 전) ──
    for rel in rels:
        a, b = _BASE_CACHE[rel], out[rel].replace(NEW_VER, OLD_VER, 1)
        assert (b.replace(NEW_LABEL, OLD_LABEL, 1) if rel in RELABEL else b) == a, rel
        assert '연금저축 22' not in out[rel] or rel.startswith('m9/account_mapping'), rel
    made, sealed = json.loads(out[NEW]), json.loads(out[SEALED])
    cards = made['rows'][0]['cards']
    assert [c['kind'] for c in cards] == ['KIS_LIVE', 'KIS_ISA', 'KIS_PENSION', 'KIS_PAPER'], NEW
    pension = cards.pop(2)
    twin = json.loads(out[UNREG])['rows'][0]['cards'][0]
    assert dict(twin, alias='kis_pension', kind='KIS_PENSION', kind_label=pension['kind_label'],
                credential_slot_id='SECRET_KIS_PENSION',
                verify_action=dict(twin['verify_action'], args={'kind': 'KIS_PENSION'})) == pension, NEW
    made['meta']['generated_at'], made['meta']['seed'] = sealed['meta']['generated_at'], sealed['meta']['seed']
    assert made == sealed, NEW      # 봉인 판 + 카드 한 장

    # ── 쓰기 ──
    for rel, text in sorted(out.items()):
        io.open(FX + '/' + rel, 'w', encoding='utf-8', newline='').write(text)
    on_disk = sum(1 for _b, _d, ns in os.walk(FX) for n in ns if n.endswith('.json'))
    assert len(out) == FILES + 1 == on_disk, (len(out), on_disk)
    print('gen_v158_pension_key_fixtures: %d files (신설 1 · 개정 %d · 버전 줄만 %d) · contract 1.58.0'
          % (len(out), len(RELABEL), FILES - len(RELABEL)))


if __name__ == '__main__':
    main()
