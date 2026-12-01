// Edge Function viewer-pair 시험(설계 13 §8 R311) — `node --test supabase/functions/tests/viewer_pair_test.mjs`.
// 배포 0 · 실 프로젝트 호출 0 · 모듈 0. CI = read_model_client `test/viewer_pair_function_test.dart` 가 부른다.
import assert from 'node:assert/strict';
import { describe, test } from 'node:test';

import {
  DEVICE, FakeSupabase, LEGACY_OPEN, LEGACY_SECRET, NONCE, OPEN, OWNER, SECRET, URL_BASE, json, load, request, source,
} from './fake_supabase.mjs';

const fn = await load();

/** 한 번 부른다 — 응답 = { status, body, text, headers }. */
async function call(sb, req = request()) {
  const res = await fn.handle(req, sb.deps);
  const text = await res.text();
  return { status: res.status, body: JSON.parse(text), text, headers: res.headers };
}

const fresh = () => new FakeSupabase().issue();
const ok = (r) => r.status === 200 && r.body.code === null;

describe('성공', () => {
  test('티켓 → 사용자 → 로그인 → 클레임 네 부름 · 새로고침 토큰과 기기 id', async () => {
    const sb = fresh();
    const r = await call(sb);
    assert.equal(r.status, 200);
    assert.deepEqual(Object.keys(r.body), ['code', 'refresh_token', 'device_id']);
    assert.equal(r.body.code, null);
    assert.equal(r.body.device_id, DEVICE);
    assert.deepEqual(sb.names(), ['ticket', 'create', 'login', 'claim']);
    const [uid] = sb.users.keys();
    assert.equal(sb.refresh.get(r.body.refresh_token), uid, '그 사용자의 새로고침 토큰');
    assert.deepEqual(sb.viewers, [
      { device_id: DEVICE, label: '아이폰', role: 'viewer', status: 'ACTIVE', platform: 'ios', owner_uid: OWNER, auth_uid: uid },
    ]);
    assert.equal(sb.tickets.length, 0, '티켓은 한 번만');
    assert.notEqual(uid, OWNER);
  });

  test('플랫폼이 없어도 된다(null 로 보낸다)', async () => {
    for (const p_platform of [undefined, null]) {
      const sb = fresh();
      assert.ok(ok(await call(sb, request({ p_platform }))));
      assert.equal(sb.viewers[0].platform, null);
    }
  });

  test('응답 = JSON · 쌓아 두지 않는다(no-store)', async () => {
    for (const req of [request(), request({}, { body: 'x' })]) {
      const r = await call(fresh(), req);
      assert.equal(r.headers.get('content-type'), 'application/json; charset=utf-8');
      assert.equal(r.headers.get('cache-control'), 'no-store');
    }
  });

  test('사용자마다 다른 주소 · 비밀번호 — 받는 곳이 없는 주소 · 글자 종류 넷 · bcrypt 길이 안', async () => {
    const seen = new Set();
    for (let i = 0; i < 3; i++) {
      const sb = fresh();
      for (let k = 0; k < i; k++) sb.deps.uuid();
      await call(sb);
      const { email, password, confirmed } = [...sb.users.values()][0];
      assert.match(email, /^viewer-[0-9a-f-]{36}@viewer\.invalid$/);
      assert.match(password, /^Aa1-[A-Za-z0-9_-]{43}$/);
      assert.ok(Buffer.byteLength(password) <= 72);
      assert.equal(confirmed, true);
      seen.add(email).add(password);
    }
    assert.equal(seen.size, 6);
  });

  test('주소의 사용자 id 와 로그인 주소는 서로 다른 무작위다(기기 id 를 싣지 않는다)', async () => {
    const sb = fresh();
    await call(sb);
    const create = JSON.parse(sb.calls[1].body);
    assert.deepEqual(Object.keys(create), ['id', 'email', 'password', 'email_confirm']);
    assert.ok(!create.email.includes(create.id));
    assert.ok(!sb.calls[1].body.includes(DEVICE));
  });

  test('서버가 우리 id 를 쓰지 않아도 그 사용자로 끝까지 간다', async () => {
    const sb = fresh();
    sb.ignoresId = true;
    assert.ok(ok(await call(sb)));
  });
});

describe('티켓을 먼저 확인한다 — 맞지 않으면 사용자를 만들지 않는다', () => {
  const cases = {
    '티켓이 없다': [(sb) => (sb.tickets = []), 'PAIRING_TICKET_INVALID'],
    '논스가 다르다': [(sb) => sb.issue('다른 논스'), 'PAIRING_TICKET_INVALID'],
    '재발급된 뒤의 옛 QR': [(sb) => sb.issue('nonce-SECRET-2'), 'PAIRING_TICKET_INVALID'],
    '만료': [(sb) => sb.issue(NONCE, -1), 'PAIRING_TICKET_EXPIRED'],
    '만료(같은 순간)': [(sb) => sb.issue(NONCE, 0), 'PAIRING_TICKET_EXPIRED'],
  };
  for (const [name, [arrange, code]] of Object.entries(cases)) {
    test(`${name} = ${code}`, async () => {
      const sb = fresh();
      arrange(sb);
      const r = await call(sb);
      assert.equal(r.status, 200);
      assert.deepEqual(r.body, { code });
      assert.deepEqual(sb.names(), ['ticket']);
      assert.equal(sb.made, 0);
    });
  }

  test('만료 1밀리초 앞 = 쓸 수 있다', async () => assert.ok(ok(await call(new FakeSupabase().issue(NONCE, 1)))));

  const broken = {
    '표 권한이 없다(42501 — 미결 314)': (sb) => (sb.ticketGrant = false),
    '망': (sb) => (sb.faults.ticket = ['down']),
    '멎음': (sb) => (sb.faults.ticket = ['hang']),
    '5xx': (sb) => (sb.faults.ticket = [{ status: 503, body: [] }]),
    'HTML': (sb) => (sb.faults.ticket = ['html']),
    '배열 아님': (sb) => (sb.faults.ticket = [{ status: 200, body: {} }]),
    '배열인 척하는 객체': (sb) => (sb.faults.ticket = [{ status: 200, body: { every: 1, length: 0 } }]),
    '행이 객체가 아님': (sb) => (sb.faults.ticket = [{ status: 200, body: [null] }]),
    '행이 배열': (sb) => (sb.faults.ticket = [{ status: 200, body: [[]] }]),
    '행 하나만 객체가 아님': (sb) =>
      (sb.faults.ticket = [{ status: 200, body: [{ expires_at: '2027-01-01T00:00:00Z' }, null] }]),
    '206': (sb) => (sb.faults.ticket = [{ status: 206, body: [{ expires_at: '2027-01-01T00:00:00Z' }] }]),
    '만료 없음': (sb) => (sb.faults.ticket = [{ status: 200, body: [{}] }]),
    '만료가 시각이 아님': (sb) => (sb.faults.ticket = [{ status: 200, body: [{ expires_at: 'x' }] }]),
    '만료가 수(연도)': (sb) => (sb.faults.ticket = [{ status: 200, body: [{ expires_at: 2099 }] }]),
    '만료가 수(밀리초)': (sb) => (sb.faults.ticket = [{ status: 200, body: [{ expires_at: 4102444800000 }] }]),
    '만료가 null': (sb) => (sb.faults.ticket = [{ status: 200, body: [{ expires_at: null }] }]),
    '쓸 수 있는 행과 읽지 못한 행': (sb) =>
      (sb.faults.ticket = [{ status: 200, body: [{ expires_at: '2027-01-01T00:00:00Z' }, { expires_at: 'x' }] }]),
  };
  for (const [name, arrange] of Object.entries(broken)) {
    test(`읽지 못함(${name}) = 502 ticket · 사용자 0`, async () => {
      const sb = fresh();
      arrange(sb);
      const r = await call(sb);
      assert.deepEqual([r.status, r.body], [502, { step: 'ticket' }]);
      assert.deepEqual(sb.names(), ['ticket']);
    });
  }

  test('만료는 읽은 뒤의 시각으로 본다', async () => {
    const sb = new FakeSupabase().issue(NONCE, 1000);
    sb.faults.ticket = [{ slow: 1000 }];
    assert.deepEqual((await call(sb)).body, { code: 'PAIRING_TICKET_EXPIRED' });
    assert.equal(sb.made, 0);
  });

  test('논스를 다듬지 않는다', async () => {
    const sb = new FakeSupabase().issue(' a b ');
    assert.ok(ok(await call(sb, request({ p_ticket_nonce: ' a b ' }))));
    assert.deepEqual((await call(new FakeSupabase().issue('a b'), request({ p_ticket_nonce: ' a b ' }))).body, {
      code: 'PAIRING_TICKET_INVALID',
    });
  });

  test('논스는 해시로만 나간다(주소 · 머리에 평문 0 · 대조 = sha256 UTF-8)', async () => {
    const sb = new FakeSupabase().issue('논스-🔑');
    assert.ok(ok(await call(sb, request({ p_ticket_nonce: '논스-🔑' }))));
    const sent = sb.calls.map((c) => `${decodeURIComponent(c.url)} ${JSON.stringify(c.headers)}`).join('\n');
    assert.ok(!sent.includes('논스'));
  });
});

describe('클레임 거절 = 글자 그대로 · 만든 사용자를 지운다', () => {
  const cases = {
    '티켓을 낸 기기가 회수됐다': [(sb) => (sb.devices[0].status = 'REVOKED'), 'PAIRING_TICKET_INVALID'],
    '이미 있는 기기 id': [
      (sb) => sb.devices.push({ device_id: DEVICE, role: 'viewer', status: 'REVOKED', owner_uid: OWNER, auth_uid: 'x' }),
      'PAIRING_DEVICE_NOT_ELIGIBLE',
    ],
  };
  for (const [name, [arrange, code]] of Object.entries(cases)) {
    test(`${name} = ${code}`, async () => {
      const sb = fresh();
      arrange(sb);
      const r = await call(sb);
      assert.deepEqual([r.status, r.body], [200, { code }]);
      assert.deepEqual(sb.names(), ['ticket', 'create', 'login', 'claim', 'delete']);
      assert.equal(sb.users.size, 0);
    });
  }

  test('확인 뒤 만료 = SQL 이 정한다(PAIRING_TICKET_EXPIRED)', async () => {
    const sb = new FakeSupabase().issue(NONCE, 5000);
    sb.faults.create = [{ slow: 5000 }];
    const r = await call(sb);
    assert.deepEqual(r.body, { code: 'PAIRING_TICKET_EXPIRED' });
    assert.equal(sb.users.size, 0);
  });

  test('지우지 못하면 되읽고(행 0) 한 번 더 지운다 — 거절은 거절이다', async () => {
    for (const f of ['down', 'lost', 'hang', { status: 500, body: {} }]) {
      const sb = fresh();
      sb.devices[0].status = 'REVOKED';
      sb.faults.delete = [f];
      const r = await call(sb);
      assert.deepEqual([r.status, r.body], [200, { code: 'PAIRING_TICKET_INVALID' }]);
      assert.deepEqual(sb.names().slice(4), ['delete', 'device', 'delete']);
      assert.equal(sb.users.size, 0);
    }
  });

  test('두 번 다 지우지 못해도 거절은 거절이다(세 번은 하지 않는다)', async () => {
    const sb = fresh();
    sb.devices[0].status = 'REVOKED';
    sb.faults.delete = ['down', 'down'];
    const r = await call(sb);
    assert.deepEqual([r.status, r.body], [200, { code: 'PAIRING_TICKET_INVALID' }]);
    assert.deepEqual(sb.names().slice(4), ['delete', 'device', 'delete']);
  });

  test('클레임이 두 번 닿아 뒤의 답(기기 자격 없음)을 받았다 = 성공이다', async () => {
    const sb = fresh();
    sb.faults.claim = ['twice'];
    const r = await call(sb);
    assert.ok(ok(r));
    assert.deepEqual(sb.names().slice(3), ['claim', 'delete', 'device']);
    assert.equal(sb.refresh.get(r.body.refresh_token), sb.viewers[0].auth_uid);
  });

  test('남의 기기 행은 내 것이 아니다 — 거절 그대로 · 지우기 실패여도', async () => {
    const sb = fresh();
    sb.devices.push({ device_id: DEVICE, role: 'viewer', status: 'ACTIVE', owner_uid: OWNER, auth_uid: 'x' });
    sb.faults.delete = ['down', 'down'];
    const r = await call(sb);
    assert.deepEqual([r.status, r.body], [200, { code: 'PAIRING_DEVICE_NOT_ELIGIBLE' }]);
  });

  test('같은 티켓 둘이 나란히 — 하나만 성공 · 진 쪽의 사용자는 지운다', async () => {
    const sb = fresh();
    const real = sb.fetch.bind(sb);
    let both;
    const barrier = new Promise((r) => (both = r));
    let claims = 0;
    sb.fetch = async (url, init) => {
      if (url.endsWith('/pairing_claim')) {
        if (++claims === 2) both();
        await barrier; // 둘 다 확인 · 만들기를 지난 뒤에 클레임한다.
      }
      return real(url, init);
    };
    const [a, b] = await Promise.all([
      call(sb, request({ p_device_id: 'a' })),
      call(sb, request({ p_device_id: 'b' })),
    ]);
    assert.equal([a, b].filter(ok).length, 1);
    assert.deepEqual([a, b].find((r) => !ok(r)).body, { code: 'PAIRING_TICKET_INVALID' });
    assert.equal(sb.made, 2, '둘 다 확인을 지났다');
    assert.equal(sb.users.size, 1);
    assert.equal(sb.viewers.length, 1);
    assert.ok(sb.users.has(sb.viewers[0].auth_uid));
  });

  test('같은 청을 다시 = 티켓 무효(사용자를 만들지 않는다 · 앞 기기는 그대로)', async () => {
    const sb = fresh();
    await call(sb);
    const r = await call(sb);
    assert.deepEqual(r.body, { code: 'PAIRING_TICKET_INVALID' });
    assert.equal(sb.made, 1);
    assert.equal(sb.viewers.length, 1);
  });
});

describe('중간 실패 = 만든 사용자를 지운다', () => {
  const table = [
    ['create', 'down', 'user'],
    ['create', 'lost', 'user'],
    ['create', 'hang', 'user'],
    ['create', 'hangAfter', 'user'],
    ['create', { status: 422, body: { error_code: 'email_exists' } }, 'user'],
    ['create', { status: 500, body: { id: '00000000-0000-4000-8000-000000000001' } }, 'user'],
    ['create', { status: 200, body: {} }, 'user'],
    ['create', { status: 200, body: [] }, 'user'],
    ['create', { status: 200, body: null }, 'user'],
    ['create', { status: 200, body: { id: 7 } }, 'user'],
    ['create', { status: 200, body: { id: ['00000000-0000-4000-8000-000000000001'] } }, 'user'],
    ['create', { status: 200, body: { id: '../../x' } }, 'user'],
    ['create', { status: 200, body: { id: '../00000000-0000-4000-8000-000000000001' } }, 'user'],
    ['create', { status: 200, body: { id: '00000000-0000-4000-8000-00000000000g' } }, 'user'],
    ['create', { status: 200, body: { id: '00000000-0000-4000-8000-000000000001/x' } }, 'user'],
    ['create', { status: 200, body: {}, effect: true }, 'user'],
    ['create', 'html', 'user'],
    ['login', 'down', 'login'],
    ['login', 'lost', 'login'],
    ['login', 'hang', 'login'],
    ['login', { status: 400, body: { access_token: 'a', refresh_token: 'r' } }, 'login'],
    ['login', { status: 200, body: { access_token: 'a' } }, 'login'],
    ['login', { status: 200, body: { refresh_token: 'r' } }, 'login'],
    ['login', { status: 200, body: { access_token: 'a', refresh_token: '' } }, 'login'],
    ['login', { status: 200, body: { access_token: 'a b', refresh_token: 'r' } }, 'login'],
    ['login', { status: 200, body: { access_token: 'a', refresh_token: 'r\n' } }, 'login'],
    ['login', { status: 200, body: { access_token: 1, refresh_token: 'r' } }, 'login'],
    ['login', { status: 200, body: null }, 'login'],
    ['claim', 'down', 'claim'],
    ['claim', 'hang', 'claim'],
    ['claim', { status: 500, body: [{ code: null }] }, 'claim'],
    ['claim', { status: 404, body: { code: 'PGRST202' } }, 'claim'],
    ['claim', { status: 200, body: [] }, 'claim'],
    ['claim', { status: 200, body: [{ code: null }, { code: null }] }, 'claim'],
    ['claim', { status: 200, body: { code: null } }, 'claim'],
    ['claim', { status: 200, body: [{}] }, 'claim'],
    ['claim', { status: 200, body: [{ code: 'LEASE_LOST' }] }, 'claim'],
    ['claim', { status: 200, body: [{ code: '' }] }, 'claim'],
    ['claim', 'html', 'claim'],
  ];
  for (const [at, fault, step] of table) {
    test(`${at} · ${JSON.stringify(fault)} = 502 ${step}`, async () => {
      const sb = fresh();
      sb.faults[at] = [fault];
      const r = await call(sb);
      assert.deepEqual([r.status, r.body], [502, { step }]);
      assert.equal(sb.users.size, 0, '사용자가 남지 않는다');
      assert.equal(sb.viewers.length, 0);
      assert.equal(sb.tickets.length, 1, '티켓 그대로 — 다시 누르면 된다');
      const asked = sb.names();
      assert.equal(asked.filter((n) => n === 'delete').length, 1, '한 번 지운다');
      assert.equal(asked.includes('claim'), step === 'claim');
    });

    for (const first of ['down', 'hang', { status: 500, body: {} }]) {
      test(`${at} · ${JSON.stringify(fault)} · 지우기 첫 번째가 ${JSON.stringify(first)} = 한 번 더 지운다`, async () => {
        const sb = fresh();
        sb.faults[at] = [fault];
        sb.faults.delete = [first];
        const r = await call(sb);
        assert.deepEqual([r.status, r.body], [502, { step }]);
        assert.equal(sb.users.size, 0);
        assert.equal(sb.names().filter((n) => n === 'delete').length, 2);
      });
    }
  }

  test('다 지운 뒤에 답한다(답한 뒤의 일은 Edge Runtime 이 끊을 수 있다)', async () => {
    for (const refused of [true, false]) {
      const sb = fresh();
      if (refused) sb.devices[0].status = 'REVOKED';
      else sb.faults.login = ['down'];
      const real = sb.fetch.bind(sb);
      let open;
      const gate = new Promise((r) => (open = r));
      sb.fetch = async (url, init) => {
        if (init.method === 'DELETE') await gate;
        return real(url, init);
      };
      let answered = false;
      const answer = call(sb).then((r) => ((answered = true), r));
      for (let i = 0; i < 20; i++) await new Promise((r) => setImmediate(r));
      assert.equal(answered, false);
      open();
      await answer;
      assert.equal(sb.users.size, 0);
    }
  });

  test('서버가 우리 id 를 쓰지 않았으면 서버가 준 id 를 지운다', async () => {
    const sb = fresh();
    sb.ignoresId = true;
    sb.faults.login = ['down'];
    await call(sb);
    assert.equal(sb.users.size, 0);
    assert.equal(sb.deleted.length, 1);
  });

  test('응답을 잃은 만들기도 지운다(id 를 우리가 지었다)', async () => {
    const sb = fresh();
    sb.faults.create = ['lost'];
    await call(sb);
    assert.equal(sb.made, 1);
    assert.equal(sb.deleted.length, 1);
  });

  test('201 로 만들어도 된다', async () => {
    const sb = fresh();
    sb.faults.create = [null];
    const real = sb.fetch.bind(sb);
    sb.fetch = async (url, init) => {
      const res = await real(url, init);
      return url.endsWith('/admin/users') && init.method === 'POST' ? json(await res.json(), 201) : res;
    };
    assert.ok(ok(await call(sb)));
  });
});

describe('클레임의 답을 잃었다 — 그 사용자로 자기 기기 행을 읽어 정한다', () => {
  for (const lost of ['lost', 'hangAfter', { status: 502, body: {}, effect: true }, { status: 200, body: [{}], effect: true }]) {
    test(`성공했는데 답을 잃음(${JSON.stringify(lost)}) = 성공`, async () => {
      const sb = fresh();
      sb.faults.claim = [lost];
      const r = await call(sb);
      assert.ok(ok(r));
      assert.deepEqual(sb.names().slice(3), ['claim', 'device']);
      assert.equal(sb.refresh.get(r.body.refresh_token), sb.viewers[0].auth_uid);
      assert.equal(sb.users.size, 1);
    });
  }

  for (const first of ['down', 'lost', 'hang', { status: 500, body: [] }, 'html']) {
    test(`읽기도 실패(${JSON.stringify(first)}) → 지우기가 외래 키에 막힌다 → 다시 읽어 성공`, async () => {
      const sb = fresh();
      sb.faults.claim = ['lost'];
      sb.faults.device = [first];
      const r = await call(sb);
      assert.ok(ok(r));
      assert.deepEqual(sb.names().slice(3), ['claim', 'device', 'delete', 'device']);
      assert.equal(sb.users.size, 1, '성공한 사용자를 지우지 않았다');
    });
  }

  test('읽은 뒤에 클레임이 닿음 → 지우기가 막힌다 → 다시 읽어 성공', async () => {
    const sb = fresh();
    sb.faults.claim = [{ late: 'delete' }];
    const r = await call(sb);
    assert.ok(ok(r));
    assert.deepEqual(sb.names().slice(3), ['claim', 'device', 'delete', 'device']);
  });

  test('먼저 지워졌으면 늦은 클레임은 실패한다(행 0)', async () => {
    const sb = fresh();
    sb.faults.claim = [{ late: 'never' }];
    const r = await call(sb);
    assert.deepEqual([r.status, r.body], [502, { step: 'claim' }]);
    assert.equal(sb.users.size, 0);
    assert.equal(sb.viewers.length, 0);
  });

  test('지우지도 읽지도 못하면 모름 = 502(토큰을 주지 않는다 · 두 번까지 지운다)', async () => {
    const sb = fresh();
    sb.faults.claim = ['lost'];
    sb.faults.device = ['down', 'down'];
    const r = await call(sb);
    assert.deepEqual([r.status, r.body], [502, { step: 'claim' }]);
    assert.deepEqual(sb.names().slice(3), ['claim', 'device', 'delete', 'device', 'delete']);
    assert.equal(sb.users.size, 1, '외래 키가 지킨다');
  });

  test('지웠으면 다시 읽지 않는다 · 없는 사용자(404)도 지운 것이다', async () => {
    const sb = fresh();
    sb.faults.claim = ['down'];
    sb.faults.delete = [{ status: 404, body: { error_code: 'user_not_found' } }];
    await call(sb);
    assert.deepEqual(sb.names().slice(3), ['claim', 'device', 'delete']);
  });

  for (const answer of [{ status: 200, body: {} }, { status: 299, body: {} }, 'empty', 'html']) {
    test(`지우기 ${JSON.stringify(answer)} = 지웠다(본문은 보지 않는다 · 빈 204 도)`, async () => {
      const sb = fresh();
      sb.faults.claim = ['down'];
      sb.faults.delete = [answer];
      await call(sb);
      assert.deepEqual(sb.names().slice(3), ['claim', 'device', 'delete']);
    });
  }

  for (const status of [400, 401, 403, 409, 500]) {
    test(`지우기 ${status} = 못 지웠다 → 다시 읽는다`, async () => {
      const sb = fresh();
      sb.faults.claim = ['down'];
      sb.faults.delete = [{ status, body: {} }];
      const r = await call(sb);
      assert.equal(r.status, 502);
      assert.deepEqual(sb.names().slice(3), ['claim', 'device', 'delete', 'device', 'delete']);
      assert.equal(sb.users.size, 0);
    });
  }

  test('없는 사용자의 404 — 새 판 GoTrue 의 글자(code)도', async () => {
    const sb = fresh();
    sb.faults.claim = ['down'];
    sb.faults.delete = [{ status: 404, body: { code: 'user_not_found', message: 'User not found' } }];
    await call(sb);
    assert.deepEqual(sb.names().slice(3), ['claim', 'device', 'delete']);
  });

  test('지우기 300 · 399 · 관문의 404 = 못 지웠다(한 번 더)', async () => {
    const answers = [
      { status: 300, body: {} }, { status: 399, body: {} }, { status: 404, body: { message: 'no Route matched with those values' } },
      { status: 404, body: null }, { status: 404, body: 'user_not_found' }, { status: 404, body: { error_code: 'not_found' } },
      { status: 500, body: { error_code: 'user_not_found' } },
    ];
    for (const answer of answers) {
      const sb = fresh();
      sb.faults.claim = ['down'];
      sb.faults.delete = [answer];
      await call(sb);
      assert.deepEqual(sb.names().slice(3), ['claim', 'device', 'delete', 'device', 'delete']);
    }
  });

  test('되읽기 — 기기 id 를 주소에 싣지 않고 그 id 의 행만 내 것으로 본다', async () => {
    const sb = fresh();
    sb.faults.claim = ['down'];
    sb.faults.device = [{ status: 200, body: [{ device_id: 'other' }] }];
    const r = await call(sb);
    assert.deepEqual([r.status, r.body], [502, { step: 'claim' }]);
    assert.ok(sb.calls.every((c) => !decodeURIComponent(c.url).includes(DEVICE)));

    const two = fresh();
    two.faults.claim = ['lost'];
    two.faults.device = [{ status: 200, body: [{ device_id: 'other' }, { device_id: DEVICE }] }];
    assert.ok(ok(await call(two)));
  });

  test('되읽기의 꼴 아님 = 모름(성공으로 읽지 않는다)', async () => {
    for (const answer of [{ status: 200, body: {} }, { status: 200, body: [null] }, { status: 206, body: [{ device_id: DEVICE }] }, 'html']) {
      const sb = fresh();
      sb.faults.claim = ['down'];
      sb.faults.device = [answer];
      const r = await call(sb);
      assert.deepEqual([r.status, r.body], [502, { step: 'claim' }]);
      assert.equal(sb.users.size, 0);
    }
  });
});

describe('시한', () => {
  test('부름마다 끊는 신호 · 상한 10초', async () => {
    const sb = fresh();
    await call(sb);
    assert.deepEqual(sb.limits, [10000, 10000, 10000, 10000, 10000], '본문 · 네 부름');
    assert.ok(sb.calls.every((c) => c.init.signal instanceof AbortSignal));
  });

  test('남은 시작 시간(15초)이 상한보다 짧으면 그만큼만', async () => {
    const sb = fresh();
    sb.faults.ticket = [{ slow: 4000 }];
    sb.faults.create = [{ slow: 7000 }];
    await call(sb);
    assert.deepEqual(sb.limits, [10000, 10000, 10000, 4000, 10000], '클레임은 온전한 10초');
  });

  test('지우기 상한 = 5초', async () => {
    const sb = fresh();
    sb.faults.claim = ['down'];
    sb.faults.delete = ['down'];
    await call(sb);
    assert.deepEqual(sb.limits.slice(5), [10000, 5000, 10000, 5000], '읽기 · 지우기 · 읽기 · 지우기');
  });

  test('시작 시간을 다 썼으면 클레임을 시작하지 않고 지운다', async () => {
    const sb = fresh();
    sb.faults.ticket = [{ slow: 9000 }];
    sb.faults.login = [{ slow: 6000 }];
    const r = await call(sb);
    assert.deepEqual([r.status, r.body], [502, { step: 'login' }]);
    assert.deepEqual(sb.names(), ['ticket', 'create', 'login', 'delete']);
    assert.equal(sb.users.size, 0);
  });

  test('1밀리초 남았으면 클레임한다', async () => {
    const sb = fresh();
    sb.faults.ticket = [{ slow: 9000 }];
    sb.faults.login = [{ slow: 5999 }];
    assert.ok(ok(await call(sb)));
  });

  test('시작 시간은 청을 받은 때부터 잰다 — 본문이 느려도 가장 긴 길은 55초 안', async () => {
    const bytes = new TextEncoder().encode(JSON.stringify({ p_ticket_nonce: NONCE, p_device_id: DEVICE, p_label: '아이폰' }));
    const slowBody = (sb, ms) =>
      request({}, { duplex: 'half', body: new ReadableStream({ pull: (c) => ((sb.clock += ms), c.enqueue(bytes), c.close()) }, { highWaterMark: 0 }) });
    const sb = fresh();
    const start = sb.clock;
    sb.faults.ticket = [{ slow: 4000 }];
    sb.faults.login = [{ slow: 1999 }];
    sb.faults.claim = ['hang'];
    sb.faults.device = ['hang', 'hang'];
    sb.faults.delete = ['hang', 'hang'];
    await call(sb, slowBody(sb, 9000));
    assert.equal(sb.clock - start, 14999 + 40000);

    const late = fresh();
    const r = await call(late, slowBody(late, 15000));
    assert.equal(r.status, 502);
    assert.equal(late.made, 0, '시간을 다 썼으면 만들지 않는다');
  });

  test('다 쓴 뒤에는 만들지 않는다(상한 0 = 부르지 않는다)', async () => {
    const sb = fresh();
    sb.faults.ticket = [{ slow: 15000 }];
    const r = await call(sb);
    assert.equal(r.status, 502);
    assert.equal(sb.made, 0);
  });

  test('가장 오래 걸려도 60초(뷰어가 기다리는 시간) 안', async () => {
    const sb = fresh();
    const start = sb.clock;
    sb.faults.ticket = [{ slow: 9000 }];
    sb.faults.create = [{ slow: 3000 }];
    sb.faults.login = [{ slow: 2999 }];
    sb.faults.claim = ['hang'];
    sb.faults.device = ['hang', 'hang'];
    sb.faults.delete = ['hang', 'hang'];
    await call(sb);
    assert.equal(sb.clock - start, 14999 + 40000);
  });
});

describe('모든 실패의 조합(망 · 답 잃음 · 멎음 · 5xx)', () => {
  const e500 = { status: 500, body: {} };
  const dels = [[null, null], ['down', null], ['lost', null], [e500, 'down'], ['down', e500]];
  test('성공 = 기기 행과 살아 있는 토큰 · 거절 · 실패 = 만든 사용자가 남지 않는다(지우기가 닿았다면)', async () => {
    const seen = {};
    const saw = (k) => (seen[k] = (seen[k] ?? 0) + 1);
    for (const ticketState of ['있음', '회수']) {
      for (const create of [null, 'lost', e500])
        for (const login of [null, 'hangAfter'])
          for (const claim of [null, 'down', 'lost', 'hangAfter', e500, { late: 'device' }, { late: 'delete' }])
            for (const d1 of [null, 'down', e500])
              for (const [del, again] of dels)
                for (const d2 of [null, 'lost', e500]) {
                  const sb = fresh();
                  if (ticketState === '회수') sb.devices[0].status = 'REVOKED';
                  sb.faults = { create: [create], login: [login], claim: [claim], device: [d1, d2], delete: [del, again] };
                  const r = await call(sb);
                  const landed = sb.deleted.length > 0;
                  const what = JSON.stringify([ticketState, create, login, claim, d1, del, again, d2]);
                  if (ok(r)) {
                    saw('성공');
                    if (sb.names().includes('device')) saw('성공(되읽어서)');
                    assert.equal(sb.viewers.length, 1, what);
                    assert.equal(sb.refresh.get(r.body.refresh_token), sb.viewers[0].auth_uid, what);
                    assert.equal(sb.users.size, 1, what);
                    assert.equal(landed, false, what);
                  } else {
                    assert.ok(!r.text.includes('ref-SECRET'), what);
                    if (r.status === 200) {
                      saw('거절');
                      assert.equal(sb.viewers.length, 0, what);
                      assert.equal(ticketState, '회수', what);
                    } else {
                      saw(`실패 ${r.body.step}`);
                      assert.equal(r.status, 502, what);
                    }
                    if (sb.users.size > 0) {
                      saw('남음');
                      // 남는 길은 둘뿐 — 지우기가 닿지 않았다 · 닿았지만 기기 행이 있어 지워지지 않았다(모름).
                      const blocked = (f) => f === 'down' || f?.status === 500;
                      assert.ok((blocked(del) && blocked(again)) || sb.viewers.length === 1, what);
                    }
                    if (sb.viewers.length > 0) {
                      saw('기기 행이 남은 모름');
                      assert.ok(sb.users.has(sb.viewers[0].auth_uid), what);
                      assert.ok(d2 !== null, `되읽기가 되는데 모름 ${what}`);
                    }
                  }
                }
    }
    for (const k of ['성공', '성공(되읽어서)', '거절', '실패 user', '실패 login', '실패 claim', '남음', '기기 행이 남은 모름']) {
      assert.ok(seen[k] > 20, `${k} = ${seen[k]}`);
    }
  });
});

describe('청한 본문', () => {
  const bad = {
    'JSON 아님': { body: 'x' },
    '빈 본문': { body: '' },
    '배열': { body: '[]' },
    'null': { body: 'null' },
    '글자': { body: '"x"' },
  };
  for (const [name, init] of Object.entries(bad)) {
    test(`${name} = 400 · 부름 0`, async () => {
      const sb = fresh();
      const r = await call(sb, request({}, init));
      assert.deepEqual([r.status, r.body], [400, { step: 'request' }]);
      assert.equal(sb.calls.length, 0);
    });
  }
  const fields = {
    '논스 없음': { p_ticket_nonce: undefined },
    '논스 null': { p_ticket_nonce: null },
    '논스 빈칸': { p_ticket_nonce: '' },
    '논스 수': { p_ticket_nonce: 1 },
    '논스 빈칸만': { p_ticket_nonce: '  ' },
    '논스 NUL': { p_ticket_nonce: 'a\u0000b' },
    '논스 줄바꿈': { p_ticket_nonce: 'a\n' },
    '기기 없음': { p_device_id: undefined },
    '기기 빈 글자': { p_device_id: '' },
    '기기 빈칸': { p_device_id: 'a b' },
    '기기 줄바꿈': { p_device_id: 'a\n' },
    '기기 한글': { p_device_id: '기기' },
    '기기 악센트': { p_device_id: 'caf\u00e9' },
    '기기 제어 글자': { p_device_id: 'a\u007f' },
    '기기 앞 빈칸': { p_device_id: ' a' },
    '기기 129자': { p_device_id: 'x'.repeat(129) },
    '기기 배열': { p_device_id: ['x'] },
    '라벨 없음': { p_label: undefined },
    '라벨 빈칸': { p_label: '  \t' },
    '라벨 수': { p_label: 1 },
    '라벨 NUL': { p_label: 'a\u0000b' },
    '라벨 탭': { p_label: 'a\tb' },
    '라벨 DEL': { p_label: 'a\u007f' },
    '라벨 0x1f': { p_label: 'a\u001f' },
    '플랫폼 수': { p_platform: 1 },
    '플랫폼 객체': { p_platform: {} },
    '플랫폼 NUL': { p_platform: 'i\u0000' },
    '플랫폼 빈 글자': { p_platform: '' },
  };
  for (const [name, over] of Object.entries(fields)) {
    test(`${name} = 400 · 부름 0`, async () => {
      const sb = fresh();
      const r = await call(sb, request(over));
      assert.equal(r.status, 400);
      assert.equal(sb.calls.length, 0);
    });
  }

  test('기기 128자 · 라벨 앞뒤 빈칸은 된다', async () => {
    const sb = fresh();
    assert.ok(ok(await call(sb, request({ p_device_id: 'x'.repeat(128), p_label: ' 아이폰 ' }))));
    assert.equal(sb.viewers[0].label, '아이폰');
  });

  const sized = (n, fill = 'x') => {
    const base = JSON.stringify({ p_ticket_nonce: '', p_device_id: 'd', p_label: 'l' });
    const pad = n - Buffer.byteLength(base);
    return base.replace('""', `"${fill.repeat(Math.floor(pad / Buffer.byteLength(fill)))}${'x'.repeat(pad % Buffer.byteLength(fill))}"`);
  };

  test('4096바이트까지만 받는다(글자 수가 아니라)', async () => {
    for (const fill of ['x', '가']) {
      for (const [n, status] of [[4096, 200], [4097, 400]]) {
        const sb = fresh();
        const r = await call(sb, request({}, { body: sized(n, fill) }));
        assert.equal(Buffer.byteLength(sized(n, fill)), n);
        assert.equal(r.status, status, `${fill} ${n}`);
        assert.equal(sb.calls.length, status === 200 ? 1 : 0);
      }
    }
  });

  /** 나눠 오는 본문 — [chunks] 를 다 주면 닫는다([endless] = 닫지 않고 계속 준다). */
  const streamed = (chunks, { endless = false, stall = false } = {}) => {
    const seen = { pulled: 0, cancelled: false };
    const body = new ReadableStream({
      pull(c) {
        seen.pulled++;
        if (chunks.length > 0) return c.enqueue(chunks.shift());
        if (endless) return c.enqueue(new Uint8Array(1024));
        if (stall) return new Promise(() => {});
        c.close();
      },
      cancel() {
        seen.cancelled = true;
      },
    });
    return [request({}, { body, duplex: 'half' }), seen];
  };

  test('나눠 온 본문도 글자가 깨지지 않는다(글자 가운데서 잘려도)', async () => {
    const bytes = new TextEncoder().encode(JSON.stringify({ p_ticket_nonce: NONCE, p_device_id: DEVICE, p_label: '조회 아이폰' }));
    const sb = fresh();
    const [req] = streamed([...bytes].map((b) => new Uint8Array([b])));
    assert.ok(ok(await call(sb, req)));
    assert.equal(sb.viewers[0].label, '조회 아이폰');
  });

  test('앞의 조각이 온전한 JSON 이어도 — 한도를 넘거나 글자가 잘렸으면 쓰지 않는다', async () => {
    const good = new TextEncoder().encode(JSON.stringify({ p_ticket_nonce: NONCE, p_device_id: DEVICE, p_label: '아이폰' }));
    for (const tail of [new Uint8Array(5000).fill(0x20), new Uint8Array([0xea]), new Uint8Array([0xea, 0xb0])]) {
      const sb = fresh();
      const [req] = streamed([good, tail]);
      const r = await call(sb, req);
      assert.deepEqual([r.status, r.body], [400, { step: 'request' }]);
      assert.equal(sb.calls.length, 0);
    }
    const sb = fresh();
    const [req] = streamed([good, new Uint8Array(10).fill(0x20)]);
    assert.ok(ok(await call(sb, req)), '뒤의 빈칸은 JSON 이다');
  });

  test('끝없는 본문 = 한도에서 그만 받고 400(다 읽지 않는다)', async () => {
    const sb = fresh();
    const [req, seen] = streamed([], { endless: true });
    const r = await call(sb, req);
    assert.deepEqual([r.status, r.body], [400, { step: 'request' }]);
    assert.ok(seen.cancelled);
    assert.ok(seen.pulled < 10, `${seen.pulled}`);
    assert.equal(sb.calls.length, 0);
  });

  test('받고 나면 끊는 신호를 놓아준다(청마다 10초씩 붙들지 않게)', async () => {
    for (const body of [undefined, 'x', 'x'.repeat(5000)]) {
      const sb = fresh();
      const deps = sb.deps;
      const held = new Set();
      const timeout = (ms) => {
        const signal = deps.timeout(ms);
        const [add, remove] = [signal.addEventListener.bind(signal), signal.removeEventListener.bind(signal)];
        signal.addEventListener = (k, f) => (held.add(f), add(k, f));
        signal.removeEventListener = (k, f) => (held.delete(f), remove(k, f));
        return signal;
      };
      // 길이가 적히지 않은 본문(스트림)으로 — 적힌 길이로 먼저 거르는 길을 지나지 않게.
      const raw = new TextEncoder().encode(body ?? (await request().text()));
      const [req] = streamed([raw]);
      await fn.handle(req, { ...deps, timeout: (ms) => (sb.calls.length === 0 && held.size === 0 ? timeout(ms) : deps.timeout(ms)) });
      assert.equal(held.size, 0);
    }
  });

  test('본문이 아예 없는 청 = 400', async () => {
    const sb = fresh();
    const req = new Request(`${URL_BASE}/functions/v1/viewer-pair`, { method: 'POST', headers: { apikey: OPEN } });
    assert.equal(req.body, null);
    const r = await call(sb, req);
    assert.deepEqual([r.status, r.body], [400, { step: 'request' }]);
  });

  test('한도만큼이라고 적힌 본문은 읽는다(적힌 길이가 없어도 · 수가 아니어도)', async () => {
    for (const length of ['4096', '0', 'x', null]) {
      const sb = fresh();
      const headers = new Headers({ apikey: OPEN });
      if (length !== null) headers.set('content-length', length);
      const r = await fn.handle({ method: 'POST', headers, body: request().body }, sb.deps);
      assert.equal((await r.json()).code, null, `${length}`);
    }
  });

  test('한도를 넘는다고 적힌 본문은 읽지 않는다', async () => {
    const sb = fresh();
    const req = { method: 'POST', headers: new Headers({ apikey: OPEN, 'content-length': '4097' }), get body() { throw new Error('읽었다'); } };
    const r = await fn.handle(req, sb.deps);
    assert.equal(r.status, 400);
    assert.deepEqual(await r.json(), { step: 'request' });
  });

  test('멎은 본문 = 10초에서 그만 기다리고 400', async () => {
    const sb = fresh();
    const part = new TextEncoder().encode(JSON.stringify({ p_ticket_nonce: NONCE, p_device_id: DEVICE, p_label: '아이폰' }));
    const [req, seen] = streamed([part], { stall: true });
    const deps = sb.deps;
    const answer = fn.handle(req, deps);
    for (let i = 0; i < 20; i++) await new Promise((r) => setImmediate(r));
    const [[c, ms]] = [...sb.controllers.values()];
    assert.equal(ms, 10000);
    c.abort();
    const r = await answer;
    assert.equal(r.status, 400, '받은 만큼이 온전한 JSON 이어도 쓰지 않는다');
    assert.ok(seen.cancelled);
    assert.equal(sb.calls.length, 0);
  });

  test('클레임에 보내는 칸 = 넷뿐(모르는 칸은 싣지 않는다)', async () => {
    const sb = fresh();
    assert.ok(ok(await call(sb, request({ p_owner_uid: OWNER, role: 'operator' }))));
    assert.deepEqual(Object.keys(JSON.parse(sb.calls[3].body)).sort(), ['p_device_id', 'p_label', 'p_platform', 'p_ticket_nonce']);
  });

  for (const method of ['GET', 'PUT', 'DELETE', 'OPTIONS']) {
    test(`${method} = 405 · 부름 0`, async () => {
      const sb = fresh();
      const r = await call(sb, new Request(`${URL_BASE}/functions/v1/viewer-pair`, { method, headers: { apikey: OPEN } }));
      assert.deepEqual([r.status, r.body], [405, { step: 'request' }]);
      assert.equal(sb.calls.length, 0);
    });
  }
});

describe('부르는 이의 공개 키', () => {
  const bad = {
    '없음': null, '빈 글자': '', '다른 키': 'sb_publishable_OTHER', '비밀 키': SECRET, '앞만 같음': OPEN.slice(0, -1), '뒤에 더': `${OPEN}x`,
    '옛 비밀 키': LEGACY_SECRET, '없는 옛 키': LEGACY_OPEN,
  };
  for (const [name, key] of Object.entries(bad)) {
    test(`${name} = 401 key · 부름 0 · 본문을 읽지 않는다`, async () => {
      const sb = fresh();
      const req = request({}, {}, key);
      const r = await call(sb, req);
      assert.deepEqual([r.status, r.body], [401, { step: 'key' }]);
      assert.equal(sb.calls.length, 0);
      assert.equal(req.bodyUsed, false);
    });
  }

  test('여러 공개 키 가운데 어느 것이든 — 그 키로 로그인 · 클레임한다(이름이 default 가 아니어도)', async () => {
    for (const key of ['sb_publishable_A', 'sb_publishable_B', LEGACY_OPEN]) {
      const sb = fresh();
      sb.openKeys = ['sb_publishable_A', 'sb_publishable_B', LEGACY_OPEN];
      sb.settings = {
        ...sb.settings,
        SUPABASE_PUBLISHABLE_KEYS: JSON.stringify({ web: 'sb_publishable_A', ios: 'sb_publishable_B' }),
        SUPABASE_ANON_KEY: LEGACY_OPEN,
      };
      assert.ok(ok(await call(sb, request({}, {}, key))));
      assert.deepEqual(sb.calls.map((c) => c.headers.apikey), [SECRET, SECRET, key, key]);
    }
  });

  test('글자가 아닌 공개 키는 없는 것이다', async () => {
    const sb = fresh();
    sb.settings = { ...sb.settings, SUPABASE_PUBLISHABLE_KEYS: JSON.stringify({ a: null, b: 1, c: '', d: OPEN }) };
    assert.ok(ok(await call(sb)));
    for (const key of ['null', '1', '']) assert.equal((await call(fresh(), request({}, {}, key))).status, 401);
  });

  test('Authorization 머리로는 들어오지 못한다(apikey 하나)', async () => {
    const sb = fresh();
    const req = new Request(`${URL_BASE}/functions/v1/viewer-pair`, {
      method: 'POST', headers: { authorization: `Bearer ${OPEN}` }, body: '{}',
    });
    assert.equal((await call(sb, req)).status, 401);
  });
});

describe('키', () => {
  const legacy = { SUPABASE_URL: URL_BASE, SUPABASE_SERVICE_ROLE_KEY: LEGACY_SECRET, SUPABASE_ANON_KEY: LEGACY_OPEN };
  const modern = new FakeSupabase().settings;
  const good = {
    '새 키': [modern, SECRET, OPEN],
    '옛 키': [legacy, LEGACY_SECRET, LEGACY_OPEN],
    '둘 다 = 새 키': [{ ...legacy, ...modern }, SECRET, OPEN],
    '이름이 default 가 아닌 하나': [
      { ...modern, SUPABASE_SECRET_KEYS: JSON.stringify({ a: SECRET }), SUPABASE_PUBLISHABLE_KEYS: JSON.stringify({ b: OPEN }) },
      SECRET, OPEN,
    ],
    '여럿이면 default': [
      { ...modern, SUPABASE_SECRET_KEYS: JSON.stringify({ a: 'sb_secret_x', default: SECRET }) },
      SECRET, OPEN,
    ],
    '새 키가 비어 있으면 옛 키': [{ ...legacy, SUPABASE_SECRET_KEYS: '{}', SUPABASE_PUBLISHABLE_KEYS: '' }, LEGACY_SECRET, LEGACY_OPEN],
    '새 키 글자가 깨졌으면 옛 키': [{ ...legacy, SUPABASE_SECRET_KEYS: 'x', SUPABASE_PUBLISHABLE_KEYS: '[]' }, LEGACY_SECRET, LEGACY_OPEN],
    '새 키가 빈 글자면 옛 키': [
      { ...legacy, SUPABASE_SECRET_KEYS: JSON.stringify({ default: '' }), SUPABASE_PUBLISHABLE_KEYS: JSON.stringify({ default: '' }) },
      LEGACY_SECRET, LEGACY_OPEN,
    ],
    '주소 끝 빗금': [{ ...modern, SUPABASE_URL: `${URL_BASE}//` }, SECRET, OPEN],
  };
  for (const [name, [settings, secret, open]] of Object.entries(good)) {
    test(`${name} — 비밀 키는 셋(티켓 · 만들기 · 지우기)에만`, async () => {
      const sb = fresh();
      sb.settings = settings;
      sb.devices[0].status = 'REVOKED';
      await call(sb, request({}, {}, open));
      const head = (n) => sb.calls.find((c) => c.name === n).headers;
      for (const n of ['ticket', 'create', 'delete']) {
        assert.equal(head(n).apikey, secret);
        assert.equal(head(n).authorization, secret.startsWith('sb_') ? undefined : `Bearer ${secret}`);
      }
      assert.deepEqual([head('login').apikey, head('login').authorization], [open, undefined]);
      assert.equal(head('claim').apikey, open);
      assert.match(head('claim').authorization, /^Bearer acc-SECRET-\d+$/);
      for (const c of sb.calls) {
        assert.ok(c.url.startsWith(`${URL_BASE}/`) && !c.url.startsWith(`${URL_BASE}//`), c.url);
        assert.equal(c.headers['content-type'], 'application/json');
        assert.equal(c.init.redirect, 'error', '키를 다른 곳으로 옮겨 싣지 않는다');
        assert.ok(!c.url.includes('SECRET'), '주소에 값 0');
      }
    });
  }

  test('되읽기도 공개 키와 그 사용자의 토큰으로', async () => {
    const sb = fresh();
    sb.faults.claim = ['lost'];
    await call(sb);
    const h = sb.calls.at(-1).headers;
    assert.equal(h.apikey, OPEN);
    assert.match(h.authorization, /^Bearer acc-SECRET-/);
  });

  const bad = {
    '주소 없음': { ...modern, SUPABASE_URL: undefined },
    '빈 주소': { ...modern, SUPABASE_URL: '' },
    '비밀 키 없음': { ...modern, SUPABASE_SECRET_KEYS: undefined },
    '공개 키 없음': { ...modern, SUPABASE_PUBLISHABLE_KEYS: undefined },
    '이름이 여럿인데 default 없음(비밀)': { ...modern, SUPABASE_SECRET_KEYS: JSON.stringify({ a: SECRET, b: 'sb_secret_x' }) },
    '키가 글자가 아님': { ...modern, SUPABASE_SECRET_KEYS: JSON.stringify({ default: 1 }) },
    '비밀 키에 빈칸': { ...modern, SUPABASE_SECRET_KEYS: JSON.stringify({ default: 'a b' }) },
    '공개 키에 빈칸': { ...modern, SUPABASE_PUBLISHABLE_KEYS: JSON.stringify({ default: 'a b' }) },
    '키가 빈 글자': { ...modern, SUPABASE_PUBLISHABLE_KEYS: JSON.stringify({ default: '' }) },
    '키 꾸러미가 null': { ...modern, SUPABASE_SECRET_KEYS: 'null' },
    '키 꾸러미가 글자': { ...modern, SUPABASE_SECRET_KEYS: '"x"' },
    '키 꾸러미가 배열': { ...modern, SUPABASE_SECRET_KEYS: JSON.stringify([SECRET]) },
    '옛 비밀 키가 빈 글자': { ...legacy, SUPABASE_SERVICE_ROLE_KEY: '' },
    '옛 공개 키가 빈 글자': { ...legacy, SUPABASE_ANON_KEY: '' },
  };
  for (const [name, settings] of Object.entries(bad)) {
    test(`${name} = 500 settings · 부름 0(키를 보기 앞에)`, async () => {
      const sb = fresh();
      sb.settings = settings;
      const r = await call(sb);
      assert.deepEqual([r.status, r.body], [500, { step: 'settings' }]);
      assert.equal(sb.calls.length, 0);
    });
  }
});

describe('값이 새지 않는다', () => {
  test('응답에는 새로고침 토큰 · 기기 id 만(그것도 성공 때만)', async () => {
    for (const faults of [{}, { create: ['lost'] }, { login: ['lost'] }, { claim: ['down'] }, { claim: ['lost'] }, { delete: ['down'], claim: ['down'] }]) {
      const sb = fresh();
      sb.faults = faults;
      const r = await call(sb);
      const rest = ok(r) ? { ...r.body, refresh_token: '', device_id: '' } : r.body;
      const text = `${JSON.stringify(rest)} ${JSON.stringify([...r.headers])}`;
      for (const v of ['SECRET', 'PUBLIC', 'Aa1-', '@viewer', '00000000-', 'ref.example']) assert.ok(!text.includes(v), v);
    }
  });

  test('아무것도 기록하지 않는다 · 바깥 모듈을 받지 않는다', async () => {
    const code = source.replace(/^\s*\/\/.*$/gm, '').replace(/\/\/ .*$/gm, '');
    for (const word of ['console', 'import', 'require', 'Deno.writeText', 'stdout', 'stderr', 'http://', 'https://']) {
      assert.ok(!code.includes(word), word);
    }
    const spoke = [];
    const saved = { ...console };
    for (const k of Object.keys(saved)) if (typeof saved[k] === 'function') console[k] = (...a) => spoke.push(a);
    try {
      for (const faults of [{}, { ticket: ['down'] }, { claim: ['hang'], device: ['html', 'down'], delete: ['down'] }]) {
        const sb = fresh();
        sb.faults = faults;
        await call(sb);
      }
    } finally {
      Object.assign(console, saved);
    }
    assert.deepEqual(spoke, []);
  });

  test('뜻밖의 던짐 = 500 error · 만든 사용자는 지운다 · 까닭을 싣지 않는다', async () => {
    const sb = fresh();
    const deps = sb.deps;
    const r = await fn.handle(request(), { ...deps, uuid: () => { throw new Error(NONCE); } });
    assert.equal(r.status, 500);
    assert.deepEqual(await r.json(), { step: 'error' });

    const sb2 = fresh();
    const deps2 = sb2.deps;
    let n = 0;
    const res = await fn.handle(request(), {
      ...deps2,
      now: () => {
        if (++n === 4) throw new Error(NONCE); // ③ 앞.
        return deps2.now();
      },
    });
    assert.equal(res.status, 500);
    assert.equal(sb2.made, 1);
    assert.equal(sb2.users.size, 0);
  });

  test('본문을 읽다 끊기면 500 error · 부름 0', async () => {
    const sb = fresh();
    const body = new ReadableStream({ pull: (c) => c.error(new Error(NONCE)) });
    const r = await fn.handle(request({}, { body, duplex: 'half' }), sb.deps);
    assert.equal(r.status, 500);
    assert.deepEqual(await r.json(), { step: 'error' });
    assert.equal(sb.calls.length, 0);
  });
});

describe('Edge Runtime', () => {
  test('Deno 가 있을 때만 선다 — 실 부품을 잇는다', async () => {
    const env = new FakeSupabase().settings;
    let served = null;
    globalThis.Deno = { serve: (h) => (served = h), env: { get: (k) => env[k] } };
    const kept = [];
    const realFetch = globalThis.fetch;
    const sent = [];
    globalThis.fetch = async (url, init) => {
      sent.push([url, init]);
      return json([]);
    };
    try {
      await import(`data:text/javascript;base64,${Buffer.from(`${source}\n// 다시 올린다`).toString('base64')}`);
      assert.equal(typeof served, 'function');
      const r = await served(request()); // EdgeRuntime 이 없어도 된다.
      assert.deepEqual(await r.json(), { code: 'PAIRING_TICKET_INVALID' });
      globalThis.EdgeRuntime = {};
      assert.equal((await served(request({}, { body: 'x' }))).status, 400);
      globalThis.EdgeRuntime = { waitUntil: (p) => kept.push(p) };
      const answer = served(request({}, { body: 'x' }));
      assert.deepEqual(kept, [answer], '뷰어가 먼저 끊어도 끝까지 한다');
      await answer;
      assert.equal(sent.length, 1);
      assert.equal(sent[0][1].headers.apikey, SECRET);
      assert.ok(sent[0][1].signal instanceof AbortSignal);

      // 만드는 값은 부를 때마다 다르고 시한은 실제 시계다.
      const created = [];
      globalThis.fetch = async (url, init) => {
        if (init.method === 'GET') return json([{ expires_at: new Date(Date.now() + 60_000).toISOString() }]);
        if (init.method === 'POST') created.push(JSON.parse(init.body));
        return json({}, 500);
      };
      await served(request());
      await served(request());
      assert.equal(created.length, 2);
      for (const k of ['id', 'email', 'password']) assert.notEqual(created[0][k], created[1][k], k);
      globalThis.fetch = async () => json([{ expires_at: new Date(Date.now() - 1000).toISOString() }]);
      assert.deepEqual(await (await served(request())).json(), { code: 'PAIRING_TICKET_EXPIRED' });
    } finally {
      globalThis.fetch = realFetch;
      delete globalThis.Deno;
      delete globalThis.EdgeRuntime;
    }
  });

  test('Deno 가 없으면 서지 않는다(시험이 올려도 배포되지 않는다)', () => assert.equal(typeof globalThis.Deno, 'undefined'));
});
