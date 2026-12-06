import SwiftUI
import SwiftData

/// The shopping list, by aisle. Checked items go into the fridge with one tap.
struct GroceryListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \GroceryItem.addedOn) private var items: [GroceryItem]

    @State private var newItemText = ""
    @State private var toast: String?
    @FocusState private var addFieldFocused: Bool

    private var toBuy: [GroceryItem] { items.filter { !$0.isChecked } }
    private var inCart: [GroceryItem] { items.filter { $0.isChecked } }
    private var sections: [CategoryGroup<GroceryItem>] { toBuy.groupedByCategory { $0.category } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(alignment: .center, spacing: 8) {
                        ScreenTitle(title: "List") {
                            Text(toBuy.count == 1 ? "1 to buy" : "\(toBuy.count) to buy")
                                .font(Brand.font(14, .regular))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Menu {
                            ShareLink(item: shareText) {
                                Label("Share list", systemImage: "square.and.arrow.up")
                            }
                            .disabled(toBuy.isEmpty)
                            Button(role: .destructive, action: clearChecked) {
                                Label("Remove checked items", systemImage: "trash")
                            }
                            .disabled(inCart.isEmpty)
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(Theme.text)
                                .frame(width: 40, height: 40)
                                .background(Theme.surface, in: Circle())
                        }
                        .menuStyle(.button)
                        .buttonStyle(.plain)
                        .accessibilityLabel("More")
                    }

                    HStack(spacing: 10) {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Theme.coral)
                        TextField("Add an item, like 2 lb chicken thighs", text: $newItemText)
                            .foregroundStyle(Theme.text)
                            .focused($addFieldFocused)
                            .submitLabel(.done)
                            .onSubmit(addTypedItem)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 50)
                    .background(Theme.surface, in: Capsule())
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))

                ForEach(sections) { section in
                    Section {
                        aisleHeader(section.category, count: section.items.count)
                        ForEach(section.items) { item in
                            GroceryRow(item: item)
                                .listRowBackground(Theme.bg)
                                .listRowSeparatorTint(Theme.line)
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                context.delete(section.items[index])
                            }
                        }
                    }
                }

                if !inCart.isEmpty {
                    Section {
                        HStack {
                            Text("In the cart")
                                .font(Brand.font(17, .heavy))
                                .foregroundStyle(Theme.text)
                            Spacer()
                            Text("\(inCart.count)")
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .padding(.top, 14)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 0, trailing: 16))

                        ForEach(inCart) { item in
                            GroceryRow(item: item)
                                .listRowBackground(Theme.bg)
                                .listRowSeparatorTint(Theme.line)
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                context.delete(inCart[index])
                            }
                        }

                        Button(action: putAway) {
                            Label("Put \(inCart.count) away in the fridge", systemImage: "refrigerator")
                        }
                        .buttonStyle(.pill)
                        .padding(.top, 10)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                    }
                }
            }
            .listStyle(.plain)
            .kitchenBackground()
            .overlay {
                if items.isEmpty {
                    EmptyState(
                        symbol: "checklist",
                        title: "Nothing to buy",
                        message: "Type above, swipe left on anything in your fridge, or send a recipe's missing ingredients here."
                    )
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .toolbar(.hidden, for: .navigationBar)
            .toast($toast)
        }
    }

    private func aisleHeader(_ category: FoodCategory, count: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: category.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(category.tint)
            Text(category.label)
                .font(Brand.font(17, .heavy))
                .foregroundStyle(Theme.text)
            Spacer()
            Text("\(count)")
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.top, 14)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 0, trailing: 16))
    }

    private var shareText: String {
        var lines = ["Grocery list"]
        for section in sections {
            lines.append("")
            lines.append(section.category.label)
            for item in section.items {
                let detail = item.detailText
                lines.append(detail.isEmpty ? "• \(item.name)" : "• \(item.name) (\(detail))")
            }
        }
        return lines.joined(separator: "\n")
    }

    private func addTypedItem() {
        let text = newItemText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let parsed = ItemTextParser.parse(text)
        context.insert(GroceryItem(name: parsed.name, quantity: parsed.quantity, unit: parsed.unit))
        newItemText = ""
        addFieldFocused = true
    }

    private func putAway() {
        let bought = inCart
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
        for item in inCart {
            context.delete(item)
        }
    }
}

struct GroceryRow: View {
    let item: GroceryItem

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.2)) {
                item.isChecked.toggle()
            }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(item.isChecked ? Theme.herb : Color.clear)
                    Circle()
                        .strokeBorder(item.isChecked ? Theme.herb : Theme.textTertiary, lineWidth: 2)
                    if item.isChecked {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundStyle(Theme.onHerb)
                    }
                }
                .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(Brand.font(16, .semibold))
                        .strikethrough(item.isChecked, color: Theme.textTertiary)
                        .foregroundStyle(item.isChecked ? Theme.textTertiary : Theme.text)
                    if !item.detailText.isEmpty {
                        Text(item.detailText)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer()
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
