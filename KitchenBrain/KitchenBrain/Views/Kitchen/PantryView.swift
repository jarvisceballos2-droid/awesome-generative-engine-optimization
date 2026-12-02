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
    @State private var paywall: PaywallReason?
    @State private var toast: String?

    private var membership: Membership { .shared }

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
                if !items.isEmpty {
                    Section {
                        filterChips
                            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                }

                if !useSoon.isEmpty && search.isEmpty {
                    Section {
                        ForEach(useSoon) { item in
                            row(item)
                        }
                    } header: {
                        SectionLabel(title: "Use soon", detail: "\(useSoon.count)")
                    }
                }

                ForEach(sections) { section in
                    Section {
                        ForEach(section.items) { item in
                            row(item)
                        }
                    } header: {
                        SectionLabel(title: section.category.label, detail: "\(section.items.count)")
                    }
                }
            }
            .paperBackground()
            .overlay {
                if items.isEmpty {
                    EmptyState(
                        symbol: "refrigerator",
                        title: "Your kitchen is empty",
                        message: "Add what you have by hand, or scan a receipt or a photo of your fridge."
                    ) {
                        VStack(spacing: 10) {
                            Button("Scan groceries", action: openScanner)
                                .buttonStyle(.primary)
                            Button("Add an item") { showingAdd = true }
                                .buttonStyle(.secondary)
                        }
                    }
                } else if filtered.isEmpty {
                    EmptyState(
                        symbol: "magnifyingglass",
                        title: "Nothing here",
                        message: search.isEmpty ? "No items stored in this spot." : "No items match \u{201C}\(search)\u{201D}."
                    )
                }
            }
            .searchable(text: $search, prompt: "Search your kitchen")
            .navigationTitle("Kitchen")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(action: openScanner) {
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
            .sheet(item: $paywall) { reason in
                PlansView(reason: reason)
            }
            .toast($toast)
        }
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(title: "All", isSelected: locationFilter == nil) {
                    locationFilter = nil
                }
                ForEach(StorageLocation.allCases) { location in
                    Chip(title: location.label, symbol: location.symbol, isSelected: locationFilter == location) {
                        locationFilter = location
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func row(_ item: PantryItem) -> some View {
        Button {
            editing = item
        } label: {
            PantryRow(item: item)
        }
        .buttonStyle(.plain)
        .listRowBackground(Theme.surface)
        .listRowSeparatorTint(Theme.hairline)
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
            .tint(Theme.basil)
        }
    }

    private func openScanner() {
        if let reason = membership.paywallReason(for: .photoScan) {
            paywall = reason
        } else {
            showingScanner = true
        }
    }

    private func addToGroceries(_ item: PantryItem) {
        context.insert(GroceryItem(name: item.name, unit: item.unit, category: item.category, note: "Running low"))
        toast = "\(item.name) added to your list"
    }
}

struct PantryRow: View {
    let item: PantryItem

    var body: some View {
        HStack(spacing: 12) {
            CategoryBadge(category: item.category)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.ink)
                Text("\(item.quantityText) · \(item.location.label)")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
            }
            Spacer(minLength: 8)
            FreshnessTag(freshness: item.freshness)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }
}
