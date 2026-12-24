// Kitchen Brain server: who is asking, which model answers, and what it costs.
// The app sends a tester code where it used to send an AI key. The real keys live only in this server's settings.
// Request bodies, answers, codes and keys are never logged.

// US dollars per million tokens: [input, output, cache write, cache read]. Read on the providers' own pages, Dec 24, 2026.
export const PRICES = {
  'claude-opus-5-5': [4, 20, 5, 0.2],
  'claude-sonnet-5-6': [2, 10, 2.5, 0.1],
  'claude-sonnet-5-5': [2, 10, 2.5, 0.1],
  'claude-haiku-5-5': [0.1, 0.5, 0.125, 0.01],
  'gpt-6.2-sol': [2, 10, 2.5, 0.1],
  'gpt-6.1-terra': [1, 5, 1.25, 0.05],
  'gpt-6-luna': [0.1, 0.5, 0.125, 0.01],
  'gemini-3.8-flash': [1.5, 7.5, 1.5, 0.15], // the price from January 1, 2027
  'gemini-3.5-flash-lite': [0.3, 2.5, 0.3, 0.03],
};
const SEARCH_PRICE = 0.01; // per web search
export const provider = (model) => (model.startsWith('claude-') ? 'claude' : model.startsWith('gpt-') ? 'openai' : 'gemini');

// What each job usually writes, in tokens, to set money aside before the call. The real cost replaces it after.
const USUAL_OUTPUT = { scan: 4000, chat: 500, ideas: 2500, options: 800, prices: 1500 };
export const JOBS = Object.keys(USUAL_OUTPUT);

const positive = (value, fallback) => {
  const n = Number(value);
  return Number.isFinite(n) && n > 0 ? n : fallback;
};
const model = (value, fallback) => (PRICES[(value ?? '').trim()] ? value.trim() : fallback);

export function settings(env = process.env) {
  const text = (name) => (env[name] ?? '').trim();
  const prices = model(env.PRICES_MODEL, 'claude-haiku-5-5');
  return {
    keys: { claude: text('ANTHROPIC_API_KEY'), openai: text('OPENAI_API_KEY'), gemini: text('GEMINI_API_KEY') },
    // Change a model here (in Vercel's settings) and redeploy: the app on people's phones stays the same.
    models: {
      scan: model(env.PHOTO_MODEL, 'claude-sonnet-5-6'),
      chat: model(env.CHAT_MODEL, 'claude-sonnet-5-6'),
      ideas: model(env.IDEAS_MODEL, 'claude-haiku-5-5'),
      options: model(env.IDEAS_MODEL, 'claude-haiku-5-5'),
      prices: provider(prices) === 'claude' ? prices : 'claude-haiku-5-5', // web search is Claude's tool
    },
    effort: { scan: text('PHOTO_EFFORT') || 'low' },
    searches: Math.floor(positive(env.PRICE_SEARCHES, 4)),
    codes: parseCodes(env.TESTER_CODES ?? ''),
    budget: positive(env.TEST_BUDGET_USD, 20),
    share: positive(env.SHARE_PER_CODE_USD, 1),
    daily: positive(env.DAILY_PER_CODE_USD, 0.35),
    round: text('TEST_ROUND') || '1', // a new number starts everyone's count again
    instacartKey: text('INSTACART_API_KEY'),
    instacartHost: env.INSTACART_TEST_SERVER === '1' ? 'connect.dev.instacart.tools' : 'connect.instacart.com',
    urls: {
      claude: env.ANTHROPIC_BASE_URL || 'https://api.anthropic.com',
      openai: env.OPENAI_BASE_URL || 'https://api.openai.com',
      gemini: env.GEMINI_BASE_URL || 'https://generativelanguage.googleapis.com',
    },
  };
}

/** "kb-maple-7rq4=House 1, kb-olive-9txc=House 2" → Map(code → label). Codes are matched in any letter case. */
export function parseCodes(text) {
  const codes = new Map();
  for (const part of text.split(/[,\n]/)) {
    const [code, ...label] = part.split('=');
    const clean = (code ?? '').trim().toLowerCase();
    if (/^kb-[a-z0-9-]{6,40}$/.test(clean)) codes.set(clean, label.join('=').trim() || clean.slice(0, 6));
  }
  return codes;
}

/** The tester's label, or null. */
export function tester(request, codes) {
  const code = (request.headers.get('x-api-key') ?? '').trim().toLowerCase();
  return codes.get(code) ?? null;
}

/** An error in Claude's own shape, which the app already reads. `x-should-retry: false` stops its retries. */
export function fail(status, type, message) {
  return Response.json({ type: 'error', error: { type, message } }, {
    status,
    headers: { 'cache-control': 'no-store', 'x-should-retry': 'false' },
  });
}

/** Today in Pacific time: the app's own daily pause ends at midnight Pacific. */
export function today(now = new Date()) {
  return new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Los_Angeles' }).format(now);
}

// ── Counters ────────────────────────────────────────────────────────────────
// In Redis when Vercel's Redis store is connected (exact, lasts the whole test), else in Vercel's Runtime Cache
// (shared, but Vercel may clear it), else in memory. The hard stop is always the prepaid credit at the AI company.

const KEEP = 60 * 60 * 24 * 60;
const memory = new Map();
const memoryStore = {
  get: async (k) => memory.get(k) ?? 0,
  add: async (k, v) => { const next = (memory.get(k) ?? 0) + v; memory.set(k, next); return next; },
};
function redisStore(url, token) {
  const run = async (commands) => {
    const r = await fetch(`${url}/pipeline`, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify(commands) });
    if (!r.ok) throw new Error(`redis ${r.status}`);
    return (await r.json()).map((x) => x.result);
  };
  return {
    get: async (k) => Number((await run([['GET', k]]))[0] ?? 0) || 0,
    add: async (k, v) => Number((await run([['INCRBYFLOAT', k, v], ['EXPIRE', k, KEEP]]))[0]) || 0,
  };
}
let store = null;
export async function counters(env = process.env) {
  if (store) return store;
  const url = env.KV_REST_API_URL || env.UPSTASH_REDIS_REST_URL;
  const token = env.KV_REST_API_TOKEN || env.UPSTASH_REDIS_REST_TOKEN;
  if (url && token) store = redisStore(url, token);
  else if (env.VERCEL) {
    const cache = (await import('@vercel/functions')).getCache();
    store = {
      get: async (k) => Number((await cache.get(k)) ?? 0) || 0,
      add: async (k, v) => { const next = (Number((await cache.get(k)) ?? 0) || 0) + v; await cache.set(k, next, { ttl: KEEP }); return next; },
    };
  } else store = memoryStore;
  return store;
}
export const read = async (key) => (await counters()).get(key);
export const add = async (key, amount) => (await counters()).add(key, amount);

const names = (s, label) => ({ all: `r${s.round}:all`, share: `r${s.round}:share:${label}`, day: `r${s.round}:day:${today()}:${label}` });

/**
 * Sets `estimate` aside for this tester, or says which limit is reached. The money is added first and taken back when
 * it doesn't fit, so requests sent at the same moment can't pass a limit together (exact with Redis; the Runtime Cache
 * can miss a few).
 */
export async function reserve(s, label, estimate) {
  const k = names(s, label);
  const change = (amount) => Promise.all([add(k.all, amount), add(k.share, amount), add(k.day, amount)]);
  const [all, share, day] = await change(estimate);
  // The app looks for these words: "test budget" and "your share" end the AI for this test, "daily" ends it for today.
  let refused = null;
  if (all > s.budget) refused = 'The test budget is used up.';
  else if (share > s.share) refused = 'You have used your share of the test.';
  // A day always allows one full scan, even when a dearer model is switched on.
  else if (day > s.daily && day - estimate > 1e-9) refused = 'The daily limit for this code is used up.';
  if (refused) { await change(-estimate); return { refused }; }
  return { settle: (real) => change(real - estimate) };
}

/** 0 to 100: how much of this tester's share is gone. */
export async function percentUsed(s, label) {
  return Math.min(100, Math.max(0, Math.round((100 * (await read(names(s, label).share))) / s.share)));
}

// ── Checking a request ──────────────────────────────────────────────────────

const FIELDS = new Set(['model', 'max_tokens', 'system', 'messages', 'output_config', 'fallbacks', 'cache_control', 'stream', 'tools', 'container']);

/** Null when the app could have sent this body, else what is wrong with it. */
export function problem(body) {
  if (!body || typeof body !== 'object' || Array.isArray(body)) return 'The request is not a JSON object.';
  for (const field of Object.keys(body)) if (!FIELDS.has(field)) return `The field ${field.slice(0, 40)} is not allowed.`;
  if (typeof body.system !== 'string') return 'system is missing.';
  if (!Number.isInteger(body.max_tokens) || body.max_tokens < 1 || body.max_tokens > 16000) return 'max_tokens is out of range.';
  if (!Array.isArray(body.messages) || body.messages.length < 1 || body.messages.length > 60) return 'messages is out of range.';
  if (images(body) > 8) return 'Too many photos.';
  if (body.tools !== undefined) {
    const ok = Array.isArray(body.tools) && body.tools.length === 1 && /^web_search_\d{8}$/.test(body.tools[0]?.type ?? '');
    if (!ok) return 'This tool is not allowed.';
  }
  return null;
}

const blocks = (body) => (body.messages ?? []).flatMap((m) => (Array.isArray(m?.content) ? m.content : [{ type: 'text', text: String(m?.content ?? '') }]));
export const images = (body) => blocks(body).filter((b) => b?.type === 'image').length;

/** Photos are always a scan and web search always a price check; the app names the rest. */
export function jobOf(body, header) {
  if (images(body) > 0) return 'scan';
  if (body.tools) return 'prices';
  return header === 'chat' || header === 'options' ? header : 'ideas';
}

// ── Cost ────────────────────────────────────────────────────────────────────

/** Usage in Claude's words, whichever company answered. */
export function cost(name, usage = {}) {
  const [input, output, write, hit] = PRICES[name] ?? PRICES[Object.keys(PRICES).find((k) => String(name).startsWith(k))] ?? PRICES['claude-opus-5-6'];
  const tokens = (usage.input_tokens ?? 0) * input + (usage.output_tokens ?? 0) * output
    + (usage.cache_creation_input_tokens ?? 0) * write + (usage.cache_read_input_tokens ?? 0) * hit;
  return tokens / 1e6 + (usage.server_tool_use?.web_search_requests ?? 0) * SEARCH_PRICE;
}

/** A guess before the call: 4 letters a token, 2,500 tokens a photo, and what the job usually writes. */
export function estimate(name, body, job, searches = 0) {
  const letters = (body.system?.length ?? 0) + JSON.stringify(body.output_config ?? {}).length
    + blocks(body).reduce((n, b) => n + (b?.text?.length ?? 0), 0);
  return cost(name, {
    input_tokens: Math.ceil(letters / 4) + images(body) * 2500 + (job === 'prices' ? 30000 : 0),
    output_tokens: Math.min(USUAL_OUTPUT[job], body.max_tokens),
    server_tool_use: { web_search_requests: job === 'prices' ? searches : 0 },
  });
}

/** The usage in a finished Claude answer: one JSON object, or the events of a stream. */
export function usageIn(text, streamed) {
  if (!streamed) {
    try { const j = JSON.parse(text); return { model: j.model, usage: j.usage ?? {} }; } catch { return { usage: {} }; }
  }
  let name; let usage = {};
  for (const line of text.split('\n')) {
    if (!line.startsWith('data:')) continue;
    try {
      const event = JSON.parse(line.slice(5));
      if (event.type === 'message_start') { name = event.message?.model; usage = { ...event.message?.usage }; }
      if (event.type === 'message_delta') usage = { ...usage, ...event.usage };
    } catch { /* a line the count can do without */ }
  }
  return { model: name, usage };
}
