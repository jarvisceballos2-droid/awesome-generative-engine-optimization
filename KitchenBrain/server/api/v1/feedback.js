// POST /v1/feedback: what a tester liked, didn't like, found wrong or missed. Kept with the label of their code.
import { fail, settings, tester, today } from '../../lib/core.js';
import { add, read, saveNote } from '../../lib/store.js';

export const KINDS = ['missing', 'wrong', 'liked', 'disliked'];

export async function handle(request, s = settings()) {
  if (request.method !== 'POST') return fail(405, 'invalid_request_error', 'Use POST.');
  const label = tester(request, s.codes);
  if (label === null) return fail(401, 'authentication_error', 'This tester code is not active.');
  let input;
  try { input = await request.json(); } catch { return fail(400, 'invalid_request_error', 'The request is not JSON.'); }
  const text = typeof input?.text === 'string' ? input.text.trim().slice(0, 2000) : '';
  if (!KINDS.includes(input?.kind) || !text) return fail(400, 'invalid_request_error', 'A note needs a kind and some words.');
  const key = `r${s.round}:notes:${today()}:${label}`;
  if ((await read(key)) >= 30) return fail(429, 'rate_limit_error', 'That is all the notes for today.');
  await add(key, 1);
  const saved = await saveNote({ at: new Date().toISOString(), house: label, kind: input.kind, text, app: String(input.app ?? '').slice(0, 20) }).catch(() => false);
  console.log(JSON.stringify({ event: 'kb.note', who: label, kind: input.kind, saved })); // never the words
  return saved ? Response.json({ saved: true }, { headers: { 'cache-control': 'no-store' } }) : fail(503, 'api_error', 'The note could not be saved.');
}

export default { fetch: (request) => handle(request) };
