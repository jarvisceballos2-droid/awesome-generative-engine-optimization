import SwiftUI
import SwiftData

/// Everything in the kitchen. Food that needs eating soon shows as colored tiles up top.
struct FridgeView: View {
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

    private var useFirst: [PantryItem] {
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
                Section {
                    header
                    if !items.isEmpty {
                        searchField
                        filterChips
                    }
                    if !useFirst.isEmpty {
                        useFirstGrid
                    }
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))

                ForEach(sections) { section in
                    Section {
                        HStack(spacing: 8) {
                            Image(systemName: section.category.symbol)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(section.category.tint)
                            Text(section.category.label)
                                .font(Brand.font(17, .heavy))
                                .foregroundStyle(Theme.text)
                            Spacer()
                            Text("\(section.items.count)")
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .padding(.top, 14)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 0, trailing: 16))

                        ForEach(section.items) { item in
                            row(item)
                        }
                    }
                }

                if !items.isEmpty && filtered.isEmpty {
                    Text(search.isEmpty ? "Nothing stored there." : "Nothing matches \u{201C}\(search)\u{201D}.")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 30)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .kitchenBackground()
            .overlay {
                if items.isEmpty {
                    EmptyState(
                        symbol: "refrigerator",
                        title: "Your fridge is empty",
                        message: "Snap a receipt or the inside of your fridge, or add things by hand."
                    ) {
                        VStack(spacing: 10) {
                            Button("Scan groceries", action: openScanner)
                                .buttonStyle(.pill)
                            Button("Add an item") { showingAdd = true }
                                .buttonStyle(.outlinePill)
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .toolbar(.hidden, for: .navigationBar)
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

    // MARK: Pieces

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            ScreenTitle(title: "Fridge") {
                Text(items.count == 1 ? "1 thing" : "\(items.count) things")
                    .font(Brand.font(14, .regular))
                    .foregroundStyle(Theme.textSecondary)
            }
            CircleIconButton(symbol: "camera.viewfinder", label: "Scan groceries", action: openScanner)
                .scaleEffect(0.8)
            CircleIconButton(symbol: "plus", label: "Add item") {
                showingAdd = true
            }
            .scaleEffect(0.8)
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.textSecondary)
            TextField("Search your kitchen", text: $search)
                .foregroundStyle(Theme.text)
                .submitLabel(.search)
            if !search.isEmpty {
                Button {
                    search = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Theme.surface, in: Capsule())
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
        }
    }

    private var useFirstGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Use first", detail: "\(useFirst.count)")
                .padding(.top, 8)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(useFirst) { item in
                    Button {
                        editing = item
                    } label: {
                        FoodTile(item: item)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func row(_ item: PantryItem) -> some View {
        Button {
            editing = item
        } label: {
            HStack(spacing: 12) {
                CategoryBadge(category: item.category, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(Brand.font(16, .semibold))
                        .foregroundStyle(Theme.text)
                    Text("\(item.quantityText) · \(item.location.label)")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 8)
                FreshnessTag(freshness: item.freshness)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Theme.bg)
        .listRowSeparatorTint(Theme.line)
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                context.delete(item)
            } label: {
                Label("Delete", systemImage: "trash")
            }
            Button {
                addToList(item)
            } label: {
                Label("Need more", systemImage: "cart.badge.plus")
            }
            .tint(Theme.herb)
        }
    }

    // MARK: Actions

    private func openScanner() {
        if let reason = membership.paywallReason(for: .photoScan) {
            paywall = reason
        } else {
            showingScanner = true
        }
    }

    private func addToList(_ item: PantryItem) {
        context.insert(GroceryItem(name: item.name, unit: item.unit, category: item.category, note: "Running low"))
        toast = "\(item.name) is on your list"
    }
}
