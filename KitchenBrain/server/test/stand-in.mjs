// The whole server on this computer, with a stand-in for the AI: `node test/stand-in.mjs 8787`. The app's live check
// (KitchenBrain/Debug/LiveCheck.swift) runs against it, so everything between the app and the AI is tried without a
// key or a cent. The stand-in is as strict as the AI company's documented rules, and answers in the shape asked for.
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';

const port = Number(process.argv[2] ?? 8787);
export const CODE = 'kb-check-only1'; export const OWNER = 'owner-check-only';

const FRIDGE = [['Whole milk', 'dairy', 'fridge'], ['Eggs', 'dairy', 'fridge'], ['Spinach', 'produce', 'fridge']];

/** A value that fits a JSON schema: enough for the app to decode. */
function sample(schema, key = '') {
  if (schema.enum) return schema.enum.includes('fridge') ? 'fridge' : schema.enum[0];
  if (schema.type === 'object') return Object.fromEntries(Object.entries(schema.properties).map(([k, v]) => [k, sample(v, k)]));
  if (schema.type === 'array') {
    if (key === 'box') return [100, 100, 500, 400];
    if (key === 'items' && schema.items.properties?.box) return FRIDGE.map(([name, category, location]) => ({ ...sample(schema.items), name, category, location, confidence: 0.9, frame: 0 }));
    if (['uses_expiring', 'adaptations', 'actions'].includes(key)) return [];
    return [sample(schema.items, key)];
  }
  if (schema.type === 'integer') return 1;
  if (schema.type === 'number') return 1;
  if (schema.type === 'boolean') return true;
  return key === 'tip' || key === 'bridge' ? '' : `Stand-in ${key}`;
}

/** What the AI's documentation says a request must be. */
function wrong(request, body) {
  if (request.headers.authorization !== 'Bearer stand-in-pass') return 'pass';
  if (!/^anthropic\/claude-(sonnet-5\.6|haiku-5\.5)$/.test(body.model)) return `model ${body.model}`;
  for (const field of Object.keys(body)) if (!['model', 'max_tokens', 'system', 'messages', 'output_config', 'cache_control', 'stream', 'tools', 'container', 'providerOptions'].includes(field)) return `field ${field}`;
  if (!['low', 'medium', 'high'].includes(body.output_config?.effort)) return 'effort';
  if (body.messages[0]?.role !== 'user') return 'first message';
  if (body.providerOptions?.gateway?.zeroDataRetention !== true) return 'keeps data';
  const check = (s, at) => {
    if (s.type === 'object') {
      if (s.additionalProperties !== false) return `${at}: additionalProperties`;
      if (String(Object.keys(s.properties).sort()) !== String([...(s.required ?? [])].sort())) return `${at}: required`;
      for (const [k, v] of Object.entries(s.properties)) { const w = check(v, `${at}.${k}`); if (w) return w; }
    }
    return s.type === 'array' ? check(s.items, `${at}[]`) : null;
  };
  const schema = body.output_config.format?.schema;
  return schema ? check(schema, 'schema') : null;
}

const seen = [];
function answer(request, body) {
  const bad = wrong(request, body);
  const photos = body.messages.flatMap((m) => (Array.isArray(m.content) ? m.content : [])).filter((b) => b.type === 'image').length;
  seen.push({ model: body.model, effort: body.output_config?.effort, photos, search: Boolean(body.tools), stream: body.stream === true, wrong: bad });
  if (bad) return new Response(JSON.stringify({ type: 'error', error: { type: 'invalid_request_error', message: `stand-in: ${bad}` } }), { status: 400 });
  const usage = { input_tokens: 1000 + photos * 2500, output_tokens: 800 };
  let content;
  if (body.tools) {
    content = [
      { type: 'web_search_tool_result', tool_use_id: 'x', content: [{ type: 'web_search_result', title: 'Eggs', url: 'https://www.publix.com/pd/eggs' }] },
      { type: 'text', text: JSON.stringify({ quotes: [{ item: 'eggs', store: 'publix', found: true, price: 3.49, unit: '12 ct', product_name: 'Eggs', url: 'https://www.publix.com/pd/eggs' }], note: '' }) },
    ];
    usage.server_tool_use = { web_search_requests: 2 };
  } else {
    const schema = body.output_config?.format?.schema;
    content = [{ type: 'text', text: schema ? JSON.stringify(sample(schema)) : 'Make an omelet with the spinach.' }];
  }
  const message = { id: 'x', type: 'message', role: 'assistant', model: body.model, content, stop_reason: 'end_turn', usage };
  if (body.stream !== true) return Response.json(message);
  const event = (type, data) => `event: ${type}\ndata: ${JSON.stringify({ type, ...data })}\n\n`;
  return new Response(event('message_start', { message: { ...message, content: [], stop_reason: null } })
    + event('content_block_start', { index: 0, content_block: { type: 'text', text: '' } })
    + event('content_block_delta', { index: 0, delta: { type: 'text_delta', text: content[0].text } })
    + event('content_block_stop', { index: 0 }) + event('message_delta', { delta: { stop_reason: 'end_turn' }, usage })
    + event('message_stop', {}), { headers: { 'content-type': 'text/event-stream' } });
}

const listen = (on, route) => createServer(async (req, res) => {
  const chunks = []; for await (const c of req) chunks.push(c);
  const body = Buffer.concat(chunks);
  let out;
  try {
    out = await route(new Request(`http://127.0.0.1:${on}${req.url}`, { method: req.method, headers: req.headers, body: ['GET', 'HEAD'].includes(req.method) ? undefined : body }), body, req);
  } catch (e) { console.error(e); out = new Response(String(e), { status: 500 }); }
  res.writeHead(out.status, Object.fromEntries(out.headers));
  res.end(Buffer.from(await out.arrayBuffer()));
}).listen(on, '127.0.0.1');

Object.assign(process.env, {
  TESTER_CODES: `${CODE}=Check`, OWNER_CODE: OWNER, AI_GATEWAY_BASE_URL: `http://127.0.0.1:${port + 1}`, VERCEL_OIDC_TOKEN: 'stand-in-pass',
});
delete process.env.ANTHROPIC_API_KEY;
const routes = {};
for (const name of ['messages', 'models', 'feedback', 'instacart', 'owner']) routes[`/v1/${name}`] = (await import(`../api/v1/${name}.js`)).default.fetch;
listen(port + 1, (request, body, req) => (req.url === '/seen' ? Response.json(seen) : answer(req, JSON.parse(body))));
listen(port, async (request) => {
  const { pathname } = new URL(request.url);
  if (/^\/[a-z]+\.html$/.test(pathname)) {
    const page = await readFile(new URL(`../public${pathname}`, import.meta.url)).catch(() => null);
    if (page) return new Response(page, { headers: { 'content-type': 'text/html' } });
  }
  return routes[pathname] ? routes[pathname](request) : new Response('not here', { status: 404 });
});
console.log(`ready on http://127.0.0.1:${port}`);
