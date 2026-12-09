// ShotsV3.swift
// Kitchen Brain, direction "Pilot": package V3's screenshot shots (wave-2 plan, "Screenshot shots"; screens spec 14.2).
// DEBUG only. ShotHarness.view(for:) asks `shotV3` for each name; it draws these five and returns nil for others.
//
//     "recipe"     08-recipe: Spinach & chickpea stew, a cookbook dish with its photo, marked against the sample
//                  kitchen plus the stew's bread, spices and vinegar, so only the garlic is missing (the recipe
//                  refreshes its marks from ShotData's in-memory kitchen); "cooking" and "cooked" use the same kitchen
//     "cooking"    08b-cooking: cooking mode on its Ingredients page (page 0), no timer running
//     "cooked"     08c-cooked: the "We cooked this" sheet over cooking mode
//     "plan"       12-plan: this week with four dinners planned (the stew today and beef & broccoli tomorrow, both
//                  with photos; shakshuka in 3 days and bandeja paisa in 5, as tiles), and the grain bowls and
//                  kaddo bourani in the Saved rail, with the tab bar
//     "groceries"  13-groceries: the sample list (olive oil, bananas, coffee) plus chicken thighs and Greek yogurt to
//                  buy and three lemons in the cart; Kale and Milk running low; with the tab bar
//
// Each calls ShotData.useSampleHousehold() first and shows its screen on ShotData.container(). The dish is
// ShotData.dishes(1)'s first (the stew), drafted against the sample kitchen. No network, AI, permission prompt or
// sound: nothing is planned, ticked, put away or timed through the screens, so no haptic and no celebration either.
// The week and the list are written once per launch into the in-memory store. The sheet in "cooked" is presented
// 0.3 s after cooking mode appears, by the same `.sheet` presentation cooking mode uses, so it has settled well
// inside the harness's 3.5 s; the plan's tiles and photos load off the main thread in the same time.

#if DEBUG
import Foundation
import SwiftData
import SwiftUI

extension ShotHarness {
    @MainActor static func shotV3(_ name: String) -> AnyView? {
        switch name {
        case "recipe":
            ShotData.useSampleHousehold()
            v3StockedKitchen()
            guard let dish = ShotData.dishes(1).first else { return nil }
            return AnyView(
                RecipeDetailView(draft: dish, saved: nil)
                    .modelContainer(ShotData.container())
            )
        case "cooking":
            ShotData.useSampleHousehold()
            v3StockedKitchen()
            guard let dish = ShotData.dishes(1).first else { return nil }
            return AnyView(
                CookingModeView(dish: dish)
                    .modelContainer(ShotData.container())
            )
        case "cooked":
            ShotData.useSampleHousehold()
            v3StockedKitchen()
            guard let dish = ShotData.dishes(1).first else { return nil }
            return AnyView(
                V3CookedShot(dish: dish)
                    .modelContainer(ShotData.container())
            )
        case "plan":
            ShotData.useSampleHousehold()
            v3PlanWeek()
            return AnyView(
                V3TabShot(tab: .plan) { PlanView() }
                    .modelContainer(ShotData.container())
            )
        case "groceries":
            ShotData.useSampleHousehold()
            v3Groceries()
            return AnyView(
                V3TabShot(tab: .groceries) { GroceriesView() }
                    .modelContainer(ShotData.container())
            )
        default:
            return nil
        }
    }

    /// The stew's bread, spices and vinegar in the kitchen next to the sample kitchen's chickpeas and kale, so its
    /// facts read as 05's do: three thumbs, "+4", the garlic in the dashed slot, "7 of 8 in your kitchen" and "Add
    /// garlic to list". Written once per launch, before the dish is drafted, so cooking mode's marks agree. None of
    /// them is fresh food, so "Used up" (08c) still lists only the kale.
    @MainActor private static func v3StockedKitchen() {
        guard !V3ShotCache.stocked else { return }
        V3ShotCache.stocked = true
        let context = ShotData.container().mainContext
        let shelf: [(name: String, category: FoodCategory)] = [
            (name: "Crusty bread", category: .bakery),
            (name: "Smoked paprika", category: .spices),
            (name: "Ground cumin", category: .spices),
            (name: "Red pepper flakes", category: .spices),
            (name: "Sherry vinegar", category: .pantry),
        ]
        for item in shelf {
            context.insert(PantryItem(name: item.name, category: item.category))
        }
        try? context.save()
    }

    /// The stew today, beef & broccoli tomorrow (also saved, so it stays out of the rail), shakshuka in 3 days and
    /// bandeja paisa in 5; the grain bowls and kaddo bourani saved and not planned. Written once per launch.
    @MainActor private static func v3PlanWeek() {
        guard !V3ShotCache.planned else { return }
        V3ShotCache.planned = true
        // ShotData's order: 0 stew, 1 beef & broccoli, 2 bandeja paisa, 3 grain bowls, 4 kaddo bourani, 5 shakshuka.
        let dishes = ShotData.dishes(6)
        let context = ShotData.container().mainContext
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let week: [(index: Int, day: Int?, saved: Bool)] = [
            (index: 0, day: 0, saved: false),
            (index: 1, day: 1, saved: true),
            (index: 5, day: 3, saved: false),
            (index: 2, day: 5, saved: false),
            (index: 3, day: nil, saved: true),
            (index: 4, day: nil, saved: true),
        ]
        for entry in week where dishes.indices.contains(entry.index) {
            let recipe = Recipe(draft: dishes[entry.index])
            recipe.isFavorite = entry.saved
            recipe.plannedFor = entry.day.flatMap { calendar.date(byAdding: .day, value: $0, to: today) }
            context.insert(recipe)
        }
        try? context.save()
    }

    /// Chicken thighs (2 lb) and Greek yogurt to buy and three lemons in the cart, next to the sample list's olive
    /// oil, bananas and coffee. Written once per launch.
    @MainActor private static func v3Groceries() {
        guard !V3ShotCache.listed else { return }
        V3ShotCache.listed = true
        let context = ShotData.container().mainContext
        let lemons = GroceryItem(name: "Lemons", quantity: 3, category: .produce)
        lemons.isChecked = true
        context.insert(GroceryItem(name: "Chicken thighs", quantity: 2, unit: "lb", category: .meat))
        context.insert(GroceryItem(name: "Greek yogurt", category: .dairy))
        context.insert(lemons)
        try? context.save()
    }
}

/// Cooking mode with "We cooked this" (8.3) presented over it as a `.sheet`, as cooking mode's own button does.
private struct V3CookedShot: View {
    let dish: RecipeDraft
    @State private var showsSheet = false

    var body: some View {
        CookingModeView(dish: dish)
            .sheet(isPresented: $showsSheet) {
                CookedSheet(dish: dish) { _ in }
            }
            .task { await presentSoon() }
    }

    /// Presents the sheet once cooking mode is on screen.
    private func presentSoon() async {
        try? await Task.sleep(for: .milliseconds(300))
        showsSheet = true
    }
}

/// A tab's screen in the root's frame: the router in the environment and, unless the router hides it, the tab bar
/// in the bottom inset, as ContentView holds them (screens.md 1.4).
private struct V3TabShot<Screen: View>: View {
    private let screen: Screen
    @State private var tab: AppTab
    @State private var router = PilotRouter()

    init(tab: AppTab, @ViewBuilder screen: () -> Screen) {
        self.screen = screen()
        _tab = State(initialValue: tab)
    }

    var body: some View {
        screen
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !router.hidesTabBar {
                    PilotTabBar(selection: $tab)
                }
            }
            .environment(router)
            .pilotRoot()
    }
}

/// What this launch has written into ShotData's store.
@MainActor private enum V3ShotCache {
    static var planned = false
    static var listed = false
    static var stocked = false
}
#endif
