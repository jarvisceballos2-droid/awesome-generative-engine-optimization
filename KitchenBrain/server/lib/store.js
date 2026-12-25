// What the server remembers: how much each code used, and the notes testers send.
// Counts live in Vercel's Runtime Cache. It is fast and shared, but Vercel may clear it, so every step worth keeping is
// also written to a private Vercel Blob store and read back from there when the cache has lost it. Notes go straight to
// Blob. Without Vercel (tests, a laptop) both live in memory. The hard stops are Vercel's own budget for this project
// and the prepaid credit.

const KEEP = 60 * 60 * 24 * 60;

export function inMemory() {
  const files = new Map(); const counts = new Map();
  return {
    cache: { get: async (k) => counts.get(k), set: async (k, v) => { counts.set(k, v); } },
    files: {
      put: async (path, text) => { files.set(path, text); },
      get: async (path) => files.get(path) ?? null,
      list: async (prefix) => [...files.keys()].filter((p) => p.startsWith(prefix)).sort(),
    },
  };
}

async function onVercel(env) {
  const cache = (await import('@vercel/functions')).getCache();
  const blob = env.BLOB_STORE_ID || env.BLOB_READ_WRITE_TOKEN ? await import('@vercel/blob') : null;
  return {
    cache: { get: (k) => cache.get(k), set: (k, v) => cache.set(k, v, { ttl: KEEP }) },
    files: blob && {
      put: (path, text) => blob.put(path, text, { access: 'private', contentType: 'application/json', allowOverwrite: true, addRandomSuffix: false, cacheControlMaxAge: 60 }),
      get: async (path) => {
        const found = await blob.get(path, { access: 'private', useCache: false }).catch(() => null);
        return found?.statusCode === 200 ? new Response(found.stream).text() : null;
      },
      list: async (prefix) => {
        const paths = []; let cursor;
        do {
          const page = await blob.list({ prefix, cursor, limit: 1000 });
          paths.push(...page.blobs.map((b) => b.pathname)); cursor = page.hasMore ? page.cursor : undefined;
        } while (cursor);
        return paths.sort();
      },
    },
  };
}

let opened = null;
const open = (env = process.env) => (opened ??= env.VERCEL ? onVercel(env) : Promise.resolve(inMemory()));
/** Tests only: swaps in other stores. */
export const use = (stores) => { opened = Promise.resolve(stores); };

const path = (key) => `counts/${encodeURIComponent(key)}.json`;

export async function read(key) {
  const { cache, files } = await open();
  const known = await cache.get(key);
  if (known !== undefined && known !== null) return Number(known) || 0;
  const saved = Number(files ? await files.get(path(key)) : 0) || 0;
  await cache.set(key, saved);
  return saved;
}

// One change to a count at a time: requests that arrive together would otherwise read the same total.
const waiting = new Map();
function inTurn(key, work) {
  const mine = (waiting.get(key) ?? Promise.resolve()).then(work);
  const quiet = mine.catch(() => {});
  waiting.set(key, quiet);
  quiet.then(() => { if (waiting.get(key) === quiet) waiting.delete(key); });
  return mine;
}

/** Adds and answers the new total. `step` is how much may be lost if the cache is cleared; leave it out for a count
 *  that only matters today. */
export const add = (key, amount, step) => inTurn(key, async () => {
  const { cache, files } = await open();
  const before = await read(key);
  const after = Math.max(0, Number((before + amount).toFixed(9)));
  await cache.set(key, after);
  if (step && files && Math.floor(after / step + 1e-9) !== Math.floor(before / step + 1e-9)) {
    // A count that could not be saved is still right in the cache.
    await files.put(path(key), String(after)).catch((e) => console.error(JSON.stringify({ event: 'kb.not_saved', why: String(e?.name) })));
  }
  return after;
});

/** False when there is nowhere to keep a note. */
export async function saveNote(note) {
  const { files } = await open();
  if (!files) return false;
  await files.put(`notes/${note.at.replace(/[:.]/g, '-')}-${Math.random().toString(36).slice(2, 8)}.json`, JSON.stringify(note));
  return true;
}

/** The newest notes first. */
export async function notes(limit = 200) {
  const { files } = await open();
  if (!files) return [];
  const newest = (await files.list('notes/')).reverse().slice(0, limit);
  const texts = await Promise.all(newest.map((p) => files.get(p)));
  return texts.flatMap((t) => { try { return [JSON.parse(t)]; } catch { return []; } });
}

export const keepsNotes = async () => Boolean((await open()).files);
