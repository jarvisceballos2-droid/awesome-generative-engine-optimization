# Kitchen Brain

An AI sous chef for iPhone. It knows what's in your fridge and who's at your table, plans one dinner that works for everyone, uses food before it goes bad, and keeps the grocery list. It started as the **Mise** concept (pitch deck and design directions from Dec 1, 2026). The look follows the owner's reference mockup: light, photo-first, one tomato-orange accent.

Native SwiftUI + SwiftData, iOS 17+, no third-party code.

## The app

| Tab | What it does |
|---|---|
| **Tonight** | Pick the mood up top (**Mix it up**, **Family favorites**, **Something new**, **Gourmet**), then a big photo card with tonight's pick for the whole household: what expires first ("Chicken thighs expire tomorrow"), how many ingredients you have, time, servings and cuisine, plus a line like "If you like teriyaki, start here" for dishes the family doesn't know yet. **Let's Cook** opens the recipe; shuffle shows the next idea, and at the end of the list it adds new ones, so ideas never run out. Each mood keeps its own ideas, so switching moods is instant and never reloads. Cookbook picks show at once; with an AI key, ideas written for your exact fridge join them in the background ("Writing ideas for your fridge…") and nothing is ever locked while they load (`Services/TonightPlanner.swift`). **Also Good Tonight** has more ideas with a **More ideas** card at the end (and **See All** has a **Load more ideas** button), then **Scan groceries** and **Ask the kitchen**. The faces at the top open Settings. |
| **Kitchen** | Everything you have, by aisle. **Use Soon** cards up top, search, filters for fridge, freezer, pantry or counter, and swipe left to delete or to add an item to Groceries. |
| **Plan** | The next 7 dinners with photos. Tap an empty day to plan a saved recipe. Saved recipes are listed below. |
| **Groceries** | A budget ring (your list vs. the weekly budget, from typical store prices), **You'll run out soon** suggestions, and the list by aisle. Type `2 lb chicken thighs` to add, check items off, then **Put checked away** moves them into the kitchen with expiration dates. **Send** shares the list. |

**Recipe page:** full photo, then time, servings (− / + rescales every amount) and cost per plate; ingredients with what you have checked and **Add to list** for the rest; a note for anyone at the table who needs a swap; the method and a tip. **Start Cooking** opens cooking mode: one big step at a time, a timer when a step mentions minutes, and the screen stays awake. The bookmark saves the recipe; the calendar button plans it for a day.

**Scan:** take a photo with the built-in camera (full-quality 12 MP capture, tap to focus, 0.5× / 1× / 2× zoom, flash, and a Retake / Use Photo check), pick one from Photos, or try the sample fridge. Photos go to the AI at up to 1600 px, small enough to upload fast and big enough for receipt print. The AI is told to think only briefly, so a scan takes seconds. Each item found gets a pin on the photo, then a review list where you tap to leave things out, and **Add to Kitchen**.

**Settings** (people button on Tonight) holds your plan, the **household** (names, diets, allergies, plus kosher, halal and budget rules), the AI (Gemini or Claude) and its model, the sample kitchen and erase-all.

## Demo mode: everything works, free

- **All access.** `Membership.demoAllAccess = true` in `Models/Membership.swift` unlocks every feature and counts nothing. There is no login. Set it to `false` to see the real Free, Student and Plus limits.
- **Demo answers.** With no API key, ideas come straight from the cookbook (below), picked by what's in your fridge and what expires first, the mood, and your household's rules, diets and allergies. There's also a sample fridge scan and canned chat answers. A note on the Tonight screen says when demo answers are on.
- **Sample data.** Settings → **Load sample kitchen and family** fills the kitchen and the grocery list, and adds the household from the deck (Me, Sam, Maya who's vegan, and Eli who's allergic to tree nuts).

## The cookbook

`KitchenBrain/RecipeLibrary.json` holds **1,509 recipes from about 150 cuisines**, written for Kitchen Brain: American and Southern, Mexican and Central American, South American and Caribbean, Italian, Spanish and Portuguese, French and Northern European, Eastern European, Balkan, Caucasus and Jewish, Greek, Turkish, Middle Eastern and North African, Indian and South Asian, Chinese, Japanese, Korean and more, Southeast Asian and African.

- **Built to taste great.** Only real, time-tested dishes, written the way a chef teaches a home cook: real salt amounts, browning and blooming spices, acid and fresh herbs at the end, and doneness cues with times and safe temperatures. Authentic flavors, with milder options for kids in the tip and grocery-store substitutes for hard-to-find ingredients.
- **Helps families try new food.** Each dish is tagged *familiar* (488), *new* (692) or *adventurous* (329); new and adventurous ones carry a bridge line ("If you like chicken noodle soup, try this"). **252 are gourmet**: special-occasion dishes that are still doable at home.
- **Every meal.** 1,038 dinners, 617 lunches, 295 breakfasts, 415 snacks; 596 are vegetarian, dairy-based or vegan, 232 are fish, 681 have meat.
- **Safe for the whole table.** Each recipe lists what it contains (pork, shellfish, alcohol, tree nuts, peanuts, gluten, dairy, egg, soy, sesame, fish). A dish with anyone's allergen, or that breaks kosher (no pork or shellfish; no meat with dairy or fish) or halal (no pork or alcohol), is never suggested. Vegetarians and vegans at a meat or fish dinner get a swap line.
- **How picks work** (`Services/RecipeLibrary.swift`): filter for safety, then the meal and mood (loosened only if too few are left), score by what's in the kitchen, what expires first and what was typed in "Anything specific?", then choose for variety in cuisine and style. A daily shuffle keeps the same kitchen from always getting the same three.
- **With real AI,** Gemini or Claude gets the same quality rules plus 12 cookbook dishes that fit the kitchen as a starting point, so its answers stay grounded in real dishes and can still go anywhere.
- **Where the recipes come from.** All of them were written for this app, in original words. In the US a dish name and its list of ingredients aren't protected by copyright, but the written directions, headnotes and photos are, so never paste text or photos from cookbooks or recipe sites into the library. Licensed sources exist (Spoonacular, TheMealDB, USDA's MyPlate Kitchen) but each has its own terms and credit requirements. Have a lawyer look before launch.
- **Adding more.** Add recipes in the same JSON shape (one per line), then run `python3 tools/validate_recipes.py KitchenBrain/RecipeLibrary.json`. It catches missing fields, duplicate titles, missing allergy flags (soy sauce without "soy", butter without "dairy") and "vegetarian" dishes with meat stock or fish sauce.
- **Photos.** 104 dishes have a picture in the app, made with AI. Every other dish, and every kind of food in the kitchen, shows a real photo from Wikimedia Commons, loaded when it is first shown (`Services/WebPhotos.swift`). Only photos under CC0, public domain, CC BY or CC BY-SA are used. The recipe page and Settings → Photo credits name the photographer and licence, and `docs/photo-credits.csv` lists them all. A dish without a photo of its own shows a similar one and says so.

## Real AI

Settings → AI → pick **Gemini** or **Claude**, then paste a key. The key stays in the phone's Keychain and only goes to that company.

- **Gemini (free tier, for testing).** Get a key at aistudio.google.com. Models: **Flash** (default) or **Flash-Lite**, using Google's `gemini-flash-latest` / `gemini-flash-lite-latest` names so they stay current. Photo scans always try Flash-Lite first because it reads groceries about twice as fast, and the AI is asked to think only briefly. The free tier has daily limits, and Google may use what you send to improve its products, so it's for testing, not for customers.
- **Claude.** Create a key at console.anthropic.com. **Haiku 5.5** is the default (cheapest, about $0.002 per dinner-ideas request); Sonnet 5.5 and Opus 5.5 are the higher-quality options. With Sonnet or Opus, a declined request is retried on a fallback model in the same call.
- **Bundled keys for demo phones:** `KitchenBrain/KitchenBrain/DemoKey.txt` (Claude) or `GeminiDemoKey.txt` (Gemini). Both are git-ignored. Anyone with the app file could extract them, so use limited keys and never ship them publicly.
- Both providers get the same prompts and JSON schemas (`KitchenPrompts` in `Services/KitchenAI.swift`), so recipes and scans decode the same way. "More ideas" sends the titles already shown so nothing repeats, and the mood and cookbook fits ride along with every request.

## Testers

A build for testers has no key in it. The AI answers through the small server in [`server/`](server/README.md), and each tester types the code from their invite, then agrees to what is sent and to whom. Set the server's address in `Services/KitchenServer.swift`. While that is empty, the app works as described above and asks for no code. Demo keys are left out of every archive, so an upload to App Store Connect can't carry one.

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

Warm light gray background (`#F3F1EE`), white cards, near-black text (`#1C1B1A`) and one tomato-orange accent (`#DC4A22`). Dish names are set in the system serif (New York), everything else in SF Pro. Food photos lead every screen, with a floating white tab bar. Colors and shared components are in `Views/Shared/`. The four dish photos and the sample fridge photo are original images made for the app with Higgsfield, sized to stay sharp on every iPhone (dishes 2370 × 1600, fridge 1931 × 2560).

## Layout

```
KitchenBrain/
├── KitchenBrain.xcodeproj
├── docs/MONTHLY-PLAN.md          # subscriptions, server, credits, AI cost per plan
├── tools/validate_recipes.py     # checks the cookbook before it ships
└── KitchenBrain/                 # every file here is in the app automatically
    ├── KitchenBrainApp.swift     # app entry, data store
    ├── ContentView.swift         # four tabs + floating tab bar
    ├── Models/                   # kitchen items, groceries, recipes, household, plans and credits
    ├── RecipeLibrary.json        # the cookbook: 1,509 recipes
    ├── Services/                 # Gemini and Claude clients, shared prompts, the cookbook and how it picks, demo answers, key storage
    ├── Views/Tonight|Kitchen|PlanTab|Groceries|Settings|Plans|Shared
    └── Assets.xcassets           # icon, accent, dish photos, sample fridge
```

Launch arguments for demos and screenshots: `-sampleKitchen YES` loads the sample kitchen into an empty app; `-startTab tonight|kitchen|plan|groceries` opens on that tab.

## Next

- Server + StoreKit 2 subscriptions (see the monthly plan)
- Send the list straight to Instacart or Kroger (their partner APIs)
- Expiration reminders, receipt history, shared family list
