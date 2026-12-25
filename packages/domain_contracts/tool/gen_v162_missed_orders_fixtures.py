#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 v1.62(빠진 주문 알림 · 01 §70 · 13 §8 R417 · 미결 515 ⓐ · 535 ~ 538) 픽스처 생성 스크립트 — 손 계산 금지.

자리: packages/domain_contracts/tool/gen_v162_missed_orders_fixtures.py (M2 소유 · 화면 담당은 고치지 않는다).
픽스처는 이 스크립트 옆 폴더(../fixtures)에서 찾는다 — 어느 폴더에서 불러도 같다.
관례는 gen_v161_x1_keys_link_fixtures.py 를 본떴다(그 스크립트는 그 판 재현용으로 그대로 둔다).

하는 일(01 §70 · 426 → 426 = 신설 0 · 개정 2 · 나머지 버전 줄만)
  (a) 전 봉투의 "contract_version": "1.61.0" → "1.62.0" 한 줄 치환(다른 글자 불변).
  (b) 개정 2 — 알림 글자를 엔진 사전(core `kAlertTexts`)과 맞춘다: `m8/alerts_stale_orders_held`(제목 · 본문) ·
      `m8/alerts_safety_resume` 의 `RESUME_COMPLETED` 본문. 코드 · 등급 · 링크 · 할 일 줄은 그대로다(core 시험이 대조한다).

멱등: 언제나 **기준 커밋(BASE)의 원문**에서 다시 만든다(`git cat-file --batch`).
몇 번을 돌려도 결과가 같다 — 돌린 뒤 `git status` 에 fixtures 변경이 없어야 한다.

쓰는 법(저장소 루트에서):
    PYTHONDONTWRITEBYTECODE=1 python packages/domain_contracts/tool/gen_v162_missed_orders_fixtures.py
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
# 계약 1.61.0 · 픽스처 426 의 기준 커밋(origin/main 1a630e6e = #489).
BASE = '1a630e6e'

OLD_VER = '"contract_version": "1.61.0"'
NEW_VER = '"contract_version": "1.62.0"'
FILES = 426

HELD = 'm8/alerts_stale_orders_held.json'
RESUME = 'm8/alerts_safety_resume.json'
TEXTS = {
    HELD: [
        ('"title": "지난 주문이 남아 있어 오늘 주문을 보류했습니다"', '"title": "계좌를 확인하지 못해 오늘 주문을 미뤘습니다"'),
        ('"body_text": "오늘 체결 조회에 지난 거래일 주문이 보입니다. 같은 종목을 두 번 사지 않도록 이 계좌의 오늘 주문을 내지 않았습니다."',
         '"body_text": "증권사에서 계좌나 앞서 낸 주문의 결과를 확인하지 못했거나, 지난 거래일 주문이 아직 보입니다. 같은 종목을 두 번 사지 '
         '않도록 확인되지 않은 계좌의 주문을 내지 않았습니다. 확인되면 다음 주문 시간에 다시 시도합니다."'),
    ],
    RESUME: [
        ('"body_text": "멈춰 있던 동안의 계획을 다시 판정했습니다. 주문은 다음 주문 시간에 나갑니다."',
         '"body_text": "멈춰 있던 동안의 계획을 다시 판정했습니다. 낼 주문이 남아 있으면 다음 주문 시간에 나갑니다."'),
    ],
}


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
    for rel, pairs in TEXTS.items():
        for old, new in pairs:
            out[rel] = once(out[rel], old, new, rel)

    # ── 자가 검사(쓰기 전) ──
    assert len(out) == FILES, len(out)
    for rel in rels:
        a, b = _BASE_CACHE[rel], out[rel]
        if rel not in TEXTS:
            assert a.replace(OLD_VER, NEW_VER, 1) == b, rel                           # 버전 줄 한 곳만
            continue
        was, now = json.loads(a), json.loads(b)
        now['meta']['contract_version'] = was['meta']['contract_version']
        assert len(was['rows']) == len(now['rows']), rel
        for x, y in zip(was['rows'], now['rows']):
            for k in ('title', 'body_text'):                                          # 제목 · 본문 글자만
                y[k] = x[k]
        assert was == now, rel

    # ── 쓰기 ──
    for rel, text in sorted(out.items()):
        io.open(FX + '/' + rel, 'w', encoding='utf-8', newline='').write(text)
    on_disk = sum(1 for _b, _d, ns in os.walk(FX) for n in ns if n.endswith('.json'))
    assert on_disk == FILES, on_disk
    print('gen_v162_missed_orders_fixtures: %d files (신설 0 · 개정 %d · 버전 줄만 %d) · contract 1.62.0'
          % (len(out), len(TEXTS), FILES - len(TEXTS)))


if __name__ == '__main__':
    main()
