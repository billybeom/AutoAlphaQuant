#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 v1.67(모의에서 통과한 실전 키를 확정 전에 바꾸는 길 · 틀린 안내 글 셋 · 01 §75 · 13 §8 R464 · 미결 691) 픽스처 생성 스크립트 — 손 계산 금지.

자리: packages/domain_contracts/tool/gen_v167_live_key_change_fixtures.py (M2 소유 · 화면 담당은 고치지 않는다).
픽스처는 이 스크립트 옆 폴더(../fixtures)에서 찾는다 — 어느 폴더에서 불러도 같다.
관례는 gen_v165_safety_stop_release_fixtures.py 를 본떴다(그 스크립트는 그 판 재현용으로 그대로 둔다).

하는 일(01 §75 · 431 → 432 = 신설 1 · 개정 21 · 나머지 버전 줄만)
  (a) 전 봉투의 "contract_version": "1.66.0" → "1.67.0" 한 줄 치환(다른 글자 불변).
  (b) 개정 6 — m9/credentials* 의 카드마다 `rotate_link` 뒤에 `account_text` · `account_warn_text` · `change` 세 칸(K574 ~ K576).
      끝 4자리 = m9/account_mapping 의 그 계좌와 같은 글자 · 모의투자 카드 = 없음 · `change` = 모의 중 통과한 실전 카드만.
  (c) 개정 1 — m9/credential_action_results 끝에 «저장했지만 다른 카드와 같은 계좌» 한 행.
  (d) 개정 14 — 사실과 다르던 안내 글(K577 ~ K579): m5/kill_switch_{off,locked} 둘째 길 · m5/kill_switch_{active_unrecorded,
      cancel_read_failed} 5번 보탬 줄 · 선택지 · m5/kill_resume_gate_* 5번 되보기 · m8/watchdog_* 한계 고지. 글자 = 엔진 그대로.
  (e) 신설 1 — m9/credentials_sim_same_account(ISA 키를 위탁 카드에도 넣은 모습 = m9/credentials_sim_sealed 에서 두 카드의 끝 4자리 ·
      경고 줄 · 레벨만 다름).

멱등: 언제나 **기준 커밋(BASE)의 원문**에서 다시 만든다(`git cat-file --batch`).
몇 번을 돌려도 결과가 같다 — 돌린 뒤 `git status` 에 fixtures 변경이 없어야 한다.

쓰는 법(저장소 루트에서):
    PYTHONDONTWRITEBYTECODE=1 python packages/domain_contracts/tool/gen_v167_live_key_change_fixtures.py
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
# 계약 1.66.0 · 픽스처 431 의 기준 커밋(origin/main 525fbdfd = #531).
BASE = '525fbdfd'

OLD_VER = '"contract_version": "1.66.0"'
NEW_VER = '"contract_version": "1.67.0"'
BASE_FILES = 431
WANT_FILES = 432

SEALED = 'm9/credentials_sim_sealed.json'
SIM = [SEALED, 'm9/credentials_sim_pension.json', 'm9/credentials_sim_unregistered.json']
CARDS = ['m9/credentials.json', 'm9/credentials_advisory.json', 'm9/credentials_locked.json'] + SIM
RESULTS = 'm9/credential_action_results.json'
SAME = 'm9/credentials_sim_same_account.json'
NEW = [SAME]

# 끝 4자리 — m9/account_mapping 의 일반 위탁 · ISA 와 같은 글자.
TAIL = {'KIS_LIVE': '계좌 ****4821', 'KIS_ISA': '계좌 ****7730'}
OPEN = '키 바꾸기'
NOTICE = ('새 키 한 벌(APP Key, APP Secret, 계좌번호)을 모두 붙여 넣으세요. 확인을 통과해야 바뀌고, '
          '통과하지 못하면 지금 키를 그대로 씁니다. 주문은 내지 않습니다.')
VERIFY = '검증 후 저장'
WARN = '%s 카드와 같은 계좌입니다. 잘못 넣은 카드의 키를 바꿔 주세요.'
SAVED_SAME = '키를 확인하고 저장했습니다. 그런데 ' + WARN % 'ISA 중개형'

# 사실과 다르던 안내 글 — (낡은 글, 새 글, 파일들).
TEXTS = [
    ('다른 기기: 조회 기기나 웹의 킬스위치를 누르면 서버를 거쳐 막습니다',
     '다른 기기: 이 판에서는 조회 기기나 웹에서 킬스위치를 켤 수 없습니다',
     ['m5/kill_switch_off.json', 'm5/kill_switch_locked.json']),
    ('전량 청산은 두 번 확인하고 기다려야 합니다. 보통은 새 매수만 막습니다.',
     '전량 청산은 두 번 확인하고 기다려야 합니다. 무엇을 고르든 킬스위치가 켜져 있는 동안 앱은 매수와 매도 주문을 모두 내지 않습니다.',
     ['m5/kill_switch_active_unrecorded.json', 'm5/kill_switch_cancel_read_failed.json']),
    ('"label": "새 매수만 막기"', '"label": "보유 종목은 그대로 두기"',
     ['m5/kill_switch_active_unrecorded.json', 'm5/kill_switch_cancel_read_failed.json']),
    ('그때 고른 범위: 새 매수만 막기', '그때 고른 범위: 보유 종목은 그대로 두기',
     ['m5/kill_resume_gate_%s.json' % k
      for k in ('condition_unmet', 'in_progress', 'locked', 'ready', 'time_unknown', 'waiting')]),
    ('healthchecks.io에 장애가 나면 경보가 오지 않을 수 있습니다. 이때는 이메일로 받습니다.',
     'healthchecks.io에 장애가 나면 텔레그램과 이메일 경보가 모두 오지 않을 수 있습니다. 그런 날은 이 화면에서 직접 확인하세요.',
     ['m8/watchdog_%s.json' % k for k in ('delayed', 'empty', 'holiday', 'paused')]),
]
TEXT_FILES = sorted({rel for _o, _n, rels in TEXTS for rel in rels})
REVISED = CARDS + [RESULTS] + TEXT_FILES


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


def once(s, old, new, rel):
    assert s.count(old) == 1, (rel, s.count(old))
    return s.replace(old, new, 1)


def j(v):
    return json.dumps(v, ensure_ascii=False)


def change_of(card, rel):
    """모의 중 통과한 실전 카드만 — 그 밖 = null."""
    if rel not in SIM or card['kind'] == 'KIS_PAPER' or card['health_code'] != 'OK':
        return 'null'
    return ('{ "open_label": %s, "notice_text": %s, "credential_slot_id": %s, "verify_action": '
            '{ "id": "CREDENTIAL_VERIFY", "args": { "kind": %s }, "label": %s } }'
            % (j(OPEN), j(NOTICE), j('SECRET_' + card['kind']), j(card['kind']), j(VERIFY)))


def with_account(s, rel):
    """카드의 마지막 칸 `rotate_link` 뒤에 세 칸 — 카드가 한 줄이면 한 줄로 · 여러 줄이면 여러 줄로."""
    cards = json.loads(s)['rows'][0]['cards']
    out, n = [], 0
    for ln in s.split('\n'):
        one = ln.startswith('        { "alias": ')
        if one or ln.startswith('          "rotate_link": '):
            card = cards[n]
            n += 1
            tail = j(TAIL.get(card['kind'])) if card['health_code'] != 'NOT_REGISTERED' else 'null'
            made = [('account_text', tail), ('account_warn_text', 'null'), ('change', change_of(card, rel))]
            if one:
                cut = ln.rindex(' }')
                ln = ln[:cut] + ''.join(', "%s": %s' % kv for kv in made) + ln[cut:]
            else:
                ln = ln + ''.join(',\n          "%s": %s' % kv for kv in made)
        out.append(ln)
    assert n == len(cards), (rel, n, len(cards))
    return '\n'.join(out)


def same_account(sealed):
    """두 카드가 ISA 계좌 하나를 가리키는 모습 — 봉인 표본에서 세 곳만."""
    s = sealed
    s = once(s, j(TAIL['KIS_LIVE']), j(TAIL['KIS_ISA']), SAME)
    lines = s.split('\n')
    for kind, other in (('KIS_LIVE', 'ISA 중개형'), ('KIS_ISA', '실전 · 위탁 01')):
        at = [i for i, ln in enumerate(lines) if ln.startswith('        { "alias": ') and '"kind": "%s", "kind_label"' % kind in ln]
        assert len(at) == 1, (kind, at)
        ln = once(lines[at[0]], '"account_warn_text": null', '"account_warn_text": ' + j(WARN % other), SAME)
        lines[at[0]] = once(ln, '"level": "INFO"', '"level": "WATCH"', SAME)
    s = '\n'.join(lines)
    s = once(s, '"generated_at": "2026-11-15T09:00:00Z"', '"generated_at": "2026-12-29T00:00:00Z"', SAME)
    return once(s, '"seed": 20261115', '"seed": 20261229', SAME)


def with_result(s):
    foot = '\n    }\n  ]\n}\n'
    assert s.endswith(foot)
    row = (',\n    {\n      "action_run_id": "ar_s02_07",\n      "id": "CREDENTIAL_VERIFY",\n      "level": "WATCH",\n'
           '      "headline": %s,\n      "reason_code": null,\n      "handoff_route": null,\n      "retryable": false'
           % j(SAVED_SAME))
    return s[:-len(foot)] + '\n    }' + row + foot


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
    assert not set(NEW) & set(rels)
    assert sorted(CARDS) == [r for r in sorted(rels) if r.startswith('m9/credentials')], CARDS
    assert len(set(REVISED)) == len(REVISED)
    preload(rels)
    # 낡은 글은 적은 파일에만 있다(빠뜨린 자리 0).
    for old, _new, files in TEXTS:
        assert sorted(files) == [r for r in sorted(rels) if old in _BASE_CACHE[r]], old
    out = {rel: once(_BASE_CACHE[rel], OLD_VER, NEW_VER, rel) for rel in rels}
    for rel in CARDS:
        out[rel] = with_account(out[rel], rel)
    out[RESULTS] = with_result(out[RESULTS])
    for old, new, files in TEXTS:
        for rel in files:
            out[rel] = once(out[rel], old, new, rel)
    out[SAME] = same_account(out[SEALED])

    # ── 자가 검사(쓰기 전) ──
    assert len(out) == WANT_FILES, len(out)
    for rel in rels:
        a, b = _BASE_CACHE[rel], out[rel]
        if rel not in REVISED:
            assert len(a) == len(b) and a.replace(OLD_VER, NEW_VER, 1) == b, rel      # 버전 줄 한 곳만
            continue
        was, now = json.loads(a), json.loads(b)
        now['meta']['contract_version'] = was['meta']['contract_version']
        if rel in CARDS:                                                              # 칸 셋만 더해졌다
            for card in now['rows'][0]['cards']:
                made = [card.pop(k) for k in ('account_text', 'account_warn_text', 'change')]
                assert (made[2] is not None) == (rel in SIM and card['kind'] != 'KIS_PAPER' and card['health_code'] == 'OK')
            assert was == now, rel
        elif rel == RESULTS:                                                          # 끝에 한 행만 더해졌다
            now['rows'].pop()
            assert was == now, rel
        else:                                                                         # 그 글자만 바뀌었다
            text = json.dumps(was, ensure_ascii=False)
            for old, new, files in TEXTS:
                text = text.replace(old, new) if rel in files else text
            assert text == json.dumps(now, ensure_ascii=False), rel
    # 끝 4자리 = 계좌 화면(S03)의 그 계좌.
    masked = [a['masked_number_text'] for a in json.loads(out['m9/account_mapping.json'])['rows'][0]['accounts']]
    assert all(t.split(' ')[1] in masked for t in TAIL.values()), masked

    # ── 쓰기 ──
    for rel, text in sorted(out.items()):
        path = FX + '/' + rel
        os.makedirs(os.path.dirname(path), exist_ok=True)
        io.open(path, 'w', encoding='utf-8', newline='').write(text)
    on_disk = sum(1 for _b, _d, ns in os.walk(FX) for n in ns if n.endswith('.json'))
    assert len(out) == WANT_FILES == on_disk, (len(out), on_disk)
    print('gen_v167_live_key_change_fixtures: %d files (기준 %d · 신설 1 · 개정 %d · 버전 줄만 %d) · contract 1.67.0'
          % (len(out), BASE_FILES, len(REVISED), len(rels) - len(REVISED)))


if __name__ == '__main__':
    main()
