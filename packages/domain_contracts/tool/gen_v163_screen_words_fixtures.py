#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 v1.63(실제와 다르게 말하던 화면 글 · 01 §71 · 13 §8 R425 · 미결 505 · 509 · 541 ⓐ · 553) 픽스처 생성 스크립트 — 손 계산 금지.

자리: packages/domain_contracts/tool/gen_v163_screen_words_fixtures.py (M2 소유 · 화면 담당은 고치지 않는다).
픽스처는 이 스크립트 옆 폴더(../fixtures)에서 찾는다 — 어느 폴더에서 불러도 같다.
관례는 gen_v162_missed_orders_fixtures.py 를 본떴다(그 스크립트는 그 판 재현용으로 그대로 둔다).

하는 일(01 §71 · 426 → 427 = 신설 1 · 개정 22 · 나머지 버전 줄만)
  (a) 전 봉투의 "contract_version": "1.62.0" → "1.63.0" 한 줄 치환(다른 글자 불변).
  (b) 개정 17 — 실전 전환 5단계(모의 기록 처리)의 글을 엔진(core `SimToAutoStep.simLedger` · `HandoverWizardTexts`)과 맞춘다:
      단계 설명 줄 16파일 · 고른 상태 글 11파일 · 고르기 단추 둘(`handover_wizard_fate_pending`) · 고른 결과 한 줄(`handover_sim_to_auto_action_results`).
      단계 id · 동작 id · 인자(`KEEP` · `DISCARD`) · 상태는 그대로다.
  (c) 개정 5 — 입금 계획 넷 · 리밸런싱 초안 하나(미결 557): A 몫의 계좌 = ISA · 줄마다 표시 이름 `account_label`.
      `m7_deposit_plan_limit` 은 까닭 · 제안 · 초안 없음 글도 엔진(core `DepositPlanTexts`)이 내는 글로 맞춘다.
  (d) 신설 1 — `m7/deposit_plan_limit_isa` = 한도 소진 표본에서 입금이 전부 A(ISA)로 가는 판(제안 글 «ISA로»).

멱등: 언제나 **기준 커밋(BASE)의 원문**에서 다시 만든다(`git cat-file --batch`).
몇 번을 돌려도 결과가 같다 — 돌린 뒤 `git status` 에 fixtures 변경이 없어야 한다.

쓰는 법(저장소 루트에서):
    PYTHONDONTWRITEBYTECODE=1 python packages/domain_contracts/tool/gen_v163_screen_words_fixtures.py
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
# 계약 1.62.0 · 픽스처 426 의 기준 커밋(origin/main f3a18d2b = #492).
BASE = 'f3a18d2b'

OLD_VER = '"contract_version": "1.62.0"'
NEW_VER = '"contract_version": "1.63.0"'
FILES = 426

WHY = ('"why_line": "모의 기록을 보관할지 지울지 고릅니다. 실전 장부에는 남지 않습니다."',
       '"why_line": "모의 기록을 어떻게 할지 골라 둡니다. 지금은 어느 쪽을 골라도 이 폰에 남고, 실전 장부와 섞이지 않습니다."')
STATE = ('"state_label": "모의 기록을 앱 밖에 파일로 보관합니다"', '"state_label": "모의 기록을 이 폰에 남겨 둡니다"')
STEPS = ['m5/handover_sim_to_auto_%s.json' % n for n in ('cooling', 'fate_pending', 'ready', 's3_blocked')] + [
    'm5/handover_wizard_%s.json' % n
    for n in ('commit_ready', 'committed', 'cooling', 'expired', 'fate_pending', 'locked', 's3_blocked', 'start_ready',
              'time_unknown', 'trial_incomplete', 'window_blocked')
] + ['m9/handover_states.json']
# 아직 고르지 않은 표본(상태 글 = «고르기 전» — 단계 설명 줄만 바뀐다).
UNDECIDED = {'m5/handover_%s.json' % n for n in ('sim_to_auto_fate_pending', 'sim_to_auto_s3_blocked', 'wizard_fate_pending',
                                                'wizard_s3_blocked', 'wizard_trial_incomplete')}
TEXTS = {rel: [WHY] if rel in UNDECIDED else [WHY, STATE] for rel in STEPS}
TEXTS['m5/handover_wizard_fate_pending.json'] = [
    WHY,
    ('"label": "(합성) 앱 밖에 파일로 보관하기"', '"label": "(합성) 이 폰에 남겨 두기"'),
    ('"label": "(합성) 모의 기록 지우기"', '"label": "(합성) 지우기로 표시해 두기"'),
]
TEXTS['m5/handover_sim_to_auto_action_results.json'] = [
    ('"headline": "(합성) 모의 기록을 앱 밖에 파일로 보관하기로 했습니다."',
     '"headline": "(합성) 모의 기록을 이 폰에 남겨 두기로 했습니다."'),
]
# ── 미결 557 — 입금 계획 · 리밸런싱 초안의 계좌 ──
PLANS = ['m7/m7_deposit_plan_%s.json' % n for n in ('default', 'expired', 'funding', 'limit')] + ['m7/m7_rebalance_preview_default.json']
LIMIT = 'm7/m7_deposit_plan_limit.json'
NEW = 'm7/deposit_plan_limit_isa.json'
# 표시 이름 — `일반` 은 별칭과 다르게 두어 «화면이 이름을 그린다»를 표본이 가른다.
ACCOUNT_LABELS = {'ISA': 'ISA', '연금저축': '연금저축', '일반': '일반 위탁'}
DRAFT = re.compile(r'"sleeve": "([ABC])"([^{}]*?)"account_alias": "([^"]+)"(?=(,\s*)?)')
# 엔진(core `DepositPlanTexts`)의 글 — core `deposit_isa_account_test` 가 표본과 맞댄다.
ROUTING_OLD = '"routing_reason_text": "올해 연금 납입한도를 다 써서 일반 계좌로 보냅니다."'
ROUTING_A = '"routing_reason_text": "계절 규칙에 따라 살 때까지 원화 현금으로 대기합니다."'
ROUTING_C = '"routing_reason_text": "다음 정기 리밸런싱에서 채권·금으로 배분할 때까지 원화 현금으로 대기합니다."'
SUGGEST_OLD = '"suggestion_text": "이번 입금은 일반 계좌로 넣도록 제안합니다."'
SUGGEST_BOTH = '"suggestion_text": "이번 입금은 ISA와 일반 계좌로 나누어 넣도록 제안합니다."'
SUGGEST_ISA = '"suggestion_text": "이번 입금은 ISA로 넣도록 제안합니다."'
EMPTY_OLD = '"orders_empty_text": "계좌를 바꾸는 달에는 주문 초안을 만들지 않습니다. 일반 계좌 입금이 확인되면 다시 계산합니다."'
EMPTY_NEW = '"orders_empty_text": "이번 입금으로 낼 주문 초안이 없습니다. 입금액은 원화 현금으로 대기하고 다음 정기 리밸런싱에서 배분합니다."'
RESIDUAL_OLD = ('"residual_krw_cash": "6000",\n        "residual_krw_cash_text": "6천원은 원화 현금으로 대기합니다(다음 리밸런싱에 사용)."')
RESIDUAL_NEW = '"residual_krw_cash": "0",\n        "residual_krw_cash_text": null'
# 바꿔도 되는 글자 열쇠(그 밖의 값이 달라지면 멈춘다).
KEYS = ('why_line', 'state_label', 'label', 'headline')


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


def with_accounts(s, rel):
    """A 몫 = ISA · 계좌 줄마다 표시 이름(글자 치환 — 다른 글자 불변)."""
    def sub(m):
        alias = 'ISA' if m.group(1) == 'A' else m.group(3)
        return '"sleeve": "%s"%s"account_alias": "%s"%s"account_label": "%s"' % (
            m.group(1), m.group(2), alias, m.group(4) or ', ', ACCOUNT_LABELS[alias])
    out, n = DRAFT.subn(sub, s)
    assert n == s.count('"account_alias"'), (rel, n)
    return out


def limit_text(s):
    s = once(s, EMPTY_OLD, EMPTY_NEW, LIMIT)
    s = once(s, SUGGEST_OLD, SUGGEST_BOTH, LIMIT)
    assert s.count(ROUTING_OLD) == 2, LIMIT
    return s.replace(ROUTING_OLD, ROUTING_A, 1).replace(ROUTING_OLD, ROUTING_C, 1)


def limit_isa(s):
    """한도 소진 판([limit_text] 뒤) → 입금이 전부 A(ISA)로 가는 판."""
    s = once(s, SUGGEST_BOTH, SUGGEST_ISA, NEW)
    s = once(s, '"plan_id": "pl_20261201_10"', '"plan_id": "pl_20261201_11"', NEW)
    s = once(s, '"amount": "36000", "amount_text": "3만 6천원"', '"amount": "100000", "amount_text": "10만원"', NEW)
    s = once(s, RESIDUAL_OLD, RESIDUAL_NEW, NEW)
    s, n = re.subn(r',\n +\{ "sleeve": "C"[^\n]*\}(?=\n)', '', s)
    assert n == 1, (NEW, n)
    return s


def check_plan(rel, was, now):
    """뜻으로 다시 맞댄다 — 바뀐 것 = 계좌 · 표시 이름(+ 한도 소진 판의 글 네 자리)뿐."""
    want = json.loads(json.dumps(was))
    body = want['rows'][0]
    body = body.get('plan') or body['preview']
    rows = body.get('allocations', []) + body['order_drafts']
    assert rows, rel
    for r in rows:
        if r['sleeve'] == 'A':
            r['account_alias'] = 'ISA'
        r['account_label'] = ACCOUNT_LABELS[r['account_alias']]
    if rel == LIMIT:
        texts = json.loads('{%s, %s}' % (SUGGEST_BOTH, EMPTY_NEW))
        body['pension_limit']['suggestion_text'] = texts['suggestion_text']
        body['orders_empty_text'] = texts['orders_empty_text']
        for r, t in zip(body['allocations'], (ROUTING_A, ROUTING_C)):
            r.update(json.loads('{%s}' % t))
    assert want == now, rel


def changed(a, b, key=None):
    """값이 달라진 자리의 열쇠 목록(꼴이 다르면 멈춘다)."""
    if isinstance(a, dict):
        assert list(a) == list(b), key
        return [x for k in a for x in changed(a[k], b[k], k)]
    if isinstance(a, list):
        assert len(a) == len(b), key
        return [x for u, v in zip(a, b) for x in changed(u, v, key)]
    return [] if a == b and type(a) is type(b) else [key]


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

    for rel in PLANS:
        out[rel] = with_accounts(out[rel], rel)
    out[LIMIT] = limit_text(out[LIMIT])
    assert NEW not in out, NEW
    out[NEW] = limit_isa(out[LIMIT])

    # ── 자가 검사(쓰기 전) ──
    assert len(out) == FILES + 1 and not set(PLANS) & set(TEXTS), len(out)
    isa = json.loads(out[NEW])['rows'][0]['plan']
    assert [(a['sleeve'], a['account_alias'], a['amount']) for a in isa['allocations']] == [('A', 'ISA', isa['deposit_amount'])]
    assert isa['residual_krw_cash'] == '0' and not isa['order_drafts'], NEW
    for rel in rels:
        a, b = _BASE_CACHE[rel], out[rel]
        if rel in PLANS:
            was, now = json.loads(a), json.loads(b)
            now['meta']['contract_version'] = was['meta']['contract_version']
            check_plan(rel, was, now)
            continue
        if rel not in TEXTS:
            assert a.replace(OLD_VER, NEW_VER, 1) == b, rel                           # 버전 줄 한 곳만
            continue
        was, now = json.loads(a), json.loads(b)
        now['meta']['contract_version'] = was['meta']['contract_version']
        diff = changed(was, now)
        assert len(diff) == len(TEXTS[rel]) and all(k in KEYS for k in diff), (rel, diff)  # 글자 열쇠만 · 개수 그대로

    for rel, text in out.items():
        assert '앱 밖에 파일로 보관' not in text and '모의 기록 지우기' not in text, rel    # 옛 글 0

    # ── 쓰기 ──
    for rel, text in sorted(out.items()):
        io.open(FX + '/' + rel, 'w', encoding='utf-8', newline='').write(text)
    on_disk = sum(1 for _b, _d, ns in os.walk(FX) for n in ns if n.endswith('.json'))
    assert on_disk == FILES + 1, on_disk
    fixed = len(TEXTS) + len(PLANS)
    print('gen_v163_screen_words_fixtures: %d files (신설 1 · 개정 %d · 버전 줄만 %d) · contract 1.63.0'
          % (len(out), fixed, FILES - fixed))


if __name__ == '__main__':
    main()
