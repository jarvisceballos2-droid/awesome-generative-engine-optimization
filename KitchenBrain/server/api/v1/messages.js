// POST /v1/messages: the app's AI requests. The server picks the model for the job, keeps each tester inside their
// share, and holds the key.
import { choose, cost, estimate, fail, jobOf, known, problem, provider, reserve, settings, tester, usageIn } from '../../lib/core.js';
import { asEvents, incoming, outgoing, way } from '../../lib/providers.js';

export async function handle(request, s = settings()) {
  if (request.method !== 'POST') return fail(405, 'invalid_request_error', 'Use POST.');
  const label = tester(request, s.codes);
  if (label === null) return fail(401, 'authentication_error', 'This tester code is not active.');

  let body;
  try { body = await request.json(); } catch { return fail(400, 'invalid_request_error', 'The request is not JSON.'); }
  const wrong = problem(body);
  if (wrong) return fail(400, 'invalid_request_error', wrong);

  const { job, model } = await choose(s, label, jobOf(body, request.headers.get('x-kb-job')));
  const by = way(model, s, request);
  if (!by) return fail(503, 'api_error', 'The AI is not switched on yet.');
  const company = by.kind === 'gateway' ? 'gateway' : provider(model);

  const money = await reserve(s, label, estimate(model, body, job, s.searches), job);
  if (money.refused) return fail(429, 'rate_limit_error', money.refused);

  const started = Date.now();
  const out = outgoing(body, { model, job, s, by });
  let upstream;
  try {
    upstream = await fetch(out.url, { method: 'POST', headers: out.headers, body: JSON.stringify(out.body), signal: request.signal });
  } catch {
    await money.settle(0, false);
    return fail(502, 'api_error', 'The AI could not be reached.');
  }

  const record = async (usage, name) => {
    const dollars = upstream.ok ? cost(known(name) ?? model, usage) : 0;
    await money.settle(dollars, upstream.ok);
    console.log(JSON.stringify({
      event: 'kb.call', who: label, job, model: known(name) ?? model, status: upstream.status, ms: Date.now() - started,
      in: usage.input_tokens ?? 0, out: usage.output_tokens ?? 0, cached: usage.cache_read_input_tokens ?? 0,
      searches: usage.server_tool_use?.web_search_requests ?? 0, dollars: Number(dollars.toFixed(5)),
    }));
  };

  if (!upstream.ok) {
    await record({});
    // 402: the credit in Vercel is used up, or was never bought.
    if (company === 'gateway' && upstream.status === 402) return fail(429, 'rate_limit_error', 'The test budget is used up.');
    // The server's own key or empty credit is not the tester's fault: never let the app say their code was refused.
    if ([401, 402, 403].includes(upstream.status)) {
      console.error(JSON.stringify({ event: 'kb.key_refused', company, status: upstream.status }));
      return fail(503, 'api_error', 'The AI is not available right now.');
    }
    if (company === 'claude') {
      const text = await upstream.text();
      if (/credit balance/i.test(text)) return fail(429, 'rate_limit_error', 'The test budget is used up.');
      return new Response(text, { status: upstream.status, headers: { 'content-type': 'application/json', 'cache-control': 'no-store' } });
    }
    return fail(upstream.status === 429 ? 429 : 502, upstream.status === 429 ? 'rate_limit_error' : 'api_error', 'The AI is busy.');
  }

  const headers = { 'content-type': body.stream === true ? 'text/event-stream' : 'application/json', 'cache-control': 'no-store', 'x-kb-job': job };
  if (company !== 'claude' && company !== 'gateway') {
    const message = incoming(model, await upstream.json().catch(() => null));
    await record(message.usage);
    return new Response(body.stream === true ? asEvents(message) : JSON.stringify(message), { headers });
  }
  if (body.stream !== true) {
    const text = await upstream.text();
    const { model: name, usage } = usageIn(text, false);
    await record(usage, name);
    return new Response(text, { headers });
  }
  let seen = '';
  const decoder = new TextDecoder();
  const tap = new TransformStream({
    transform(chunk, controller) { seen += decoder.decode(chunk, { stream: true }); controller.enqueue(chunk); },
    async flush() { const { model: name, usage } = usageIn(seen, true); await record(usage, name); },
  });
  return new Response(upstream.body.pipeThrough(tap), { headers });
}

export default { fetch: (request) => handle(request) };
