# Kitchen Brain

An AI sous chef for iPhone. It knows what's in your fridge and who's at your table, plans one dinner that works for everyone, uses food before it goes bad, and keeps the grocery list. It started as the **Mise** concept (pitch deck and design directions from Dec 1, 2026). This build uses design direction **C · The Pantry**.

Native SwiftUI + SwiftData, iOS 17+, no third-party code.

## The app

| Tab | What it does |
|---|---|
| **Tonight** | A coral card with tonight's dinner for your whole household: how many of the ingredients you have, what it uses up, and a swap for anyone who can't eat it ("Maya (vegan): roast chickpeas with the same za'atar"). **Cook it** opens the recipe; shuffle shows the next idea. Below: your fridge as colored tiles, then **Scan groceries** and **Ask the kitchen**. The people button opens Settings. |
| **Fridge** | Everything you have. Tiles up top for food to use first (yellow = today, green = next few days, coral = expired), then every item by aisle. Search, filter by fridge, freezer, pantry or counter, and swipe left to delete or to add an item to the list. |
| **Week** | The next 7 dinners. Tap a day to plan a saved recipe, or plan one from a recipe's page. Saved recipes are listed below. |
| **List** | Grocery list by aisle. Type `2 lb chicken thighs` to add, check items off, then **Put away** moves them into the fridge with expiration dates. Share it as text. |

**Settings** (people button on Tonight) holds your plan, the **household** (names, diets, allergies, plus kosher, halal and budget rules), AI connection, model choice, the sample kitchen and erase-all.

## Demo mode: everything works, free

- **All access.** `Membership.demoAllAccess = true` in `Models/Membership.swift` unlocks every feature and counts nothing. There is no login. Set it to `false` to see the real Free, Student and Plus limits.
- **Demo answers.** With no API key, the AI is replaced by built-in answers: dinner ideas picked from a recipe book by what's in your fridge and what expires first, following kosher rules and your household's diets and allergies. There's also a sample scan and canned chat answers. A note on the Tonight screen says when demo answers are on.
- **Sample data.** Settings → **Load sample kitchen and family** fills the fridge and the list, and adds the household from the deck (Me, Sam, Maya who's vegan, and Eli who's allergic to tree nuts).

## Real AI

- Paste an Anthropic API key under Settings → AI (create one at console.anthropic.com).
- Or bundle one for demo phones: save it as `KitchenBrain/KitchenBrain/DemoKey.txt`. That file is git-ignored. Anyone with the app file could extract it, so use a low spend limit and never ship it publicly.
- **Model:** Settings → AI → Model. **Haiku 5.5** is the default (cheapest, about $0.002 per dinner-ideas request). Sonnet 5.5 and Opus 5.5 are the higher-quality options.
- Recipes and scans use structured outputs (JSON schemas), so answers always decode. With Sonnet or Opus, a declined request is retried on a fallback model in the same call.

## Plans (from the Mise deck)

| | Free | Student | Plus |
|---|---|---|---|
| Price | $0 | $4.99/mo (.edu) | $9.99/mo or $79.99/yr |
| AI credits a month | 20 | 200 | 500 |
| Dinner ideas | ✓ 3 at a time | ✓ 3 at a time | ✓ 5 at a time |
| Photo scan | ✓ | ✓ | ✓ |
| Ask the kitchen | — | ✓ | ✓ |
| Household profiles | 1 | 4 | 12 |
| House rules | — | ✓ | ✓ |
| Saved recipes | 10 | Unlimited | Unlimited |

Credits: dinner ideas 3, scan 2, chat 1. How to make this pay for itself each month: **[docs/MONTHLY-PLAN.md](docs/MONTHLY-PLAN.md)**.

## Run it

1. Open `KitchenBrain/KitchenBrain.xcodeproj` in Xcode 16 or later.
2. KitchenBrain target → Signing & Capabilities → choose your own Team (your Apple ID's Personal Team works). Use a bundle ID unique to you, like `com.yourname.kitchenbrain`.
3. Choose your iPhone or a simulator and press Run.

## Design

The palette is warm near-black (`#141312`), coral for tonight's dinner (`#FF6B4A`), and food colors for freshness (butter `#FFD166`, herb `#7BD389`, sky `#6EC1FF`, plum `#C3A6FF`). The type is Bricolage Grotesque, bundled under the SIL Open Font License (`Fonts/BricolageGrotesque-OFL.txt`). There's a floating pill tab bar, rounded tiles and pill buttons. Colors, fonts and shared components are in `Views/Shared/`.

## Layout

```
KitchenBrain/
├── KitchenBrain.xcodeproj
├── docs/MONTHLY-PLAN.md          # subscriptions, server, credits, AI cost per plan
└── KitchenBrain/                 # every file here is in the app automatically
    ├── KitchenBrainApp.swift     # app entry, data store, fonts
    ├── ContentView.swift         # four tabs + pill tab bar
    ├── Models/                   # fridge items, list, recipes, household, plans and credits
    ├── Services/                 # Claude client, prompts, demo answers, key storage
    ├── Views/Tonight|Fridge|Week|List|Settings|Plans|Shared
    ├── Fonts/                    # Bricolage Grotesque + license
    └── Assets.xcassets
```

Launch arguments for demos and screenshots: `-sampleKitchen YES` loads the sample kitchen into an empty app; `-startTab tonight|fridge|week|list` opens on that tab.

## Next

- Cooking mode with step timers (from the deck's MVP list)
- Server + StoreKit 2 subscriptions (see the monthly plan)
- Send the list to Instacart or Kroger
- Expiration reminders, receipt history, shared family list
