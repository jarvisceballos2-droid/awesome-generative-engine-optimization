# Kitchen Brain

An AI kitchen app for iPhone. It tracks what's in your kitchen, keeps your grocery list, and uses Claude to plan meals around what you already have before it goes bad.

Native SwiftUI + SwiftData, iOS 17+, no third-party dependencies.

## What it does

| Tab | What you can do |
|---|---|
| **Kitchen** | Everything you have, grouped by aisle, with a **Use soon** section for anything expiring in the next 3 days. Filter by fridge, freezer, pantry or counter. Swipe to delete, or swipe **Need more** to put it on the grocery list. When you add an item, it guesses the category, where it's stored, and a typical expiration date. |
| **Groceries** | Quick-add by typing (`2 lb chicken thighs` is read as quantity, unit and name), grouped by aisle. Check items off as you shop, then tap **Put away** to move them into your kitchen with expiration dates filled in. Share the list as text. |
| **Brain** | **What should I cook?** gives recipe ideas built from your inventory, using expiring items first, and shows what you have and what you'd need to buy. **Scan groceries** takes a photo of a receipt, a grocery haul or the inside of your fridge, and Claude lists the items with storage and shelf-life estimates for you to review and add. **Ask Kitchen Brain** is a chat that knows what's in your kitchen. |
| **Recipes** | Recipes you saved, with favorites. Each recipe can add its missing ingredients to the grocery list in one tap. |
| **Settings** | Your Anthropic API key (stored in the Keychain), household size, diet, allergies and dislikes (Claude follows these in every answer), a sample kitchen to try the app, and an erase-all option. |

## Run it

1. Open `KitchenBrain/KitchenBrain.xcodeproj` in Xcode 16 or later.
2. Select the **KitchenBrain** target → **Signing & Capabilities** → choose your Team. If Xcode says the bundle ID is taken, change `com.kitchenbrain.app` to something unique, like `com.yourname.kitchenbrain`.
3. Pick an iPhone simulator or your phone and press **Run**.
4. In the app: **Settings → AI → paste your Anthropic API key** (create one at console.anthropic.com). Tap **Load sample kitchen** to try everything right away.

The camera button only appears on a real device. In the simulator, use **Choose from Photos**.

## How the AI works

- Model: **Claude Opus 5.5** (`claude-opus-5-5`), called directly over HTTPS at `POST /v1/messages` (`Services/ClaudeClient.swift`). There's no official Anthropic SDK for Swift.
- Recipe ideas and photo scans use **structured outputs** (`output_config.format` with a JSON schema), so the app always gets JSON it can decode (`Services/KitchenAI.swift`).
- **Server-side refusal fallback** is on (`fallbacks: "default"` with the `server-side-fallback-2026-07-01` beta header). If Opus 5.5 declines a request, the API retries it on a fallback model within the same call.
- Effort is `medium` for recipes and scans and `low` for chat, so chat replies come back quickly.
- Rate limits (429) and server errors (5xx) are retried twice with backoff.

> **Before shipping to the App Store:** the app currently calls the API with the user's own key from the device. For a public release, put a small backend in between so your key never ships in the app, and have the app call that backend instead.

## Project layout

```
KitchenBrain/
├── KitchenBrain.xcodeproj
└── KitchenBrain/                 # Xcode picks up every file in this folder automatically
    ├── KitchenBrainApp.swift     # App entry, SwiftData container
    ├── ContentView.swift         # Tab bar
    ├── Models/                   # PantryItem, GroceryItem, Recipe (SwiftData), categories, freshness
    ├── Services/                 # ClaudeClient, KitchenAI prompts + schemas, Keychain, inventory helpers
    ├── Views/
    │   ├── Kitchen/              # Inventory list + item editor
    │   ├── Groceries/            # Shopping list
    │   ├── Brain/                # AI hub, photo scan, chat
    │   ├── Recipes/              # Saved recipes + recipe detail
    │   ├── Settings/
    │   └── Shared/               # Toasts, card styling
    └── Assets.xcassets           # App icon, accent color
```

## Ideas for next steps

- Expiration reminders (local notifications the day before something goes bad)
- "I cooked this": subtract a recipe's ingredients from the kitchen
- Let the chat act on things directly, like "add eggs to my list" (Claude tool use)
- Barcode scanning for packaged goods
- iCloud sync between household members (SwiftData + CloudKit)
- Weekly meal plan that builds the grocery list for you
