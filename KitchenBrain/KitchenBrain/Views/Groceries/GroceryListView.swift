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
                    HStack {
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(.tint)
                        TextField("Add an item, e.g. 2 lb chicken thighs", text: $newItemText)
                            .focused($addFieldFocused)
                            .submitLabel(.done)
                            .onSubmit(addTypedItem)
                    }
                }

                if items.isEmpty {
                    Section {
                        ContentUnavailableView(
                            "Your list is empty",
                            systemImage: "cart",
                            description: Text("Add items above, swipe on something in your kitchen, or let Kitchen Brain add what a recipe is missing.")
                        )
                    }
                    .listRowBackground(Color.clear)
                }

                ForEach(sections) { section in
                    Section("\(section.category.emoji) \(section.category.label)") {
                        ForEach(section.items) { item in
                            GroceryRow(item: item)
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
                        ForEach(inCart) { item in
                            GroceryRow(item: item)
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                context.delete(inCart[index])
                            }
                        }
                        Button(action: putAway) {
                            Label("Put away \(inCart.count) in the kitchen", systemImage: "refrigerator")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .listRowBackground(Color.clear)
                    } header: {
                        Text("In the cart")
                    } footer: {
                        Text("Putting items away adds them to your kitchen with a typical expiration date.")
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Groceries")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(item: shareText) {
                        Label("Share list", systemImage: "square.and.arrow.up")
                    }
                    .disabled(toBuy.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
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
        toast = bought.count == 1 ? "Put away 1 item" : "Put away \(bought.count) items"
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
            withAnimation {
                item.isChecked.toggle()
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: item.isChecked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isChecked ? Color.green : Color.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .strikethrough(item.isChecked)
                        .foregroundStyle(item.isChecked ? Color.secondary : Color.primary)
                    if !item.detailText.isEmpty {
                        Text(item.detailText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
