# Kitchen Brain

An AI kitchen app for iPhone. It tracks what's in your kitchen, keeps your grocery list, and uses Claude to plan meals around what you already have before it goes bad.

Native SwiftUI + SwiftData, iOS 17+, no third-party dependencies.

## What it does

| Tab | What you can do |
|---|---|
| **Kitchen** | Everything you have, grouped by aisle, with a **Use soon** section for anything expiring in the next 3 days. Filter by fridge, freezer, pantry or counter. Swipe to delete, or swipe **Need more** to put it on the list. New items get a guessed category, storage spot and expiration date. |
| **List** | Quick-add by typing (`2 lb chicken thighs` is read as quantity, unit and name), grouped by aisle. Check items off as you shop, then **Put away** moves them into your kitchen with expiration dates filled in. Share the list as text. |
| **Cook** | **Plan a meal**: recipe ideas built from your inventory, using expiring items first, showing what you have and what you'd need to buy. **Scan groceries**: a photo of a receipt, a haul or your fridge becomes kitchen items to review and add. **Ask the kitchen**: a chat that knows what you have. |
| **Recipes** | Saved recipes and favorites. Send a recipe's missing ingredients to the list in one tap. |
| **Settings** | Your plan and credits, AI access, household size, diet, allergies and dislikes (Claude follows these in every answer), a sample kitchen, and erase-all. |

## Plans and credits

The kitchen and grocery list are free. AI features use credits, which reset monthly. A failed request doesn't use any.

| | Free | Plus | Pro |
|---|---|---|---|
| Price | $0 | $4.99/mo | $9.99/mo |
| AI credits per month | 15 | 120 | 250 |
| Recipe ideas (3 credits) | ✓ 3 per ask | ✓ 3 per ask | ✓ 5 per ask |
| Photo scan (2 credits) | — | ✓ | ✓ |
| Ask the kitchen (1 credit) | — | ✓ | ✓ |
| Saved recipes | 10 | Unlimited | Unlimited |

Prices, credit amounts and limits all live in `KitchenBrain/Models/Membership.swift`.

**Demo build:** choosing a plan switches it instantly with no charge. Real subscriptions need StoreKit and products set up in App Store Connect.

## Run it

1. Open `KitchenBrain/KitchenBrain.xcodeproj` in Xcode 16 or later.
2. **KitchenBrain** target → **Signing & Capabilities** → pick your Team. Use a bundle ID that's unique to you, like `com.yourname.kitchenbrain`.
3. Pick your iPhone or a simulator and press **Run**.

### Connecting the AI

The AI runs on your Anthropic account. Create a key at console.anthropic.com, then either:

- **On one phone:** paste it in the app under **Settings → AI access**. It's stored in that phone's Keychain.
- **Built into your demo builds:** save the key as a plain text file named `DemoKey.txt` inside the `KitchenBrain/KitchenBrain/` folder (next to `ContentView.swift`), then rebuild. Every phone you install that build on works without setup. The file is git-ignored so it is never committed. Anyone who has the app file could extract the key, so set a monthly spend limit on it in the Anthropic Console, and don't ship this to the App Store. A public release should call Claude through your own server instead.

## How the AI works

- Model: **Claude Opus 5.5** (`claude-opus-5-5`), called over HTTPS at `POST /v1/messages` (`Services/ClaudeClient.swift`). There's no official Anthropic SDK for Swift.
- Recipe ideas and photo scans use **structured outputs** (a JSON schema), so the app always gets data it can decode (`Services/KitchenAI.swift`).
- **Server-side refusal fallback** is on: if Opus 5.5 declines a request, the API retries it on a fallback model in the same call.
- Effort is `medium` for recipes and scans and `low` for chat.
- Rate limits (429) and server errors (5xx) are retried twice with backoff.

## Design

Warm paper background, deep basil green for actions, tomato and amber only for things about to expire, and serif (New York) headlines. Category icons are SF Symbols on tinted tiles. Colors, type and shared components live in `Views/Shared/Theme.swift` and `Views/Shared/Components.swift`. Light and dark mode are both supported.

## Project layout

```
KitchenBrain/
├── KitchenBrain.xcodeproj
└── KitchenBrain/                 # Xcode picks up every file in this folder automatically
    ├── KitchenBrainApp.swift     # App entry, SwiftData container, appearance
    ├── ContentView.swift         # Tab bar, demo launch options
    ├── Models/                   # Pantry, grocery and recipe data, categories, freshness, plans and credits
    ├── Services/                 # Claude client, prompts and schemas, Keychain and demo key, inventory helpers
    ├── Views/
    │   ├── Kitchen/              # Inventory and item editor
    │   ├── Groceries/            # Shopping list
    │   ├── Brain/                # Cook tab, photo scan, chat
    │   ├── Recipes/              # Saved recipes and recipe detail
    │   ├── Plans/                # Plans and upgrade screen
    │   ├── Settings/
    │   └── Shared/               # Theme, components, toasts
    └── Assets.xcassets           # App icon, accent color
```

## Demo and screenshot launch options

In the scheme's Run arguments (or with `xcrun simctl launch`):

- `-sampleKitchen YES` loads the sample kitchen into an empty app.
- `-startTab kitchen|groceries|cook|recipes|settings` opens on that tab.

## Next steps

- Real subscriptions with StoreKit 2
- A small backend that holds the API key and counts credits server-side
- Expiration reminders (local notifications)
- "I cooked this": subtract a recipe's ingredients from the kitchen
- Let the chat act directly, like "add eggs to my list" (Claude tool use)
- Barcode scanning, and iCloud sharing between household members
