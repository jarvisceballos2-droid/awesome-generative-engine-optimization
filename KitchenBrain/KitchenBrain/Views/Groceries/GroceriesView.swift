import SwiftUI
import SwiftData

/// This week's shopping: budget ring, what's about to run out, and the list by aisle.
struct GroceriesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \GroceryItem.addedOn) private var items: [GroceryItem]
    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]
    @AppStorage(Household.storageKey) private var household = Household()

    @State private var newItemText = ""
    @State private var toast: String?
    @State private var editingBudget = false
    @State private var budgetText = ""
    @FocusState private var addFieldFocused: Bool

    private var toBuy: [GroceryItem] { items.filter { !$0.isChecked } }
    private var checked: [GroceryItem] { items.filter { $0.isChecked } }
    private var sections: [CategoryGroup<GroceryItem>] { items.groupedByCategory { $0.category } }

    private var estimatedTotal: Double {
        items.reduce(0) { $0 + PriceEstimator.estimate($1) }
    }

    /// Kitchen items that are gone or nearly gone and aren't on the list yet.
    private var runningOut: [PantryItem] {
        let onList = Set(items.map { $0.name.lowercased() })
        return pantry
            .filter { !onList.contains($0.name.lowercased()) }
            .filter { item in
                switch item.freshness {
                case .expired, .today: return true
                default: return !item.unit.isEmpty && item.quantity < 1
                }
            }
            .prefix(3)
            .map { $0 }
    }

    var body: some View {
        List {
            Section {
                header
                budgetCard
                addField
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))

            if !runningOut.isEmpty {
                Section {
                    ForEach(runningOut) { item in
                        runningOutRow(item)
                    }
                } header: {
                    GroupHeader(title: "You'll Run Out Soon")
                }
            }

            if items.isEmpty {
                Section {
                    EmptyState(
                        symbol: "checklist",
                        title: "Nothing to buy yet",
                        message: "Type above, swipe left on anything in your kitchen, or add a recipe's missing ingredients."
                    )
                    .frame(maxWidth: .infinity)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            ForEach(sections) { section in
                Section {
                    ForEach(section.items) { item in
                        GroceryRow(item: item)
                            .listRowBackground(Theme.card)
                            .listRowSeparatorTint(Theme.line)
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            context.delete(section.items[index])
                        }
                    }
                } header: {
                    GroupHeader(title: section.category.label)
                }
            }

            if !checked.isEmpty {
                Section {
                    Button(action: putAway) {
                        Label("Put \(checked.count) Checked Away", systemImage: "refrigerator")
                    }
                    .buttonStyle(.outlinePill)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .kitchenBackground()
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !toBuy.isEmpty {
                ShareLink(item: shareText) {
                    Label("Send \(toBuy.count) \(toBuy.count == 1 ? "Item" : "Items")", systemImage: "cart")
                }
                .buttonStyle(.darkPill)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
        }
        .alert("Weekly budget", isPresented: $editingBudget) {
            TextField("Dollars", text: $budgetText)
                .keyboardType(.numberPad)
            Button("Save", action: saveBudget)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Kitchen Brain checks your list against it.")
        }
        .toast($toast)
    }

    // MARK: Pieces

    private var header: some View {
        ScreenHeader(eyebrow: "This week", title: "Groceries") {
            Menu {
                ShareLink(item: shareText) {
                    Label("Share list", systemImage: "square.and.arrow.up")
                }
                .disabled(toBuy.isEmpty)
                Button(role: .destructive, action: clearChecked) {
                    Label("Remove checked items", systemImage: "trash")
                }
                .disabled(checked.isEmpty)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 40, height: 40)
                    .background(Theme.card, in: Circle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .accessibilityLabel("More")
            .padding(.bottom, 4)
        }
        .padding(.top, 8)
    }

    private var budgetCard: some View {
        let budget = household.rules.weeklyBudget
        let total = estimatedTotal
        let left = budget - total
        return Button {
            budgetText = String(Int(min(max(budget, 0), 100_000)))
            editingBudget = true
        } label: {
            HStack(spacing: 18) {
                BudgetRing(progress: budget > 0 ? total / budget : 0)
                    .frame(width: 86, height: 86)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(Self.dollars(total))
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(Theme.ink)
                        Text("of \(Self.dollars(budget))")
                            .font(.system(size: 16))
                            .foregroundStyle(Theme.inkSecondary)
                    }
                    Text(left >= 0
                         ? "\(Self.dollars(left)) left this week, from typical store prices."
                         : "\(Self.dollars(-left)) over this week's budget, from typical store prices.")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
            }
            .card(padding: 18, radius: 22)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Change the weekly budget")
    }

    private var addField: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.accentText)
            TextField("Add an item, like 2 lb chicken thighs", text: $newItemText)
                .foregroundStyle(Theme.ink)
                .focused($addFieldFocused)
                .submitLabel(.done)
                .onSubmit(addTypedItem)
        }
        .padding(.horizontal, 16)
        .frame(height: 50)
        .background(Theme.card, in: Capsule())
    }

    private func runningOutRow(_ item: PantryItem) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Theme.accent)
                .frame(width: 10, height: 10)
                .frame(width: 36, height: 36)
                .background(Theme.accentSoft, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.system(size: 17))
                    .foregroundStyle(Theme.ink)
                Text(runningOutReason(item))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.inkSecondary)
            }
            Spacer(minLength: 8)
            Button("Add") { restock(item) }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.accentText)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Theme.accentSoft, in: Capsule())
                .buttonStyle(.plain)
        }
        .listRowBackground(Theme.card)
        .listRowSeparatorTint(Theme.line)
    }

    private func runningOutReason(_ item: PantryItem) -> String {
        switch item.freshness {
        case .expired: return "Expired · time for a fresh one"
        case .today: return "Use today, then restock"
        default: return "Only \(item.quantityText) left"
        }
    }

    private var shareText: String {
        var lines = ["Groceries"]
        for section in toBuy.groupedByCategory({ $0.category }) {
            lines.append("")
            lines.append(section.category.label)
            for item in section.items {
                let detail = item.detailText
                lines.append(detail.isEmpty ? "• \(item.name)" : "• \(item.name) (\(detail))")
            }
        }
        return lines.joined(separator: "\n")
    }

    static func dollars(_ value: Double) -> String {
        value.formatted(.currency(code: "USD").precision(.fractionLength(0)))
    }

    // MARK: Actions

    private func addTypedItem() {
        let text = newItemText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let parsed = ItemTextParser.parse(text)
        context.insert(GroceryItem(name: parsed.name, quantity: parsed.quantity, unit: parsed.unit))
        newItemText = ""
        addFieldFocused = true
    }

    private func restock(_ item: PantryItem) {
        context.insert(GroceryItem(name: item.name, unit: item.unit, category: item.category, note: "Restock"))
        toast = "\(item.name) added"
    }

    private func saveBudget() {
        let digits = budgetText.filter { $0.isNumber || $0 == "." }
        guard let value = Double(digits), value > 0, value <= 100_000 else { return }
        household.rules.weeklyBudget = value
    }

    private func putAway() {
        let bought = checked
        guard !bought.isEmpty else { return }
        for item in bought {
            KitchenStore.stock(
                name: item.name,
                quantity: item.quantity,
                unit: item.unit,
                category: item.category,
                shelfLifeDays: item.category.typicalShelfLifeDays,
                in: context
            )
            context.delete(item)
        }
        toast = bought.count == 1 ? "1 item put away" : "\(bought.count) items put away"
    }

    private func clearChecked() {
        for item in checked {
            context.delete(item)
        }
    }
}

/// Orange ring showing how much of the weekly budget the list uses.
struct BudgetRing: View {
    let progress: Double

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.accentSoft, lineWidth: 13)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(progress > 1 ? Theme.expired : Theme.accent, style: StrokeStyle(lineWidth: 13, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(7)
        .animation(.easeOut(duration: 0.4), value: progress)
        .accessibilityHidden(true)
    }
}

struct GroceryRow: View {
    let item: GroceryItem

    private var amount: String? {
        item.quantity != 1 || !item.unit.isEmpty ? Quantity.format(item.quantity, unit: item.unit) : nil
    }

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.2)) {
                item.isChecked.toggle()
            }
        } label: {
            HStack(spacing: 14) {
                CheckCircle(isOn: item.isChecked)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.system(size: 17))
                        .strikethrough(item.isChecked, color: Theme.inkTertiary)
                        .foregroundStyle(item.isChecked ? Theme.inkTertiary : Theme.ink)
                    if !item.note.isEmpty {
                        Text(item.note)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.inkTertiary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                if let amount {
                    Text(amount)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.inkTertiary)
                }
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(item.isChecked ? .isSelected : [])
    }
}
