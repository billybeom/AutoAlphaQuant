#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 v1.52(X1 새 폰 받기 거부 등재 · 바깥 백업 올리기 거부 알림 · 뷰어 시각 까닭 글자 · 01 §60 · 13 §8 R359 · 미결 376 · 409 · 402)
픽스처 생성 스크립트 — 손 계산 금지.

자리: packages/domain_contracts/tool/gen_v152_x1_receive_fixtures.py (M2 소유 · 화면 담당은 고치지 않는다).
픽스처는 이 스크립트 옆 폴더(../fixtures)에서 찾는다 — 어느 폴더에서 불러도 같다.
관례는 gen_v150_d9_upload_viewer_gate_fixtures.py(결과 표본 신설 · 머리 = 기준 표본)와 gen_v151_run_mode_fixtures.py(버전 줄)를
본떴다(그 스크립트들은 그 판 재현용으로 그대로 둔다).

하는 일(01 §60 · 415 → 416 = 신설 1 · 개정 0 · 나머지 버전 줄만)
  (a) 전 봉투의 "contract_version": "1.51.0" → "1.52.0" 한 줄 치환(다른 글자 불변).
  (b) 신설 1 — x1/x1_plan_receive_results(결과 3 · 머리 = 기준 `x1/x1_action_results` · K494).
      `X1_RECOVERY_STEP` · BLOCKED · 코드 = `X1PlanReceiveResultCodes` 셋 전수 · 다시 = `X1_BACKUP_FETCH_FAILED` 하나 ·
      글자 = core `X1ScreenTexts.rejected` 그대로 + «(합성) » 머리(표본 = 엔진 글자 · core 시험이 대조한다 · C-82 ⑦ 결).
  🔴 바깥 백업 올리기 거부 알림 3(409) · 뷰어 시각 까닭 글자 2(402) = 표본 0(계약 상수 · 엔진 글자 사전).

멱등: 언제나 **기준 커밋(BASE)의 원문**에서 다시 만든다(`git cat-file --batch`).
몇 번을 돌려도 결과가 같다 — 돌린 뒤 `git status` 에 fixtures 변경이 없어야 한다.

쓰는 법(저장소 루트에서):
    PYTHONDONTWRITEBYTECODE=1 python packages/domain_contracts/tool/gen_v152_x1_receive_fixtures.py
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
# 계약 1.51.0 · 픽스처 415 의 기준 커밋(origin/main 36cdc7a3 — 픽스처 트리 = #426 17fba287 과 같다).
BASE = '36cdc7a3'

OLD_VER = '"contract_version": "1.51.0"'
NEW_VER = '"contract_version": "1.52.0"'
BASE_FILES = 415
WANT_FILES = 416

SRC_X1_RESULTS = 'x1/x1_action_results.json'
X1_RECEIVE_RESULTS = 'x1/x1_plan_receive_results.json'

ROWS_OPEN = '  "rows": [\n'
TAIL = '  ]\n}\n'

STEP = 'X1_RECOVERY_STEP'
X1_RECEIVE_ROWS = [
    (STEP, 'BLOCKED', False, 'X1_TICKET_UNREADABLE', '(합성) 이전 QR 이 아닙니다 — 옛 폰 화면의 QR 을 다시 읽으십시오'),
    (STEP, 'BLOCKED', False, 'X1_TICKET_BACKUP_MISMATCH', '(합성) 올라간 백업이 QR 과 맞지 않습니다'),
    (STEP, 'BLOCKED', True, 'X1_BACKUP_FETCH_FAILED', '(합성) 백업을 받아 오지 못했습니다 — 다시 하십시오'),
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
    assert X1_RECEIVE_RESULTS not in rels, X1_RECEIVE_RESULTS
    preload(rels)
    out = {rel: bump(_BASE_CACHE[rel], rel) for rel in rels}
    out[X1_RECEIVE_RESULTS] = results(SRC_X1_RESULTS, X1_RECEIVE_RESULTS, 'ar_x1r', X1_RECEIVE_ROWS)

    # ── 자가 검사(쓰기 전) ──
    assert len(out) == WANT_FILES, len(out)
    for rel in rels:
        a, b = _BASE_CACHE[rel], out[rel]
        assert len(a) == len(b) and a.replace(OLD_VER, NEW_VER, 1) == b, rel      # 버전 줄 한 곳만
    doc = json.loads(out[X1_RECEIVE_RESULTS])
    src = json.loads(out[SRC_X1_RESULTS])
    assert doc['meta'] == src['meta'] and doc['as_of'] == src['as_of'], X1_RECEIVE_RESULTS     # 머리 = 기준 표본
    assert [r['reason_code'] for r in doc['rows']] == [r[3] for r in X1_RECEIVE_ROWS]
    assert [r['retryable'] for r in doc['rows']] == [False, False, True]
    assert all(r['headline'].startswith('(합성) ') for r in doc['rows'])

    # ── 쓰기 ──
    for rel, text in sorted(out.items()):
        path = FX + '/' + rel
        os.makedirs(os.path.dirname(path), exist_ok=True)
        io.open(path, 'w', encoding='utf-8', newline='').write(text)
    on_disk = sum(1 for _b, _d, ns in os.walk(FX) for n in ns if n.endswith('.json'))
    assert len(out) == WANT_FILES == on_disk, (len(out), on_disk)
    print('gen_v152_x1_receive_fixtures: %d files (기준 %d · 신설 1 · 버전 줄만 %d) · contract 1.52.0'
          % (len(out), BASE_FILES, len(out) - 1))


if __name__ == '__main__':
    main()
