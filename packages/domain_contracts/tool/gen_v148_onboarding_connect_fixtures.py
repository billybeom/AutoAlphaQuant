#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""계약 v1.48(온보딩 남은 셋 — o_10 healthchecks · o_09 알림 · 워치독 채널 · o_08 GitHub · 01 §56 · 13 R304 · 미결 270) 픽스처 생성 스크립트 — 손 계산 금지.

자리: packages/domain_contracts/tool/gen_v148_onboarding_connect_fixtures.py (M2 소유 · 화면 담당은 고치지 않는다).
픽스처는 이 스크립트 옆 폴더(../fixtures)에서 찾는다 — 어느 폴더에서 불러도 같다.

하는 일(01 §56 · 신설 7 · 나머지 = 버전 줄만)
  (a) 전 봉투의 "contract_version": OLD → NEW 한 줄 치환(OLD == NEW 면 치환 0 — 판 올리기 전 내용만 만들 때).
  (b) 신설 7 — m8/onboarding_step_detail_healthchecks · _notify_send · _notify_confirm · _github(상세 4) ·
      m8/onboarding_healthchecks_results · _notify_results · _github_results(결과 3).
  🔴 상세 글자(where · how · 확인 글자 · 동작 이름) = 엔진 카탈로그가 그대로 쓸 글자(조립 카드 13 §8 R307 · R308 이 맞춘다).
  🔴 키 · 토큰 · 저장소 주소 · 이메일 값 0(종류만).

멱등: 언제나 **기준 커밋(BASE)의 원문**에서 다시 만든다(`git cat-file --batch`).

쓰는 법(저장소 루트에서):
    PYTHONDONTWRITEBYTECODE=1 python packages/domain_contracts/tool/gen_v148_onboarding_connect_fixtures.py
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
# 기준 커밋(origin/main) — 🔴 판 올리기(1.47.0 → 1.48.0)는 v1.46(#397) · v1.47(#398) 병합 뒤 그 main 으로 바꾼다.
BASE = 'd734f825'
OLD = '1.45.0'
NEW = '1.45.0'
OLD_VER = '"contract_version": "%s"' % OLD
NEW_VER = '"contract_version": "%s"' % NEW

DETAIL_HC = 'm8/onboarding_step_detail_healthchecks.json'
DETAIL_NOTIFY_SEND = 'm8/onboarding_step_detail_notify_send.json'
DETAIL_NOTIFY_CONFIRM = 'm8/onboarding_step_detail_notify_confirm.json'
DETAIL_GITHUB = 'm8/onboarding_step_detail_github.json'
RESULTS_HC = 'm8/onboarding_healthchecks_results.json'
RESULTS_NOTIFY = 'm8/onboarding_notify_results.json'
RESULTS_GITHUB = 'm8/onboarding_github_results.json'
NEW_FILES = (DETAIL_HC, DETAIL_NOTIFY_SEND, DETAIL_NOTIFY_CONFIRM, DETAIL_GITHUB, RESULTS_HC, RESULTS_NOTIFY, RESULTS_GITHUB)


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


def inline(d):
    if not d:
        return '{}'
    return '{ ' + ', '.join('%s: %s' % (j(k), inline(v) if isinstance(v, dict) else j(v)) for k, v in d.items()) + ' }'


HEAD = ('{\n  "meta": {\n    "fixture_version": "0.1.0-draft",\n    "contract_version": "%s",\n'
        '    "generated_at": "2026-11-03T09:00:00Z",\n    "mode": "LIVE",\n    "config_hash": "cfg_fake_0000000000000000",\n'
        '    "seed": 20261103,\n    "notice": "합성 데이터. 실계좌·실키 없음."\n  },\n'
        '  "as_of": { "observed_at": "2026-08-31T09:00:00Z", "trade_date": "2026-08-31", "source": "LOCAL_SQLITE", '
        '"stale_after_seconds": 93600, "label": "온보딩 기준 2026-08-31" },\n'
        '  "empty_kind": "NO_DATA",\n  "empty_label": null,\n  "has_more": false,\n  "rows": [\n')
TAIL = '  ]\n}\n'

OPEN_GATE = {'code': 'STEP_OPEN', 'label': '열렸습니다', 'state': 'PASS', 'blocked_reason_code': None}


def step(step_id, order, title, why, seconds, estimated, state, label, gate):
    return {
        'step_id': step_id, 'track': 'FRESH', 'order': order, 'title': title, 'why_line': why,
        'where_deep_link': None, 'estimated_seconds': seconds, 'estimated_text': estimated,
        'requirement': 'REQUIRED', 'state': state, 'verification_label': label, 'verified_until': None,
        'failure_reason_code': None, 'requirement_label': '필수', 'warning_label': None,
        'verified_until_text': None, 'failure_text': None, 'gate': gate,
        'detail_deep_link': 'aaq://onboarding/%s' % step_id,
    }


def detail(st, where, how, verify, slot):
    return (HEAD % NEW) + ('    {\n      "step": %s,\n      "missing_label": null,\n      "where_text": %s,\n'
                           '      "how_text": %s,\n      "verify": %s,\n      "secret_slot_id": %s\n    }\n'
                           % (inline(st), j(where), j(how), inline(verify), j(slot))) + TAIL


def results(prefix, rows):
    out = []
    for i, (aid, level, retry, code, headline) in enumerate(rows, 1):
        out.append('    {\n      "action_run_id": %s,\n      "id": %s,\n      "level": %s,\n      "headline": %s,\n'
                   '      "reason_code": %s,\n      "handoff_route": null,\n      "retryable": %s\n    }'
                   % (j('%s_%02d' % (prefix, i)), j(aid), j(level), j(headline), j(code), 'true' if retry else 'false'))
    return (HEAD % NEW) + ',\n'.join(out) + '\n' + TAIL


# ── 상세 4 ─────────────────────────────────────────────────────────────
O10 = ('o_10', 9, 'healthchecks.io 연결', '폰이 멈추면 바깥에서 알려 줍니다.', 300, '약 5분')
O09 = ('o_09', 8, '알림 채널 · 워치독 채널', '안내를 못 받는 것도 사고입니다.', 480, '약 8분')
O08 = ('o_08', 7, 'GitHub 데이터 저장소', '매일 기록을 보관합니다.', 600, '약 10분')

HC_WHERE = 'healthchecks.io 프로젝트의 Settings → API Access 화면에서 API key(읽기쓰기)와 Ping key 를 만들어 복사합니다. 읽기 전용 키는 넣지 않습니다.'
HC_HOW = '키를 확인하고 운영 방식에 맞는 감시 체크를 만든 뒤 첫 신호를 한 번 보냅니다. 모두 통과해야 키를 저장합니다.'
NOTIFY_WHERE = 'healthchecks.io 프로젝트의 Integrations 화면에 이메일과 텔레그램을 붙여 둡니다.'
NOTIFY_HOW = '시험 알림을 한 번 보냅니다. 휴대폰과 메일에서 받은 것을 확인한 뒤 받음 확인을 누릅니다.'
NOTIFY_SENT_LABEL = '시험 알림을 보냈습니다 — 받았으면 받음 확인을 누르십시오'
NOTIFY_CONFIRM_WHERE = 'healthchecks.io 가 보낸 시험 알림(DOWN)을 이메일과 텔레그램에서 찾습니다.'
NOTIFY_CONFIRM_HOW = '받았으면 받음 확인을 누릅니다. 받지 못했으면 연동을 고친 뒤 다시 보냅니다. 확인하면 시험 체크를 정상으로 되돌립니다.'
GITHUB_WHERE = ('GitHub 의 Settings → Developer settings → Fine-grained tokens 에서 데이터 저장소 하나에만 Contents 읽기쓰기를 준 토큰을 만들어 복사합니다. '
                '저장소 이름은 소유자/이름 꼴입니다.')
GITHUB_HOW = '저장소가 비공개인지 확인하고 토큰으로 빈 커밋을 한 번 올립니다. 통과해야 토큰을 저장하고 만료일을 보여 줍니다.'


def new_files():
    out = {}
    out[DETAIL_HC] = detail(step(*O10, 'NOT_STARTED', None, None), HC_WHERE, HC_HOW,
                            {'id': 'CONNECTION_TEST', 'args': {'target': 'HEALTHCHECKS'}, 'label': '연결 확인'},
                            'SECRET_HEALTHCHECKS')
    out[DETAIL_NOTIFY_SEND] = detail(step(*O09, 'NOT_STARTED', None, OPEN_GATE), NOTIFY_WHERE, NOTIFY_HOW,
                                     {'id': 'CONNECTION_TEST', 'args': {'target': 'NOTIFY_CHANNEL'}, 'label': '시험 알림 보내기'},
                                     None)
    out[DETAIL_NOTIFY_CONFIRM] = detail(step(*O09, 'IN_PROGRESS', NOTIFY_SENT_LABEL, OPEN_GATE), NOTIFY_CONFIRM_WHERE,
                                        NOTIFY_CONFIRM_HOW, {'id': 'NOTIFY_TEST_CONFIRM', 'args': {}, 'label': '받음 확인'},
                                        'SECRET_NOTIFY_TEST')
    out[DETAIL_GITHUB] = detail(step(*O08, 'NOT_STARTED', None, None), GITHUB_WHERE, GITHUB_HOW,
                                {'id': 'CONNECTION_TEST', 'args': {'target': 'GITHUB_ARCHIVE'}, 'label': '연결 확인'},
                                'SECRET_GITHUB_ARCHIVE')
    ct = 'CONNECTION_TEST'
    out[RESULTS_HC] = results('ar_hc', [
        (ct, 'OK', False, None, '키를 확인하고 감시 체크를 만들었습니다. 첫 신호를 보냈습니다.'),
        (ct, 'BLOCKED', False, 'HEALTHCHECKS_INPUT_EMPTY', 'API key 와 Ping key 를 모두 붙여 넣으십시오.'),
        (ct, 'BLOCKED', False, 'HEALTHCHECKS_INPUT_WHITESPACE', '붙여 넣은 값에 빈칸이나 따옴표가 섞였습니다. 다시 복사하십시오.'),
        (ct, 'BLOCKED', False, 'HEALTHCHECKS_API_KEY_INVALID', 'API key 꼴이 아닙니다. API Access 화면의 키를 그대로 복사하십시오.'),
        (ct, 'BLOCKED', False, 'HEALTHCHECKS_PING_KEY_INVALID', 'Ping key 꼴이 아닙니다. API Access 화면의 키를 그대로 복사하십시오.'),
        (ct, 'BLOCKED', False, 'HEALTHCHECKS_UNAUTHORIZED', '키가 거절되었습니다. API Access 화면에서 키를 다시 확인하십시오.'),
        (ct, 'BLOCKED', False, 'HEALTHCHECKS_READ_ONLY_KEY', '읽기 전용 키입니다. 읽기쓰기 API key 를 만들어 붙여 넣으십시오.'),
        (ct, 'BLOCKED', False, 'HEALTHCHECKS_CHECK_LIMIT', '체크를 더 만들 수 없습니다. 쓰지 않는 체크를 지운 뒤 다시 확인하십시오.'),
        (ct, 'WATCH', True, 'HEALTHCHECKS_RATE_LIMITED', '시도가 너무 잦습니다. 잠시 뒤 다시 확인하십시오.'),
        (ct, 'WATCH', True, 'HEALTHCHECKS_SERVER_ERROR', '서버가 응답하지 못했습니다. 잠시 뒤 다시 확인하십시오.'),
        (ct, 'BLOCKED', False, 'HEALTHCHECKS_BAD_RESPONSE', '예상하지 못한 응답입니다. 잠시 뒤 다시 확인하십시오.'),
        (ct, 'WATCH', True, 'HEALTHCHECKS_NETWORK', '연결되지 않았습니다. 망을 확인한 뒤 다시 확인하십시오.'),
    ])
    out[RESULTS_NOTIFY] = results('ar_ntf', [
        (ct, 'OK', False, None, '시험 알림을 보냈습니다. 받았으면 받음 확인을 누르십시오.'),
        (ct, 'BLOCKED', False, 'NOTIFY_CHANNEL_NONE', '붙인 알림 채널이 없습니다. Integrations 화면에서 이메일과 텔레그램을 붙인 뒤 다시 보내십시오.'),
        (ct, 'BLOCKED', False, 'HEALTHCHECKS_UNAUTHORIZED', '키가 거절되었습니다. healthchecks.io 연결 단계를 다시 확인하십시오.'),
        (ct, 'WATCH', True, 'HEALTHCHECKS_NETWORK', '연결되지 않았습니다. 망을 확인한 뒤 다시 보내십시오.'),
        ('NOTIFY_TEST_CONFIRM', 'OK', False, None, '알림 채널을 확인했습니다.'),
        ('NOTIFY_TEST_CONFIRM', 'BLOCKED', False, 'NOTIFY_TEST_NOT_SENT', '보낸 시험 알림이 없습니다. 시험 알림을 먼저 보내십시오.'),
    ])
    out[RESULTS_GITHUB] = results('ar_gh', [
        (ct, 'OK', False, None, '비공개 저장소에 빈 커밋을 올렸습니다. 토큰 만료일을 달력에 적어 두십시오.'),
        (ct, 'BLOCKED', False, 'GITHUB_INPUT_EMPTY', '저장소 이름과 토큰을 모두 붙여 넣으십시오.'),
        (ct, 'BLOCKED', False, 'GITHUB_INPUT_WHITESPACE', '붙여 넣은 값에 빈칸이나 따옴표가 섞였습니다. 다시 복사하십시오.'),
        (ct, 'BLOCKED', False, 'GITHUB_REPO_INVALID', '저장소 이름은 소유자/이름 꼴로 붙여 넣으십시오.'),
        (ct, 'BLOCKED', False, 'GITHUB_CLASSIC_TOKEN_REJECTED', 'Classic 토큰은 받지 않습니다. 저장소 하나에만 권한을 준 Fine-grained 토큰을 만드십시오.'),
        (ct, 'BLOCKED', False, 'GITHUB_TOKEN_INVALID', '토큰 꼴이 아닙니다. 만든 토큰을 그대로 복사하십시오.'),
        (ct, 'BLOCKED', False, 'GITHUB_UNAUTHORIZED', '토큰이 거절되었습니다. 만료되었거나 틀린 토큰입니다. 새로 만들어 붙여 넣으십시오.'),
        (ct, 'BLOCKED', False, 'GITHUB_REPO_NOT_FOUND', '저장소를 찾지 못했습니다. 이름과 토큰의 저장소 범위를 확인하십시오.'),
        (ct, 'BLOCKED', False, 'GITHUB_REPO_PUBLIC_REJECTED', '공개 저장소에는 기록을 올리지 않습니다. 비공개 저장소를 고르십시오.'),
        (ct, 'BLOCKED', False, 'GITHUB_REPO_EMPTY', '저장소가 비어 있습니다. README 하나로 첫 커밋을 만든 뒤 다시 확인하십시오.'),
        (ct, 'BLOCKED', False, 'GITHUB_WRITE_DENIED', '토큰에 쓰기 권한이 없습니다. Contents 권한을 Read and write 로 주십시오.'),
        (ct, 'WATCH', True, 'GITHUB_RATE_LIMITED', '시도가 너무 잦습니다. 잠시 뒤 다시 확인하십시오.'),
        (ct, 'WATCH', True, 'GITHUB_SERVER_ERROR', '서버가 응답하지 못했습니다. 잠시 뒤 다시 확인하십시오.'),
        (ct, 'BLOCKED', False, 'GITHUB_BAD_RESPONSE', '예상하지 못한 응답입니다. 잠시 뒤 다시 확인하십시오.'),
        (ct, 'WATCH', True, 'GITHUB_NETWORK', '연결되지 않았습니다. 망을 확인한 뒤 다시 확인하십시오.'),
    ])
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
        for bad in ('@', 'ghp_', 'github_pat_', 'hc-ping.com', 'api_key', 'ping_key'):
            assert bad not in t, (rel, bad)

    # ── 쓰기 ──
    for rel, text in sorted(out.items()):
        path = FX + '/' + rel
        os.makedirs(os.path.dirname(path), exist_ok=True)
        if not os.path.exists(path) or io.open(path, encoding='utf-8', newline='').read() != text:
            io.open(path, 'w', encoding='utf-8', newline='').write(text)
    on_disk = sum(1 for _b, _d, ns in os.walk(FX) for n in ns if n.endswith('.json'))
    assert len(out) == on_disk, (len(out), on_disk)
    print('gen_v148_onboarding_connect_fixtures: %d files (기준 %d · 신설 %d) · contract %s → %s'
          % (len(out), len(rels), len(NEW_FILES), OLD, NEW))


if __name__ == '__main__':
    main()
