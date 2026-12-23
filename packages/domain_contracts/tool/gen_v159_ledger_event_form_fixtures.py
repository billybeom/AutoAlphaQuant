#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 v1.59(L-4 입출금 · 분배금 기록 · 01 §67 · 13 §8 R393) 픽스처 생성 스크립트 — 손 계산 금지.

자리: packages/domain_contracts/tool/gen_v159_ledger_event_form_fixtures.py (M2 소유 · 화면 담당은 고치지 않는다).
픽스처는 이 스크립트 옆 폴더(../fixtures)에서 찾는다 — 어느 폴더에서 불러도 같다.
관례는 gen_v158_pension_key_fixtures.py 를 본떴다(그 스크립트는 그 판 재현용으로 그대로 둔다).

하는 일(01 §67 · 421 → 425 = 신설 4 · 개정 0 · 나머지 버전 줄만)
  (a) 전 봉투의 "contract_version": "1.58.0" → "1.59.0" 한 줄 치환(다른 글자 불변).
  (b) 신설 4 — `m6/ledger_event_form`(최근 기록 셋 · 하나는 무효) · `_empty`(최근 기록 0) · `_blocked`(원장 개시 전 = 폼 없음) ·
      `m6/ledger_event_receipts_8`(기록 · 어긋남 · 무효 · 거부 넷 · 보류).
      행 = 엔진이 실제로 낸 값이다(core `test/ledger_event_fixture_test.dart` 가 같은 값인지 견준다 — 엔진 글자를 고치면 여기를 같이 고친다).

멱등: 언제나 **기준 커밋(BASE)의 원문**에서 다시 만든다(`git cat-file --batch`).
몇 번을 돌려도 결과가 같다 — 돌린 뒤 `git status` 에 fixtures 변경이 없어야 한다.

쓰는 법(저장소 루트에서):
    PYTHONDONTWRITEBYTECODE=1 python packages/domain_contracts/tool/gen_v159_ledger_event_form_fixtures.py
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
# 계약 1.58.0 · 픽스처 421 의 기준 커밋(origin/main f53f1bbe = #470).
BASE = 'f53f1bbe'

OLD_VER = '"contract_version": "1.58.0"'
NEW_VER = '"contract_version": "1.59.0"'
FILES = 421

AS_OF = {"observed_at": "2026-12-23T03:00:00.000Z", "trade_date": "2026-12-23", "source": "LOCAL_SQLITE", "stale_after_seconds": 93600, "label": "2026-12-23 기준", "stale_reason_code": None, "stale_label": None}
KINDS = [
    {"kind": "WITHDRAWAL", "label": "출금", "hint_text": "계좌에서 밖으로 나간 돈입니다. 내 다른 계좌로 옮긴 돈도 보낸 계좌에서는 출금입니다. 낙폭 계산은 아직 출금을 따로 빼지 않으므로, 큰 금액을 빼면 방어 단계가 올라갈 수 있습니다.", "date_label": "출금한 날", "amount_label": "출금액(원)", "tax_label": None, "symbol_label": None},
    {"kind": "DISTRIBUTION", "label": "분배금", "hint_text": "ETF 분배금입니다. 세금을 떼기 전 금액을 적고, 떼인 세금이 있으면 따로 적으십시오.", "date_label": "분배금이 들어온 날", "amount_label": "세금 떼기 전 금액(원)", "tax_label": "떼인 세금(원) · 모르면 비워 두십시오", "symbol_label": "종목"},
    {"kind": "TAX_WITHHELD", "label": "원천징수", "hint_text": "분배금과 따로 떼인 세금입니다. 예탁금 이용료에서 뗀 세금이 여기에 들어갑니다.", "date_label": "세금이 빠진 날", "amount_label": "떼인 세금(원)", "tax_label": None, "symbol_label": None},
]
ACCOUNTS = [{"alias": "일반", "label": "일반 계좌"}, {"alias": "연금저축", "label": "연금저축 계좌"}]
SYMBOLS = [
    {"symbol": "379810", "label": "379810", "sleeve": "A"},
    {"symbol": "133690", "label": "133690 TIGER 미국나스닥100", "sleeve": "B"},
    {"symbol": "214980", "label": "214980 KODEX 단기채권PLUS", "sleeve": "B"},
    {"symbol": "411060", "label": "411060 ACE KRX금현물", "sleeve": "B"},
    {"symbol": "0085P0", "label": "0085P0 ACE 미국10년국채액티브", "sleeve": "C"},
]
# 거래일(최근 것부터 · 원장 개시 2026-12-01 까지) — (날, 요일).
DATES = [('2026-12-23', '수'),
         ('2026-12-22', '화'),
         ('2026-12-21', '월'),
         ('2026-12-18', '금'),
         ('2026-12-17', '목'),
         ('2026-12-16', '수'),
         ('2026-12-15', '화'),
         ('2026-12-14', '월'),
         ('2026-12-11', '금'),
         ('2026-12-10', '목'),
         ('2026-12-09', '수'),
         ('2026-12-08', '화'),
         ('2026-12-07', '월'),
         ('2026-12-04', '금'),
         ('2026-12-03', '목'),
         ('2026-12-02', '수'),
         ('2026-12-01', '화')]
RECENT = [
    {"event_id": "LE-0000000000000003", "kind": "DISTRIBUTION", "summary_text": "분배금 12,345원", "detail_text": "2026-12-22 · 일반 계좌 · 0085P0 ACE 미국10년국채액티브 · 떼인 세금 1,901원", "status_label": None, "void_label": "무효로 하기", "void_confirm_text": "분배금 12,345원 기록을 무효로 할까요? 원래 줄은 남고, 되돌리는 줄이 하나 더 생깁니다."},
    {"event_id": "LE-0000000000000002", "kind": "WITHDRAWAL", "summary_text": "출금 500,000원", "detail_text": "2026-12-21 · 일반 계좌", "status_label": None, "void_label": "무효로 하기", "void_confirm_text": "출금 500,000원 기록을 무효로 할까요? 원래 줄은 남고, 되돌리는 줄이 하나 더 생깁니다."},
    {"event_id": "LE-0000000000000001", "kind": "TAX_WITHHELD", "summary_text": "원천징수 308원", "detail_text": "2026-12-21 · 연금저축 계좌", "status_label": "무효로 했습니다", "void_label": None, "void_confirm_text": None},
]
BLOCKED = "원장이 아직 시작되지 않아 적을 수 없습니다. 온보딩을 먼저 마치십시오"
RECENT_EMPTY = "아직 적은 기록이 없습니다"
# (상태, 글자, 거부 코드, 되묻기 코드, 되묻기 글자)
RECEIPTS = [
    ("EXECUTED", "원장에 적었습니다", None, None, None),
    ("EXECUTED", "원장에 적었습니다. 앱이 알던 값과 맞지 않습니다. 원장 실사에서 잔고를 확인하십시오", None, None, None),
    ("EXECUTED", "무효로 했습니다. 되돌리는 줄을 원장에 더했습니다", None, None, None),
    ("REJECTED", "적지 않았습니다. 금액을 적으십시오", "INPUT_INVALID", None, None),
    ("REJECTED", "적지 않았습니다. 휴장일입니다. 그다음 거래일로 적으십시오", "LEDGER_EVENT_DATE_INVALID", None, None),
    ("REJECTED", "적지 않았습니다. 하루 안에 종류와 날짜, 금액이 같은 기록이 있습니다", "LEDGER_EVENT_DUPLICATE_SUSPECTED", "DUPLICATE_ACK", "다른 건이 맞습니다. 적기"),
    ("REJECTED", "적지 않았습니다. 무효로 할 기록이 없거나 이미 무효입니다", "LEDGER_EVENT_VOID_TARGET_NOT_ACTIVE", None, None),
    ("HELD_FOR_INTEGRITY", "적지 않았습니다. 원장 무결성을 점검하는 중입니다. 점검이 끝난 뒤 다시 적으십시오", None, None, None),
]


def date_option(day, weekday):
    _y, m, dd = day.split('-')
    return {'date': day, 'label': '%d월 %d일(%s)' % (int(m), int(dd), weekday)}


def form(recent, blocked=None):
    return {
        'title_text': "입출금 · 분배금 기록",
        'notice_text': "매매가 아닌데 계좌 현금이 바뀐 일을 적는 자리입니다. 증권사 앱의 거래내역을 보고 적으십시오. 입금은 입금 계획 화면에서 등록합니다.",
        'kinds': KINDS,
        'accounts': ACCOUNTS,
        'symbols': SYMBOLS,
        'dates': [] if blocked else [date_option(*d) for d in DATES],
        'date_hint_text': "휴장일에 움직인 돈은 그다음 거래일로 적으십시오.",
        'submit_label': "원장에 적기",
        'recent_title': "최근 기록",
        # 막히면 무효 버튼도 없다.
        'recent': [dict(r, void_label=None, void_confirm_text=None) if blocked else r for r in recent],
        'recent_empty_label': None if recent else RECENT_EMPTY,
        'blocked_text': blocked,
        'as_of': AS_OF,
    }


def receipt(n, row):
    # 다른 접수증 표본처럼 없는 칸은 싣지 않는다(C-46 ⑧ — 되묻기 칸이 있으면 값이 있다).
    state, label, code, retry, retry_label = row
    full = {
        'command_id': 'cmd_20261223_%04d' % n, 'kind': 'LEDGER_EVENT_RECORD', 'state': state, 'state_label': label,
        'requested_at': '2026-12-23T03:00:00.000Z', 'expires_at': '2026-12-23T03:30:00.000Z',
        'nonce': 'n_4c1d7e90a2b%d' % n, 'issued_by_device_id': 'dev_operator_01',
        'reject_reason_code': code, 'retry_code': retry, 'retry_label': retry_label,
    }
    return {k: v for k, v in full.items() if v is not None}


def envelope(rows):
    env = {
        'meta': {
            'fixture_version': '0.1.0-draft', 'contract_version': '1.59.0', 'generated_at': '2026-12-23T03:00:00Z',
            'mode': 'LIVE', 'config_hash': 'cfg_fake_0000000000000000', 'seed': 20261223,
            'notice': '합성 데이터. 실계좌·실키 없음.',
        },
        'as_of': {k: v for k, v in AS_OF.items() if v is not None},
        'empty_kind': 'NO_DATA', 'empty_label': None, 'has_more': False, 'rows': rows,
    }
    return json.dumps(env, ensure_ascii=False, indent=2) + '\n'


NEW = {
    'm6/ledger_event_form.json': [form(RECENT)],
    'm6/ledger_event_form_empty.json': [form([])],
    'm6/ledger_event_form_blocked.json': [form(RECENT, BLOCKED)],
    'm6/ledger_event_receipts_8.json': [receipt(n, r) for n, r in enumerate(RECEIPTS, 1)],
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
    for rel, rows in NEW.items():
        assert rel not in out, rel
        out[rel] = envelope(rows)

    # ── 자가 검사(쓰기 전) ──
    for rel in rels:
        assert out[rel].replace(NEW_VER, OLD_VER, 1) == _BASE_CACHE[rel], rel
    for rel, rows in NEW.items():
        env = json.loads(out[rel])
        assert env['rows'] == rows and out[rel].count(NEW_VER) == 1, rel
    for rel in list(NEW)[:3]:
        vm = NEW[rel][0]
        assert (vm['recent_empty_label'] is None) == bool(vm['recent']), rel
        for r in vm['recent']:
            assert (r['void_label'] is None) == (r['void_confirm_text'] is None), rel
            assert r['status_label'] is None or r['void_label'] is None, rel
            assert vm['blocked_text'] is None or r['void_label'] is None, rel

    # ── 쓰기 ──
    for rel, text in sorted(out.items()):
        io.open(FX + '/' + rel, 'w', encoding='utf-8', newline='').write(text)
    on_disk = sum(1 for _b, _d, ns in os.walk(FX) for n in ns if n.endswith('.json'))
    assert len(out) == FILES + len(NEW) == on_disk, (len(out), on_disk)
    print('gen_v159_ledger_event_form_fixtures: %d files (신설 %d · 개정 0 · 버전 줄만 %d) · contract 1.59.0'
          % (len(out), len(NEW), FILES))


if __name__ == '__main__':
    main()
