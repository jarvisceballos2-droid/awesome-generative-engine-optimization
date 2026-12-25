// POST /v1/instacart: a grocery list in, the link of an Instacart shopping-list page out.
// The body follows Instacart's "Create shopping list page": measurements go in line_item_measurements (quantity and
// unit on the line itself are deprecated), and enable_pantry_items is left out because it only works for recipes.
import { fail, settings, tester, today } from '../../lib/core.js';
import { add, read } from '../../lib/store.js';

const clean = (value, max) => (typeof value === 'string' ? value.replace(/\s+/g, ' ').trim().slice(0, max) : '');

export function instacartBody(input) {
  const lines = Array.isArray(input?.lines) ? input.lines.slice(0, 150) : [];
  const items = [];
  for (const line of lines) {
    const name = clean(line?.name, 120);
    if (!name) continue;
    const quantity = Number(line.quantity) > 0 && Number.isFinite(Number(line.quantity)) ? Number(line.quantity) : 1;
    items.push({
      name,
      display_text: clean(line.display_text, 160) || name,
      line_item_measurements: [{ quantity, unit: clean(line.unit, 20) || 'each' }],
    });
  }
  return items.length === 0 ? null : {
    title: clean(input.title, 80) || 'Groceries from Kitchen Brain',
    link_type: 'shopping_list',
    expires_in: 30,
    line_items: items,
  };
}

export async function handle(request, s = settings()) {
  if (request.method !== 'POST') return fail(405, 'invalid_request_error', 'Use POST.');
  const label = tester(request, s.codes);
  if (label === null) return fail(401, 'authentication_error', 'This tester code is not active.');
  if (!s.instacartKey) return fail(503, 'api_error', 'Instacart is not switched on yet.');
  let input;
  try { input = await request.json(); } catch { return fail(400, 'invalid_request_error', 'The request is not JSON.'); }
  const body = instacartBody(input);
  if (!body) return fail(400, 'invalid_request_error', 'The list is empty.');
  const key = `r${s.round}:lists:${today()}:${label}`;
  if ((await read(key)) >= 40) return fail(429, 'rate_limit_error', 'The daily limit for lists is used up.');
  await add(key, 1);

  let upstream;
  try {
    upstream = await fetch(`https://${s.instacartHost}/idp/v1/products/products_link`, {
      method: 'POST',
      headers: { authorization: `Bearer ${s.instacartKey}`, 'content-type': 'application/json', accept: 'application/json' },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(20_000),
    });
  } catch {
    return fail(502, 'api_error', 'Instacart could not be reached.');
  }
  const answer = await upstream.json().catch(() => null);
  console.log(JSON.stringify({ event: 'kb.instacart', who: label, items: body.line_items.length, status: upstream.status }));
  if (!upstream.ok || typeof answer?.products_link_url !== 'string') return fail(502, 'api_error', 'Instacart did not make the list.');
  return Response.json({ products_link_url: answer.products_link_url }, { headers: { 'cache-control': 'no-store' } });
}

export default { fetch: (request) => handle(request) };
