// ShotData.swift
// Kitchen Brain, direction "Pilot": sample data for screenshot shots (wave-2 plan, "Screenshot shots"). Package V0b.
// DEBUG only. A shot uses it like this:
//
//     ShotData.useSampleHousehold()
//     return AnyView(SomeScreen(dishes: ShotData.dishes(3)).modelContainer(ShotData.container()))
//
// Everything is made once per launch and then reused, so a view body may call these as often as it likes: the same
// container, and the same drafts (the same ids) for the same positions.

#if DEBUG
import Foundation
import SwiftData

enum ShotData {
    /// An in-memory store with the app's model types (StoreOpener.schema), filled by SampleData.load(into:replaceHousehold: false).
    @MainActor static func container() -> ModelContainer {
        if let made = ShotDataCache.container { return made }
        let schema = StoreOpener.schema
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let made: ModelContainer
        do {
            made = try ModelContainer(for: schema, configurations: configuration)
        } catch {
            fatalError("ShotData: the in-memory store could not be opened: \(error)")
        }
        SampleData.load(into: made.mainContext, replaceHousehold: false)
        ShotDataCache.container = made
        return made
    }

    /// Saves Household.sample (Elena, Rosa, Mateo, Lucy, Dad) with Household.save and marks setup completed.
    @MainActor static func useSampleHousehold() {
        Household.save(Household.sample)
        Household.markSetupCompleted()
    }

    /// `count` real cookbook dishes as RecipeDraft, via RecipeLibrary.recipe(titled:) and LibraryRecipe.draft(have:expiringNames:household:) against the sample kitchen and household: first the dishes the mockups show when the cookbook has them, then the first dishes that fit the sample table. Blocking on the cookbook is fine in DEBUG.
    /// The order: Spinach & chickpea stew, Beef & broccoli, Bandeja paisa (the 06 poll, in its order), Mediterranean
    /// grain bowls, Kaddo bourani (05's rail), Shakshuka (05c's hero); then cookbook dinners, in cookbook order, that
    /// everyone at the sample table can eat unchanged.
    @MainActor static func dishes(_ count: Int) -> [RecipeDraft] {
        guard count > 0 else { return [] }
        if ShotDataCache.dishes.count < count {
            // The list is the same sequence for any count, so the drafts already handed out keep their ids.
            let longer = makeDishes(count)
            ShotDataCache.dishes += longer.dropFirst(ShotDataCache.dishes.count)
        }
        return Array(ShotDataCache.dishes.prefix(count))
    }

    // MARK: - Private

    /// The mockups' dishes that the cookbook has ("Salmon with crispy rice" and "Sesame noodles" are not in it).
    private static let mockupTitles = [
        "Spinach & chickpea stew",
        "Beef & broccoli",
        "Bandeja paisa (Colombian feast platter)",
        "Mediterranean grain bowls",
        "Kaddo bourani (sweet pumpkin with garlic yogurt)",
        "Shakshuka",
    ]

    @MainActor private static func makeDishes(_ count: Int) -> [RecipeDraft] {
        let kitchen = sampleKitchen()
        let household = Household.sample
        var drafts: [RecipeDraft] = []
        var seen = Set<String>()

        for title in mockupTitles {
            if drafts.count >= count { break }
            guard let recipe = RecipeLibrary.recipe(titled: title), seen.insert(recipe.title.lowercased()).inserted else { continue }
            drafts.append(recipe.draft(have: kitchen.have, expiringNames: kitchen.expiring, household: household))
        }

        if drafts.count < count {
            let table = TableScreen(household)
            for recipe in RecipeLibrary.all {
                if drafts.count >= count { break }
                guard recipe.meals.contains("dinner"), !seen.contains(recipe.title.lowercased()),
                      table.fit(recipe.facts).everyoneCanEat else { continue }
                seen.insert(recipe.title.lowercased())
                drafts.append(recipe.draft(have: kitchen.have, expiringNames: kitchen.expiring, household: household))
            }
        }
        return drafts
    }

    /// The sample kitchen's names (sorted, so matching is the same every launch) and its items with 0 to 3 days left,
    /// soonest first (PlanInputs.expiringNames: never past its date).
    @MainActor private static func sampleKitchen() -> (have: [String], expiring: [String]) {
        let descriptor = FetchDescriptor<PantryItem>(sortBy: [SortDescriptor(\PantryItem.name)])
        let items = (try? container().mainContext.fetch(descriptor)) ?? []
        let have = items.map(\.name)
        let expiring = items
            .compactMap { item -> (name: String, days: Int)? in
                guard let days = item.daysUntilExpiry, (0...3).contains(days) else { return nil }
                return (item.name, days)
            }
            .sorted { $0.days != $1.days ? $0.days < $1.days : $0.name < $1.name }
            .map { $0.name }
        return (have, expiring)
    }
}

/// What ShotData has made this launch.
@MainActor private enum ShotDataCache {
    static var container: ModelContainer?
    static var dishes: [RecipeDraft] = []
}
#endif
