# Kitchen Brain server

A small server between the app and the AI, for testers. There is no key in the app and none to paste here: the AI is paid from the AI Gateway credit of the Vercel account it runs on. Each tester has a code. The server picks the AI model for each job, counts what each code uses and stops at the limits below. It also keeps the notes testers send.

## Put it online

On a Mac that is signed in to the Vercel command line:

```
bash KitchenBrain/server/scripts/go-live.sh ~/kitchen-brain-beta.env
```

The first time, it makes the codes: the file named above for the server, and `Kitchen Brain codes.txt` on the Desktop to read and hand out. Both stay out of this repository. Then it makes one Vercel project, a private store for notes and counts, a $20 limit on what the project may ever spend on AI, and then checks everything. It buys nothing. Run it again after any change here.

Then buy the credit: Vercel → AI Gateway → the credit button → $20. Leave auto-reload off. Open `/owner.html`, type the owner code and press **Test the AI**.

The app's address for the server is in `KitchenBrain/KitchenBrain/Services/KitchenServer.swift`.

## What each code gets

| | Model | How many | About, each |
|---|---|---|---|
| Full scan | `claude-sonnet-5-6` | 4 | 6 cents |
| Quick scan | `claude-haiku-5-5` | 96 | half a cent or less |
| Question to Sous | `claude-sonnet-5-6` | inside the share | under a cent |
| Price check (up to 8 items) | `claude-haiku-5-5` | 6 | 4 to 5 cents |

A code stops at $1. From 70 cents on, or 35 cents in one day, it moves to the cheap model for everything instead of stopping. If 20 houses used every scan and price check and asked 40 questions each, that would come to about $18 (worked out in `test/server.test.js`, not measured).

## Settings, all optional but the first two

| Name | What it does | Default |
|---|---|---|
| `TESTER_CODES` | `kb-code=House 1, kb-code=House 2` | |
| `OWNER_CODE` | Opens `/owner.html`, 12 letters or more | |
| `TEST_BUDGET_USD`, `SHARE_PER_CODE_USD`, `DAILY_PER_CODE_USD` | Limits in dollars | 20, 1, 0.35 |
| `FULL_SCANS`, `QUICK_SCANS`, `PRICE_CHECKS` | How many each code gets | 4, 96, 6 |
| `TEST_ROUND` | A new number starts every count again | 1 |
| `PHOTO_MODEL`, `QUICK_PHOTO_MODEL`, `CHAT_MODEL`, `IDEAS_MODEL`, `PRICES_MODEL` | The models; it knows those in `PRICES` in `lib/core.js` | above |
| `ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, `GEMINI_API_KEY` | Pays that company directly instead of through Vercel | |
| `INSTACART_API_KEY`, `INSTACART_TEST_SERVER` | "Shop on Instacart"; `1` for a development key | |

When a model is another company's, update `public/privacy.html` first: the app then asks every tester again before it sends anything.

## Checks

`node --test test/*.test.js` runs against stand-ins for the AI, with no key. `node test/stand-in.mjs` runs the whole server on this computer with a stand-in, and GitHub's check runs the app itself against it.
