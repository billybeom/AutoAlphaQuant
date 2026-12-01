// 시험 다리 — 뷰어 클라이언트(Dart)가 보낸 글자를 함수 원문에 그대로 넣고 응답 글자를 그대로 돌려준다(가짜 Supabase · 실 호출 0).
// 쓰는 쪽 = read_model_client `test/viewer_pair_function_test.dart`. 들어오는 것 = 표준 입력 JSON {scenario, nonce, url, method, headers, body}.
import { FakeSupabase, load } from './fake_supabase.mjs';

let text = '';
for await (const chunk of process.stdin.setEncoding('utf8')) text += chunk;
const { scenario, nonce, url, method, headers, body } = JSON.parse(text);

const sb = new FakeSupabase().issue(nonce);
sb.openKeys = [headers.apikey];
sb.settings = { ...sb.settings, SUPABASE_PUBLISHABLE_KEYS: JSON.stringify({ default: headers.apikey }) };
const arrange = {
  ok() {},
  used: () => (sb.tickets = []),
  expired: () => sb.issue(nonce, -1),
  exists: () => sb.devices.push({ device_id: JSON.parse(body).p_device_id, role: 'viewer', status: 'ACTIVE', owner_uid: 'x', auth_uid: 'x' }),
  noGrant: () => (sb.ticketGrant = false),
  noKeys: () => (sb.settings = {}),
  otherKey: () => (sb.settings = { ...sb.settings, SUPABASE_PUBLISHABLE_KEYS: JSON.stringify({ default: 'sb_publishable_OTHER' }) }),
  lostClaim: () => (sb.faults.claim = ['lost']),
};
arrange[scenario]();

const { handle } = await load();
const res = await handle(new Request(url, { method, headers, body }), sb.deps);
process.stdout.write(
  JSON.stringify({
    status: res.status,
    headers: Object.fromEntries(res.headers),
    body: await res.text(),
    devices: sb.viewers.map((d) => ({ id: d.device_id, label: d.label, platform: d.platform })),
    users: sb.users.size,
  }),
);
