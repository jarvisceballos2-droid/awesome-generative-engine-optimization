// Kitchen Brain server: who is asking, which model answers, and what it costs.
// The app sends a tester code where it used to send an AI key. The real keys live only in this server's settings.
// Request bodies, answers, codes and keys are never logged.
import { add, read } from './store.js';

// US dollars per million tokens: [input, output, cache write, cache read]. Read on the providers' own pages, Dec 24, 2026.
// Vercel's AI Gateway charges the same prices, with nothing added (vercel.com/docs/ai-gateway/pricing, Dec 25, 2026).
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
// `scan` is a full scan; `quick` is the cheap one for every other day.
const USUAL_OUTPUT = { scan: 3500, quick: 6000, chat: 500, ideas: 2500, options: 800, prices: 1500 };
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
    // With no key here, the AI is paid from the project's AI Gateway credit in Vercel (see providers.js).
    keys: { claude: text('ANTHROPIC_API_KEY'), openai: text('OPENAI_API_KEY'), gemini: text('GEMINI_API_KEY') },
    // Change a model here (in Vercel's settings) and redeploy: the app on people's phones stays the same.
    models: {
      scan: model(env.PHOTO_MODEL, 'claude-sonnet-5-6'),
      quick: model(env.QUICK_PHOTO_MODEL, 'claude-haiku-5-5'),
      chat: model(env.CHAT_MODEL, 'claude-sonnet-5-6'),
      ideas: model(env.IDEAS_MODEL, 'claude-haiku-5-5'),
      options: model(env.IDEAS_MODEL, 'claude-haiku-5-5'),
      prices: provider(prices) === 'claude' ? prices : 'claude-haiku-5-5', // web search is Claude's tool
    },
    // The cheap model costs so little that it may think harder, and it finds more when it does.
    effort: { scan: text('PHOTO_EFFORT') || 'low', quick: text('QUICK_PHOTO_EFFORT') || 'high' },
    searches: Math.floor(positive(env.PRICE_SEARCHES, 4)),
    codes: parseCodes(env.TESTER_CODES ?? ''),
    ownerCode: text('OWNER_CODE'),
    budget: positive(env.TEST_BUDGET_USD, 20),
    share: positive(env.SHARE_PER_CODE_USD, 1),
    daily: positive(env.DAILY_PER_CODE_USD, 0.35),
    // How many of each one code gets in the whole test.
    counts: {
      scan: Math.floor(positive(env.FULL_SCANS, 4)),
      quick: Math.floor(positive(env.QUICK_SCANS, 96)),
      prices: Math.floor(positive(env.PRICE_CHECKS, 6)),
    },
    round: text('TEST_ROUND') || '1', // a new number starts everyone's count again
    instacartKey: text('INSTACART_API_KEY'),
    instacartHost: env.INSTACART_TEST_SERVER === '1' ? 'connect.dev.instacart.tools' : 'connect.instacart.com',
    urls: {
      gateway: env.AI_GATEWAY_BASE_URL || 'https://ai-gateway.vercel.sh',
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

// ── Limits ──────────────────────────────────────────────────────────────────
// Three things keep the whole test inside its money: a share for each code, a number of full scans, quick scans and
// price checks for each code, and a budget for everyone together. Before a code runs out it moves to the cheap model
// ("saving"), so Sous goes on answering instead of stopping.

const SAVE_AT = 0.7; // of a share, and of the whole budget 0.9
const QUICK_COST = 0.005; // what one more quick scan needs, in dollars, for the number shown

const names = (s, label) => ({
  all: `r${s.round}:all`, share: `r${s.round}:share:${label}`, day: `r${s.round}:day:${today()}:${label}`,
  count: (job) => `r${s.round}:n-${job}:${label}`,
});

async function where(s, label) {
  const k = names(s, label);
  const [all, share, day, scan, quick, prices] = await Promise.all([k.all, k.share, k.day, k.count('scan'), k.count('quick'), k.count('prices')].map((key) => read(key)));
  return { all, share, day, used: { scan, quick, prices }, saving: share >= s.share * SAVE_AT || day >= s.daily || all >= s.budget * 0.9 };
}

/** The job and model this request gets now: a full scan becomes a quick one when the full ones are gone, and while a
 *  code is saving everything goes to the cheap model. */
export async function choose(s, label, asked) {
  const now = await where(s, label);
  const job = asked === 'scan' && (now.saving || now.used.scan >= s.counts.scan) ? 'quick' : asked;
  return { job, model: now.saving && job === 'chat' ? s.models.ideas : s.models[job] };
}

/**
 * Sets `estimate` aside for this tester, or says which limit is reached. The money is added first and taken back when
 * it doesn't fit, so requests sent at the same moment can't pass a limit together (two copies of the server can miss a few).
 */
export async function reserve(s, label, estimate, job) {
  const k = names(s, label);
  const money = (amount) => Promise.all([add(k.all, amount, 0.5), add(k.share, amount, 0.1), add(k.day, amount)]);
  const counted = s.counts[job];
  const count = (n) => (counted ? add(k.count(job), n, job === 'quick' ? 4 : 1) : 0);
  const [[all, share], used] = await Promise.all([money(estimate), count(1)]);
  // The app looks for these words: "test budget" and "your share" end the AI for this test, "your scans" and "price
  // checks" end only those.
  let refused = null;
  if (all > s.budget) refused = 'The test budget is used up.';
  else if (share > s.share) refused = 'You have used your share of the test.';
  else if (counted && used > counted) refused = job === 'prices' ? 'You have used your price checks.' : 'You have used your scans.';
  if (refused) { await Promise.all([money(-estimate), count(-1)]); return { refused }; }
  /** The real cost, and whether it worked: a scan that failed is not counted. */
  return { settle: (real, worked = true) => Promise.all([money(real - estimate), worked ? 0 : count(-1)]) };
}

/** What Settings and the scan screen show a tester. */
export async function standing(s, label) {
  const now = await where(s, label);
  const money = Math.max(0, s.share - now.share);
  const left = (job) => Math.max(0, s.counts[job] - now.used[job]);
  return {
    percent_used: Math.min(100, Math.max(0, Math.round((100 * now.share) / s.share))),
    full_scans_left: now.saving ? 0 : left('scan'),
    quick_scans_left: now.all >= s.budget ? 0 : Math.min(left('quick'), Math.floor(money / QUICK_COST)),
    saving: now.saving,
  };
}

/** For the owner's page: every code's use, and the whole test's. */
export async function usage(s) {
  const houses = await Promise.all([...s.codes.values()].map(async (label) => {
    const now = await where(s, label);
    return { house: label, dollars: Number(now.share.toFixed(4)), full_scans: now.used.scan, quick_scans: now.used.quick, price_checks: now.used.prices };
  }));
  return { dollars: Number((await read(`r${s.round}:all`)).toFixed(4)), budget: s.budget, houses };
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
  if (images(body) > 0) return header === 'quick' ? 'quick' : 'scan';
  if (body.tools) return 'prices';
  return header === 'chat' || header === 'options' ? header : 'ideas';
}

// ── Cost ────────────────────────────────────────────────────────────────────

/** Our name for a model, however the answer spells it ("anthropic/claude-sonnet-5.6"). */
export function known(name) {
  const plain = String(name ?? '').replace(/^.*\//, '');
  const spelled = plain.startsWith('claude-') ? plain.replaceAll('.', '-') : plain;
  return PRICES[spelled] ? spelled : Object.keys(PRICES).find((k) => spelled.startsWith(k)) ?? null;
}

/** Usage in Claude's words, whichever company answered. A model we don't know counts as the dearest one. */
export function cost(name, usage = {}) {
  const [input, output, write, hit] = PRICES[known(name) ?? 'claude-opus-5-5'];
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
