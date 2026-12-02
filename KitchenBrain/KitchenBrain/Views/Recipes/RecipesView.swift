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
                if !recipes.isEmpty {
                    Section {
                        HStack(spacing: 8) {
                            Chip(title: "All", isSelected: !favoritesOnly) { favoritesOnly = false }
                            Chip(title: "Favorites", symbol: "heart", isSelected: favoritesOnly) { favoritesOnly = true }
                        }
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                }

                Section {
                    ForEach(shown) { recipe in
                        NavigationLink {
                            RecipeDetailView(draft: recipe.draft, saved: recipe)
                        } label: {
                            RecipeRow(recipe: recipe)
                        }
                        .listRowBackground(Theme.surface)
                        .listRowSeparatorTint(Theme.hairline)
                    }
                    .onDelete { offsets in
                        let current = shown
                        for index in offsets {
                            context.delete(current[index])
                        }
                    }
                }
            }
            .paperBackground()
            .overlay {
                if recipes.isEmpty {
                    EmptyState(
                        symbol: "book.closed",
                        title: "No saved recipes yet",
                        message: "Ask for ideas on the Cook tab and save the ones you like."
                    )
                } else if shown.isEmpty {
                    EmptyState(
                        symbol: "heart",
                        title: "No favorites yet",
                        message: "Tap the heart on a recipe to keep it here."
                    )
                }
            }
            .navigationTitle("Recipes")
        }
    }
}

struct RecipeRow: View {
    let recipe: Recipe

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(recipe.title)
                    .font(Theme.display(18))
                    .foregroundStyle(Theme.ink)
                if recipe.isFavorite {
                    Image(systemName: "heart.fill")
                        .font(.caption)
                        .foregroundStyle(Theme.tomato)
                }
            }
            Text("\(recipe.minutes) min · serves \(recipe.servings) · \(recipe.difficulty)")
                .font(.footnote)
                .foregroundStyle(Theme.inkSecondary)
        }
        .padding(.vertical, 4)
    }
}
