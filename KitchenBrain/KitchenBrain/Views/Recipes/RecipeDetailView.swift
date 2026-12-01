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

    /// True once a recipe with this title is in Recipes, so the same idea can't be saved twice.
    private var alreadySaved: Bool {
        savedRecipes.contains { $0.title == draft.title }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text(draft.summary)
                    HStack(spacing: 14) {
                        Label("\(draft.minutes) min", systemImage: "clock")
                        Label("Serves \(draft.servings)", systemImage: "person.2")
                        Label(draft.difficulty.capitalized, systemImage: "chart.bar")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            Section("Ingredients") {
                ForEach(Array(draft.ingredients.enumerated()), id: \.offset) { _, ingredient in
                    HStack(spacing: 10) {
                        Image(systemName: ingredient.inPantry ? "checkmark.circle.fill" : "cart.circle")
                            .foregroundStyle(ingredient.inPantry ? Color.green : Color.orange)
                        Text(ingredient.name)
                        Spacer()
                        Text(ingredient.amount)
                            .foregroundStyle(.secondary)
                    }
                }
                if !draft.missingIngredients.isEmpty {
                    Button(action: addMissingToGroceries) {
                        Label("Add \(draft.missingIngredients.count) missing to grocery list", systemImage: "cart.badge.plus")
                    }
                }
            }

            Section("Steps") {
                ForEach(Array(draft.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.headline)
                            .foregroundStyle(.tint)
                            .frame(width: 22)
                        Text(step)
                    }
                    .padding(.vertical, 2)
                }
            }

            if !draft.tip.isEmpty {
                Section("Kitchen Brain tip") {
                    Label(draft.tip, systemImage: "lightbulb")
                }
            }
        }
        .navigationTitle(draft.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if let saved {
                    Button {
                        saved.isFavorite.toggle()
                    } label: {
                        Label("Favorite", systemImage: saved.isFavorite ? "heart.fill" : "heart")
                    }
                } else {
                    Button(alreadySaved ? "Saved" : "Save") {
                        context.insert(Recipe(draft: draft))
                        toast = "Saved to Recipes"
                    }
                    .disabled(alreadySaved)
                }
            }
        }
        .toast($toast)
    }

    private func addMissingToGroceries() {
        let onList = Set(groceries.filter { !$0.isChecked }.map { $0.name.lowercased() })
        var added = 0
        for ingredient in draft.missingIngredients where !onList.contains(ingredient.name.lowercased()) {
            let note = ingredient.amount.isEmpty ? "For \(draft.title)" : "\(ingredient.amount) · for \(draft.title)"
            context.insert(GroceryItem(name: ingredient.name, category: ingredient.foodCategory, note: note))
            added += 1
        }
        toast = added == 0 ? "Already on your list" : "Added \(added) to your grocery list"
    }
}
