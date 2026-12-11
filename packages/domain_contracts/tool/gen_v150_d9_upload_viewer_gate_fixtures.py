#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 v1.50(D9 올리기 묶음 · X1 진행기 결과 · 01 §58 · 13 §8 R343 · 미결 354 ⓒⓔ) 픽스처 생성 스크립트 — 손 계산 금지.

자리: packages/domain_contracts/tool/gen_v150_d9_upload_viewer_gate_fixtures.py (M2 소유 · 화면 담당은 고치지 않는다).
픽스처는 이 스크립트 옆 폴더(../fixtures)에서 찾는다 — 어느 폴더에서 불러도 같다.

하는 일(01 §58 · 신설 5 · 나머지 = 버전 줄만)
  (a) 전 봉투의 "contract_version": OLD → NEW 한 줄 치환(OLD == NEW 면 치환 0 — 판 올리기 전 내용만 만들 때).
  (b) 신설 5 — m9/backup_uploaded · backup_upload_failed · backup_upload_off(S09 VM 3 = 기준 `m9/backup` 의 세 줄만 바꾼 판 ·
      새 칸 0 · K475) · m9/backup_upload_action_results(결과 7 · 머리 = 기준 `m9/backup_action_results`) ·
      x1/x1_plan_step_results(결과 4 · 머리 = 기준 `x1/x1_action_results` · K476).
  🔴 결과 글자 = «(합성)» 머리(S09 · X1 결과 표본 관례 · C-58 ⑤) — 엔진 글자 원천(368 · D9f/D9g)이 머리를 뗀 글자를 쓴다.
  🔴 «새 폰에서 받을 수 있다» 약속 글자 0(받기 = D9f 뒤) · 크기 · 경로 · 파일 이름 · 저장소 주소 · 토큰 값 0.

멱등: 언제나 **기준 커밋(BASE)의 원문**에서 다시 만든다(`git cat-file --batch`).

쓰는 법(저장소 루트에서):
    PYTHONDONTWRITEBYTECODE=1 python packages/domain_contracts/tool/gen_v150_d9_upload_viewer_gate_fixtures.py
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
# 기준 커밋(origin/main · v1.49 #402 병합 뒤 · 픽스처 410 · 계약 1.49.0).
BASE = '1989e7df'
OLD = '1.49.0'
NEW = '1.50.0'
OLD_VER = '"contract_version": "%s"' % OLD
NEW_VER = '"contract_version": "%s"' % NEW

SRC_BACKUP = 'm9/backup.json'
SRC_BACKUP_RESULTS = 'm9/backup_action_results.json'
SRC_X1_RESULTS = 'x1/x1_action_results.json'

UPLOADED = 'm9/backup_uploaded.json'
UPLOAD_FAILED = 'm9/backup_upload_failed.json'
UPLOAD_OFF = 'm9/backup_upload_off.json'
UPLOAD_RESULTS = 'm9/backup_upload_action_results.json'
X1_STEP_RESULTS = 'x1/x1_plan_step_results.json'
NEW_FILES = (UPLOAD_RESULTS, UPLOAD_FAILED, UPLOAD_OFF, UPLOADED, X1_STEP_RESULTS)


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
    return [p[len(FX_REL) + 1:] for p in out.split('\n') if p.endswith('.json')]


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


def j(v):
    return json.dumps(v, ensure_ascii=False)


def swap(s, old, new, rel):
    assert s.count(old) == 1, (rel, old)
    return s.replace(old, new, 1)


# ── S09 VM 3(기준 `m9/backup` 의 세 줄만 바꾼다 — 지점 · 버튼 · 링크 · 기준 시각 그대로) ─────────────────────
LAST = '"last_backup_text": "마지막 백업 11-17 21:40",'
LEVEL = '"level": "OK",'
NOTICE = '"notice_text": "백업은 이 폰 안에만 있습니다. 폰을 잃어버리면 사본도 함께 잃습니다.",'

VM_SWAPS = {
    UPLOADED: (
        '"last_backup_text": "마지막 백업 11-17 21:40 · 바깥 저장소에 올림",',
        '"level": "OK",',
        '"notice_text": "백업은 이 폰과 비공개 아카이브 저장소에 있습니다.",',
    ),
    UPLOAD_FAILED: (
        '"last_backup_text": "마지막 백업 11-17 21:40 · 바깥 저장소에 못 올림",',
        '"level": "WATCH",',
        '"notice_text": "바깥 저장소에는 11-10 20:05 지점까지만 있습니다. 지금 백업을 다시 눌러 주세요.",',
    ),
    UPLOAD_OFF: (
        '"last_backup_text": "마지막 백업 11-17 21:40",',
        '"level": "INFO",',
        '"notice_text": "바깥 올리기가 꺼져 있어 백업은 이 폰 안에만 있습니다. 폰을 잃어버리면 사본도 함께 잃습니다.",',
    ),
}


def vm_variant(rel):
    s = bump(_BASE_CACHE[SRC_BACKUP], rel)
    last, level, notice = VM_SWAPS[rel]
    s = swap(s, LAST, last, rel)
    s = swap(s, LEVEL, level, rel)
    s = swap(s, NOTICE, notice, rel)
    return s


# ── 결과 2(머리 = 기준 형제 표본의 봉투 그대로 · 행만 새로) ─────────────────────────────────────────────
ROWS_OPEN = '  "rows": [\n'
TAIL = '  ]\n}\n'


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


BRN = 'BACKUP_RUN_NOW'
UPLOAD_ROWS = [
    (BRN, 'OK', False, None, '(합성) 복원 지점을 만들어 바깥 저장소에 올렸습니다.'),
    (BRN, 'WATCH', False, None,
     '(합성) 복원 지점은 만들었지만 바깥 저장소에 올리지 못했습니다. 지점은 이 폰에 남아 있습니다. 잠시 뒤 다시 눌러 주세요.'),
    (BRN, 'INFO', False, None, '(합성) 복원 지점을 만들었습니다. 바깥 저장소에는 다음 백업 때 함께 올립니다.'),
    (BRN, 'INFO', False, 'BACKUP_UPLOAD_OFF', '(합성) 복원 지점을 이 폰 안에만 만들었습니다. 바깥 올리기가 꺼져 있습니다.'),
    (BRN, 'ACT', False, 'BACKUP_TOO_LARGE',
     '(합성) 복원 지점이 너무 커서 바깥 저장소에 올리지 않았습니다. 지점은 이 폰에 남아 있습니다.'),
    (BRN, 'BLOCKED', False, 'BACKUP_SECRET_BLOCKED',
     '(합성) 복원 지점에서 비밀 값으로 보이는 글자를 찾아 바깥 저장소에 올리지 않았습니다. 지점은 이 폰에 남아 있습니다.'),
    (BRN, 'ACT', False, 'BACKUP_REMOTE_CONFLICT',
     '(합성) 바깥 저장소에 같은 이름의 다른 지점이 있어 덮어쓰지 않았습니다. 지점은 이 폰에 남아 있습니다.'),
]

STEP = 'X1_PLAN_STEP'
X1_STEP_ROWS = [
    (STEP, 'BLOCKED', True, 'X1_BACKUP_PUSH_FAILED',
     '(합성) 백업을 바깥 저장소에 올리지 못했습니다 — 지점은 이 폰에 남아 있습니다 · 다시 하십시오'),
    (STEP, 'BLOCKED', True, 'X1_BACKUP_NOT_UPLOADED', '(합성) 이번 백업이 바깥 저장소에 없습니다 — 다시 하십시오'),
    (STEP, 'BLOCKED', False, 'X1_BACKUP_NOT_CONFIRMED', '(합성) 바깥 저장소의 백업이 이 폰의 백업과 다릅니다'),
    (STEP, 'BLOCKED', False, 'X1_RETIRE_NOT_MIGRATED',
     '(합성) 서버에 기기 은퇴 기능이 아직 없습니다 — 서버 이주 SQL 을 붙인 뒤 다시 하십시오'),
]


def new_files():
    out = {}
    for rel in (UPLOADED, UPLOAD_FAILED, UPLOAD_OFF):
        out[rel] = vm_variant(rel)
    out[UPLOAD_RESULTS] = results(SRC_BACKUP_RESULTS, UPLOAD_RESULTS, 'ar_s09u', UPLOAD_ROWS)
    out[X1_STEP_RESULTS] = results(SRC_X1_RESULTS, X1_STEP_RESULTS, 'ar_x1s', X1_STEP_ROWS)
    return out


def main():
    check_base_fresh()
    rels = base_files()
    preload(rels)
    out = {}
    for rel in rels:
        assert rel not in NEW_FILES, rel
        out[rel] = bump(_BASE_CACHE[rel], rel)
    made = new_files()
    out.update(made)

    # ── 자가 검사(쓰기 전) ──
    assert len(out) == len(rels) + len(NEW_FILES), len(out)
    for rel in rels:
        assert _BASE_CACHE[rel].replace(OLD_VER, NEW_VER, 1) == out[rel], rel      # 버전 줄 한 곳만
    for rel, text in out.items():
        json.loads(text)
        assert '\r' not in text, rel
    for rel in NEW_FILES:
        t = out[rel]
        for bad in ('@', 'ghp_', 'github_pat_', 'https://', 'http://', '.sqlite', 'manifest', 'KB', 'MB', '바이트',
                    '받을 수 있', '새 폰에서'):
            assert bad not in t, (rel, bad)
    # VM 3 = 기준 `m9/backup` 과 세 줄만 다르다.
    base_lines = bump(_BASE_CACHE[SRC_BACKUP], SRC_BACKUP).split('\n')
    for rel in (UPLOADED, UPLOAD_FAILED, UPLOAD_OFF):
        lines = out[rel].split('\n')
        assert len(lines) == len(base_lines), rel
        diff = [i for i, (a, b) in enumerate(zip(base_lines, lines)) if a != b]
        assert len(diff) <= 3 and diff, (rel, diff)

    # ── 쓰기 ──
    for rel, text in sorted(out.items()):
        path = FX + '/' + rel
        os.makedirs(os.path.dirname(path), exist_ok=True)
        if not os.path.exists(path) or io.open(path, encoding='utf-8', newline='').read() != text:
            io.open(path, 'w', encoding='utf-8', newline='').write(text)
    on_disk = sum(1 for _b, _d, ns in os.walk(FX) for n in ns if n.endswith('.json'))
    assert len(out) == on_disk, (len(out), on_disk)
    print('gen_v150_d9_upload_viewer_gate_fixtures: %d files (기준 %d · 신설 %d) · contract %s → %s'
          % (len(out), len(rels), len(NEW_FILES), OLD, NEW))


if __name__ == '__main__':
    main()
