import SwiftUI
import SwiftData

struct DaySlot: Identifiable {
    let date: Date
    var id: Date { date }
}

/// The next seven dinners, plus every saved recipe.
struct PlanView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Recipe.createdOn, order: .reverse) private var recipes: [Recipe]

    @State private var pickingFor: DaySlot?
    // A value copy, so the open recipe never points at a deleted model.
    @State private var openDraft: RecipeDraft?

    private var days: [Date] {
        let today = Calendar.current.startOfDay(for: .now)
        return (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
    }

    private var plannedCount: Int {
        days.filter { planned(on: $0) != nil }.count
    }

    var body: some View {
        List {
            Section {
                ScreenHeader(eyebrow: "This week", title: "Plan") {
                    Text("\(plannedCount) of 7 planned")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.inkSecondary)
                        .padding(.bottom, 6)
                }
                .padding(.top, 8)
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))

            Section {
                ForEach(Array(days.enumerated()), id: \.element) { index, day in
                    dayRow(day, isToday: index == 0)
                }
            } header: {
                GroupHeader(title: "Dinners")
            }

            Section {
                if recipes.isEmpty {
                    Text("Tap the bookmark on any recipe to keep it here.")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.inkSecondary)
                        .padding(.vertical, 6)
                        .listRowBackground(Theme.card)
                }
                ForEach(recipes) { recipe in
                    Button {
                        openDraft = recipe.draft
                    } label: {
                        SavedRecipeRow(recipe: recipe)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Theme.card)
                    .listRowSeparatorTint(Theme.line)
                }
                .onDelete { offsets in
                    let current = recipes
                    for index in offsets {
                        context.delete(current[index])
                    }
                }
            } header: {
                GroupHeader(title: "Saved Recipes", detail: recipes.isEmpty ? nil : "\(recipes.count)")
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .kitchenBackground()
        .sheet(item: $pickingFor) { slot in
            RecipePickerSheet(day: slot.date, recipes: recipes) { recipe in
                assign(recipe, to: slot.date)
                pickingFor = nil
            }
        }
        .fullScreenCover(item: $openDraft) { draft in
            RecipeDetailView(draft: draft, saved: nil)
        }
    }

    @ViewBuilder
    private func dayRow(_ day: Date, isToday: Bool) -> some View {
        if let recipe = planned(on: day) {
            Button {
                openDraft = recipe.draft
            } label: {
                HStack(spacing: 14) {
                    DayBadge(day: day, isToday: isToday)
                    DishPhoto(title: recipe.title)
                        .frame(width: 52, height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(recipe.title)
                            .font(Theme.serif(17))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(2)
                        Text("\(recipe.minutes) min · \(recipe.draft.styleLabel)")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.inkSecondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .listRowBackground(Theme.card)
            .listRowSeparatorTint(Theme.line)
            .swipeActions(edge: .trailing) {
                Button {
                    recipe.plannedFor = nil
                } label: {
                    Label("Unplan", systemImage: "calendar.badge.minus")
                }
                .tint(Theme.accent)
            }
        } else {
            Button {
                pickingFor = DaySlot(date: day)
            } label: {
                HStack(spacing: 14) {
                    DayBadge(day: day, isToday: isToday)
                    Text("Plan a dinner")
                        .font(.system(size: 16))
                        .foregroundStyle(Theme.inkTertiary)
                    Spacer(minLength: 0)
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.accentText)
                }
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .listRowBackground(Theme.card)
            .listRowSeparatorTint(Theme.line)
        }
    }

    private func planned(on day: Date) -> Recipe? {
        recipes.first { recipe in
            guard let date = recipe.plannedFor else { return false }
            return Calendar.current.isDate(date, inSameDayAs: day)
        }
    }

    private func assign(_ recipe: Recipe, to day: Date) {
        if let existing = planned(on: day), existing !== recipe {
            existing.plannedFor = nil
        }
        recipe.plannedFor = day
    }
}

/// "TUE / 2" at the start of a day row.
struct DayBadge: View {
    let day: Date
    let isToday: Bool

    var body: some View {
        VStack(spacing: 1) {
            Text(isToday ? "TODAY" : day.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.4)
                .foregroundStyle(isToday ? Theme.accentText : Theme.inkSecondary)
            Text(day.formatted(.dateTime.day()))
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Theme.ink)
        }
        .frame(width: 46)
    }
}

/// Saved recipe with its photo.
struct SavedRecipeRow: View {
    let recipe: Recipe

    var body: some View {
        HStack(spacing: 12) {
            DishPhoto(title: recipe.title)
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(recipe.title)
                    .font(Theme.serif(17))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.inkSecondary)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    private var detail: String {
        var parts = ["\(recipe.minutes) min", recipe.draft.styleLabel]
        if let date = recipe.plannedFor {
            parts.append(date.formatted(.dateTime.weekday(.wide)))
        }
        return parts.joined(separator: " · ")
    }
}

/// Pick a saved recipe for a day.
struct RecipePickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    let day: Date
    let recipes: [Recipe]
    let onPick: (Recipe) -> Void

    var body: some View {
        NavigationStack {
            List {
                if recipes.isEmpty {
                    Text("No saved recipes yet. Open any recipe on Tonight and tap the bookmark.")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.inkSecondary)
                        .listRowBackground(Theme.card)
                }
                ForEach(recipes) { recipe in
                    Button {
                        onPick(recipe)
                    } label: {
                        SavedRecipeRow(recipe: recipe)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Theme.card)
                }
            }
            .listStyle(.insetGrouped)
            .kitchenBackground()
            .navigationTitle(day.formatted(.dateTime.weekday(.wide).month().day()))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationBackground(Theme.bg)
    }
}
