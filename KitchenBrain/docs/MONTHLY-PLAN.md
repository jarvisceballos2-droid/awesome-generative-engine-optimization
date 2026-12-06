# Paying for the AI every month

Every AI request Kitchen Brain makes costs money on an Anthropic account, billed by tokens. Customers pay a monthly subscription. This is how the two fit together safely.

## The setup

```
iPhone app ──(StoreKit 2)──▶ App Store            billing, renewals, refunds
    │
    └──(request + signed receipt)──▶ Kitchen Brain server ──▶ Claude API
                                       │  holds the API key (never in the app)
                                       │  checks the plan and credits left
                                       │  deducts credits after a good answer
                                       └─ database: credits per user per month
```

1. **App Store subscriptions (StoreKit 2).** Student $4.99 a month; Plus $9.99 a month or $79.99 a year. Apple handles payment, renewals and refunds. Under Apple's Small Business Program the commission is 15%, so Plus nets about $8.49 a month and Student about $4.24.
2. **A small server between the app and Claude.** A serverless function (Cloudflare Workers, Vercel or Supabase Edge Functions all work) holds the Anthropic key as a secret. The app calls the server, never Anthropic directly. This is the only safe way to ship. A key inside the app can be extracted.
3. **A credit ledger.** For each request, the server checks the user's plan (from the App Store's signed transaction) and their credits left this month. It calls Claude, deducts credits only after a successful answer, and resets the balance each billing month. The app already has this logic, in `Models/Membership.swift`; it moves to the server.
4. **Guardrails on the Anthropic account.** Set a monthly spend limit and usage alerts in the Anthropic Console, plus a per-user rate limit on the server.

## What each action costs (estimates)

The estimates assume these request sizes (input / output tokens, thinking included): dinner ideas ≈ 2,000 / 4,000; photo scan ≈ 3,000 / 2,500; chat message ≈ 2,000 / 600. Prices are Anthropic's list prices per million tokens at the time of writing: Haiku 5.5 $0.10 / $0.50, Sonnet 5.5 $2 / $10, Opus 5.5 $4 / $20.

| Action (credits) | Haiku 5.5 | Sonnet 5.5 | Opus 5.5 |
|---|---|---|---|
| Dinner ideas (3) | ~$0.002 | ~$0.044 | ~$0.088 |
| Photo scan (2) | ~$0.002 | ~$0.031 | ~$0.062 |
| Chat message (1) | ~$0.0005 | ~$0.010 | ~$0.020 |
| **Per credit, worst case** | **~$0.0008** | **~$0.015** | **~$0.030** |

## Worst case per user per month (every credit used)

| Plan | Credits | Haiku 5.5 | Sonnet 5.5 | Opus 5.5 | You keep after Apple |
|---|---|---|---|---|---|
| Free | 20 | $0.02 | $0.30 | $0.60 | $0 |
| Student | 200 | $0.16 | $3.00 | $6.00 | $4.24 |
| Plus | 500 | $0.40 | $7.50 | $15.00 | $8.49 |

Most people won't use every credit, but the plan has to survive the ones who do.

## Recommendation

- **Launch on Haiku 5.5 for everything.** A Plus user who uses every credit costs about $0.40 a month, under the "AI cost below $1 per user" target in the Mise deck.
- **If recipe quality isn't good enough in testing,** move only dinner ideas to Sonnet 5.5 and lower Plus to about 300 credits. Opus 5.5 only makes sense for a premium tier.
- **Measure, don't guess.** Every Claude response reports the tokens it used. Log them on the server for the first few weeks and update the table above with real numbers.
- **Cache the system prompt** (prompt caching) to cut the input cost of repeat requests.

The model is one setting: `ClaudeModel` in `Services/ClaudeClient.swift`. In the app it's under Settings → AI → Model.

## Testing now

- **Free:** with no API key, the app uses built-in demo answers. Every screen works, and nothing is spent.
- **Real AI, nearly free:** create a key at console.anthropic.com, add a small prepaid balance, and pick Haiku 5.5 in Settings. At about $0.002 per dinner-ideas request, a few dollars covers thousands of tests. Set a low spend limit on that key's workspace.

There is no free tier of the Claude API. Some other AI providers have free tiers, but switching would mean rebuilding the AI layer for a different model.

## Build order

1. App Store Connect: a subscription group with Student and Plus (monthly and yearly).
2. Server: three endpoints (`/recipes`, `/scan`, `/chat`). Each one checks the App Store entitlement and the credits left, calls Claude, logs token usage and returns the result.
3. App: point `ClaudeClient` at the server, add the StoreKit 2 purchase flow to the Plans screen, and remove the local API key and demo key.
4. Turn off `Membership.demoAllAccess`, so the real Free, Student and Plus limits apply.
