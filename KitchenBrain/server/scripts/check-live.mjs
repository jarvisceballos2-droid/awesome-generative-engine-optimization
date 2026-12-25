// Is the server online and ready? `node scripts/check-live.mjs https://… path/to/kitchen-brain-beta.env`
// Prints one line per check and never a code. It leaves one note, "Setup check", on the owner's page.
import { readFileSync } from 'node:fs';

const [, , address, file] = process.argv;
const env = Object.fromEntries(readFileSync(file, 'utf8').split('\n').filter((l) => /^[A-Z_]+=/.test(l)).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1).replace(/^"|"$/g, '')]));
const setup = env.TESTER_CODES.split(',').map((p) => p.split('=')).find(([, label]) => label?.trim() === 'Setup check')[0].trim();
let failed = 0;
const say = (ok, name, more = '') => { if (!ok) failed += 1; console.log(`${ok ? 'ok    ' : 'FAILED'} ${name}${more ? `: ${more}` : ''}`); };
const get = (path, init = {}) => fetch(address + path, { ...init, signal: AbortSignal.timeout(60_000), redirect: 'manual' });
const json = (r) => r.json().catch(() => ({}));

let r = await get('/privacy.html'); let text = await r.text();
say(r.status === 200 && text.includes('Kitchen Brain privacy') && !/\[|DRAFT/.test(text), 'the privacy page is up', `status ${r.status}`);
r = await get('/v1/models', { headers: { 'x-api-key': 'kb-not-a-code' } }); say(r.status === 401, 'a wrong code is refused', `status ${r.status}`);
r = await get('/v1/models', { headers: { 'x-api-key': setup } }); let j = await json(r);
say(r.status === 200 && j.quick_scans_left > 0, 'a tester code works', `${j.full_scans_left} full and ${j.quick_scans_left} quick scans left`);
say(j.notes === true, 'there is a place to keep notes');
r = await get('/v1/feedback', { method: 'POST', headers: { 'x-api-key': setup }, body: JSON.stringify({ kind: 'liked', text: 'Setup check' }) });
say(r.status === 200, 'a note can be sent', `status ${r.status}`);
r = await get('/v1/owner', { headers: { 'x-owner-code': 'not-the-owner-code' } }); say(r.status === 401, "the owner's page is locked", `status ${r.status}`);
r = await get('/v1/owner', { headers: { 'x-owner-code': env.OWNER_CODE } }); j = await json(r);
say(r.status === 200 && j.notes?.some((n) => n.text === 'Setup check'), "the owner's page shows the note", `${j.houses?.length ?? 0} codes`);
r = await get('/v1/owner', { method: 'POST', headers: { 'x-owner-code': env.OWNER_CODE } }); j = await json(r);
const works = j.tried?.length > 0 && j.tried.every((t) => t.works);
console.log(works ? 'ok     the AI answers' : `later  the AI: ${[...new Set((j.tried ?? []).map((t) => t.why))].join(' ') || `status ${r.status}`}`);
if (works) {
  const ask = await get('/v1/messages', { method: 'POST', headers: { 'x-api-key': setup, 'x-kb-job': 'chat' }, body: JSON.stringify({ model: 'app', max_tokens: 1000, system: 'Answer in one short sentence.', messages: [{ role: 'user', content: 'What goes with eggs?' }], output_config: { effort: 'low' } }) });
  say(ask.status === 200, 'Sous answers a tester', `status ${ask.status}`);
}
console.log(failed ? `${failed} failed` : works ? 'Everything works.' : 'Everything is ready except the AI credit.');
process.exit(failed ? 1 : 0);
