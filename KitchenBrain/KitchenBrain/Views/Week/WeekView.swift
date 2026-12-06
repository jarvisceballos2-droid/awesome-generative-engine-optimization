import SwiftUI
import SwiftData

struct DaySlot: Identifiable {
    let date: Date
    var id: Date { date }
}

/// The next seven dinners, plus every saved recipe.
struct WeekView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Recipe.createdOn, order: .reverse) private var recipes: [Recipe]

    @State private var pickingFor: DaySlot?

    private var days: [Date] {
        let today = Calendar.current.startOfDay(for: .now)
        return (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
    }

    private var plannedCount: Int {
        days.filter { planned(on: $0) != nil }.count
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ScreenTitle(title: "Week") {
                        Text("\(plannedCount) of 7 planned")
                            .font(Brand.font(14, .regular))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))

                Section {
                    ForEach(Array(days.enumerated()), id: \.element) { index, day in
                        dayRow(day, isToday: index == 0)
                    }
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))

                Section {
                    SectionTitle(title: "Saved recipes", detail: recipes.isEmpty ? nil : "\(recipes.count)")
                        .padding(.top, 14)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))

                    if recipes.isEmpty {
                        Text("Tap Cook it on Tonight, then Save, to keep a recipe here.")
                            .font(.system(size: 15))
                            .foregroundStyle(Theme.textSecondary)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                    }

                    ForEach(recipes) { recipe in
                        NavigationLink {
                            RecipeDetailView(draft: recipe.draft, saved: recipe)
                        } label: {
                            SavedRecipeRow(recipe: recipe)
                        }
                        .listRowBackground(Theme.bg)
                        .listRowSeparatorTint(Theme.line)
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    }
                    .onDelete { offsets in
                        let current = recipes
                        for index in offsets {
                            context.delete(current[index])
                        }
                    }
                }
            }
            .listStyle(.plain)
            .kitchenBackground()
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $pickingFor) { slot in
                RecipePickerSheet(day: slot.date, recipes: recipes) { recipe in
                    assign(recipe, to: slot.date)
                    pickingFor = nil
                }
            }
        }
    }

    @ViewBuilder
    private func dayRow(_ day: Date, isToday: Bool) -> some View {
        let recipe = planned(on: day)
        let label = DayLabel(day: day, isToday: isToday, isPlanned: recipe != nil)

        if let recipe {
            ZStack {
                // Invisible link so the whole card opens the recipe without the list's disclosure arrow.
                NavigationLink {
                    RecipeDetailView(draft: recipe.draft, saved: recipe)
                } label: {
                    EmptyView()
                }
                .opacity(0)

                HStack(spacing: 14) {
                    label
                    VStack(alignment: .leading, spacing: 3) {
                        Text(recipe.title)
                            .font(Brand.font(17, .heavy))
                            .foregroundStyle(Theme.onButter)
                            .lineLimit(2)
                        Text("\(recipe.draft.styleLabel) · \(recipe.minutes) min · serves \(recipe.servings)")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.onButter.opacity(0.75))
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(Theme.butter, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .swipeActions(edge: .trailing) {
                Button {
                    recipe.plannedFor = nil
                } label: {
                    Label("Unplan", systemImage: "calendar.badge.minus")
                }
                .tint(Theme.coral)
            }
        } else {
            Button {
                pickingFor = DaySlot(date: day)
            } label: {
                HStack(spacing: 14) {
                    label
                    Text("Plan a dinner")
                        .font(Brand.font(16, .semibold))
                        .foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 0)
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(12)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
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

/// "TUE / 2" day block at the start of a week row.
struct DayLabel: View {
    let day: Date
    let isToday: Bool
    let isPlanned: Bool

    var body: some View {
        VStack(spacing: 0) {
            Text(isToday ? "TODAY" : day.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                .font(Brand.font(11, .semibold))
            Text(day.formatted(.dateTime.day()))
                .font(Brand.font(24, .heavy))
        }
        .foregroundStyle(isPlanned ? Theme.onButter : Theme.text)
        .frame(width: 54, height: 54)
        .background(isPlanned ? Theme.onButter.opacity(0.08) : Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct SavedRecipeRow: View {
    let recipe: Recipe

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(recipe.title)
                        .font(Brand.font(17, .heavy))
                        .foregroundStyle(Theme.text)
                    if recipe.isFavorite {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.coral)
                    }
                }
                Text("\(recipe.draft.styleLabel) · \(recipe.minutes) min · serves \(recipe.servings)")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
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
                    Text("No saved recipes yet. Plan tonight, tap Cook it, then Save.")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.textSecondary)
                        .listRowBackground(Color.clear)
                }
                ForEach(recipes) { recipe in
                    Button {
                        onPick(recipe)
                    } label: {
                        SavedRecipeRow(recipe: recipe)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Theme.surface)
                }
            }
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
