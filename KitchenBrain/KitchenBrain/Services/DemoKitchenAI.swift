import Foundation

/// Free stand-in for the AI, used when no API key is set. Answers are built from a small recipe book,
/// ranked by what's in the kitchen and what expires first, and adapted to the household.
struct DemoKitchenAI: KitchenAIService {
    var isDemo: Bool { true }

    func suggestRecipes(inventory: String, household: Household, request: RecipeRequest) async throws -> [RecipeDraft] {
        try await Task.sleep(for: .seconds(1.4))
        let have = request.pantryNames.map { $0.lowercased() }
        let expiring = request.expiringNames.map { $0.lowercased() }

        func appears(_ keyword: String, in names: [String]) -> Bool {
            names.contains { $0.contains(keyword) }
        }

        let allowed = DemoRecipeBook.templates.filter { template in
            !(household.rules.kosher && template.mixesMeatAndDairy)
        }

        let ranked = allowed.map { template -> (template: DemoRecipeTemplate, score: Int) in
            var score = template.meals.contains(request.mealType) ? 10 : 0
            for ingredient in template.ingredients where appears(ingredient.keyword, in: have) {
                score += 2
            }
            if request.prioritizeExpiring {
                for ingredient in template.ingredients where appears(ingredient.keyword, in: expiring) {
                    score += 4
                }
            }
            return (template: template, score: score)
        }
        .sorted { $0.score > $1.score }

        // Hand-written recipes for this meal come first. After that, new dishes are put together without end.
        let avoid = Set(request.avoidTitles.map { $0.lowercased() })
        let fresh = ranked.map { $0.template }.filter { !avoid.contains($0.title.lowercased()) }
        var picks = Array(fresh.filter { $0.meals.contains(request.mealType) }.prefix(request.count))
        if picks.count < request.count {
            let taken = avoid.union(picks.map { $0.title.lowercased() })
            picks += DemoRecipeMaker.recipes(
                count: request.count - picks.count,
                avoid: taken,
                recent: request.avoidTitles + picks.map(\.title),
                have: have,
                expiring: expiring,
                request: request,
                household: household
            )
        }
        if picks.count < request.count {
            let chosen = Set(picks.map { $0.title.lowercased() })
            picks += fresh.filter { !chosen.contains($0.title.lowercased()) }.prefix(request.count - picks.count)
        }

        return picks.map { template in
            template.draft(have: have, expiringNames: request.expiringNames, household: household)
        }
    }

    func scanGroceries(jpeg: Data?) async throws -> ScanResult {
        try await Task.sleep(for: .seconds(1.6))
        // Matches the sample fridge photo shown during a demo scan.
        return ScanResult(
            items: [
                ScannedItem(name: "Salmon fillets", quantity: 2, unit: "", category: "seafood", location: "fridge", shelfLifeDays: 1),
                ScannedItem(name: "Red bell peppers", quantity: 4, unit: "", category: "produce", location: "fridge", shelfLifeDays: 5),
                ScannedItem(name: "Cucumbers", quantity: 2, unit: "", category: "produce", location: "fridge", shelfLifeDays: 6),
                ScannedItem(name: "Strawberries", quantity: 1, unit: "lb", category: "produce", location: "fridge", shelfLifeDays: 3),
                ScannedItem(name: "Milk", quantity: 1, unit: "gallon", category: "dairy", location: "fridge", shelfLifeDays: 7),
                ScannedItem(name: "Eggs", quantity: 12, unit: "", category: "dairy", location: "fridge", shelfLifeDays: 21),
                ScannedItem(name: "Orange juice", quantity: 1, unit: "carton", category: "beverages", location: "fridge", shelfLifeDays: 7),
                ScannedItem(name: "Kale", quantity: 1, unit: "bunch", category: "produce", location: "fridge", shelfLifeDays: 5),
                ScannedItem(name: "Romaine lettuce", quantity: 1, unit: "head", category: "produce", location: "fridge", shelfLifeDays: 6),
                ScannedItem(name: "Lemon curd", quantity: 1, unit: "jar", category: "pantry", location: "fridge", shelfLifeDays: 14),
                ScannedItem(name: "Pickles", quantity: 1, unit: "jar", category: "pantry", location: "fridge", shelfLifeDays: 0),
                ScannedItem(name: "Strawberry jam", quantity: 1, unit: "jar", category: "pantry", location: "fridge", shelfLifeDays: 0),
            ],
            summary: "Sample fridge photo. Add a free Gemini key in Settings → AI to scan your own."
        )
    }

    func chat(history: [ChatMessage], inventory: String, household: Household) async throws -> String {
        try await Task.sleep(for: .seconds(0.9))
        let question = history.last(where: { $0.role == .user })?.text.lowercased() ?? ""

        if question.contains("rice") && (question.contains("keep") || question.contains("last")) {
            return "Cooked rice keeps 3–4 days in a sealed container in the fridge. Cool it fast, refrigerate within an hour or two, and reheat until steaming hot."
        }
        if question.contains("buttermilk") {
            return "Stir 1 tablespoon of lemon juice or white vinegar into 1 cup of milk and let it sit 5 minutes. Plain yogurt thinned with a splash of milk works too."
        }
        if question.contains("20 minutes") || question.contains("quick") || question.contains("fast") {
            return "Quick picks from your kitchen:\n• Veggie fried rice, 20 min\n• Lemony pasta with peas, 20 min\n• Black bean and pepper tacos, 25 min"
        }
        if question.contains("plan") || question.contains("dinners") || question.contains("week") {
            return "Three dinners from what you have:\n1. Za'atar chicken and crushed potatoes (uses the chicken first)\n2. Black bean and pepper tacos\n3. Spinach and cheddar frittata\nTap Plan tonight for the full recipes, sized for \(household.headcountLabel)."
        }
        return "This is a demo answer, so it can't read your question yet. Add a free Gemini key in Settings → AI and Kitchen Brain will answer anything about cooking with what's in your fridge."
    }
}

struct DemoIngredient {
    let name: String
    let amount: String
    /// Lowercase word matched against kitchen item names.
    let keyword: String
    let category: FoodCategory
    var staple = false
}

struct DemoRecipeTemplate {
    let title: String
    let summary: String
    let minutes: Int
    let difficulty: String
    let style: String
    let meals: Set<MealType>
    var mixesMeatAndDairy = false
    let ingredients: [DemoIngredient]
    let steps: [String]
    let tip: String
    /// What to make instead for someone who can't eat the main dish.
    let swap: String
    var costPerServing: Double = 3

    func draft(have: [String], expiringNames: [String], household: Household) -> RecipeDraft {
        let recipeIngredients = ingredients.map { ingredient in
            RecipeIngredient(
                name: ingredient.name,
                amount: ingredient.amount,
                inPantry: ingredient.staple || have.contains { $0.contains(ingredient.keyword) },
                category: ingredient.category.rawValue
            )
        }
        let usesExpiring = expiringNames.filter { name in
            ingredients.contains { name.lowercased().contains($0.keyword) }
        }
        return RecipeDraft(
            title: title,
            summary: summary,
            minutes: minutes,
            servings: household.headcount,
            difficulty: difficulty,
            style: style,
            usesExpiring: usesExpiring,
            ingredients: recipeIngredients,
            steps: steps,
            tip: tip,
            adaptations: adaptations(for: household),
            estimatedCost: costPerServing * Double(household.headcount)
        )
    }

    private func adaptations(for household: Household) -> [String] {
        let hasDairy = ingredients.contains { $0.category == .dairy }
        var lines: [String] = []
        for member in household.members {
            switch member.diet {
            case .vegan:
                if ["meat", "fish"].contains(style) || hasDairy {
                    lines.append("\(member.name) (vegan): \(swap)")
                }
            case .vegetarian:
                if ["meat", "fish"].contains(style) {
                    lines.append("\(member.name) (vegetarian): \(swap)")
                }
            case .pescatarian:
                if style == "meat" {
                    lines.append("\(member.name) (pescatarian): \(swap)")
                }
            case .dairyFree:
                if ingredients.contains(where: { $0.category == .dairy && $0.keyword != "egg" }) {
                    lines.append("\(member.name) (dairy-free): leave off the cheese and dairy")
                }
            case .glutenFree:
                if ingredients.contains(where: { ["pasta", "bread", "flour", "granola"].contains($0.keyword) }) {
                    lines.append("\(member.name) (gluten-free): use a gluten-free version")
                }
            case .anything:
                break
            }

            let allergy = member.allergies.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !allergy.isEmpty {
                let flagged = ingredients.filter { allergy.contains($0.keyword) || $0.name.lowercased().contains(allergy) }
                if flagged.isEmpty {
                    lines.append("\(member.name): no \(allergy) in this dish")
                } else {
                    lines.append("\(member.name): leave out the \(flagged.map { $0.name.lowercased() }.joined(separator: ", ")) (allergy)")
                }
            }
        }
        return lines
    }
}

/// The demo recipe book. Real answers come from Gemini or Claude once a key is added.
enum DemoRecipeBook {
    static let templates: [DemoRecipeTemplate] = [
        DemoRecipeTemplate(
            title: "Za'atar chicken & crushed potatoes",
            summary: "Crispy sheet-pan chicken with lemon and za'atar, and smashed potatoes that soak up the juices.",
            minutes: 45, difficulty: "medium", style: "meat", meals: [.dinner],
            ingredients: [
                DemoIngredient(name: "Chicken thighs", amount: "2 lb", keyword: "chicken", category: .meat),
                DemoIngredient(name: "Potatoes", amount: "2 lb", keyword: "potato", category: .produce),
                DemoIngredient(name: "Lemons", amount: "2", keyword: "lemon", category: .produce),
                DemoIngredient(name: "Garlic", amount: "4 cloves", keyword: "garlic", category: .produce),
                DemoIngredient(name: "Za'atar", amount: "3 tbsp", keyword: "za'atar", category: .spices),
                DemoIngredient(name: "Olive oil", amount: "3 tbsp", keyword: "oil", category: .pantry, staple: true),
            ],
            steps: [
                "Heat the oven to 425°F.",
                "Boil the potatoes until just tender, about 15 minutes, then drain.",
                "Toss the chicken with za'atar, lemon zest, garlic, olive oil and salt.",
                "Spread chicken and potatoes on a sheet pan and crush each potato with the bottom of a glass.",
                "Roast 25–30 minutes, until the chicken is golden and reaches 165°F.",
                "Squeeze lemon over everything and serve.",
            ],
            tip: "No za'atar? Mix dried thyme, toasted sesame seeds and lemon zest.",
            swap: "roast a tray of chickpeas with the same za'atar and lemon",
            costPerServing: 3.40
        ),
        DemoRecipeTemplate(
            title: "Spinach & chickpea stew",
            summary: "A cozy tomato and chickpea stew that wilts in a whole bag of spinach. Great over rice.",
            minutes: 30, difficulty: "easy", style: "pareve", meals: [.dinner, .lunch],
            ingredients: [
                DemoIngredient(name: "Chickpeas", amount: "2 cans", keyword: "chickpea", category: .pantry),
                DemoIngredient(name: "Baby spinach", amount: "1 bag", keyword: "spinach", category: .produce),
                DemoIngredient(name: "Crushed tomatoes", amount: "28 oz", keyword: "tomato", category: .pantry),
                DemoIngredient(name: "Yellow onion", amount: "1", keyword: "onion", category: .produce),
                DemoIngredient(name: "Garlic", amount: "3 cloves", keyword: "garlic", category: .produce),
                DemoIngredient(name: "Cumin", amount: "1 tsp", keyword: "cumin", category: .spices),
                DemoIngredient(name: "Jasmine rice", amount: "2 cups", keyword: "rice", category: .pantry),
            ],
            steps: [
                "Start the rice.",
                "Soften the onion in olive oil, about 6 minutes, then add garlic and cumin.",
                "Add the tomatoes and drained chickpeas and simmer 15 minutes.",
                "Stir in the spinach until it wilts, then season with salt and a squeeze of lemon.",
                "Serve over the rice.",
            ],
            tip: "Mash a few chickpeas against the pot to thicken the stew.",
            swap: "it's already plant-based",
            costPerServing: 1.80
        ),
        DemoRecipeTemplate(
            title: "Beef & broccoli",
            summary: "Takeout-style beef and broccoli in a glossy garlic ginger sauce, over rice.",
            minutes: 25, difficulty: "easy", style: "meat", meals: [.dinner],
            ingredients: [
                DemoIngredient(name: "Flank steak", amount: "1½ lb", keyword: "beef", category: .meat),
                DemoIngredient(name: "Broccoli", amount: "2 heads", keyword: "broccoli", category: .produce),
                DemoIngredient(name: "Garlic", amount: "3 cloves", keyword: "garlic", category: .produce),
                DemoIngredient(name: "Ginger", amount: "1 inch", keyword: "ginger", category: .produce),
                DemoIngredient(name: "Soy sauce", amount: "¼ cup", keyword: "soy sauce", category: .spices),
                DemoIngredient(name: "Jasmine rice", amount: "2 cups", keyword: "rice", category: .pantry),
            ],
            steps: [
                "Start the rice.",
                "Slice the steak thinly against the grain.",
                "Sear the beef in a very hot pan in batches, then set aside.",
                "Stir-fry the broccoli 3 minutes with a splash of water.",
                "Add garlic, ginger and soy sauce, return the beef and toss until glossy.",
            ],
            tip: "Freeze the steak for 15 minutes first; it slices much thinner.",
            swap: "tofu and broccoli in the same sauce",
            costPerServing: 3.90
        ),
        DemoRecipeTemplate(
            title: "Mediterranean grain bowls",
            summary: "Rice bowls with crunchy cucumber, carrots, chickpeas and a lemony yogurt sauce.",
            minutes: 20, difficulty: "easy", style: "vegetarian", meals: [.lunch, .dinner],
            ingredients: [
                DemoIngredient(name: "Jasmine rice", amount: "2 cups", keyword: "rice", category: .pantry),
                DemoIngredient(name: "Cucumber", amount: "1", keyword: "cucumber", category: .produce),
                DemoIngredient(name: "Carrots", amount: "2", keyword: "carrot", category: .produce),
                DemoIngredient(name: "Chickpeas", amount: "1 can", keyword: "chickpea", category: .pantry),
                DemoIngredient(name: "Greek yogurt", amount: "1 cup", keyword: "yogurt", category: .dairy),
                DemoIngredient(name: "Lemon", amount: "1", keyword: "lemon", category: .produce),
            ],
            steps: [
                "Cook the rice and let it cool a little.",
                "Dice the cucumber and grate the carrots.",
                "Roast or pan-crisp the chickpeas with salt and cumin.",
                "Stir lemon juice and salt into the yogurt.",
                "Build bowls and spoon the sauce on top.",
            ],
            tip: "Warm rice with cold, crunchy vegetables is the whole point. Don't skip the lemon.",
            swap: "tahini sauce instead of the yogurt",
            costPerServing: 2.60
        ),
        DemoRecipeTemplate(
            title: "Lemon garlic chicken with spinach rice",
            summary: "Golden chicken in a quick lemon garlic pan sauce over rice with wilted spinach.",
            minutes: 35, difficulty: "easy", style: "meat", meals: [.dinner, .lunch],
            ingredients: [
                DemoIngredient(name: "Chicken thighs", amount: "1½ lb", keyword: "chicken", category: .meat),
                DemoIngredient(name: "Jasmine rice", amount: "2 cups", keyword: "rice", category: .pantry),
                DemoIngredient(name: "Baby spinach", amount: "1 bag", keyword: "spinach", category: .produce),
                DemoIngredient(name: "Lemon", amount: "1", keyword: "lemon", category: .produce),
                DemoIngredient(name: "Garlic", amount: "3 cloves", keyword: "garlic", category: .produce),
                DemoIngredient(name: "Olive oil", amount: "2 tbsp", keyword: "oil", category: .pantry, staple: true),
            ],
            steps: [
                "Start the rice.",
                "Season the chicken and sear it 5–6 minutes per side until cooked through.",
                "Add garlic and lemon juice to the pan and scrape up the browned bits.",
                "Stir the spinach into the hot rice until it wilts.",
                "Slice the chicken over the rice and spoon the pan sauce on top.",
            ],
            tip: "Rest the chicken 5 minutes before slicing so it stays juicy.",
            swap: "the same lemon garlic sauce over chickpeas or tofu"
        ),
        DemoRecipeTemplate(
            title: "Black bean & pepper tacos",
            summary: "Smoky black beans with charred peppers and onions in warm corn tortillas.",
            minutes: 25, difficulty: "easy", style: "vegetarian", meals: [.dinner, .lunch],
            ingredients: [
                DemoIngredient(name: "Corn tortillas", amount: "12", keyword: "tortilla", category: .bakery),
                DemoIngredient(name: "Black beans", amount: "2 cans", keyword: "bean", category: .pantry),
                DemoIngredient(name: "Bell peppers", amount: "2", keyword: "pepper", category: .produce),
                DemoIngredient(name: "Yellow onion", amount: "1", keyword: "onion", category: .produce),
                DemoIngredient(name: "Cheddar cheese", amount: "1 cup", keyword: "cheddar", category: .dairy),
                DemoIngredient(name: "Lime", amount: "1", keyword: "lime", category: .produce),
                DemoIngredient(name: "Cumin", amount: "1 tsp", keyword: "cumin", category: .spices),
            ],
            steps: [
                "Slice the peppers and onion and cook in a hot pan until charred at the edges.",
                "Add the drained beans, cumin and a splash of water; mash a few beans to thicken.",
                "Warm the tortillas in a dry pan.",
                "Fill with beans and peppers, top with cheese and a squeeze of lime.",
            ],
            tip: "Char the tortillas right over a gas flame for a few seconds for more flavor.",
            swap: "skip the cheese and add avocado"
        ),
        DemoRecipeTemplate(
            title: "Spinach & cheddar frittata",
            summary: "A fluffy oven frittata that uses up spinach and eggs. Good hot or cold.",
            minutes: 25, difficulty: "easy", style: "vegetarian", meals: [.breakfast, .lunch, .dinner],
            ingredients: [
                DemoIngredient(name: "Eggs", amount: "8", keyword: "egg", category: .dairy),
                DemoIngredient(name: "Baby spinach", amount: "3 cups", keyword: "spinach", category: .produce),
                DemoIngredient(name: "Cheddar cheese", amount: "1 cup", keyword: "cheddar", category: .dairy),
                DemoIngredient(name: "Yellow onion", amount: "1", keyword: "onion", category: .produce),
                DemoIngredient(name: "Milk", amount: "¼ cup", keyword: "milk", category: .dairy),
            ],
            steps: [
                "Heat the oven to 375°F.",
                "Soften the onion in an oven-safe pan, then add the spinach until it wilts.",
                "Whisk the eggs with milk, salt and pepper and pour over the vegetables.",
                "Scatter the cheese on top and bake 15 minutes until just set.",
            ],
            tip: "Take it out while the center still jiggles a little; it finishes cooking as it rests.",
            swap: "a tofu scramble with the same spinach and onion"
        ),
        DemoRecipeTemplate(
            title: "Lemony pasta with peas",
            summary: "Bright, fast pasta with sweet peas, garlic and lemon. Dinner in 20 minutes.",
            minutes: 20, difficulty: "easy", style: "vegetarian", meals: [.dinner, .lunch],
            ingredients: [
                DemoIngredient(name: "Pasta", amount: "1 lb", keyword: "pasta", category: .pantry),
                DemoIngredient(name: "Frozen peas", amount: "2 cups", keyword: "peas", category: .frozen),
                DemoIngredient(name: "Lemon", amount: "1", keyword: "lemon", category: .produce),
                DemoIngredient(name: "Garlic", amount: "2 cloves", keyword: "garlic", category: .produce),
                DemoIngredient(name: "Parmesan", amount: "½ cup", keyword: "parmesan", category: .dairy),
                DemoIngredient(name: "Olive oil", amount: "3 tbsp", keyword: "oil", category: .pantry, staple: true),
            ],
            steps: [
                "Boil the pasta; add the peas for the last 2 minutes.",
                "Warm sliced garlic in olive oil over low heat.",
                "Drain, saving a cup of pasta water.",
                "Toss pasta and peas with the garlic oil, lemon zest and juice, parmesan and a splash of pasta water.",
            ],
            tip: "The starchy pasta water makes the sauce cling. Add it a little at a time.",
            swap: "skip the parmesan and finish with toasted breadcrumbs"
        ),
        DemoRecipeTemplate(
            title: "Veggie fried rice",
            summary: "Leftover-friendly fried rice with egg, peas and peppers.",
            minutes: 20, difficulty: "easy", style: "vegetarian", meals: [.dinner, .lunch],
            ingredients: [
                DemoIngredient(name: "Cooked jasmine rice", amount: "4 cups", keyword: "rice", category: .pantry),
                DemoIngredient(name: "Eggs", amount: "3", keyword: "egg", category: .dairy),
                DemoIngredient(name: "Frozen peas", amount: "1 cup", keyword: "peas", category: .frozen),
                DemoIngredient(name: "Bell pepper", amount: "1", keyword: "pepper", category: .produce),
                DemoIngredient(name: "Yellow onion", amount: "1", keyword: "onion", category: .produce),
                DemoIngredient(name: "Soy sauce", amount: "3 tbsp", keyword: "soy sauce", category: .spices),
            ],
            steps: [
                "Get a large pan very hot with a little oil.",
                "Stir-fry the onion and pepper 3 minutes.",
                "Push them aside, scramble the eggs, then add the rice and peas.",
                "Season with soy sauce and keep tossing until the rice crisps in spots.",
            ],
            tip: "Day-old rice fries best; fresh rice gets mushy.",
            swap: "leave out the egg and add extra peas and pepper"
        ),
        DemoRecipeTemplate(
            title: "Shakshuka",
            summary: "Eggs gently poached in a spiced pepper and tomato sauce. Bring bread.",
            minutes: 30, difficulty: "easy", style: "vegetarian", meals: [.breakfast, .dinner],
            ingredients: [
                DemoIngredient(name: "Eggs", amount: "6", keyword: "egg", category: .dairy),
                DemoIngredient(name: "Crushed tomatoes", amount: "28 oz", keyword: "tomato", category: .pantry),
                DemoIngredient(name: "Bell peppers", amount: "2", keyword: "pepper", category: .produce),
                DemoIngredient(name: "Yellow onion", amount: "1", keyword: "onion", category: .produce),
                DemoIngredient(name: "Garlic", amount: "3 cloves", keyword: "garlic", category: .produce),
                DemoIngredient(name: "Cumin", amount: "1 tsp", keyword: "cumin", category: .spices),
            ],
            steps: [
                "Soften onion and peppers in olive oil, about 8 minutes.",
                "Add garlic and cumin, then the tomatoes; simmer 10 minutes.",
                "Make wells and crack in the eggs.",
                "Cover and cook 5–7 minutes until the whites set.",
            ],
            tip: "Turn the heat down once the eggs go in so the yolks stay runny.",
            swap: "simmer chickpeas in the sauce instead of eggs"
        ),
        DemoRecipeTemplate(
            title: "Yogurt, banana & granola bowls",
            summary: "Creamy yogurt with sliced banana, crunchy granola and a drizzle of honey.",
            minutes: 5, difficulty: "easy", style: "vegetarian", meals: [.breakfast, .snack],
            ingredients: [
                DemoIngredient(name: "Greek yogurt", amount: "2 cups", keyword: "yogurt", category: .dairy),
                DemoIngredient(name: "Bananas", amount: "2", keyword: "banana", category: .produce),
                DemoIngredient(name: "Granola", amount: "1 cup", keyword: "granola", category: .snacks),
                DemoIngredient(name: "Honey", amount: "2 tbsp", keyword: "honey", category: .pantry),
            ],
            steps: [
                "Spoon yogurt into bowls.",
                "Top with sliced banana and granola.",
                "Drizzle with honey.",
            ],
            tip: "Add the granola right before eating so it stays crunchy.",
            swap: "coconut yogurt with the same toppings"
        ),
        DemoRecipeTemplate(
            title: "Chicken & cheddar quesadillas",
            summary: "Crispy quesadillas stuffed with chicken, peppers and melty cheddar.",
            minutes: 20, difficulty: "easy", style: "meat", meals: [.lunch, .dinner],
            mixesMeatAndDairy: true,
            ingredients: [
                DemoIngredient(name: "Corn tortillas", amount: "8", keyword: "tortilla", category: .bakery),
                DemoIngredient(name: "Chicken thighs", amount: "1 lb", keyword: "chicken", category: .meat),
                DemoIngredient(name: "Cheddar cheese", amount: "1½ cups", keyword: "cheddar", category: .dairy),
                DemoIngredient(name: "Bell pepper", amount: "1", keyword: "pepper", category: .produce),
                DemoIngredient(name: "Yellow onion", amount: "1", keyword: "onion", category: .produce),
            ],
            steps: [
                "Cook and shred the chicken, or use leftovers.",
                "Soften the pepper and onion in a pan.",
                "Fill tortillas with chicken, vegetables and cheese.",
                "Toast in a dry pan 2–3 minutes per side until crisp and melted.",
            ],
            tip: "Press down with a spatula so the cheese glues everything together.",
            swap: "black beans instead of chicken"
        ),
        DemoRecipeTemplate(
            title: "Veggie plate with lemon yogurt dip",
            summary: "Crunchy vegetables with a garlicky lemon yogurt dip.",
            minutes: 10, difficulty: "easy", style: "vegetarian", meals: [.snack, .lunch],
            ingredients: [
                DemoIngredient(name: "Greek yogurt", amount: "1 cup", keyword: "yogurt", category: .dairy),
                DemoIngredient(name: "Lemon", amount: "1", keyword: "lemon", category: .produce),
                DemoIngredient(name: "Garlic", amount: "1 clove", keyword: "garlic", category: .produce),
                DemoIngredient(name: "Bell peppers", amount: "2", keyword: "pepper", category: .produce),
                DemoIngredient(name: "Cucumber", amount: "1", keyword: "cucumber", category: .produce),
            ],
            steps: [
                "Stir yogurt with grated garlic, lemon zest, a squeeze of juice and salt.",
                "Slice the vegetables into sticks.",
                "Serve the dip with the vegetables.",
            ],
            tip: "Make the dip 15 minutes ahead so the garlic mellows.",
            swap: "hummus instead of the yogurt dip"
        ),
    ]
}
