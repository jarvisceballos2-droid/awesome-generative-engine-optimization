import SwiftUI
import SwiftData

/// The shopping list, grouped by aisle. Checked items can be put away into the kitchen in one tap.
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
                    HStack(spacing: 12) {
                        Image(systemName: "plus")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.basil)
                            .frame(width: 26, height: 26)
                        TextField("Add an item, like 2 lb chicken thighs", text: $newItemText)
                            .focused($addFieldFocused)
                            .submitLabel(.done)
                            .onSubmit(addTypedItem)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(Theme.surface)
                }

                if items.isEmpty {
                    Section {
                        EmptyState(
                            symbol: "checklist",
                            title: "Nothing to buy",
                            message: "Type above, swipe left on anything in your kitchen, or send a recipe's missing ingredients here."
                        )
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                    }
                }

                ForEach(sections) { section in
                    Section {
                        ForEach(section.items) { item in
                            GroceryRow(item: item)
                                .listRowBackground(Theme.surface)
                                .listRowSeparatorTint(Theme.hairline)
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                context.delete(section.items[index])
                            }
                        }
                    } header: {
                        SectionLabel(title: section.category.label, detail: "\(section.items.count)")
                    }
                }

                if !inCart.isEmpty {
                    Section {
                        ForEach(inCart) { item in
                            GroceryRow(item: item)
                                .listRowBackground(Theme.surface)
                                .listRowSeparatorTint(Theme.hairline)
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                context.delete(inCart[index])
                            }
                        }
                    } header: {
                        SectionLabel(title: "In the cart", detail: "\(inCart.count)")
                    }

                    Section {
                        Button(action: putAway) {
                            Label("Put \(inCart.count) away in the kitchen", systemImage: "refrigerator")
                        }
                        .buttonStyle(.primary)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    } footer: {
                        Text("Adds them to your kitchen with a typical expiration date.")
                            .foregroundStyle(Theme.inkTertiary)
                    }
                }
            }
            .paperBackground()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("List")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ShareLink(item: shareText) {
                            Label("Share list", systemImage: "square.and.arrow.up")
                        }
                        .disabled(toBuy.isEmpty)
                        Button(action: putAway) {
                            Label("Put away checked items", systemImage: "refrigerator")
                        }
                        .disabled(inCart.isEmpty)
                        Button(role: .destructive, action: clearChecked) {
                            Label("Remove checked items", systemImage: "trash")
                        }
                        .disabled(inCart.isEmpty)
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                }
            }
            .toast($toast)
        }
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
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(item.isChecked ? Theme.basil : Color.clear)
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(item.isChecked ? Theme.basil : Theme.inkTertiary, lineWidth: 1.5)
                    if item.isChecked {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.onBasil)
                    }
                }
                .frame(width: 24, height: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.body.weight(.medium))
                        .strikethrough(item.isChecked, color: Theme.inkTertiary)
                        .foregroundStyle(item.isChecked ? Theme.inkTertiary : Theme.ink)
                    if !item.detailText.isEmpty {
                        Text(item.detailText)
                            .font(.footnote)
                            .foregroundStyle(Theme.inkSecondary)
                    }
                }
                Spacer()
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
