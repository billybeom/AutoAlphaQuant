#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 v1.43(보관 명령 확정의 조건 · M5-13 글자 — 01 §52 · 13 R286 · 미결 258 · 259) 픽스처 생성 스크립트 — 손 계산 금지.

자리: packages/domain_contracts/tool/gen_v143_held_review_fixtures.py (M2 소유 · 화면 담당은 고치지 않는다).
픽스처는 이 스크립트 옆 폴더(../fixtures)에서 찾는다 — 어느 폴더에서 불러도 같다.

하는 일(01 §52 · 402 → 403 = 신설 1 · 개정 4 · 나머지 398 = 버전 줄만)
  (a) 전 봉투의 "contract_version": "1.42.0" → "1.43.0" 한 줄 치환.
  (b) 개정 4 — m5/self_audit_resolve_open(카운터 계좌 글자 · 경로 · 조치 글자 · 실사 링크 2) · m5/held_review_results(거부 +1) ·
      m6/self_report_diff_result · m6/self_report_cash_2(경로 글자).
  (c) 신설 1 — m5/self_audit_resolve_held_not_replayable(= held_blocked 를 바탕으로 막힘 까닭 · 머리 · 둘째 행 요약만 다름).

멱등: 언제나 **기준 커밋(BASE)의 원문**에서 다시 만든다(`git cat-file --batch`).

쓰는 법(저장소 루트에서):
    PYTHONDONTWRITEBYTECODE=1 python packages/domain_contracts/tool/gen_v143_held_review_fixtures.py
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
# 계약 1.42.0 · 픽스처 402 의 기준 커밋(origin/main · R283 병합 5c9bb384 — 🔴 R280(1db02d92)이 손으로 고친
# m6/self_report_diff_result 두 줄(route · route_label)이 이 밑동에 들어 있다).
BASE = '5c9bb384'

OLD_VER = '"contract_version": "1.42.0"'
NEW_VER = '"contract_version": "1.43.0"'
BASE_FILES = 402
WANT_FILES = 403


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


def sub(s, old, new, n=1):
    assert s.count(old) == n, (s.count(old), old)
    return s.replace(old, new)


NEW_REL = 'm5/self_audit_resolve_held_not_replayable.json'
BLOCKED_REL = 'm5/self_audit_resolve_held_blocked.json'


def amend_open(s):
    s = sub(s, '실사 갭 — 일반 위탁 계좌 마지막 실사 뒤 63일', '실사 갭 — 일반 계좌 마지막 실사 뒤 63일')
    s = sub(s, '"route_label": "다시 실사로 해소"', '"route_label": "다음 실사로 해소"', 2)
    s = sub(s, '"label": "다시 실사하기"', '"label": "실사 결과 보기"', 2)
    return sub(s, '        { "label": "일반 위탁 계좌 실사 하기", "deep_link": "aaq://ledger/self-report/2026-08/일반" }\n',
               '        { "label": "일반 계좌 실사 하기", "deep_link": "aaq://ledger/self-report/2026-09/일반" },\n'
               '        { "label": "연금저축 계좌 실사 하기", "deep_link": "aaq://ledger/self-report/2026-09/연금저축" }\n')


def amend_results(s):
    tail = '      "reason_code": "HELD_REVIEW_ARGS_INVALID",\n      "handoff_route": null,\n      "retryable": false\n    }\n'
    row = ('    {\n      "action_run_id": "ar_held_05",\n      "id": "HELD_COMMANDS_CONFIRM",\n      "level": "BLOCKED",\n'
           '      "headline": "(합성) 다시 처리할 수 있는지 확인되지 않은 명령이 있어 확정하지 않았습니다 — 보관된 명령은 그대로 남습니다",\n'
           '      "reason_code": "HELD_REVIEW_NOT_REPLAYABLE",\n      "handoff_route": null,\n      "retryable": false\n    }\n')
    return sub(s, tail, tail[:-1] + ',\n' + row)


def amend_route(s):
    return sub(s, '다시 실사로 해소', '다음 실사로 해소')


AMEND = {
    'm5/self_audit_resolve_open.json': amend_open,
    'm5/held_review_results.json': amend_results,
    'm6/self_report_diff_result.json': amend_route,
    'm6/self_report_cash_2.json': amend_route,
}


def make_new(s):
    s = sub(s, '(합성) 보관된 명령 2건 — 무결성 점검 중', '(합성) 보관된 명령 2건 — 아직 확정할 수 없습니다')
    s = sub(s, '(합성) 원장 무결성 점검이 끝나야 확정할 수 있습니다',
            '(합성) 다시 처리할 수 있는지 확인되지 않은 명령이 있어 확정할 수 없습니다 · 보관된 명령은 그대로 남습니다')
    return sub(s, '(합성) 2026-08 연금저축 계좌 실사', '원문은 원장에 없습니다 — 접수 사실과 지문만 남아 있습니다')


def main():
    check_base_fresh()
    rels = base_files()
    preload(rels)
    out = {}
    for rel in rels:
        s = bump(_BASE_CACHE[rel], rel)
        out[rel] = AMEND[rel](s) if rel in AMEND else s
    assert NEW_REL not in out
    out[NEW_REL] = make_new(bump(_BASE_CACHE[BLOCKED_REL], BLOCKED_REL))

    # ── 자가 검사(쓰기 전) ──
    assert len(out) == WANT_FILES, len(out)
    for rel in rels:
        if rel not in AMEND:
            assert _BASE_CACHE[rel].replace(OLD_VER, NEW_VER, 1) == out[rel], rel      # 버전 줄 한 곳만
    for rel, text in out.items():
        json.loads(text)
        assert '\r' not in text, rel

    # ── 쓰기 ──
    for rel, text in sorted(out.items()):
        path = FX + '/' + rel
        os.makedirs(os.path.dirname(path), exist_ok=True)
        io.open(path, 'w', encoding='utf-8', newline='').write(text)
    on_disk = sum(1 for _b, _d, ns in os.walk(FX) for n in ns if n.endswith('.json'))
    assert len(out) == WANT_FILES == on_disk, (len(out), on_disk)
    print('gen_v143_held_review_fixtures: %d files (기준 %d · 버전 줄만 %d · 개정 %d · 신설 1) · contract 1.43.0'
          % (len(out), BASE_FILES, BASE_FILES - len(AMEND), len(AMEND)))


if __name__ == '__main__':
    main()
