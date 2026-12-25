import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { cost, estimate, jobOf, known, parseCodes, problem, settings, standing } from '../lib/core.js';
import { add, inMemory, read, use } from '../lib/store.js';
import { gatewayName } from '../lib/providers.js';
import { handle as feedback } from '../api/v1/feedback.js';
import { handle as owner } from '../api/v1/owner.js';
import { handle as messages } from '../api/v1/messages.js';
import { handle as models } from '../api/v1/models.js';
import { handle as instacart, instacartBody } from '../api/v1/instacart.js';

const base = { ANTHROPIC_API_KEY: 'server-key', OPENAI_API_KEY: 'open-key', GEMINI_API_KEY: 'gem-key', INSTACART_API_KEY: 'insta-key', ANTHROPIC_BASE_URL: 'https://claude.test', OPENAI_BASE_URL: 'https://openai.test', GEMINI_BASE_URL: 'https://gemini.test' };
let n = 0; let env; let code; let calls; let reply;
const make = (over = {}) => settings({ ...base, TESTER_CODES: `${code}=House ${n}, bad code=x`, TEST_ROUND: `t${n}`, ...over });
beforeEach(() => {
  n += 1; code = `kb-test-code${n}`; env = make(); calls = [];
  reply = () => Response.json({ model: 'claude-sonnet-5-6', content: [{ type: 'text', text: 'hi' }], stop_reason: 'end_turn', usage: { input_tokens: 1000, output_tokens: 500 } });
  globalThis.fetch = async (url, init) => { calls.push({ url: String(url), ...init, json: JSON.parse(init.body) }); return reply(); };
});
const schema = { type: 'object', properties: { a: { type: 'string' } }, required: ['a'], additionalProperties: false };
const chat = (over = {}) => ({ model: 'claude-sonnet-5-5', max_tokens: 4000, system: 's', messages: [{ role: 'user', content: 'dinner?' }], output_config: { effort: 'low' }, fallbacks: 'default', cache_control: { type: 'ephemeral' }, ...over });
const percentUsed = async (s, label) => (await standing(s, label)).percent_used;
const post = (body, { key = code, job } = {}) => new Request('https://kb.test/v1/messages', { method: 'POST', headers: { 'x-api-key': key, 'anthropic-beta': 'something-else', ...(job ? { 'x-kb-job': job } : {}) }, body: JSON.stringify(body) });
const photo = { role: 'user', content: [{ type: 'text', text: 'Photo 1:' }, { type: 'image', source: { type: 'base64', media_type: 'image/jpeg', data: 'AAAA' } }, { type: 'text', text: 'read' }] };
const scan = (over = {}) => chat({ messages: [photo], max_tokens: 16000, output_config: { effort: 'medium', format: { type: 'json_schema', schema } }, ...over });
const said = async (r) => (await r.json()).error.message;

test('a wrong code is refused and nothing is sent', async () => {
  const r = await messages(post(chat(), { key: 'kb-not-a-code' }), env);
  assert.equal(r.status, 401); assert.equal(calls.length, 0);
});
test('a good code is relayed with the server key, and neither the code nor the key leaks', async () => {
  const r = await messages(post(chat(), { key: code.toUpperCase(), job: 'chat' }), env);
  assert.equal(r.status, 200);
  const text = await r.text();
  assert.equal(JSON.parse(text).content[0].text, 'hi');
  assert.equal(calls[0].url, 'https://claude.test/v1/messages');
  assert.equal(calls[0].headers['x-api-key'], 'server-key');
  assert.equal(calls[0].headers['anthropic-beta'], 'server-side-fallback-2026-07-01');
  assert.ok(!calls[0].body.includes(code)); assert.ok(!text.includes('server-key'));
});
test('the server picks the model for the job, whatever the app asked for', async () => {
  await messages(post(scan()), env);
  await messages(post(chat(), { job: 'chat' }), env);
  await messages(post(chat(), { job: 'ideas' }), env);
  await messages(post(scan(), { job: 'quick' }), env);
  assert.deepEqual(calls.map((c) => c.json.model), ['claude-sonnet-5-6', 'claude-sonnet-5-6', 'claude-haiku-5-5', 'claude-haiku-5-5']);
  assert.equal(calls[3].json.output_config.effort, 'high');
  assert.equal(calls[0].json.output_config.effort, 'low');
  assert.deepEqual(calls[0].json.output_config.format.schema, schema);
  assert.equal(calls[2].json.fallbacks, undefined); assert.equal(calls[2].headers['anthropic-beta'], undefined);
});
test('photos and web search decide the job themselves', () => {
  assert.equal(jobOf(scan(), 'ideas'), 'scan'); assert.equal(jobOf(scan(), 'quick'), 'quick');
  assert.equal(jobOf(chat(), 'quick'), 'ideas');
  assert.equal(jobOf(chat({ tools: [{}] }), 'chat'), 'prices');
  assert.equal(jobOf(chat(), 'nonsense'), 'ideas');
});
test('price checks are held to the search limit', async () => {
  await messages(post(chat({ tools: [{ type: 'web_search_20260318', name: 'web_search', max_uses: 12 }] })), env);
  assert.deepEqual(calls[0].json.tools, [{ type: 'web_search_20260318', name: 'web_search', max_uses: 4 }]);
});
test('OpenAI: request and answer are translated, photos and schema included', async () => {
  reply = () => Response.json({ choices: [{ finish_reason: 'stop', message: { content: '{"a":"b"}' } }], usage: { prompt_tokens: 1000, completion_tokens: 200, prompt_tokens_details: { cached_tokens: 400 } } });
  const r = await messages(post(scan()), make({ PHOTO_MODEL: 'gpt-6.1-terra' }));
  const j = await r.json();
  assert.equal(j.content[0].text, '{"a":"b"}'); assert.equal(j.stop_reason, 'end_turn');
  const c = calls[0];
  assert.equal(c.url, 'https://openai.test/v1/chat/completions'); assert.equal(c.headers.authorization, 'Bearer open-key');
  assert.equal(c.json.messages[1].content[1].image_url.url, 'data:image/jpeg;base64,AAAA');
  assert.deepEqual(c.json.response_format.json_schema.schema, schema); assert.equal(c.json.store, false);
  assert.ok(Math.abs(cost('gpt-6.1-terra', j.usage) - (600 * 1 + 400 * 0.05 + 200 * 5) / 1e6) < 1e-12);
});
test('Gemini: request and answer are translated, thoughts left out but paid for', async () => {
  reply = () => Response.json({ candidates: [{ finishReason: 'STOP', content: { parts: [{ text: 'hm', thought: true }, { text: 'ok' }] } }], usageMetadata: { promptTokenCount: 100, candidatesTokenCount: 10, thoughtsTokenCount: 5 } });
  const r = await messages(post(chat({ messages: [{ role: 'user', content: 'a' }, { role: 'assistant', content: 'b' }, { role: 'user', content: 'c' }] }), { job: 'chat' }), make({ CHAT_MODEL: 'gemini-3.5-flash-lite' }));
  const j = await r.json();
  assert.equal(j.content[0].text, 'ok'); assert.equal(j.usage.output_tokens, 15);
  assert.equal(calls[0].url, 'https://gemini.test/v1beta/models/gemini-3.5-flash-lite:generateContent');
  assert.deepEqual(calls[0].json.contents.map((c) => c.role), ['user', 'model', 'user']);
});
test('a stream from another company still arrives as Claude events', async () => {
  reply = () => Response.json({ choices: [{ finish_reason: 'stop', message: { content: 'soup' } }], usage: { prompt_tokens: 10, completion_tokens: 2 } });
  const r = await messages(post(chat({ stream: true }), { job: 'chat' }), make({ CHAT_MODEL: 'gpt-6-luna' }));
  const text = await r.text();
  assert.match(text, /event: content_block_delta\ndata: .*"text":"soup"/); assert.match(text, /message_stop/);
});
test('Claude streams pass through unchanged and are counted', async () => {
  const sse = 'event: message_start\ndata: {"type":"message_start","message":{"model":"claude-sonnet-5-6","usage":{"input_tokens":1000,"output_tokens":1}}}\n\nevent: message_delta\ndata: {"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":9800}}\n\n';
  reply = () => new Response(sse, { headers: { 'content-type': 'text/event-stream' } });
  const r = await messages(post(chat({ stream: true }), { job: 'chat' }), env);
  assert.equal(await r.text(), sse);
  assert.equal(await percentUsed(env, `House ${n}`), 10); // 1000 x $2 + 9800 x $10 per million = $0.10 of $1
});
test('a code moves to the cheap model before its share runs out, stops at the share, and others go on', async () => {
  const s = make({ TESTER_CODES: `${code}=A, kb-other-person=B`, SHARE_PER_CODE_USD: '0.12', DAILY_PER_CODE_USD: '9' });
  reply = () => Response.json({ model: 'claude-sonnet-5-6', content: [], usage: { input_tokens: 0, output_tokens: 6000 } }); // $0.06
  assert.equal((await messages(post(scan()), s)).status, 200);
  assert.equal((await messages(post(scan()), s)).status, 200); // $0.12 now: saving
  assert.equal((await standing(s, 'A')).saving, true); assert.equal((await standing(s, 'A')).full_scans_left, 0);
  const r = await messages(post(scan()), s);
  assert.equal(r.status, 429); assert.match(await said(r), /your share/);
  assert.equal((await messages(post(scan(), { key: 'kb-other-person' }), s)).status, 200);
});
test('while a code is saving, chat and scans use the cheap model', async () => {
  const s = make({ SHARE_PER_CODE_USD: '0.10', DAILY_PER_CODE_USD: '9' });
  reply = () => Response.json({ model: 'claude-sonnet-5-6', content: [], usage: { input_tokens: 0, output_tokens: 8000 } }); // $0.08
  await messages(post(chat(), { job: 'chat' }), s);
  reply = () => Response.json({ model: 'claude-haiku-5-5', content: [], usage: { input_tokens: 1000, output_tokens: 1000 } });
  await messages(post(chat(), { job: 'chat' }), s);
  const r = await messages(post(scan()), s);
  assert.equal(r.headers.get('x-kb-job'), 'quick');
  assert.deepEqual(calls.map((c) => c.json.model), ['claude-sonnet-5-6', 'claude-haiku-5-5', 'claude-haiku-5-5']);
});
test('a busy day goes on with the cheap model instead of stopping', async () => {
  const s = make({ DAILY_PER_CODE_USD: '0.005' });
  assert.equal((await messages(post(scan()), s)).headers.get('x-kb-job'), 'scan');
  assert.equal((await messages(post(scan()), s)).headers.get('x-kb-job'), 'quick');
});
test('full scans run out into quick ones, then scans stop but chat goes on', async () => {
  const s = make({ FULL_SCANS: '1', QUICK_SCANS: '2', DAILY_PER_CODE_USD: '9' });
  reply = () => Response.json({ model: 'claude-haiku-5-5', content: [], usage: { input_tokens: 5000, output_tokens: 3000 } });
  const jobs = [];
  for (let i = 0; i < 3; i += 1) jobs.push((await messages(post(scan()), s)).headers.get('x-kb-job'));
  assert.deepEqual(jobs, ['scan', 'quick', 'quick']);
  const r = await messages(post(scan()), s);
  assert.equal(r.status, 429); assert.match(await said(r), /your scans/);
  assert.equal((await messages(post(chat(), { job: 'chat' }), s)).status, 200);
  const now = await standing(s, `House ${n}`);
  assert.equal(now.full_scans_left, 0); assert.equal(now.quick_scans_left, 0);
});
test('price checks have their own number', async () => {
  const s = make({ PRICE_CHECKS: '1' });
  const ask = () => messages(post(chat({ tools: [{ type: 'web_search_20260318', name: 'web_search' }] })), s);
  assert.equal((await ask()).status, 200);
  const r = await ask();
  assert.equal(r.status, 429); assert.match(await said(r), /price checks/);
});
test('a scan that fails is not counted', async () => {
  reply = () => Response.json({ type: 'error', error: { type: 'overloaded_error', message: 'busy' } }, { status: 529 });
  await messages(post(scan()), env); await messages(post(scan(), { job: 'quick' }), env);
  const now = await standing(env, `House ${n}`);
  assert.equal(now.full_scans_left, 4); assert.equal(now.quick_scans_left, 96); assert.equal(now.percent_used, 0);
});
test('the whole test never goes past its budget', async () => {
  const codes = Array.from({ length: 20 }, (_, i) => `kb-person-${i + 10}`);
  const s = make({ TESTER_CODES: codes.map((c) => `${c}=${c}`).join(','), TEST_BUDGET_USD: '1', DAILY_PER_CODE_USD: '9', FULL_SCANS: '99' });
  reply = () => Response.json({ model: 'claude-sonnet-5-6', content: [], usage: { input_tokens: 3000, output_tokens: 4000 } }); // $0.046
  let spent = 0; let stopped = 0;
  for (let i = 0; i < 60; i += 1) {
    const r = await messages(post(scan(), { key: codes[i % 20] }), s);
    if (r.status === 200) spent += 0.046; else { stopped += 1; assert.match(await said(r), /test budget/); }
  }
  assert.ok(spent <= 1.05 && spent > 0.9, `spent ${spent}`); assert.ok(stopped > 0);
});
test('requests sent at the same moment can not slip past the budget together', async () => {
  const s = make({ TEST_BUDGET_USD: '0.1', DAILY_PER_CODE_USD: '9' });
  const all = await Promise.all(Array.from({ length: 10 }, () => messages(post(scan()), s)));
  const ok = all.filter((r) => r.status === 200).length;
  assert.equal(ok, 2, `${ok} passed`); // a full scan sets about 4 cents aside
});
test('20 houses that use every scan they get, 40 questions and 6 price checks each stay inside $20', async () => {
  // Real-size answers: a 4-photo full scan (7 cents), quick scans of 1 or 2 photos, questions on Sonnet.
  const codes = Array.from({ length: 20 }, (_, i) => `kb-full-use-${i + 10}`);
  const s = make({ TESTER_CODES: codes.map((c) => `${c}=${c}`).join(','), DAILY_PER_CODE_USD: '99' });
  let spent = 0;
  const say = (model, input, output, searches = 0) => { reply = () => { const usage = { input_tokens: input, output_tokens: output, server_tool_use: { web_search_requests: searches } }; spent += cost(model, usage); return Response.json({ model, content: [], usage }); }; };
  let refused = 0;
  const go = async (body, opts) => { const r = await messages(post(body, opts), s); if (r.status !== 200) refused += 1; return r.headers.get('x-kb-job'); };
  for (const key of codes) {
    for (let i = 0; i < 4; i += 1) { say('claude-sonnet-5-6', 13000, 3500); await go(scan(), { key }); }
    for (let i = 0; i < 6; i += 1) { say('claude-haiku-5-5', 40000, 2000, 4); await go(chat({ tools: [{ type: 'web_search_20260318', name: 'web_search' }] }), { key }); }
    for (let i = 0; i < 96; i += 1) {
      say('claude-haiku-5-5', 6000, 4000); await go(scan(), { key, job: 'quick' });
      if (i < 40) { const saving = (await standing(s, key)).saving; say(saving ? 'claude-haiku-5-5' : 'claude-sonnet-5-6', 2500, 250); await go(chat(), { key, job: 'chat' }); }
    }
  }
  console.log('worst case dollars', spent.toFixed(2)); assert.ok(spent < 20, `spent ${spent}`); assert.equal(refused, 0, `${refused} refused, spent ${spent}`);
});
test('a failed call costs the tester nothing', async () => {
  reply = () => Response.json({ type: 'error', error: { type: 'overloaded_error', message: 'busy' } }, { status: 529 });
  assert.equal((await messages(post(scan()), env)).status, 529);
  assert.equal(await percentUsed(env, `House ${n}`), 0);
});
test('empty prepaid credit reads as the end of the test, a refused key as busy', async () => {
  reply = () => Response.json({ error: { type: 'invalid_request_error', message: 'Your credit balance is too low' } }, { status: 400 });
  assert.match(await said(await messages(post(chat()), env)), /test budget/);
  reply = () => Response.json({ error: { type: 'authentication_error', message: 'invalid x-api-key' } }, { status: 401 });
  assert.equal((await messages(post(chat()), env)).status, 503);
});
test('no key and no credit yet: 503', async () => {
  assert.equal((await messages(post(chat()), make({ ANTHROPIC_API_KEY: '' }))).status, 503);
});
const pass = (request) => { request.headers.set('x-vercel-oidc-token', 'short-lived-pass'); return request; };
test('with no key, the AI is paid from the Vercel credit, and the AI company may keep nothing', async () => {
  const s = make({ ANTHROPIC_API_KEY: '', AI_GATEWAY_BASE_URL: 'https://gateway.test' });
  reply = () => Response.json({ model: 'anthropic/claude-sonnet-5.6', content: [{ type: 'text', text: 'hi' }], stop_reason: 'end_turn', usage: { input_tokens: 0, output_tokens: 10000 } });
  const r = await messages(pass(post(scan())), s);
  assert.equal(r.status, 200); assert.equal((await r.json()).content[0].text, 'hi');
  const c = calls[0];
  assert.equal(c.url, 'https://gateway.test/v1/messages'); assert.equal(c.headers.authorization, 'Bearer short-lived-pass');
  assert.equal(c.json.model, 'anthropic/claude-sonnet-5.6'); assert.equal(c.json.fallbacks, undefined);
  assert.deepEqual(c.json.providerOptions, { gateway: { only: ['anthropic'], zeroDataRetention: true } });
  assert.deepEqual(c.json.output_config, { effort: 'low', format: { type: 'json_schema', schema } });
  assert.equal(await percentUsed(s, `House ${n}`), 10);
  await messages(pass(post(chat({ tools: [{ type: 'web_search_20260318', name: 'web_search', max_uses: 12 }] }))), s);
  assert.deepEqual(calls[1].json.tools, [{ type: 'web_search_20250305', name: 'web_search', max_uses: 4 }]);
});
test('the credit running out reads as the end of the test, a refused pass as not available', async () => {
  const s = make({ ANTHROPIC_API_KEY: '' });
  reply = () => Response.json({ error: { message: 'Project budget exceeded.', type: 'quota_for_entity_exceeded' } }, { status: 402 });
  const r = await messages(pass(post(chat())), s);
  assert.equal(r.status, 429); assert.match(await said(r), /test budget/);
  reply = () => Response.json({ error: 'requires a paid account', type: 'permission_denied' }, { status: 403 });
  assert.equal((await messages(pass(post(chat())), s)).status, 503);
});
test('model names: ours, the gateway\'s and dated ones are the same model, an unknown one costs the most', () => {
  assert.equal(gatewayName('claude-haiku-5-5'), 'anthropic/claude-haiku-5.5'); assert.equal(gatewayName('gpt-6.1-terra'), 'openai/gpt-6.1-terra');
  assert.equal(known('anthropic/claude-sonnet-5.6'), 'claude-sonnet-5-6'); assert.equal(known('claude-haiku-5-5-20261101'), 'claude-haiku-5-5');
  assert.equal(cost('something-new', { output_tokens: 1e6 }), 20); assert.equal(cost(undefined, { input_tokens: 1e6 }), 4);
});
test('counts come back from the saved copy when the cache is cleared', async () => {
  const cache = new Map(); const files = new Map();
  use({ cache: { get: async (k) => cache.get(k), set: async (k, v) => { cache.set(k, v); } }, files: { put: async (p, t) => { files.set(p, t); }, get: async (p) => files.get(p) ?? null, list: async () => [] } });
  await add('a', 0.04, 0.1); assert.equal(files.size, 0);
  await add('a', 0.09, 0.1); assert.equal(files.size, 1);
  await add('today', 5); assert.equal(files.size, 1);
  cache.clear();
  assert.equal(await read('a'), 0.13); assert.equal(await read('today'), 0);
  use(inMemory());
});
test('a note reaches the owner with the house, and nobody else', async () => {
  const s = make({ OWNER_CODE: 'owner-code-for-test' });
  const send = (body, key = code) => feedback(new Request('https://kb.test/v1/feedback', { method: 'POST', headers: { 'x-api-key': key }, body: JSON.stringify(body) }), s);
  assert.equal((await send({ kind: 'missing', text: '  A shared list  ', app: '0.1' })).status, 200);
  assert.equal((await send({ kind: 'liked', text: ' ' })).status, 400); assert.equal((await send({ kind: 'x', text: 'y' })).status, 400);
  assert.equal((await send({ kind: 'liked', text: 'y' }, 'kb-wrong-wrong')).status, 401);
  const see = (key, method = 'GET') => owner(new Request('https://kb.test/v1/owner', { method, headers: key ? { 'x-owner-code': key } : {} }), s);
  assert.equal((await see('')).status, 401); assert.equal((await see(code)).status, 401);
  assert.equal((await owner(new Request('https://kb.test/v1/owner', { headers: { 'x-owner-code': '' } }), make())).status, 401);
  const page = await (await see('owner-code-for-test')).json();
  const note = page.notes.find((x) => x.house === `House ${n}`);
  assert.deepEqual([note.kind, note.text, note.app], ['missing', 'A shared list', '0.1']); assert.equal(page.houses[0].house, `House ${n}`);
  const { tried } = await (await see('owner-code-for-test', 'POST')).json();
  assert.deepEqual(tried.map((t) => [t.model, t.works]), [['claude-sonnet-5-6', true], ['claude-haiku-5-5', true]]);
});
test('an unknown model name in the settings falls back to the default', () => {
  assert.equal(make({ PHOTO_MODEL: 'made-up' }).models.scan, 'claude-sonnet-5-6');
  assert.equal(make({ PRICES_MODEL: 'gpt-6-luna' }).models.prices, 'claude-haiku-5-5');
});
test('only what the app sends is allowed', () => {
  assert.equal(problem(chat()), null);
  assert.ok(problem(chat({ max_tokens: 64000 }))); assert.ok(problem(chat({ mcp_servers: [] })));
  assert.ok(problem(chat({ tools: [{ type: 'bash_20250124', name: 'bash' }] })));
  assert.ok(problem(chat({ messages: Array(9).fill(photo) })));
});
test('the guess for a four-photo scan is close to the worked example', () => {
  const four = scan({ system: 'x'.repeat(12000), messages: [{ role: 'user', content: Array(4).fill(photo.content[1]) }] });
  const guess = estimate('claude-sonnet-5-6', four, 'scan');
  assert.ok(guess > 0.055 && guess < 0.07, String(guess));
});
test('the code check answers without calling any AI', async () => {
  const get = (key) => new Request('https://kb.test/v1/models?limit=1', { headers: { 'x-api-key': key } });
  const ok = await models(get(code), env);
  const j = await ok.json();
  assert.equal(ok.status, 200); assert.equal(j.percent_used, 0); assert.equal(j.full_scans_left, 4); assert.equal(j.quick_scans_left, 96); assert.equal(j.saving, false); assert.equal(j.notes, true); assert.deepEqual(j.ai, ['Anthropic']);
  assert.deepEqual((await (await models(get(code), make({ PHOTO_MODEL: 'gpt-6.1-terra' }))).json()).ai.sort(), ['Anthropic', 'OpenAI']);
  assert.equal((await models(get('kb-wrong-wrong'), env)).status, 401);
  assert.equal(calls.length, 0);
});
test('Instacart: current field names, server key, link back', async () => {
  reply = () => Response.json({ products_link_url: 'https://www.instacart.com/store/shopping_lists/1' });
  const r = await instacart(post({ title: 'Week', lines: [{ name: 'Large eggs', quantity: 12, unit: 'each', display_text: '12 eggs' }, { name: ' ' }] }), env);
  assert.equal((await r.json()).products_link_url, 'https://www.instacart.com/store/shopping_lists/1');
  assert.equal(calls[0].headers.authorization, 'Bearer insta-key');
  assert.deepEqual(calls[0].json.line_items, [{ name: 'Large eggs', display_text: '12 eggs', line_item_measurements: [{ quantity: 12, unit: 'each' }] }]);
  assert.equal(calls[0].json.landing_page_configuration, undefined);
  assert.equal(instacartBody({ lines: [] }), null);
});
test('codes: only well-formed ones count', () => {
  assert.deepEqual([...parseCodes('KB-Maple-7rq4 = House 1,short=x,kb-a=y')], [['kb-maple-7rq4', 'House 1']]);
});
