#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 v1.51(운영 폰 «지금 실행 모드» · 월간 리포트 발행 알림 · o_08 머리 움직임 · 01 §59 · 13 §8 R350 · 미결 252 · 321 · 305)
픽스처 생성 스크립트 — 손 계산 금지.

자리: packages/domain_contracts/tool/gen_v151_run_mode_fixtures.py (M2 소유 · 화면 담당은 고치지 않는다).
픽스처는 이 스크립트 옆 폴더(../fixtures)에서 찾는다 — 어느 폴더에서 불러도 같다.
관례는 gen_v149_kill_cancel_alert_fixtures.py(버전 줄만 판)를 본떴다(그 스크립트는 그 판 재현용으로 그대로 둔다).

하는 일(01 §59 · 415 → 415 = 신설 0 · 개정 1 · 나머지 버전 줄만)
  (a) 전 봉투의 "contract_version": "1.50.0" → "1.51.0" 한 줄 치환(다른 글자 불변).
  (b) 개정 1 — m8/onboarding_github_results 끝에 한 줄(ar_gh_16 · `GITHUB_HEAD_MOVING` · WATCH · 재시도 — 미결 305).
      글자 = data_sync `GithubArchiveOnboardingText.failure` 그대로(표본 = 엔진 글자 · C-80 결).
  🔴 운영 폰 실행 모드 칸(252) · 뷰어 명령 막힘 문장 · 실행 모드 이름 · 월간 리포트 알림 2(321) = 표본 0(계약 상수 · 엔진 사전).

멱등: 언제나 **기준 커밋(BASE)의 원문**에서 다시 만든다(`git cat-file --batch`).
몇 번을 돌려도 결과가 같다 — 돌린 뒤 `git status` 에 fixtures 변경이 없어야 한다.

쓰는 법(저장소 루트에서):
    PYTHONDONTWRITEBYTECODE=1 python packages/domain_contracts/tool/gen_v151_run_mode_fixtures.py
"""
import io
import os
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8')

HERE = os.path.dirname(os.path.abspath(__file__))
FX = os.path.normpath(os.path.join(HERE, '..', 'fixtures')).replace(os.sep, '/')
ROOT = os.path.normpath(os.path.join(HERE, '..', '..', '..')).replace(os.sep, '/')
FX_REL = os.path.relpath(FX, ROOT).replace(os.sep, '/')
# 계약 1.50.0 · 픽스처 415 의 기준 커밋(origin/main 5b50f103).
BASE = '5b50f103'

OLD_VER = '"contract_version": "1.50.0"'
NEW_VER = '"contract_version": "1.51.0"'
BASE_FILES = 415
WANT_FILES = 415

GITHUB = 'm8/onboarding_github_results.json'
GITHUB_TAIL = '''      "reason_code": "GITHUB_NETWORK",
      "handoff_route": null,
      "retryable": true
    }
  ]
}
'''
GITHUB_ROW = '''      "reason_code": "GITHUB_NETWORK",
      "handoff_route": null,
      "retryable": true
    },
    {
      "action_run_id": "ar_gh_16",
      "id": "CONNECTION_TEST",
      "level": "WATCH",
      "headline": "다른 곳에서 이 저장소에 올리는 중입니다. 잠시 뒤 다시 확인하십시오.",
      "reason_code": "GITHUB_HEAD_MOVING",
      "handoff_route": null,
      "retryable": true
    }
  ]
}
'''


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


def github(s):
    assert s.endswith(GITHUB_TAIL) and s.count('"action_run_id"') == 15, GITHUB
    return s[:-len(GITHUB_TAIL)] + GITHUB_ROW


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
    out[GITHUB] = github(out[GITHUB])

    # ── 자가 검사(쓰기 전) ──
    assert len(out) == WANT_FILES, len(out)
    for rel in rels:
        a, b = _BASE_CACHE[rel], out[rel]
        if rel == GITHUB:
            assert b.count('"action_run_id"') == 16 and b.count('GITHUB_HEAD_MOVING') == 1, rel
            assert b.startswith(a.replace(OLD_VER, NEW_VER, 1)[:-len(GITHUB_TAIL)]), rel     # 앞은 그대로
            continue
        assert len(a) == len(b) and a.replace(OLD_VER, NEW_VER, 1) == b, rel      # 버전 줄 한 곳만

    # ── 쓰기 ──
    for rel, text in sorted(out.items()):
        path = FX + '/' + rel
        os.makedirs(os.path.dirname(path), exist_ok=True)
        io.open(path, 'w', encoding='utf-8', newline='').write(text)
    on_disk = sum(1 for _b, _d, ns in os.walk(FX) for n in ns if n.endswith('.json'))
    assert len(out) == WANT_FILES == on_disk, (len(out), on_disk)
    print('gen_v151_run_mode_fixtures: %d files (기준 %d · 개정 1 · 버전 줄만 %d · 신설 0) · contract 1.51.0'
          % (len(out), BASE_FILES, len(out) - 1))


if __name__ == '__main__':
    main()
