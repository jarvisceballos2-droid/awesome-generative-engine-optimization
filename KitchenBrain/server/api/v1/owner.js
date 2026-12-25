// The owner's page (public/owner.html): GET answers every house's use and the testers' notes, POST asks each AI model
// for one word, to see that the credit works. Both need OWNER_CODE.
import { timingSafeEqual } from 'node:crypto';
import { cost, fail, known, provider, settings, usage, usageIn } from '../../lib/core.js';
import { incoming, outgoing, way } from '../../lib/providers.js';
import { keepsNotes, notes } from '../../lib/store.js';

function isOwner(request, s) {
  const given = Buffer.from((request.headers.get('x-owner-code') ?? '').trim());
  const right = Buffer.from(s.ownerCode);
  return right.length >= 12 && given.length === right.length && timingSafeEqual(given, right);
}

async function tryModel(model, s, request) {
  const by = way(model, s, request);
  if (!by) return { model, works: false, why: 'No AI credit or key is connected.' };
  const body = { max_tokens: 1000, system: 'Answer with one word.', messages: [{ role: 'user', content: 'Say ready.' }], output_config: { effort: 'low' } };
  const out = outgoing(body, { model, job: 'ideas', s, by });
  try {
    const r = await fetch(out.url, { method: 'POST', headers: out.headers, body: JSON.stringify(out.body), signal: AbortSignal.timeout(40_000) });
    if (r.ok) {
      const text = await r.text();
      const told = by.kind === 'gateway' || provider(model) === 'claude' ? usageIn(text, false) : { usage: incoming(model, JSON.parse(text)).usage };
      return { model, works: true, dollars: Number(cost(known(told.model) ?? model, told.usage).toFixed(6)) };
    }
    const why = r.status === 402 || /credit/i.test(await r.text()) ? 'The AI credit is empty. Buy it in Vercel, under AI Gateway.' : `The AI answered with error ${r.status}.`;
    return { model, works: false, why };
  } catch { return { model, works: false, why: 'The AI could not be reached.' }; }
}

export async function handle(request, s = settings()) {
  if (!isOwner(request, s)) return fail(401, 'authentication_error', 'That code is not right.');
  const headers = { 'cache-control': 'no-store' };
  if (request.method === 'GET') return Response.json({ ...(await usage(s)), counts: s.counts, share: s.share, keeps_notes: await keepsNotes(), notes: await notes() }, { headers });
  if (request.method === 'POST') return Response.json({ tried: await Promise.all([...new Set(Object.values(s.models))].map((m) => tryModel(m, s, request))) }, { headers });
  return fail(405, 'invalid_request_error', 'Use GET or POST.');
}

export default { fetch: (request) => handle(request) };
