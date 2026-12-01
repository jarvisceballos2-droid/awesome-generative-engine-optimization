import SwiftUI
import SwiftData

/// Recipes the user saved from Kitchen Brain's ideas.
struct RecipesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Recipe.createdOn, order: .reverse) private var recipes: [Recipe]

    @State private var favoritesOnly = false

    private var shown: [Recipe] {
        favoritesOnly ? recipes.filter { $0.isFavorite } : recipes
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(shown) { recipe in
                    NavigationLink {
                        RecipeDetailView(draft: recipe.draft, saved: recipe)
                    } label: {
                        RecipeRow(recipe: recipe)
                    }
                }
                .onDelete { offsets in
                    let current = shown
                    for index in offsets {
                        context.delete(current[index])
                    }
                }
            }
            .overlay {
                if recipes.isEmpty {
                    ContentUnavailableView(
                        "No saved recipes yet",
                        systemImage: "book",
                        description: Text("Ask Kitchen Brain for ideas and save the ones you like.")
                    )
                } else if shown.isEmpty {
                    ContentUnavailableView(
                        "No favorites yet",
                        systemImage: "heart",
                        description: Text("Tap the heart on a recipe to keep it here.")
                    )
                }
            }
            .navigationTitle("Recipes")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Toggle(isOn: $favoritesOnly) {
                        Label("Favorites", systemImage: favoritesOnly ? "heart.fill" : "heart")
                    }
                    .toggleStyle(.button)
                }
            }
        }
    }
}

struct RecipeRow: View {
    let recipe: Recipe

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(recipe.title)
                    .font(.headline)
                if recipe.isFavorite {
                    Image(systemName: "heart.fill")
                        .font(.caption)
                        .foregroundStyle(.pink)
                }
            }
            Text("\(recipe.minutes) min · serves \(recipe.servings) · \(recipe.difficulty)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
