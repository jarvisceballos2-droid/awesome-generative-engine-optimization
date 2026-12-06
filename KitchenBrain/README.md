# Kitchen Brain

An AI sous chef for iPhone. It knows what's in your fridge and who's at your table, plans one dinner that works for everyone, uses food before it goes bad, and keeps the grocery list. It started as the **Mise** concept (pitch deck and design directions from Dec 1, 2026). The look follows the owner's reference mockup: light, photo-first, one tomato-orange accent.

Native SwiftUI + SwiftData, iOS 17+, no third-party code.

## The app

| Tab | What it does |
|---|---|
| **Tonight** | A big photo card with tonight's pick for the whole household: what expires first ("Chicken thighs expire tomorrow"), how many ingredients you have, time, servings and style. **Let's Cook** opens the recipe; shuffle shows the next idea. **Also Good Tonight** has more ideas, then **Scan groceries** and **Ask the kitchen**. The faces at the top open Settings. |
| **Kitchen** | Everything you have, by aisle. **Use Soon** cards up top, search, filters for fridge, freezer, pantry or counter, and swipe left to delete or to add an item to Groceries. |
| **Plan** | The next 7 dinners with photos. Tap an empty day to plan a saved recipe. Saved recipes are listed below. |
| **Groceries** | A budget ring (your list vs. the weekly budget, from typical store prices), **You'll run out soon** suggestions, and the list by aisle. Type `2 lb chicken thighs` to add, check items off, then **Put checked away** moves them into the kitchen with expiration dates. **Send** shares the list. |

**Recipe page:** full photo, then time, servings (− / + rescales every amount) and cost per plate; ingredients with what you have checked and **Add to list** for the rest; a note for anyone at the table who needs a swap; the method and a tip. **Start Cooking** opens cooking mode: one big step at a time, a timer when a step mentions minutes, and the screen stays awake. The bookmark saves the recipe; the calendar button plans it for a day.

**Scan:** take or pick a photo (or try the sample fridge). Each item found gets a pin on the photo, then a review list where you tap to leave things out, and **Add to Kitchen**.

**Settings** (people button on Tonight) holds your plan, the **household** (names, diets, allergies, plus kosher, halal and budget rules), AI connection, model choice, the sample kitchen and erase-all.

## Demo mode: everything works, free

- **All access.** `Membership.demoAllAccess = true` in `Models/Membership.swift` unlocks every feature and counts nothing. There is no login. Set it to `false` to see the real Free, Student and Plus limits.
- **Demo answers.** With no API key, the AI is replaced by built-in answers: dinner ideas picked from a recipe book by what's in your fridge and what expires first, following kosher rules and your household's diets and allergies. There's also a sample fridge scan and canned chat answers. A note on the Tonight screen says when demo answers are on.
- **Sample data.** Settings → **Load sample kitchen and family** fills the kitchen and the grocery list, and adds the household from the deck (Me, Sam, Maya who's vegan, and Eli who's allergic to tree nuts).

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

Warm light gray background (`#F3F1EE`), white cards, near-black text (`#1C1B1A`) and one tomato-orange accent (`#DC4A22`). Dish names are set in the system serif (New York), everything else in SF Pro. Food photos lead every screen, with a floating white tab bar. Colors and shared components are in `Views/Shared/`. The demo dish photos are cropped from the reference mockup; replace them with your own shots for release.

## Layout

```
KitchenBrain/
├── KitchenBrain.xcodeproj
├── docs/MONTHLY-PLAN.md          # subscriptions, server, credits, AI cost per plan
└── KitchenBrain/                 # every file here is in the app automatically
    ├── KitchenBrainApp.swift     # app entry, data store
    ├── ContentView.swift         # four tabs + floating tab bar
    ├── Models/                   # kitchen items, groceries, recipes, household, plans and credits
    ├── Services/                 # Claude client, prompts, demo answers, key storage
    ├── Views/Tonight|Kitchen|PlanTab|Groceries|Settings|Plans|Shared
    └── Assets.xcassets           # icon, accent, dish photos, sample fridge
```

Launch arguments for demos and screenshots: `-sampleKitchen YES` loads the sample kitchen into an empty app; `-startTab tonight|kitchen|plan|groceries` opens on that tab.

## Next

- Server + StoreKit 2 subscriptions (see the monthly plan)
- Send the list straight to Instacart or Kroger (their partner APIs)
- Expiration reminders, receipt history, shared family list
