import SwiftUI
import SwiftData

/// Everything in the kitchen, with the items that need using first pinned to the top.
struct PantryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PantryItem.name) private var items: [PantryItem]

    @State private var search = ""
    @State private var locationFilter: StorageLocation?
    @State private var showingAdd = false
    @State private var editing: PantryItem?
    @State private var showingScanner = false
    @State private var toast: String?

    private var filtered: [PantryItem] {
        items.filter { item in
            let matchesLocation = locationFilter == nil || item.location == locationFilter
            let matchesSearch = search.isEmpty || item.name.localizedCaseInsensitiveContains(search)
            return matchesLocation && matchesSearch
        }
    }

    private var useSoon: [PantryItem] {
        filtered
            .filter { $0.freshness.needsAttention }
            .sorted { ($0.daysUntilExpiry ?? Int.max) < ($1.daysUntilExpiry ?? Int.max) }
    }

    private var sections: [CategoryGroup<PantryItem>] {
        filtered.groupedByCategory { $0.category }
    }

    var body: some View {
        NavigationStack {
            List {
                if !useSoon.isEmpty && search.isEmpty {
                    Section {
                        ForEach(useSoon) { item in
                            row(item)
                        }
                    } header: {
                        Label("Use soon", systemImage: "clock.badge.exclamationmark")
                            .foregroundStyle(.orange)
                    }
                }

                ForEach(sections) { section in
                    Section("\(section.category.emoji) \(section.category.label)") {
                        ForEach(section.items) { item in
                            row(item)
                        }
                    }
                }
            }
            .overlay {
                if items.isEmpty {
                    emptyState
                } else if filtered.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            .searchable(text: $search, prompt: "Search your kitchen")
            .navigationTitle(locationFilter?.label ?? "Kitchen")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    locationMenu
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showingScanner = true
                    } label: {
                        Label("Scan groceries", systemImage: "camera.viewfinder")
                    }
                    Button {
                        showingAdd = true
                    } label: {
                        Label("Add item", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAdd) {
                PantryItemEditor(item: nil)
            }
            .sheet(item: $editing) { item in
                PantryItemEditor(item: item)
            }
            .sheet(isPresented: $showingScanner) {
                ScanGroceriesView()
            }
            .toast($toast)
        }
    }

    private func row(_ item: PantryItem) -> some View {
        Button {
            editing = item
        } label: {
            PantryRow(item: item)
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                context.delete(item)
            } label: {
                Label("Delete", systemImage: "trash")
            }
            Button {
                addToGroceries(item)
            } label: {
                Label("Need more", systemImage: "cart.badge.plus")
            }
            .tint(.green)
        }
    }

    private var locationMenu: some View {
        Menu {
            Picker("Show", selection: $locationFilter) {
                Text("Everywhere").tag(StorageLocation?.none)
                ForEach(StorageLocation.allCases) { location in
                    Label(location.label, systemImage: location.symbol)
                        .tag(StorageLocation?.some(location))
                }
            }
        } label: {
            Label(
                "Filter",
                systemImage: locationFilter == nil
                    ? "line.3.horizontal.decrease.circle"
                    : "line.3.horizontal.decrease.circle.fill"
            )
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Your kitchen is empty", systemImage: "refrigerator")
        } description: {
            Text("Add items by hand, scan a receipt or fridge photo, or put away groceries from your list.")
        } actions: {
            Button("Scan groceries") { showingScanner = true }
                .buttonStyle(.borderedProminent)
            Button("Add an item") { showingAdd = true }
        }
    }

    private func addToGroceries(_ item: PantryItem) {
        context.insert(GroceryItem(name: item.name, unit: item.unit, category: item.category, note: "Running low"))
        toast = "Added \(item.name) to your list"
    }
}

struct PantryRow: View {
    let item: PantryItem

    var body: some View {
        HStack(spacing: 12) {
            Text(item.category.emoji)
                .font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                Text("\(item.quantityText) · \(item.location.label)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            FreshnessBadge(freshness: item.freshness)
        }
        .contentShape(Rectangle())
    }
}

struct FreshnessBadge: View {
    let freshness: Freshness

    var body: some View {
        if let text = freshness.badgeText {
            Text(text)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .foregroundStyle(freshness.color)
                .background(freshness.color.opacity(0.15), in: Capsule())
        }
    }
}
