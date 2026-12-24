// GET /v1/models: the app's free check that a tester code works, and how much of their share is used. Calls no AI.
import { fail, percentUsed, provider, settings, tester } from '../../lib/core.js';

const COMPANY = { claude: 'Anthropic', openai: 'OpenAI', gemini: 'Google' };

/** The companies whose AI answers with today's settings: the app names them before it sends anything. */
export const companies = (s) => [...new Set(Object.values(s.models).map((m) => COMPANY[provider(m)]))];

export async function handle(request, s = settings()) {
  if (request.method !== 'GET') return fail(405, 'invalid_request_error', 'Use GET.');
  const label = tester(request, s.codes);
  if (label === null) return fail(401, 'authentication_error', 'This tester code is not active.');
  return Response.json({ data: [], has_more: false, percent_used: await percentUsed(s, label), ai: companies(s), instacart: Boolean(s.instacartKey) }, {
    headers: { 'cache-control': 'no-store' },
  });
}

export default { fetch: (request) => handle(request) };
