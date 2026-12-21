// RotationStaples.swift
// Kitchen Brain, "Sous" round: the everyday dinners a family makes on repeat ("What's on repeat at your house?",
// RotationSetupView). Plain staples, not restaurant dishes. Each one names the cookbook recipes it stands for, so the
// plan and Sous can lean on them, and the bundled photo shown on its tile.
//
//     RotationStaples.all                       // in the order the setup shows them
//     RotationStaples.staple(id: "tacos")
//     household.rules.rotationStaples           // the picked ones (Household.swift)
//
// `cookbookTitles` are exact RecipeLibrary.json titles; `photo` is a DishPhotoTable asset name (nil: the dish tile).

import Foundation

struct RotationStaple: Identifiable, Hashable, Sendable {
    /// Stable id saved in `HouseRules.rotation`. Never rename one: saved households keep the old id.
    let id: String
    /// What the tile says: "Taco night".
    let label: String
    /// Optional decoration for text-only places (chat chips). The setup tiles use the photo.
    let emoji: String?
    /// Bundled photo asset, or nil.
    let photo: String?
    /// Exact cookbook titles this staple stands for; the first one picks the tile art when there is no photo.
    let cookbookTitles: [String]
    /// How the AI hears it: "tacos".
    let promptName: String
}

enum RotationStaples {
    static let all: [RotationStaple] = [
        RotationStaple(id: "tacos", label: "Taco night", emoji: "🌮", photo: "dish-black-bean-pepper-tacos",
                       cookbookTitles: ["Black bean & pepper tacos", "Crispy beef tacos", "Baja fish tacos"],
                       promptName: "tacos"),
        RotationStaple(id: "spaghetti", label: "Spaghetti night", emoji: "🍝", photo: "dish-baked-ziti",
                       cookbookTitles: ["Spaghetti and meatballs", "Baked ziti", "Lemony pasta with peas"],
                       promptName: "spaghetti and pasta"),
        RotationStaple(id: "grilled-chicken", label: "Grilled chicken", emoji: "🍗",
                       photo: "dish-lemon-garlic-chicken-with-spinach-rice",
                       cookbookTitles: ["Lemon garlic chicken with spinach rice"],
                       promptName: "grilled chicken"),
        RotationStaple(id: "stir-fry", label: "Stir-fry", emoji: "🥦", photo: "dish-beef-broccoli",
                       cookbookTitles: ["Beef & broccoli", "Tomato and egg stir-fry"],
                       promptName: "stir-fry"),
        RotationStaple(id: "burgers", label: "Burgers", emoji: "🍔", photo: "dish-smash-burgers",
                       cookbookTitles: ["Smash burgers", "Black bean burgers"],
                       promptName: "burgers"),
        RotationStaple(id: "pizza", label: "Pizza night", emoji: "🍕", photo: "dish-pizza-margherita",
                       cookbookTitles: ["Pizza Margherita"],
                       promptName: "pizza night"),
        RotationStaple(id: "mac-cheese", label: "Mac & cheese", emoji: "🧀",
                       photo: "dish-southern-baked-macaroni-and-cheese",
                       cookbookTitles: ["Southern baked macaroni and cheese"],
                       promptName: "mac and cheese"),
        RotationStaple(id: "chili", label: "Chili", emoji: "🌶️", photo: "dish-texas-chili-con-carne",
                       cookbookTitles: ["Texas chili con carne"],
                       promptName: "chili"),
        RotationStaple(id: "sheet-pan-chicken", label: "Sheet-pan chicken", emoji: "🍗", photo: "dish-zaatar-chicken",
                       cookbookTitles: ["Za'atar chicken & crushed potatoes"],
                       promptName: "sheet-pan chicken"),
        RotationStaple(id: "breakfast-dinner", label: "Breakfast for dinner", emoji: "🥞",
                       photo: "dish-buttermilk-pancakes",
                       cookbookTitles: ["Buttermilk pancakes"],
                       promptName: "breakfast for dinner"),
        RotationStaple(id: "quesadillas", label: "Quesadillas", emoji: "🧀",
                       photo: "dish-chicken-cheddar-quesadillas",
                       cookbookTitles: ["Chicken & cheddar quesadillas"],
                       promptName: "quesadillas"),
        RotationStaple(id: "rice-bowls", label: "Rice bowls", emoji: "🍚", photo: "dish-grain-bowl",
                       cookbookTitles: ["Mediterranean grain bowls", "Oyakodon (chicken and egg rice bowl)"],
                       promptName: "rice bowls"),
        RotationStaple(id: "soup-grilled-cheese", label: "Soup & grilled cheese", emoji: "🥣",
                       photo: "dish-french-onion-soup",
                       cookbookTitles: ["Grilled cheese and tomato soup", "French onion soup"],
                       promptName: "soup and grilled cheese"),
        RotationStaple(id: "fried-rice", label: "Fried rice", emoji: "🍳", photo: "dish-veggie-fried-rice",
                       cookbookTitles: ["Veggie fried rice"],
                       promptName: "fried rice"),
        RotationStaple(id: "teriyaki", label: "Teriyaki chicken", emoji: "🍱", photo: "dish-chicken-teriyaki",
                       cookbookTitles: ["Chicken teriyaki"],
                       promptName: "teriyaki chicken"),
        RotationStaple(id: "salmon", label: "Salmon night", emoji: "🐟", photo: "dish-maple-glazed-salmon",
                       cookbookTitles: ["Maple-glazed salmon"],
                       promptName: "salmon"),
        RotationStaple(id: "chicken-parm", label: "Chicken parm", emoji: "🍗", photo: "dish-chicken-parmesan",
                       cookbookTitles: ["Chicken parmesan"],
                       promptName: "chicken parm"),
        RotationStaple(id: "fried-chicken", label: "Fried chicken", emoji: "🍗",
                       photo: "dish-buttermilk-fried-chicken",
                       cookbookTitles: ["Buttermilk fried chicken"],
                       promptName: "fried chicken"),
    ]

    private static let byID: [String: RotationStaple] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static func staple(id: String) -> RotationStaple? { byID[id] }

    /// Every cookbook title behind the given ids, in order, without repeats.
    static func cookbookTitles(for ids: [String]) -> [String] {
        var seen = Set<String>()
        var titles: [String] = []
        for id in ids {
            for title in staple(id: id)?.cookbookTitles ?? [] where seen.insert(title.lowercased()).inserted {
                titles.append(title)
            }
        }
        return titles
    }
}
