// CookedSheet.swift
// Kitchen Brain, direction "Pilot": "We cooked this" (08c), screens spec 8.3. Package V3a.
// A `.sheet` over cooking mode, detent large, `.pilotSheet()`. Built from the V0 components and tokens; the one local
// piece is the 24 pt open circle of an unticked row (SelectionCheck has no "off" look), drawn from the tokens.

import SwiftData
import SwiftUI

/// Takes what was used out of the kitchen, keeps leftovers, and remembers how it went (KB-14). Done does the work,
/// hands the toast to `onDone` (cooking mode closes, then the recipe) and closes the sheet.
struct CookedSheet: View {
    let dish: RecipeDraft
    let onDone: (PilotToastItem) -> Void

    /// `dish` is the dish as cooked (fresh marks, at the chosen servings).
    init(dish: RecipeDraft, onDone: @escaping (PilotToastItem) -> Void) {
        self.dish = dish
        self.onDone = onDone
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]

    /// The kitchen as the sheet opened (the rows do not move while it is up).
    @State private var kitchen: [CookedKitchenRow] = []
    @State private var used: [RecipeScreenText.UsedRow] = []
    /// Ticked rows, by kitchen index. Every row starts ticked.
    @State private var ticked: Set<Int> = []
    @State private var taps = 0
    @State private var plates = 0
    @State private var rating: MealRating? = nil
    @State private var loaded = false
    @State private var finishing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(RecipeScreenText.cookedHead)
                    .pilotText(.head)
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(RecipeScreenText.cookedMeta)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, PilotSpace.xxs)
                usedUp
                    .padding(.top, PilotSpace.margin)
                leftovers
                    .padding(.top, PilotSpace.xl)
                howWasIt
                    .padding(.top, PilotSpace.xl)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.vertical, PilotSpace.xl)
        }
        .background(PilotColor.canvas)
        .safeAreaInset(edge: .bottom) {
            PinnedFooter {
                Button(RecipeScreenText.done, action: finish)
                    .buttonStyle(.pilotKey)
            }
        }
        .sensoryFeedback(trigger: taps) { _, _ in Effects.feedback(.selection) }
        .onAppear(perform: snapshot)
        .presentationDetents([.large])
        .pilotSheet()
    }

    // MARK: Used up

    @ViewBuilder private var usedUp: some View {
        VStack(alignment: .leading, spacing: 0) {
            label(RecipeScreenText.usedUpHead)
            if used.isEmpty {
                Text(RecipeScreenText.nothingToTakeOut)
                    .pilotText(.meta)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, PilotSpace.s)
            } else {
                VStack(alignment: .leading, spacing: PilotSpace.xs) {
                    ForEach(used, id: \.kitchen) { row in
                        if kitchen.indices.contains(row.kitchen) {
                            CookedUsedRowButton(name: kitchen[row.kitchen].name,
                                                amount: kitchen[row.kitchen].amount,
                                                isTicked: ticked.contains(row.kitchen)) {
                                toggle(row.kitchen)
                            }
                        }
                    }
                }
                .padding(.top, PilotSpace.xs)
            }
        }
    }

    // MARK: Leftovers and rating

    private var leftovers: some View {
        VStack(alignment: .leading, spacing: PilotSpace.s) {
            label(RecipeScreenText.leftoversHead)
            PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
                ForEach(RecipeScreenText.leftoverChoices.indices, id: \.self) { index in
                    let choice = RecipeScreenText.leftoverChoices[index]
                    PilotChip(choice.title, isOn: plates == choice.plates) {
                        plates = choice.plates
                    }
                }
            }
        }
    }

    private var howWasIt: some View {
        VStack(alignment: .leading, spacing: PilotSpace.s) {
            label(RecipeScreenText.ratingHead)
            PilotFlowLayout(spacing: PilotSpace.s, lineSpacing: PilotSpace.s) {
                ForEach(RecipeScreenText.ratingChoices.indices, id: \.self) { index in
                    let choice = RecipeScreenText.ratingChoices[index]
                    PilotChip(choice.title, isOn: rating == choice.rating) {
                        // Single select, none on at first; a second tap on the one that is on clears it.
                        rating = rating == choice.rating ? nil : choice.rating
                    }
                }
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .pilotText(.label)
            .foregroundStyle(PilotColor.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Actions

    /// The kitchen and the "Used up" rows, once, as the sheet opens; every row ticked.
    private func snapshot() {
        guard !loaded else { return }
        loaded = true
        let rows: [CookedKitchenRow] = pantry.map {
            CookedKitchenRow(name: $0.name, amount: $0.quantityText, category: $0.category)
        }
        let pairs: [(name: String, category: FoodCategory)] = rows.map { ($0.name, $0.category) }
        kitchen = rows
        used = RecipeScreenText.usedRows(dish.ingredients, kitchen: pairs)
        ticked = Set(used.map(\.kitchen))
    }

    private func toggle(_ row: Int) {
        taps += 1
        withAnimation(PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)) {
            if ticked.contains(row) {
                ticked.remove(row)
            } else {
                ticked.insert(row)
            }
        }
    }

    /// 8.3 on Done: the ticked items out of the kitchen, the leftovers in, the history and its rating, the poll marked
    /// cooked, one save; then the toast goes back to where the recipe was opened, and the sheet closes.
    private func finish() {
        guard !finishing else { return }
        finishing = true
        let names = kitchen.map(\.name)
        let cookedDish = RecipeScreenText.usedDish(dish, rows: used, ticked: ticked, kitchenNames: names)
        let removed = KitchenStore.cooked(cookedDish, in: context)
        if plates > 0 {
            KitchenStore.addLeftovers(of: DishText.split(dish.title).short, plates: plates, in: context)
        }
        let poll = decidedPoll(for: dish.title)
        let record = MealHistory.shared.record(title: dish.title, pollID: poll?.id)
        if let rating {
            MealHistory.shared.rate(record.id, rating)
        }
        if let poll {
            PollStore.shared.markCooked(poll.id)
        }
        try? context.save()

        let store = context
        var toast = PilotToastItem(text: RecipeScreenText.cookedToast(removed: removed.count))
        if !removed.isEmpty {
            toast.actionTitle = RecipeScreenText.undo
            toast.action = { KitchenStore.restore(removed, in: store) }
        }
        onDone(toast)
        dismiss()
    }

    /// Today's poll when it is decided and its winner is this dish (DECISION 8.3: the contract's `onCook` hands over
    /// only the dish, so the poll is found by title).
    private func decidedPoll(for title: String) -> DinnerPoll? {
        guard let poll = PollStore.shared.current, poll.status == .decided,
              let winner = poll.winnerDish?.title else { return nil }
        let wanted = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return winner.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == wanted ? poll : nil
    }
}

// MARK: - Parts

/// A kitchen row as the sheet opened.
private struct CookedKitchenRow: Equatable {
    let name: String
    let amount: String
    let category: FoodCategory
}

/// One "Used up" row: 52 tall, the check (on) or the open circle (off), the item's name in body ink and its amount in
/// meta ink 2. The whole row ticks; it shades while pressed, as a value row does.
private struct CookedUsedRowButton: View {
    let name: String
    let amount: String
    let isTicked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: PilotSpace.m) {
                // 24 wide, as the check draws: its ink circle starts on the 20 pt margin (the canvas ring hangs out).
                Group {
                    if KBDesign.isYolk {
                        YolkTick(isOn: isTicked)
                    } else if isTicked {
                        SelectionCheck()
                    } else {
                        CookedOpenCircle()
                    }
                }
                .frame(width: 24, height: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name)
                        .pilotText(.body)
                        .foregroundStyle(PilotColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if !amount.isEmpty {
                        Text(amount)
                            .pilotText(.meta)
                            .foregroundStyle(PilotColor.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, PilotSpace.xs)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(ShadeOnPressStyle(shape: AnyShape(Rectangle()), rest: PilotColor.canvas, pressed: PilotColor.surface,
                                       outlined: false))
        .accessibilityLabel(Text(amount.isEmpty ? name : "\(name), \(amount)"))
        .accessibilityAddTraits(isTicked ? .isSelected : [])
    }
}

/// An unticked row's mark: a 24 pt circle of 1.5 pt `line`, where the check would be.
private struct CookedOpenCircle: View {
    var body: some View {
        Circle()
            .strokeBorder(PilotColor.line, lineWidth: PilotLine.dash)
            .frame(width: 24, height: 24)
            .accessibilityHidden(true)
    }
}
