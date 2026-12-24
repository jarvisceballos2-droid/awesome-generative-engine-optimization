# Kitchen Brain server

A small server between the app and the AI, for testers. It holds the AI key, so no key is in the app. Each tester has a code. The server picks the AI model for each job, counts what each code uses and stops at the limits below.

## Put it on Vercel

1. In Vercel: **Add New → Project**, pick this repository, and set **Root Directory** to `KitchenBrain/server`.
2. Add the settings marked "needed" under **Environment Variables**.
3. In the project's **Storage** tab, add a Redis store (Upstash) and connect it. It keeps the counts exact.
4. Deploy, then open `https://<your address>/privacy.html` to see that it is up.
5. Put the address in `KitchenBrain/KitchenBrain/Services/KitchenServer.swift` (`address`) and build the app.

## Settings

| Name | Needed | What it does | Default |
|---|---|---|---|
| `ANTHROPIC_API_KEY` | yes | The key for Claude | |
| `TESTER_CODES` | yes | `kb-code=House 1, kb-code=House 2` | |
| `TEST_BUDGET_USD` | | The whole test stops here | 20 |
| `SHARE_PER_CODE_USD` | | One tester stops here | 1 |
| `DAILY_PER_CODE_USD` | | One tester stops here for the day | 0.35 |
| `TEST_ROUND` | | A new number starts every count again | 1 |
| `PHOTO_MODEL` | | Reads the photos | `claude-sonnet-5-6` |
| `CHAT_MODEL` | | Chat with Sous | `claude-sonnet-5-6` |
| `IDEAS_MODEL` | | Dinner ideas and item types | `claude-haiku-5-5` |
| `PRICES_MODEL` | | Store prices (Claude only) | `claude-haiku-5-5` |
| `OPENAI_API_KEY`, `GEMINI_API_KEY` | | Only when a model above is theirs | |
| `INSTACART_API_KEY` | | Turns on "Shop on Instacart" for every tester | |
| `INSTACART_TEST_SERVER` | | `1` for a development key | |

Models it knows: see `PRICES` in `lib/core.js`. Change one here and redeploy, and the app on people's phones stays the same. When the new model is another company's, update `public/privacy.html` first: the app then asks every tester again before it sends anything.

The hard stop is the prepaid credit at the AI company. Keep its auto-reload off.

## Checks

`node --test test/*.test.js` runs against stand-ins for the AI companies, with no key.
