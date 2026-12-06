import SwiftUI
import SwiftData

/// Full recipe. Works for a fresh idea (`saved == nil`) and for a saved recipe.
struct RecipeDetailView: View {
    @Environment(\.modelContext) private var context
    @Query private var groceries: [GroceryItem]
    @Query private var savedRecipes: [Recipe]

    let draft: RecipeDraft
    let saved: Recipe?

    @State private var toast: String?
    @State private var paywall: PaywallReason?

    private var membership: Membership { .shared }

    /// The saved copy of this recipe, if there is one.
    private var savedCopy: Recipe? {
        saved ?? savedRecipes.first { $0.title == draft.title }
    }

    private var nextDays: [Date] {
        let today = Calendar.current.startOfDay(for: .now)
        return (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if !draft.adaptations.isEmpty {
                    tableNotes
                }
                ingredients
                method
                if !draft.tip.isEmpty {
                    tip
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Theme.bg)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if let copy = savedCopy {
                    Button {
                        copy.isFavorite.toggle()
                    } label: {
                        Label("Favorite", systemImage: copy.isFavorite ? "heart.fill" : "heart")
                    }
                    .tint(Theme.coral)
                } else {
                    Button("Save", action: save)
                        .fontWeight(.semibold)
                }
            }
        }
        .sheet(item: $paywall) { reason in
            PlansView(reason: reason)
        }
        .toast($toast)
    }

    // MARK: Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(draft.styleLabel) · \(draft.difficulty.capitalized)")
                .font(Brand.font(13, .semibold))
                .foregroundStyle(Theme.coral)
            Text(draft.title)
                .font(Brand.font(34, .heavy))
                .tracking(-1)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Text(draft.summary)
                .font(.system(size: 16))
                .foregroundStyle(Theme.textSecondary)

            HStack(spacing: 8) {
                StatTile(value: "\(draft.minutes)", label: "minutes", fill: Theme.butter, ink: Theme.onButter)
                StatTile(value: "\(draft.servings)", label: "plates", fill: Theme.herb, ink: Theme.onHerb)
                StatTile(value: "\(draft.onHandCount)/\(draft.ingredients.count)", label: "on hand", fill: Theme.sky, ink: Theme.onSky)
            }
            .padding(.top, 4)

            Menu {
                ForEach(nextDays, id: \.self) { day in
                    Button(day.formatted(.dateTime.weekday(.wide).month().day())) {
                        plan(for: day)
                    }
                }
            } label: {
                Label(plannedLabel, systemImage: "calendar")
                    .font(Brand.font(16, .semibold))
                    .foregroundStyle(Theme.text)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(Theme.surface, in: Capsule())
            }
        }
    }

    private var plannedLabel: String {
        if let date = savedCopy?.plannedFor {
            return "Planned for \(date.formatted(.dateTime.weekday(.wide)))"
        }
        return "Plan for a day this week"
    }

    private var tableNotes: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("For everyone at the table")
                .font(Brand.font(17, .heavy))
            ForEach(draft.adaptations, id: \.self) { line in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "person.fill")
                        .font(.system(size: 12))
                        .padding(.top, 3)
                    Text(line)
                        .font(.system(size: 15))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .foregroundStyle(Theme.onCoral)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.coral, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Ingredients", detail: draft.missingIngredients.isEmpty ? "All on hand" : "\(draft.missingIngredients.count) to buy")
            VStack(spacing: 0) {
                ForEach(Array(draft.ingredients.enumerated()), id: \.offset) { index, ingredient in
                    HStack(spacing: 12) {
                        Image(systemName: ingredient.inPantry ? "checkmark.circle.fill" : "cart.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(ingredient.inPantry ? Theme.herb : Theme.coral)
                            .frame(width: 22)
                        Text(ingredient.name)
                            .font(.system(size: 16))
                            .foregroundStyle(Theme.text)
                        Spacer()
                        Text(ingredient.amount)
                            .font(Brand.font(15, .semibold))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .padding(.vertical, 11)
                    if index < draft.ingredients.count - 1 {
                        Rectangle()
                            .fill(Theme.line)
                            .frame(height: 1)
                    }
                }
            }
            .surfaceCard(padding: 14)

            if !draft.missingIngredients.isEmpty {
                Button(action: addMissingToList) {
                    Label("Add \(draft.missingIngredients.count) to your list", systemImage: "cart.badge.plus")
                }
                .buttonStyle(.pill)
            }
        }
    }

    private var method: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Method", detail: "\(draft.steps.count) steps")
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(draft.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 14) {
                        Text("\(index + 1)")
                            .font(Brand.font(15, .heavy))
                            .foregroundStyle(Theme.onCoral)
                            .frame(width: 28, height: 28)
                            .background(Theme.coral, in: Circle())
                        Text(step)
                            .font(.system(size: 16))
                            .foregroundStyle(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .surfaceCard()
        }
    }

    private var tip: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "lightbulb.fill")
            Text(draft.tip)
                .font(.system(size: 15))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Theme.onHerb)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.herb, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    // MARK: Actions

    /// Saves the recipe if it isn't yet. Returns nil when the plan's limit blocks it.
    @discardableResult
    private func ensureSaved() -> Recipe? {
        if let copy = savedCopy {
            return copy
        }
        if !Membership.demoAllAccess, let limit = membership.effectivePlan.savedRecipeLimit, savedRecipes.count >= limit {
            paywall = .recipeLimit(limit)
            return nil
        }
        let recipe = Recipe(draft: draft)
        context.insert(recipe)
        return recipe
    }

    private func save() {
        if ensureSaved() != nil {
            toast = "Saved to Week"
        }
    }

    private func plan(for day: Date) {
        guard let recipe = ensureSaved() else { return }
        for other in savedRecipes where other !== recipe {
            if let date = other.plannedFor, Calendar.current.isDate(date, inSameDayAs: day) {
                other.plannedFor = nil
            }
        }
        recipe.plannedFor = day
        toast = "Planned for \(day.formatted(.dateTime.weekday(.wide)))"
    }

    private func addMissingToList() {
        let onList = Set(groceries.filter { !$0.isChecked }.map { $0.name.lowercased() })
        var added = 0
        for ingredient in draft.missingIngredients where !onList.contains(ingredient.name.lowercased()) {
            let note = ingredient.amount.isEmpty ? "For \(draft.title)" : "\(ingredient.amount) · for \(draft.title)"
            context.insert(GroceryItem(name: ingredient.name, category: ingredient.foodCategory, note: note))
            added += 1
        }
        toast = added == 0 ? "Already on your list" : "Added \(added) to your list"
    }
}

/// Big number tile ("45 minutes").
struct StatTile: View {
    let value: String
    let label: String
    let fill: Color
    let ink: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(Brand.font(26, .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .opacity(0.8)
        }
        .foregroundStyle(ink)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(fill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
