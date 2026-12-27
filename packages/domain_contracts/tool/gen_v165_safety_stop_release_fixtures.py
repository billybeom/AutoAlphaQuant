#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 v1.65(오래 쉰 뒤의 안전 정지를 사람이 확인하는 단추 · 01 §73 · 13 §8 R446 · 미결 579) 픽스처 생성 스크립트 — 손 계산 금지.

자리: packages/domain_contracts/tool/gen_v165_safety_stop_release_fixtures.py (M2 소유 · 화면 담당은 고치지 않는다).
픽스처는 이 스크립트 옆 폴더(../fixtures)에서 찾는다 — 어느 폴더에서 불러도 같다.
관례는 gen_v161_x1_keys_link_fixtures.py 를 본떴다(그 스크립트는 그 판 재현용으로 그대로 둔다).

하는 일(01 §73 · 427 → 431 = 신설 4 · 개정 8 · 나머지 버전 줄만)
  (a) 전 봉투의 "contract_version": "1.63.0" → "1.65.0" 한 줄 치환(다른 글자 불변 · 1.64.0 = 다른 창 01 §72).
  (b) 개정 5 — x2/resume_gate_* 의 `locked_label` 줄 뒤에 `release_text` · `release` 두 줄(둘 다 null — 안전 정지가 아니다 · K566).
  (c) 개정 3 — 안전 정지 · 재개 점검 글: x2/resume_report_recovery_full · x2/resume_report_screen_recovery_full 의 머리 꼬리 ·
      m5/block_board_resume_incomplete 의 꼬리표 · 푸는 길(K568). 글자 = core 그대로.
  (d) 신설 4 — x2/resume_gate_safety_stop(확인할 수 있음 · 단추) · _confirmed(확인한 뒤) · _recon(대사 불일치라 못 함) ·
      x2/resume_release_results(결과 6 = 남김 1 + 거부 5).

멱등: 언제나 **기준 커밋(BASE)의 원문**에서 다시 만든다(`git cat-file --batch`).
몇 번을 돌려도 결과가 같다 — 돌린 뒤 `git status` 에 fixtures 변경이 없어야 한다.

쓰는 법(저장소 루트에서):
    PYTHONDONTWRITEBYTECODE=1 python packages/domain_contracts/tool/gen_v165_safety_stop_release_fixtures.py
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
# 계약 1.63.0 · 픽스처 427 의 기준 커밋(origin/main 0f4ecb8f = #505).
BASE = '0f4ecb8f'

OLD_VER = '"contract_version": "1.63.0"'
NEW_VER = '"contract_version": "1.65.0"'
BASE_FILES = 427
WANT_FILES = 431

GATES = ['x2/resume_gate_clear.json', 'x2/resume_gate_conservative_defer.json', 'x2/resume_gate_locked.json',
         'x2/resume_gate_reevaluation_failed.json', 'x2/resume_gate_seasonal_pending.json']
REPORTS = ['x2/resume_report_recovery_full.json', 'x2/resume_report_screen_recovery_full.json']
BOARD = 'm5/block_board_resume_incomplete.json'
REVISED = GATES + REPORTS + [BOARD]

TAIL_OLD = '안전 정지: 매매하지 않습니다.'
TAIL_NEW = '안전 정지: 매매하지 않습니다. 재개 화면에서 직접 확인해야 풀립니다.'
# 재개 미완 행의 푸는 길 두 칸(성격 · 안내) — 나란히 붙어 있어 한 토막으로 바꾼다.
_FLAG = '"clear_kind_label": "(합성) %s", "clear_instruction": "%s"'
FLAG_OLD = _FLAG % ('자동으로 풀립니다', '재개 점검이 끝나면 자동으로 풀립니다.')
FLAG_NEW = _FLAG % ('재개 점검에서 풀립니다', '재개 점검이 끝나면 자동으로 풀립니다. 안전 정지이면 재개 화면에서 직접 확인해야 합니다.')

STOPPED = '오래 쉬었거나 오래된 백업으로 되살려 매매를 멈춰 두었습니다. 날이 바뀌어도 저절로 풀리지 않습니다.'
AFTER = '다음 점검에서 한 번 더 확인한 뒤 매매를 다시 시작합니다. 밀린 월말 계획은 새로 주문하지 않고 다음 정기 회차로 넘깁니다.'
READY = STOPPED + ' 보유 종목과 현금이 실제와 맞는지 보고, 맞으면 아래 단추를 눌러 주세요. ' + AFTER
CONFIRMED = '확인했습니다. ' + AFTER
RECON = STOPPED + ' 증권사 기록과 어긋난 잔고가 남아 있어 아직 다시 시작할 수 없습니다. 주문 차단 화면에서 먼저 해결해 주세요.'
BUTTON = '확인하고 다시 시작'

STOP = 'x2/resume_gate_safety_stop.json'
STOP_CONFIRMED = 'x2/resume_gate_safety_stop_confirmed.json'
STOP_RECON = 'x2/resume_gate_safety_stop_recon.json'
RESULTS = 'x2/resume_release_results.json'
NEW = [STOP, STOP_CONFIRMED, STOP_RECON, RESULTS]

AS_OF = ('{ "observed_at": "2026-12-22T00:45:00Z", "trade_date": "2026-12-22", "source": "LOCAL_SQLITE", '
         '"stale_after_seconds": 93600, "label": "재개 기준 2026-12-22 09:45" }')
HEAD = ('{\n  "meta": {\n    "fixture_version": "0.1.0-draft",\n    ' + NEW_VER + ',\n'
        '    "generated_at": "2026-12-27T03:00:00Z",\n    "mode": "LIVE",\n    "config_hash": "cfg_fake_0000000000000000",\n'
        '    "seed": 20261227,\n    "notice": "합성 데이터. 실계좌·실키 없음."\n  },\n'
        '  "as_of": ' + AS_OF + ',\n  "empty_kind": "NO_DATA",\n  "empty_label": null,\n  "has_more": false,\n  "rows": [\n')
FOOT = '\n  ]\n}\n'

# x2/resume_report_recovery_full 과 같은 회차(항목 · 셈 그대로).
ROWS = [('pw_x2_11', '(합성) 슬리브 B 밴드 이탈 매수', 'SAFETY_STOP', '안전 정지: 기기와 장부 검증이 먼저입니다', 'BLOCKED'),
        ('pw_x2_12', '(합성) 슬리브 C 재매수', 'SAFETY_STOP', '안전 정지: 기기와 장부 검증이 먼저입니다', 'BLOCKED'),
        ('pw_x2_13', '(합성) 슬리브 A 트랜치 다음 단계', 'DUE_PASSED', '유효기한(12월 19일)이 지났습니다', 'INFO')]
# 결과 = core `resumeReleaseResultOf` 의 수준 · 글자.
RESULT_ROWS = [
    ('OK', CONFIRMED, None),
    ('INFO', '지금은 안전 정지가 아니어서 확인할 것이 없습니다.', 'RESUME_RELEASE_NOT_STOPPED'),
    ('INFO', '이미 확인했습니다. 다음 점검에서 매매를 다시 시작합니다.', 'RESUME_RELEASE_ALREADY'),
    ('BLOCKED', '증권사 기록과 어긋난 잔고가 남아 있어 확인을 받지 않았습니다.', 'RECON_MISMATCH_REMAINS'),
    ('BLOCKED', '체결됐는지 모르는 주문이 남아 있어 확인을 받지 않았습니다.', 'UNKNOWN_ORDERS_REMAIN'),
    ('BLOCKED', '처리 중인 주문이 남아 있어 확인을 받지 않았습니다.', 'RESIDUAL_ORDERS_REMAIN'),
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


def once(s, old, new, rel):
    assert s.count(old) == 1, (rel, s.count(old))
    return s.replace(old, new, 1)


def j(v):
    return json.dumps(v, ensure_ascii=False)


def release_lines(text, pressable):
    button = '{ "id": "RESUME_RELEASE", "args": {}, "label": %s }' % j(BUTTON) if pressable else 'null'
    return '      "release_text": %s,\n      "release": %s,\n' % (j(text), button)


def with_release_null(s, rel):
    lines = s.split('\n')
    at = [i for i, ln in enumerate(lines) if ln.startswith('      "locked_label": ')]
    assert len(at) == 1, (rel, at)
    lines[at[0]:at[0] + 1] = [lines[at[0]], '      "release_text": null,', '      "release": null,']
    return '\n'.join(lines)


def gate(text, pressable):
    rows = ',\n'.join(
        '        {\n          "work_id": %s,\n          "one_line": %s,\n          "reason_code": %s,\n'
        '          "reason_label": %s,\n          "level": %s,\n          "actions": []\n        }'
        % tuple(j(v) for v in r) for r in ROWS)
    return (HEAD + '    {\n      "headline": '
            + j('11거래일 미실행: 재판정 0 / 만료 1 / 대체 0 / 차단 2 / 복구할 수 없음 1. ' + TAIL_NEW)
            + ',\n      "mode_label": "11거래일 미실행: 안전 정지",\n      "level": "BLOCKED",\n      "rows": [\n' + rows
            + '\n      ],\n      "report_link": { "label": "(합성) 재개 리포트 보기", "deep_link": "aaq://x2/resume-report" },\n'
              '      "locked_label": null,\n' + release_lines(text, pressable) + '      "as_of": ' + AS_OF + '\n    }' + FOOT)


def results():
    return HEAD + ',\n'.join(
        '    {\n      "action_run_id": "ar_x2_rel_%02d",\n      "id": "RESUME_RELEASE",\n      "level": %s,\n'
        '      "headline": %s,\n      "reason_code": %s,\n      "handoff_route": null,\n      "retryable": false\n    }'
        % (i + 1, j(level), j('(합성) ' + line), j(code)) for i, (level, line, code) in enumerate(RESULT_ROWS)) + FOOT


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
    assert sorted(GATES) == [r for r in sorted(rels) if r.startswith('x2/resume_gate_')], GATES
    preload(rels)
    out = {rel: once(_BASE_CACHE[rel], OLD_VER, NEW_VER, rel) for rel in rels}
    for rel in GATES:
        out[rel] = with_release_null(out[rel], rel)
    for rel in REPORTS:
        out[rel] = once(out[rel], TAIL_OLD, TAIL_NEW, rel)
    out[BOARD] = once(out[BOARD], FLAG_OLD, FLAG_NEW, BOARD)
    out[STOP] = gate(READY, True)
    out[STOP_CONFIRMED] = gate(CONFIRMED, False)
    out[STOP_RECON] = gate(RECON, False)
    out[RESULTS] = results()

    # ── 자가 검사(쓰기 전) ──
    assert len(out) == WANT_FILES, len(out)
    for rel in rels:
        a, b = _BASE_CACHE[rel], out[rel]
        if rel not in REVISED:
            assert len(a) == len(b) and a.replace(OLD_VER, NEW_VER, 1) == b, rel      # 버전 줄 한 곳만
            continue
        was, now = json.loads(a), json.loads(b)
        now['meta']['contract_version'] = was['meta']['contract_version']
        if rel in GATES:                                                              # 칸 둘만 더해졌다
            row = now['rows'][0]
            assert row.pop('release_text', 0) is None and row.pop('release', 0) is None, rel
            assert was == now, rel
        else:                                                                         # 그 글자만 바뀌었다
            assert json.dumps(was, ensure_ascii=False).replace(TAIL_OLD, TAIL_NEW).replace(FLAG_OLD, FLAG_NEW) \
                == json.dumps(now, ensure_ascii=False), rel
    full = json.loads(out[REPORTS[0]])['rows'][0]
    for rel in (STOP, STOP_CONFIRMED, STOP_RECON):                                    # 같은 회차를 말한다
        g = json.loads(out[rel])['rows'][0]
        assert g['headline'] == full['headline'] and g['mode_label'] == full['mode_label'], rel
        assert [(r['work_id'], r['one_line'], r['reason_label']) for r in g['rows']] \
            == [(i['work_id'], i['one_line'], i['reevaluated_line']) for i in full['items']], rel

    # ── 쓰기 ──
    for rel, text in sorted(out.items()):
        path = FX + '/' + rel
        os.makedirs(os.path.dirname(path), exist_ok=True)
        io.open(path, 'w', encoding='utf-8', newline='').write(text)
    on_disk = sum(1 for _b, _d, ns in os.walk(FX) for n in ns if n.endswith('.json'))
    assert len(out) == WANT_FILES == on_disk, (len(out), on_disk)
    print('gen_v165_safety_stop_release_fixtures: %d files (기준 %d · 신설 4 · 개정 %d · 버전 줄만 %d) · contract 1.65.0'
          % (len(out), BASE_FILES, len(REVISED), len(rels) - len(REVISED)))


if __name__ == '__main__':
    main()
