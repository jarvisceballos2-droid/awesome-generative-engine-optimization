import SwiftUI
import SwiftData
import UIKit

/// Full recipe: big photo, white sheet with stats, ingredients and method, and a "Start Cooking" bar.
/// Works for a fresh idea and for a saved recipe. Present it full screen; it has its own back button.
struct RecipeDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var groceries: [GroceryItem]
    @Query private var savedRecipes: [Recipe]

    let draft: RecipeDraft
    let saved: Recipe?

    @State private var servings: Int
    @State private var toast: String?
    @State private var paywall: PaywallReason?
    @State private var cooking = false

    private var membership: Membership { .shared }

    init(draft: RecipeDraft, saved: Recipe?) {
        self.draft = draft
        self.saved = saved
        _servings = State(initialValue: max(draft.servings, 1))
    }

    /// The saved copy of this recipe, if there is one.
    private var savedCopy: Recipe? {
        savedRecipes.first { $0 === saved } ?? savedRecipes.first { $0.title == draft.title }
    }

    private var scale: Double {
        Double(servings) / Double(max(draft.servings, 1))
    }

    private var onList: Set<String> {
        Set(groceries.filter { !$0.isChecked }.map { $0.name.lowercased() })
    }

    private var nextDays: [Date] {
        let today = Calendar.current.startOfDay(for: .now)
        return (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Color.clear
                    .frame(height: 400)
                    .overlay { DishPhoto(title: draft.title) }
                    .clipped()
                sheet
                    .padding(.top, -30)
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(Theme.card)
        .overlay(alignment: .top) { topButtons }
        .safeAreaInset(edge: .bottom) { cookBar }
        .fullScreenCover(isPresented: $cooking) {
            CookingModeView(title: draft.title, steps: draft.steps)
        }
        .sheet(item: $paywall) { reason in
            PlansView(reason: reason)
        }
        .toast($toast)
        .preferredColorScheme(.light)
    }

    // MARK: Top

    private var topButtons: some View {
        HStack(spacing: 10) {
            GlassCircleButton(symbol: "chevron.left", label: "Back") { dismiss() }
            Spacer()
            ShareLink(item: shareText) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Share recipe")
            GlassCircleButton(
                symbol: savedCopy == nil ? "bookmark" : "bookmark.fill",
                label: savedCopy == nil ? "Save recipe" : "Remove from saved",
                action: toggleSaved
            )
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    // MARK: Sheet

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            SmallCaps("\(MealType.forNow.label) for \(servings) · \(draft.kindLabel)", color: Theme.accentText)
            Text(draft.title)
                .font(Theme.serif(32))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            if !draft.summary.isEmpty {
                Text(draft.summary)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            if let bridge = draft.bridge, !bridge.isEmpty {
                Text(bridge)
                    .font(Theme.serif(17).italic())
                    .foregroundStyle(Theme.accentText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }

            stats
                .padding(.top, 18)

            ingredients
                .padding(.top, 24)

            if !draft.adaptations.isEmpty {
                tableNotes
                    .padding(.top, 24)
            }

            planMenu
                .padding(.top, 24)

            method
                .padding(.top, 28)

            if !draft.tip.isEmpty {
                tip
                    .padding(.top, 20)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 26)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Theme.card,
            in: UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)
        )
    }

    private var stats: some View {
        HStack(spacing: 0) {
            statColumn("Time") {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(draft.minutes)")
                        .font(.system(size: 24, weight: .semibold))
                    Text("min")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.inkSecondary)
                }
            }
            divider
            statColumn("Serves") {
                HStack(spacing: 12) {
                    Button {
                        servings = max(1, servings - 1)
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(servings > 1 ? Theme.inkSecondary : Theme.line)
                            .frame(width: 22, height: 30)
                    }
                    .buttonStyle(.plain)
                    .disabled(servings <= 1)
                    .accessibilityLabel("Fewer servings")
                    Text("\(servings)")
                        .font(.system(size: 24, weight: .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Button {
                        servings = min(40, servings + 1)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.accentText)
                            .frame(width: 22, height: 30)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("More servings")
                }
                .animation(.snappy, value: servings)
            }
            divider
            statColumn("Per plate") {
                Text(draft.costPerPlate.map { $0.formatted(.currency(code: "USD")) } ?? "—")
                    .font(.system(size: 24, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(width: 1, height: 48)
    }

    private func statColumn<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SmallCaps(title)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
    }

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: 4) {
            GroupHeader(title: "Ingredients", detail: "\(draft.onHandCount) of \(draft.ingredients.count) on hand")
            ForEach(Array(draft.ingredients.enumerated()), id: \.offset) { index, ingredient in
                HStack(spacing: 14) {
                    CheckCircle(isOn: ingredient.inPantry)
                    Text(ingredient.name)
                        .font(.system(size: 17))
                        .foregroundStyle(Theme.ink)
                    Spacer(minLength: 8)
                    if ingredient.inPantry {
                        Text(AmountScaler.scale(ingredient.amount, by: scale))
                            .font(.system(size: 16))
                            .foregroundStyle(Theme.inkSecondary)
                    } else if onList.contains(ingredient.name.lowercased()) {
                        Label("On list", systemImage: "checkmark")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Theme.inkTertiary)
                    } else {
                        Button("Add to list") { addToList(ingredient) }
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(Theme.accentText)
                            .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 11)
                if index < draft.ingredients.count - 1 {
                    Rectangle()
                        .fill(Theme.line)
                        .frame(height: 1)
                        .padding(.leading, 38)
                }
            }
            let missing = draft.missingIngredients.filter { !onList.contains($0.name.lowercased()) }
            if missing.count > 1 {
                Button("Add all \(missing.count) to list", action: addMissingToList)
                    .buttonStyle(.outlinePill)
                    .padding(.top, 10)
            }
        }
    }

    private var tableNotes: some View {
        VStack(alignment: .leading, spacing: 10) {
            SmallCaps("For everyone at the table", color: Theme.accentText)
            ForEach(draft.adaptations, id: \.self) { line in
                HStack(alignment: .top, spacing: 10) {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 6, height: 6)
                        .padding(.top, 7)
                    Text(line)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var planMenu: some View {
        Menu {
            ForEach(nextDays, id: \.self) { day in
                Button(day.formatted(.dateTime.weekday(.wide).month().day())) {
                    plan(for: day)
                }
            }
        } label: {
            Label(plannedLabel, systemImage: "calendar")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.35), lineWidth: 1.5))
                .contentShape(Capsule())
        }
    }

    private var plannedLabel: String {
        if let date = savedCopy?.plannedFor {
            return "Planned for \(date.formatted(.dateTime.weekday(.wide)))"
        }
        return "Add to this week's plan"
    }

    private var method: some View {
        VStack(alignment: .leading, spacing: 16) {
            GroupHeader(title: "Method", detail: "\(draft.steps.count) steps")
            ForEach(Array(draft.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text("\(index + 1)")
                        .font(Theme.serif(22))
                        .foregroundStyle(Theme.accentText)
                        .frame(width: 24, alignment: .leading)
                    Text(step)
                        .font(.system(size: 17))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var tip: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "lightbulb")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.accentText)
            Text(draft.tip)
                .font(.system(size: 15))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.bg, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: Bottom bar

    private var cookBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Ready in \(draft.minutes) min")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                if let hint = draft.firstStepHint {
                    Text(hint)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.inkSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Button("Start Cooking") { cooking = true }
                .buttonStyle(FilledPillStyle(height: 50))
                .frame(width: 156)
                .disabled(draft.steps.isEmpty)
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Color.black.opacity(0.1), radius: 16, y: 6)
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }

    private var shareText: String {
        var lines = [draft.title, ""]
        lines.append("\(draft.minutes) min · serves \(servings)")
        lines.append("")
        lines.append("Ingredients")
        for ingredient in draft.ingredients {
            let amount = AmountScaler.scale(ingredient.amount, by: scale)
            lines.append("• \(ingredient.name)" + (amount.isEmpty ? "" : " — \(amount)"))
        }
        lines.append("")
        lines.append("Method")
        for (index, step) in draft.steps.enumerated() {
            lines.append("\(index + 1). \(step)")
        }
        lines.append("")
        lines.append("Planned with Kitchen Brain")
        return lines.joined(separator: "\n")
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

    private func toggleSaved() {
        if let copy = savedCopy {
            context.delete(copy)
            toast = "Removed from saved"
        } else if ensureSaved() != nil {
            toast = "Saved to Plan"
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

    private func groceryItem(for ingredient: RecipeIngredient) -> GroceryItem {
        let amount = AmountScaler.scale(ingredient.amount, by: scale)
        let note = amount.isEmpty ? "For \(draft.title)" : "\(amount) · for \(draft.title)"
        return GroceryItem(name: ingredient.name, category: ingredient.foodCategory, note: note)
    }

    private func addToList(_ ingredient: RecipeIngredient) {
        context.insert(groceryItem(for: ingredient))
        toast = "Added \(ingredient.name) to Groceries"
    }

    private func addMissingToList() {
        let current = onList
        var added = 0
        for ingredient in draft.missingIngredients where !current.contains(ingredient.name.lowercased()) {
            context.insert(groceryItem(for: ingredient))
            added += 1
        }
        toast = added == 0 ? "Already on your list" : "Added \(added) to Groceries"
    }
}

/// Step-by-step cooking, one big step at a time, with a timer when the step mentions minutes.
/// Keeps the screen awake while it's open.
struct CookingModeView: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let steps: [String]

    @State private var index = 0
    @State private var timerEnd: Date?
    @State private var timerMinutes = 0

    private var step: String {
        steps.indices.contains(index) ? steps[index] : ""
    }

    private var isLast: Bool { index >= steps.count - 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    SmallCaps("Step \(index + 1) of \(max(steps.count, 1))", color: Theme.accentText)
                    Text(title)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.inkSecondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 40, height: 40)
                        .background(Theme.card, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }

            progress
                .padding(.top, 14)

            ScrollView {
                Text(step)
                    .font(Theme.serif(30))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 28)
                    .id(index)
                    .transition(.opacity)
            }

            if let minutes = StepTimer.minutes(in: step) {
                timerCard(minutes: minutes)
                    .padding(.bottom, 14)
            }

            HStack(spacing: 12) {
                OutlineCircleButton(symbol: "chevron.left", label: "Previous step") {
                    withAnimation(.easeInOut(duration: 0.2)) { index = max(0, index - 1) }
                }
                .disabled(index == 0)
                .opacity(index == 0 ? 0.4 : 1)
                if isLast {
                    Button("Done — Enjoy!") { dismiss() }
                        .buttonStyle(.accentPill)
                } else {
                    Button("Next Step") {
                        withAnimation(.easeInOut(duration: 0.2)) { index += 1 }
                    }
                    .buttonStyle(.darkPill)
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(Theme.bg.ignoresSafeArea())
        .preferredColorScheme(.light)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var progress: some View {
        GeometryReader { proxy in
            let fraction = steps.isEmpty ? 0 : CGFloat(index + 1) / CGFloat(steps.count)
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.line)
                Capsule().fill(Theme.accent)
                    .frame(width: proxy.size.width * fraction)
            }
        }
        .frame(height: 5)
        .animation(.easeInOut(duration: 0.25), value: index)
    }

    @ViewBuilder
    private func timerCard(minutes: Int) -> some View {
        if let end = timerEnd, timerMinutes == minutes {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let remaining = max(0, Int(end.timeIntervalSince(context.date).rounded(.up)))
                HStack {
                    Image(systemName: remaining == 0 ? "bell.fill" : "timer")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Theme.accentText)
                    Text(remaining == 0 ? "Time's up" : String(format: "%ld:%02ld", remaining / 60, remaining % 60))
                        .font(.system(size: 22, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Button("Stop") { timerEnd = nil }
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Theme.accentText)
                }
                .card(padding: 16, radius: 18)
            }
        } else {
            Button {
                timerMinutes = minutes
                timerEnd = Date.now.addingTimeInterval(Double(minutes) * 60)
            } label: {
                HStack {
                    Image(systemName: "timer")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Theme.accentText)
                    Text("Start a \(minutes) min timer")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Image(systemName: "play.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.accentText)
                }
                .card(padding: 16, radius: 18)
            }
            .buttonStyle(.plain)
        }
    }
}

/// Finds "12 minutes" or "10-12 min" in a step.
enum StepTimer {
    private static let pattern = try? NSRegularExpression(
        pattern: "(\\d+)\\s*(?:-|–|to)?\\s*(\\d+)?\\s*(?:min|minute)",
        options: [.caseInsensitive]
    )

    static func minutes(in step: String) -> Int? {
        let range = NSRange(step.startIndex..., in: step)
        guard let pattern,
              let match = pattern.firstMatch(in: step, range: range),
              let numberRange = Range(match.range(at: 1), in: step),
              let value = Int(step[numberRange]),
              value > 0, value <= 240 else { return nil }
        return value
    }
}
