#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 v1.54(X1 비상 복원 거부 등재 · S06 QR 연결 결과 머리 · 01 §62 · 13 §8 R368 · 미결 427 · 438 ⓑ)
픽스처 생성 스크립트 — 손 계산 금지.

자리: packages/domain_contracts/tool/gen_v154_x1_emergency_restore_fixtures.py (M2 소유 · 화면 담당은 고치지 않는다).
픽스처는 이 스크립트 옆 폴더(../fixtures)에서 찾는다 — 어느 폴더에서 불러도 같다.
관례는 gen_v152_x1_receive_fixtures.py(결과 표본 신설 · 머리 = 기준 표본 · 버전 줄)를 본떴다(그 스크립트는 그 판 재현용으로 그대로 둔다).

하는 일(01 §62 · 416 → 418 = 신설 2 · 개정 0 · 나머지 버전 줄만)
  (a) 전 봉투의 "contract_version": "1.53.0" → "1.54.0" 한 줄 치환(다른 글자 불변).
  (b) 신설 1 — x1/x1_emergency_restore_results(결과 5 · 머리 = 기준 `x1/x1_action_results` · K506).
      `X1_RECOVERY_STEP` · BLOCKED · 코드 = `X1EmergencyRestoreResultCodes` 다섯 전수 · 다시 0 ·
      글자 = core `X1ScreenTexts.rejected` 그대로 + «(합성) » 머리(core 시험이 대조한다).
  (c) 신설 1 — m9/device_access_claimed(기준 `m9/device_access` 에서 `pairing.headline` 한 줄만 · K507 ·
      글자 = core `PairingTicketCardTexts.headlineClaimed` · core 시험이 대조한다).

멱등: 언제나 **기준 커밋(BASE)의 원문**에서 다시 만든다(`git cat-file --batch`).
몇 번을 돌려도 결과가 같다 — 돌린 뒤 `git status` 에 fixtures 변경이 없어야 한다.

쓰는 법(저장소 루트에서):
    PYTHONDONTWRITEBYTECODE=1 python packages/domain_contracts/tool/gen_v154_x1_emergency_restore_fixtures.py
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
# 계약 1.53.0 · 픽스처 416 의 기준 커밋(origin/main 5bf9d43b = #444).
BASE = '5bf9d43b'

OLD_VER = '"contract_version": "1.53.0"'
NEW_VER = '"contract_version": "1.54.0"'
BASE_FILES = 416
WANT_FILES = 418

SRC_X1_RESULTS = 'x1/x1_action_results.json'
X1_EMERGENCY_RESULTS = 'x1/x1_emergency_restore_results.json'
SRC_ACCESS = 'm9/device_access.json'
ACCESS_CLAIMED = 'm9/device_access_claimed.json'
HEAD_ISSUE = '"headline": "조회 전용 기기를 하나 더 연결합니다."'
HEAD_CLAIMED = '"headline": "조회 전용 기기가 연결됐습니다. 하나 더 연결하려면 «QR 만들기»를 누르세요."'

ROWS_OPEN = '  "rows": [\n'
TAIL = '  ]\n}\n'

STEP = 'X1_RECOVERY_STEP'
X1_EMERGENCY_ROWS = [
    (STEP, 'BLOCKED', False, 'X1_EMERGENCY_RESTORE_CLOSED', '(합성) 복원은 아직 열리지 않았습니다'),
    (STEP, 'BLOCKED', False, 'X1_REISSUE_INCOMPLETE', '(합성) 키 재발급을 모두 기록한 뒤 복원하십시오'),
    (STEP, 'BLOCKED', False, 'X1_LIVE_REFUSED', '(합성) 이 폰의 원장은 손상이 아니라 앱 판이 맞지 않아 열리지 않았습니다. 앱을 갱신하십시오'),
    (STEP, 'BLOCKED', False, 'X1_RESTORE_DAY_STAMPED', '(합성) 오늘 날짜가 받은 백업에 이미 찍혀 있습니다. 내일 다시 하십시오'),
    (STEP, 'BLOCKED', False, 'X1_REISSUE_NOT_IN_VAULT', '(합성) 재발급한 새 값이 이 폰 금고에 없습니다. 새 값을 넣은 뒤 다시 하십시오'),
]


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


def j(v):
    return json.dumps(v, ensure_ascii=False)


def head_of(src, rel):
    s = bump(_BASE_CACHE[src], rel)
    i = s.index(ROWS_OPEN)
    return s[:i + len(ROWS_OPEN)]


def results(src, rel, prefix, rows):
    out = []
    for i, (aid, level, retry, code, headline) in enumerate(rows, 1):
        out.append('    {\n      "action_run_id": %s,\n      "id": %s,\n      "level": %s,\n      "headline": %s,\n'
                   '      "reason_code": %s,\n      "handoff_route": null,\n      "retryable": %s\n    }'
                   % (j('%s_%02d' % (prefix, i)), j(aid), j(level), j(headline), j(code), 'true' if retry else 'false'))
    return head_of(src, rel) + ',\n'.join(out) + '\n' + TAIL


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
    for rel in (X1_EMERGENCY_RESULTS, ACCESS_CLAIMED):
        assert rel not in rels, rel
    preload(rels)
    out = {rel: bump(_BASE_CACHE[rel], rel) for rel in rels}
    out[X1_EMERGENCY_RESULTS] = results(SRC_X1_RESULTS, X1_EMERGENCY_RESULTS, 'ar_x1e', X1_EMERGENCY_ROWS)
    src = out[SRC_ACCESS]
    assert src.count(HEAD_ISSUE) == 1, SRC_ACCESS
    out[ACCESS_CLAIMED] = src.replace(HEAD_ISSUE, HEAD_CLAIMED, 1)

    # ── 자가 검사(쓰기 전) ──
    assert len(out) == WANT_FILES, len(out)
    for rel in rels:
        a, b = _BASE_CACHE[rel], out[rel]
        assert len(a) == len(b) and a.replace(OLD_VER, NEW_VER, 1) == b, rel      # 버전 줄 한 곳만
    doc = json.loads(out[X1_EMERGENCY_RESULTS])
    base = json.loads(out[SRC_X1_RESULTS])
    assert doc['meta'] == base['meta'] and doc['as_of'] == base['as_of'], X1_EMERGENCY_RESULTS     # 머리 = 기준 표본
    assert [r['reason_code'] for r in doc['rows']] == [r[3] for r in X1_EMERGENCY_ROWS]
    assert not any(r['retryable'] for r in doc['rows'])
    assert all(r['headline'].startswith('(합성) ') for r in doc['rows'])
    was, now = json.loads(out[SRC_ACCESS]), json.loads(out[ACCESS_CLAIMED])
    now['rows'][0]['pairing']['headline'] = was['rows'][0]['pairing']['headline']
    assert was == now, ACCESS_CLAIMED     # 머리 한 줄만

    # ── 쓰기 ──
    for rel, text in sorted(out.items()):
        path = FX + '/' + rel
        os.makedirs(os.path.dirname(path), exist_ok=True)
        io.open(path, 'w', encoding='utf-8', newline='').write(text)
    on_disk = sum(1 for _b, _d, ns in os.walk(FX) for n in ns if n.endswith('.json'))
    assert len(out) == WANT_FILES == on_disk, (len(out), on_disk)
    print('gen_v154_x1_emergency_restore_fixtures: %d files (기준 %d · 신설 2 · 버전 줄만 %d) · contract 1.54.0'
          % (len(out), BASE_FILES, len(rels)))


if __name__ == '__main__':
    main()
