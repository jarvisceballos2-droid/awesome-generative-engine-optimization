import Foundation

/// Endless demo recipes: once the hand-written recipe book runs out, new dishes are put together from
/// a main (chicken, salmon, tofu…), a flavor (ginger-garlic, harissa…) and a format (tacos, stir-fry, soup…).
/// Hundreds of combinations, ranked by what's in the kitchen and what expires first.
enum DemoRecipeMaker {
    struct Main {
        /// Used in titles: "Harissa chickpea soup".
        let short: String
        /// Used in steps: "Season the chickpeas…".
        let noun: String
        let ingredient: DemoIngredient
        /// meat, fish, vegan, vegetarian or dairy.
        let style: String
        let cook: String
        let doneness: String
        var extraMinutes = 0
        let costPerServing: Double
        var breakfast = false
        var noSoup = false
        /// Formats this main doesn't work in.
        var notIn: Set<String> = []

        var isAnimal: Bool { style == "meat" || style == "fish" }
    }

    struct Flavor {
        let title: String
        let cuisine: Cuisine
        let ingredients: [DemoIngredient]
        let rub: String
        let finish: String
        let tip: String
        var dairy = false
    }

    enum Cuisine {
        case asian, mexican, mediterranean, smoky, curry
    }

    struct Format {
        let key: String
        let meals: Set<MealType>
        let cuisines: Set<Cuisine>
        let minutes: Int
        let ingredients: [DemoIngredient]
        let title: (_ flavor: String, _ main: String) -> String
        let summary: (_ flavor: String, _ main: String) -> String
        let steps: (_ main: Main, _ flavor: Flavor) -> [String]
        var breakfastOnly = false
    }

    // MARK: Building blocks

    static let mains: [Main] = [
        Main(short: "chicken", noun: "chicken", ingredient: DemoIngredient(name: "Chicken thighs", amount: "1½ lb", keyword: "chicken", category: .meat),
             style: "meat", cook: "Cook the chicken in a hot pan with a little oil, 6–8 minutes, until it reaches 165°F.",
             doneness: "until the chicken reaches 165°F", costPerServing: 3),
        Main(short: "beef", noun: "beef", ingredient: DemoIngredient(name: "Ground beef", amount: "1 lb", keyword: "beef", category: .meat),
             style: "meat", cook: "Brown the ground beef in a hot pan, breaking it up, 6–8 minutes.",
             doneness: "until the beef is browned and cooked through", costPerServing: 3.5, notIn: ["sheet-pan"]),
        Main(short: "turkey", noun: "turkey", ingredient: DemoIngredient(name: "Ground turkey", amount: "1 lb", keyword: "turkey", category: .meat),
             style: "meat", cook: "Brown the ground turkey in a hot pan, breaking it up, until cooked through, about 8 minutes.",
             doneness: "until the turkey is cooked through", costPerServing: 3, notIn: ["sheet-pan"]),
        Main(short: "salmon", noun: "salmon", ingredient: DemoIngredient(name: "Salmon fillets", amount: "1¼ lb", keyword: "salmon", category: .seafood),
             style: "fish", cook: "Sear the salmon skin-side down for 4 minutes, flip and cook 2–3 minutes more, until it flakes.",
             doneness: "until the salmon flakes easily", costPerServing: 5, noSoup: true),
        Main(short: "cod", noun: "cod", ingredient: DemoIngredient(name: "Cod fillets", amount: "1¼ lb", keyword: "cod", category: .seafood),
             style: "fish", cook: "Pan-sear the cod 3–4 minutes a side, until it flakes.",
             doneness: "until the cod flakes easily", costPerServing: 4.5),
        Main(short: "tofu", noun: "tofu", ingredient: DemoIngredient(name: "Extra-firm tofu", amount: "14 oz", keyword: "tofu", category: .produce),
             style: "vegan", cook: "Pat the tofu dry, cut it into cubes and pan-fry until golden on all sides, about 10 minutes.",
             doneness: "until the tofu is golden", costPerServing: 1.5, breakfast: true),
        Main(short: "chickpea", noun: "chickpeas", ingredient: DemoIngredient(name: "Chickpeas", amount: "2 cans", keyword: "chickpea", category: .pantry),
             style: "vegan", cook: "Drain the chickpeas, pat them dry and pan-fry until crisp, about 8 minutes.",
             doneness: "until the chickpeas are crisp at the edges", costPerServing: 1),
        Main(short: "black bean", noun: "black beans", ingredient: DemoIngredient(name: "Black beans", amount: "2 cans", keyword: "bean", category: .pantry),
             style: "vegan", cook: "Warm the drained black beans in a pan with a splash of water and lightly mash a few.",
             doneness: "until the beans are hot", costPerServing: 1, breakfast: true, notIn: ["sheet-pan"]),
        Main(short: "lentil", noun: "lentils", ingredient: DemoIngredient(name: "Green lentils", amount: "1 cup", keyword: "lentil", category: .pantry),
             style: "vegan", cook: "Simmer the lentils in salted water until tender, about 20 minutes, then drain.",
             doneness: "until the lentils are tender", extraMinutes: 15, costPerServing: 0.8, notIn: ["sheet-pan", "lettuce cups"]),
        Main(short: "egg", noun: "eggs", ingredient: DemoIngredient(name: "Eggs", amount: "8", keyword: "egg", category: .dairy),
             style: "vegetarian", cook: "Soft-scramble the eggs in a little oil over low heat, stirring gently.",
             doneness: "until the eggs are just set", costPerServing: 1, breakfast: true, noSoup: true),
        Main(short: "halloumi", noun: "halloumi", ingredient: DemoIngredient(name: "Halloumi", amount: "8 oz", keyword: "halloumi", category: .dairy),
             style: "dairy", cook: "Slice the halloumi and sear it in a dry pan until golden, about 2 minutes a side.",
             doneness: "until the halloumi is golden", costPerServing: 2.5, breakfast: true, noSoup: true),
        Main(short: "mushroom", noun: "mushrooms", ingredient: DemoIngredient(name: "Mushrooms", amount: "1 lb", keyword: "mushroom", category: .produce),
             style: "vegan", cook: "Sear the sliced mushrooms in a hot pan, without stirring at first, until browned, about 8 minutes.",
             doneness: "until the mushrooms are browned", costPerServing: 1.5, breakfast: true),
    ]

    private static func spice(_ name: String, _ amount: String, _ keyword: String) -> DemoIngredient {
        DemoIngredient(name: name, amount: amount, keyword: keyword, category: .spices)
    }

    private static func produce(_ name: String, _ amount: String, _ keyword: String) -> DemoIngredient {
        DemoIngredient(name: name, amount: amount, keyword: keyword, category: .produce)
    }

    static let flavors: [Flavor] = [
        Flavor(title: "Lemon-herb", cuisine: .mediterranean,
               ingredients: [produce("Lemon", "1", "lemon"), produce("Parsley", "1 bunch", "parsley"), produce("Garlic", "3 cloves", "garlic")],
               rub: "lemon zest, garlic and chopped parsley", finish: "a squeeze of lemon and more parsley",
               tip: "Zest the lemon before you juice it. The zest carries most of the flavor."),
        Flavor(title: "Smoky paprika", cuisine: .smoky,
               ingredients: [spice("Smoked paprika", "1 tbsp", "paprika"), produce("Garlic", "3 cloves", "garlic")],
               rub: "smoked paprika, garlic and a pinch of cumin", finish: "a drizzle of olive oil and chopped parsley",
               tip: "Bloom the paprika in warm oil for 30 seconds to wake it up, but don't let it burn."),
        Flavor(title: "Ginger-garlic", cuisine: .asian,
               ingredients: [produce("Fresh ginger", "1 inch", "ginger"), produce("Garlic", "4 cloves", "garlic"), spice("Soy sauce", "3 tbsp", "soy")],
               rub: "grated ginger, garlic and soy sauce", finish: "sliced scallions",
               tip: "Freeze fresh ginger and grate it straight from frozen. No peeling needed."),
        Flavor(title: "Honey-soy", cuisine: .asian,
               ingredients: [spice("Honey", "2 tbsp", "honey"), spice("Soy sauce", "3 tbsp", "soy")],
               rub: "honey, soy sauce and garlic", finish: "toasted sesame seeds",
               tip: "Add the honey-soy at the end. Honey burns fast over high heat."),
        Flavor(title: "Harissa", cuisine: .mediterranean,
               ingredients: [spice("Harissa paste", "2 tbsp", "harissa"), produce("Lemon", "1", "lemon")],
               rub: "harissa paste and lemon juice", finish: "chopped cilantro and a squeeze of lemon",
               tip: "No harissa? Mix chili flakes, cumin, garlic and a spoon of tomato paste."),
        Flavor(title: "Chipotle-lime", cuisine: .mexican,
               ingredients: [spice("Chipotle in adobo", "2 peppers", "chipotle"), produce("Limes", "2", "lime")],
               rub: "chopped chipotle, lime zest and cumin", finish: "lime juice and cilantro",
               tip: "Freeze leftover chipotles flat in a bag and snap off what you need."),
        Flavor(title: "Coconut curry", cuisine: .curry,
               ingredients: [spice("Curry powder", "2 tbsp", "curry"), DemoIngredient(name: "Coconut milk", amount: "1 can", keyword: "coconut", category: .pantry)],
               rub: "curry powder and garlic", finish: "a splash of coconut milk and chopped cilantro",
               tip: "Fry the curry powder in oil for a minute before adding liquid for a deeper flavor."),
        Flavor(title: "Pesto", cuisine: .mediterranean,
               ingredients: [DemoIngredient(name: "Basil pesto", amount: "½ cup", keyword: "pesto", category: .dairy)],
               rub: "a few spoonfuls of basil pesto", finish: "extra pesto and a squeeze of lemon",
               tip: "Loosen pesto with a spoon of hot water so it coats instead of clumping.", dairy: true),
        Flavor(title: "Za'atar", cuisine: .mediterranean,
               ingredients: [spice("Za'atar", "2 tbsp", "za'atar"), produce("Lemon", "1", "lemon")],
               rub: "za'atar, lemon zest and olive oil", finish: "a squeeze of lemon",
               tip: "No za'atar? Mix dried thyme, toasted sesame seeds and lemon zest."),
        Flavor(title: "Miso-sesame", cuisine: .asian,
               ingredients: [spice("White miso", "2 tbsp", "miso"), spice("Sesame oil", "1 tbsp", "sesame")],
               rub: "miso, sesame oil and a little honey", finish: "sesame seeds and scallions",
               tip: "Whisk miso with a little warm water first so it blends in smoothly."),
        Flavor(title: "Garlic-parmesan", cuisine: .mediterranean,
               ingredients: [DemoIngredient(name: "Parmesan", amount: "½ cup grated", keyword: "parmesan", category: .dairy), produce("Garlic", "4 cloves", "garlic")],
               rub: "garlic, black pepper and grated parmesan", finish: "more parmesan and black pepper",
               tip: "Grate parmesan finely so it melts instead of clumping.", dairy: true),
        Flavor(title: "Sweet chili", cuisine: .asian,
               ingredients: [spice("Sweet chili sauce", "⅓ cup", "chili sauce"), produce("Lime", "1", "lime")],
               rub: "sweet chili sauce and lime zest", finish: "lime juice and cilantro",
               tip: "Thin sweet chili sauce with lime juice for a quick dressing."),
        Flavor(title: "Greek oregano", cuisine: .mediterranean,
               ingredients: [spice("Dried oregano", "2 tsp", "oregano"), produce("Lemon", "1", "lemon"), DemoIngredient(name: "Olives", amount: "½ cup", keyword: "olive", category: .pantry)],
               rub: "oregano, garlic and lemon", finish: "olives and a squeeze of lemon",
               tip: "Rub dried oregano between your palms to release its oils."),
        Flavor(title: "Cajun", cuisine: .smoky,
               ingredients: [spice("Cajun seasoning", "1 tbsp", "cajun"), produce("Bell pepper", "1", "pepper")],
               rub: "Cajun seasoning", finish: "sliced scallions and a squeeze of lemon",
               tip: "Taste your Cajun blend first. Some are very salty, so salt the dish after."),
    ]

    static let formats: [Format] = [
        Format(key: "rice bowls", meals: [.lunch, .dinner], cuisines: [.asian, .mexican, .mediterranean, .smoky, .curry], minutes: 30,
               ingredients: [DemoIngredient(name: "Rice", amount: "1½ cups", keyword: "rice", category: .pantry), produce("Cucumber", "1", "cucumber"), produce("Carrots", "2", "carrot")],
               title: { "\($0) \($1) rice bowls" },
               summary: { "Warm rice bowls with \($0.lowercased()) \($1), crunchy cucumber and carrots. Easy to set out so everyone builds their own." },
               steps: { main, flavor in [
                   "Cook the rice.",
                   "Season the \(main.noun) with salt and \(flavor.rub).",
                   main.cook,
                   "Slice the cucumber and shred the carrots.",
                   "Fill bowls with rice, top with the \(main.noun) and vegetables, and finish with \(flavor.finish).",
               ] }),
        Format(key: "stir-fry", meals: [.dinner], cuisines: [.asian, .curry, .smoky], minutes: 25,
               ingredients: [DemoIngredient(name: "Rice", amount: "1½ cups", keyword: "rice", category: .pantry), produce("Broccoli", "1 head", "broccoli"), produce("Bell pepper", "1", "pepper")],
               title: { "\($0) \($1) stir-fry" },
               summary: { "A quick \($0.lowercased()) stir-fry with \($1), broccoli and peppers over rice. Faster than takeout." },
               steps: { main, flavor in [
                   "Cook the rice.",
                   "Season the \(main.noun) with \(flavor.rub).",
                   main.cook + " Move it to a plate.",
                   "Stir-fry the broccoli and pepper in the same pan for 4–5 minutes, until crisp-tender.",
                   "Return the \(main.noun), toss everything together and serve over rice with \(flavor.finish).",
               ] }),
        Format(key: "tacos", meals: [.lunch, .dinner], cuisines: [.mexican, .smoky, .asian, .mediterranean], minutes: 25,
               ingredients: [DemoIngredient(name: "Tortillas", amount: "8", keyword: "tortilla", category: .bakery), produce("Red cabbage", "¼ head", "cabbage"), produce("Avocado", "1", "avocado")],
               title: { "\($0) \($1) tacos" },
               summary: { "Warm tortillas filled with \($0.lowercased()) \($1), crunchy cabbage and avocado." },
               steps: { main, flavor in [
                   "Season the \(main.noun) with salt and \(flavor.rub).",
                   main.cook,
                   "Thinly slice the cabbage and toss it with a pinch of salt and a squeeze of citrus.",
                   "Warm the tortillas in a dry pan or over a gas flame.",
                   "Fill the tortillas with the \(main.noun), cabbage and sliced avocado, then finish with \(flavor.finish).",
               ] }),
        Format(key: "pasta", meals: [.dinner], cuisines: [.mediterranean, .smoky], minutes: 25,
               ingredients: [DemoIngredient(name: "Pasta", amount: "1 lb", keyword: "pasta", category: .pantry), produce("Spinach", "4 oz", "spinach"), produce("Cherry tomatoes", "1 pint", "tomato")],
               title: { "\($0) \($1) pasta" },
               summary: { "Weeknight pasta with \($0.lowercased()) \($1), blistered tomatoes and spinach." },
               steps: { main, flavor in [
                   "Boil the pasta in well-salted water. Save a cup of the water before draining.",
                   "Season the \(main.noun) with \(flavor.rub).",
                   main.cook,
                   "Add the tomatoes to the pan until they burst, then stir in the spinach until it wilts.",
                   "Toss in the pasta with a splash of pasta water and finish with \(flavor.finish).",
               ] }),
        Format(key: "soup", meals: [.lunch, .dinner], cuisines: [.asian, .mexican, .mediterranean, .smoky, .curry], minutes: 35,
               ingredients: [DemoIngredient(name: "Broth", amount: "6 cups", keyword: "broth", category: .pantry), produce("Onion", "1", "onion"), produce("Carrots", "2", "carrot"), produce("Celery", "2 stalks", "celery")],
               title: { "\($0) \($1) soup" },
               summary: { "A cozy pot of \($0.lowercased()) soup with \($1) and vegetables. Even better the next day." },
               steps: { main, flavor in [
                   main.cook + " Move it to a plate.",
                   "Soften the chopped onion, carrots and celery in the same pot with a little oil, about 8 minutes.",
                   "Stir in \(flavor.rub) and cook for 1 minute.",
                   "Add the broth, return the \(main.noun) and simmer 10 minutes.",
                   "Season with salt and finish each bowl with \(flavor.finish).",
               ] }),
        Format(key: "salad", meals: [.lunch], cuisines: [.asian, .mexican, .mediterranean, .smoky], minutes: 20,
               ingredients: [produce("Mixed greens", "6 oz", "green"), produce("Cucumber", "1", "cucumber"), produce("Cherry tomatoes", "1 pint", "tomato")],
               title: { "\($0) \($1) salad" },
               summary: { "A big, filling salad topped with warm \($0.lowercased()) \($1)." },
               steps: { main, flavor in [
                   "Season the \(main.noun) with salt and \(flavor.rub).",
                   main.cook,
                   "Toss the greens, sliced cucumber and halved tomatoes with olive oil, lemon and salt.",
                   "Top with the warm \(main.noun) and finish with \(flavor.finish).",
               ] }),
        Format(key: "wraps", meals: [.lunch], cuisines: [.asian, .mexican, .mediterranean, .smoky, .curry], minutes: 20,
               ingredients: [DemoIngredient(name: "Large tortillas or pitas", amount: "4", keyword: "pita", category: .bakery), produce("Romaine lettuce", "1 head", "lettuce"), produce("Tomatoes", "2", "tomato")],
               title: { "\($0) \($1) wraps" },
               summary: { "Hand-held \($0.lowercased()) \($1) wraps with crisp lettuce and tomato. Good warm or packed for later." },
               steps: { main, flavor in [
                   "Season the \(main.noun) with salt and \(flavor.rub).",
                   main.cook,
                   "Shred the lettuce and slice the tomatoes.",
                   "Warm the wraps, fill them with the \(main.noun) and vegetables, and finish with \(flavor.finish).",
               ] }),
        Format(key: "skillet", meals: [.dinner], cuisines: [.mexican, .mediterranean, .smoky, .curry], minutes: 30,
               ingredients: [produce("Potatoes", "1½ lb", "potato"), produce("Kale", "1 bunch", "kale"), produce("Onion", "1", "onion")],
               title: { "\($0) \($1) skillet with potatoes & greens" },
               summary: { "One pan of crispy potatoes, greens and \($0.lowercased()) \($1). Few dishes to wash." },
               steps: { main, flavor in [
                   "Cut the potatoes into small cubes and cook them in oil over medium-high heat, covered, for 10 minutes.",
                   "Uncover, add the sliced onion and cook until the potatoes are crisp, 8–10 minutes more.",
                   "Season the \(main.noun) with \(flavor.rub). " + main.cook,
                   "Stir in the chopped kale until it wilts.",
                   "Bring it all together in the pan and finish with \(flavor.finish).",
               ] }),
        Format(key: "grain bowls", meals: [.lunch, .dinner], cuisines: [.mediterranean, .smoky, .mexican], minutes: 30,
               ingredients: [DemoIngredient(name: "Quinoa", amount: "1 cup", keyword: "quinoa", category: .pantry), produce("Cucumber", "1", "cucumber"), produce("Cherry tomatoes", "1 pint", "tomato")],
               title: { "\($0) \($1) grain bowls" },
               summary: { "Fluffy quinoa bowls with \($0.lowercased()) \($1), cucumber and tomatoes." },
               steps: { main, flavor in [
                   "Rinse the quinoa and simmer it in 2 cups of salted water for 15 minutes.",
                   "Season the \(main.noun) with salt and \(flavor.rub).",
                   main.cook,
                   "Chop the cucumber and halve the tomatoes.",
                   "Spoon quinoa into bowls, top with the \(main.noun) and vegetables, and finish with \(flavor.finish).",
               ] }),
        Format(key: "sheet-pan", meals: [.dinner], cuisines: [.asian, .mexican, .mediterranean, .smoky, .curry], minutes: 40,
               ingredients: [produce("Baby potatoes", "1½ lb", "potato"), produce("Broccoli", "1 head", "broccoli"), produce("Red onion", "1", "onion")],
               title: { "Sheet-pan \($0.lowercased()) \($1) & vegetables" },
               summary: { "Everything roasts together on one pan: \($0.lowercased()) \($1), crisp potatoes and charred broccoli." },
               steps: { main, flavor in [
                   "Heat the oven to 425°F.",
                   "Halve the potatoes, cut the broccoli into florets and the onion into wedges. Toss with oil and salt and roast 15 minutes.",
                   "Toss the \(main.noun) with oil, salt and \(flavor.rub).",
                   "Add the \(main.noun) to the pan and roast 15–20 minutes more, \(main.doneness).",
                   "Finish with \(flavor.finish).",
               ] }),
        Format(key: "breakfast tacos", meals: [.breakfast], cuisines: [.mexican, .smoky, .mediterranean], minutes: 15,
               ingredients: [DemoIngredient(name: "Small tortillas", amount: "8", keyword: "tortilla", category: .bakery), produce("Avocado", "1", "avocado"), produce("Tomato", "1", "tomato")],
               title: { "\($0) \($1) breakfast tacos" },
               summary: { "Warm breakfast tacos with \($0.lowercased()) \($1), avocado and fresh tomato." },
               steps: { main, flavor in [
                   "Season the \(main.noun) with salt and \(flavor.rub).",
                   main.cook,
                   "Warm the tortillas in a dry pan.",
                   "Fill with the \(main.noun), sliced avocado and diced tomato, then finish with \(flavor.finish).",
               ] }, breakfastOnly: true),
        Format(key: "hash", meals: [.breakfast, .dinner], cuisines: [.mexican, .smoky, .mediterranean], minutes: 30,
               ingredients: [produce("Potatoes", "1½ lb", "potato"), produce("Bell pepper", "1", "pepper"), produce("Onion", "1", "onion")],
               title: { "\($0) \($1) hash" },
               summary: { "Crispy potato hash with peppers, onions and \($0.lowercased()) \($1). Breakfast or dinner." },
               steps: { main, flavor in [
                   "Cut the potatoes into small cubes and cook in oil over medium-high heat, covered, for 10 minutes.",
                   "Add the chopped pepper and onion and cook uncovered until everything is crisp, about 10 minutes.",
                   "Season the \(main.noun) with \(flavor.rub). " + main.cook,
                   "Fold it into the potatoes and finish with \(flavor.finish).",
               ] }),
        Format(key: "toast", meals: [.breakfast, .snack], cuisines: [.mediterranean, .smoky, .mexican, .asian], minutes: 15,
               ingredients: [DemoIngredient(name: "Sourdough bread", amount: "4 slices", keyword: "bread", category: .bakery), produce("Cherry tomatoes", "1 cup", "tomato")],
               title: { "\($0) \($1) toast" },
               summary: { "Thick toast piled with \($0.lowercased()) \($1) and juicy tomatoes." },
               steps: { main, flavor in [
                   "Toast the bread until deeply golden.",
                   "Season the \(main.noun) with salt and \(flavor.rub).",
                   main.cook,
                   "Pile onto the toast with halved tomatoes and finish with \(flavor.finish).",
               ] }, breakfastOnly: true),
        Format(key: "lettuce cups", meals: [.snack, .lunch], cuisines: [.asian, .mexican, .smoky], minutes: 15,
               ingredients: [produce("Butter lettuce", "1 head", "lettuce"), produce("Carrots", "2", "carrot"), produce("Cucumber", "1", "cucumber")],
               title: { "\($0) \($1) lettuce cups" },
               summary: { "Light, crunchy lettuce cups filled with \($0.lowercased()) \($1). Great for sharing." },
               steps: { main, flavor in [
                   "Season the \(main.noun) with salt and \(flavor.rub).",
                   main.cook,
                   "Separate the lettuce leaves and cut the carrots and cucumber into thin sticks.",
                   "Spoon the \(main.noun) into the leaves, add the vegetables and finish with \(flavor.finish).",
               ] }),
    ]

    private static let oil = DemoIngredient(name: "Olive oil", amount: "3 tbsp", keyword: "oil", category: .pantry, staple: true)

    // MARK: Making recipes

    /// `count` new recipes whose titles aren't in `avoid`, best matches for the kitchen first.
    static func recipes(
        count: Int,
        avoid: Set<String>,
        recent: [String],
        have: [String],
        expiring: [String],
        request: RecipeRequest,
        household: Household
    ) -> [DemoRecipeTemplate] {
        func inKitchen(_ keyword: String, _ names: [String]) -> Bool {
            names.contains { $0.contains(keyword) }
        }

        // Breakfast and snacks use their own formats when there are any; otherwise everything is fair game.
        let mealFormats = formats.filter { $0.meals.contains(request.mealType) }
        let usable = mealFormats.isEmpty ? formats.filter { !$0.breakfastOnly } : mealFormats

        var candidates: [(template: DemoRecipeTemplate, main: String, format: String, flavor: String, score: Int)] = []
        for format in usable {
            for main in mains {
                if request.mealType == .breakfast && !main.breakfast { continue }
                if format.key == "soup" && main.noSoup { continue }
                if main.notIn.contains(format.key) { continue }
                if main.short == "egg" && !["breakfast tacos", "hash", "toast", "skillet"].contains(format.key) { continue }
                for flavor in flavors where format.cuisines.contains(flavor.cuisine) {
                    let mixes = main.style == "meat" && flavor.dairy
                    if household.rules.kosher && mixes { continue }
                    let template = make(main: main, flavor: flavor, format: format, mixesMeatAndDairy: mixes)
                    guard !avoid.contains(template.title.lowercased()) else { continue }

                    var score = 0
                    if inKitchen(main.ingredient.keyword, have) { score += 6 }
                    if request.prioritizeExpiring && inKitchen(main.ingredient.keyword, expiring) { score += 10 }
                    for ingredient in format.ingredients + flavor.ingredients {
                        if inKitchen(ingredient.keyword, have) { score += 1 }
                        if request.prioritizeExpiring && inKitchen(ingredient.keyword, expiring) { score += 3 }
                    }
                    // A little day-to-day variety, stable within a day.
                    score += jitter(template.title)
                    candidates.append((template: template, main: main.short, format: format.key, flavor: flavor.title, score: score))
                }
            }
        }

        // Count what the last few ideas used, so the next ones aren't the same main, format or flavor again.
        var mainUse: [String: Int] = [:]
        var formatUse: [String: Int] = [:]
        var flavorUse: [String: Int] = [:]
        for title in recent.suffix(8).map({ $0.lowercased() }) {
            for main in mains where title.contains(main.short) { mainUse[main.short, default: 0] += 1 }
            for format in formats where title.contains(format.key) { formatUse[format.key, default: 0] += 1 }
            for flavor in flavors where title.contains(flavor.title.lowercased()) { flavorUse[flavor.title, default: 0] += 1 }
        }

        var picked: [DemoRecipeTemplate] = []
        while picked.count < count, !candidates.isEmpty {
            var bestIndex = 0
            var bestScore = Int.min
            for (index, candidate) in candidates.enumerated() {
                let score = candidate.score
                    - 7 * mainUse[candidate.main, default: 0]
                    - 5 * formatUse[candidate.format, default: 0]
                    - 4 * flavorUse[candidate.flavor, default: 0]
                if score > bestScore {
                    bestScore = score
                    bestIndex = index
                }
            }
            let best = candidates.remove(at: bestIndex)
            picked.append(best.template)
            mainUse[best.main, default: 0] += 1
            formatUse[best.format, default: 0] += 1
            flavorUse[best.flavor, default: 0] += 1
        }
        return picked
    }

    private static func make(main: Main, flavor: Flavor, format: Format, mixesMeatAndDairy: Bool) -> DemoRecipeTemplate {
        let style: String
        if main.isAnimal || main.style == "dairy" {
            style = main.style
        } else if flavor.dairy || main.style == "vegetarian" {
            style = "vegetarian"
        } else {
            style = "vegan"
        }

        // One line per ingredient, even when the format and flavor both call for, say, lemon.
        var seen = Set<String>()
        let ingredients = ([main.ingredient] + format.ingredients + flavor.ingredients + [oil]).filter { ingredient in
            seen.insert(ingredient.name.lowercased()).inserted
        }

        let swap: String
        if main.isAnimal {
            swap = "make theirs with crispy chickpeas and the same \(flavor.title.lowercased()) seasoning"
        } else if flavor.dairy {
            swap = "skip the \(flavor.title.lowercased()) and use olive oil, lemon and herbs instead"
        } else {
            swap = "use olive oil instead of any butter, and leave off the cheese"
        }

        return DemoRecipeTemplate(
            title: format.title(flavor.title, main.short),
            summary: format.summary(flavor.title, main.noun),
            minutes: format.minutes + main.extraMinutes,
            difficulty: format.minutes + main.extraMinutes > 35 ? "medium" : "easy",
            style: style,
            meals: format.meals,
            mixesMeatAndDairy: mixesMeatAndDairy,
            ingredients: ingredients,
            steps: format.steps(main, flavor),
            tip: flavor.tip,
            swap: swap,
            costPerServing: main.costPerServing + 1
        )
    }

    private static func jitter(_ title: String) -> Int {
        let day = Calendar.current.ordinality(of: .day, in: .year, for: .now) ?? 0
        let seed = title.unicodeScalars.reduce(day &* 31) { ($0 &* 33) &+ Int($1.value) }
        return abs(seed % 4)
    }
}
