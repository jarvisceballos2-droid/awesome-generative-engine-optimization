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

    /// True once a recipe with this title is in Recipes, so the same idea can't be saved twice.
    private var alreadySaved: Bool {
        savedRecipes.contains { $0.title == draft.title }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                ingredients
                steps
                if !draft.tip.isEmpty {
                    tip
                }
            }
            .padding(20)
            .padding(.bottom, 20)
        }
        .background(Theme.paper)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if let saved {
                    Button {
                        saved.isFavorite.toggle()
                    } label: {
                        Label("Favorite", systemImage: saved.isFavorite ? "heart.fill" : "heart")
                    }
                    .tint(Theme.tomato)
                } else {
                    Button(alreadySaved ? "Saved" : "Save", action: save)
                        .fontWeight(.semibold)
                        .disabled(alreadySaved)
                }
            }
        }
        .sheet(item: $paywall) { reason in
            PlansView(reason: reason)
        }
        .toast($toast)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(draft.title)
                .font(Theme.display(30))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(draft.summary)
                .font(.body)
                .foregroundStyle(Theme.inkSecondary)
            HStack(spacing: 8) {
                MetaPill(symbol: "clock", text: "\(draft.minutes) min")
                MetaPill(symbol: "person.2", text: "Serves \(draft.servings)")
                MetaPill(symbol: "chart.bar", text: draft.difficulty.capitalized)
            }
        }
    }

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(title: "Ingredients", detail: "\(draft.ingredients.count)")
            VStack(spacing: 0) {
                ForEach(Array(draft.ingredients.enumerated()), id: \.offset) { index, ingredient in
                    HStack(spacing: 12) {
                        Image(systemName: ingredient.inPantry ? "checkmark.circle.fill" : "cart")
                            .font(.subheadline)
                            .foregroundStyle(ingredient.inPantry ? Theme.basil : Theme.tomato)
                            .frame(width: 22)
                        Text(ingredient.name)
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        Text(ingredient.amount)
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSecondary)
                    }
                    .padding(.vertical, 11)
                    if index < draft.ingredients.count - 1 {
                        Rectangle()
                            .fill(Theme.hairline)
                            .frame(height: 1)
                    }
                }
            }
            .surfaceCard(padding: 14)

            if !draft.missingIngredients.isEmpty {
                Button(action: addMissingToGroceries) {
                    Label("Add \(draft.missingIngredients.count) missing to your list", systemImage: "cart.badge.plus")
                }
                .buttonStyle(.secondary)
            }
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(title: "Method")
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(draft.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 14) {
                        Text("\(index + 1)")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Theme.basil)
                            .frame(width: 26, height: 26)
                            .background(Theme.basilSoft, in: Circle())
                        Text(step)
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .surfaceCard()
        }
    }

    private var tip: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "lightbulb")
                .foregroundStyle(Theme.basil)
            Text(draft.tip)
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.basilSoft, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
    }

    private func save() {
        if let limit = membership.plan.savedRecipeLimit, savedRecipes.count >= limit {
            paywall = .recipeLimit(limit)
            return
        }
        context.insert(Recipe(draft: draft))
        toast = "Saved to Recipes"
    }

    private func addMissingToGroceries() {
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

struct MetaPill: View {
    let symbol: String
    let text: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption.weight(.medium))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Theme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.hairline))
    }
}
