import SwiftUI
import SwiftData

/// Everything in the kitchen, by aisle, with what to use soon up top.
struct KitchenView: View {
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
        List {
            Section {
                header
                if !items.isEmpty {
                    SearchField(prompt: "Search your kitchen", text: $search)
                    filterChips
                }
                if !useSoon.isEmpty {
                    useSoonStrip
                        .padding(.top, 8)
                }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))

            ForEach(sections) { section in
                Section {
                    ForEach(section.items) { item in
                        row(item)
                    }
                } header: {
                    GroupHeader(title: section.category.label, detail: "\(section.items.count)")
                }
            }

            if !items.isEmpty && filtered.isEmpty {
                Text(search.isEmpty ? "Nothing stored there." : "Nothing matches \u{201C}\(search)\u{201D}.")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 30)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .kitchenBackground()
        .overlay {
            if items.isEmpty {
                EmptyState(
                    symbol: "refrigerator",
                    title: "Your kitchen is empty",
                    message: "Snap a receipt or the inside of your fridge, or add things by hand."
                ) {
                    VStack(spacing: 10) {
                        Button("Scan Groceries", action: openScanner)
                            .buttonStyle(.accentPill)
                        Button("Add an Item") { showingAdd = true }
                            .buttonStyle(.outlinePill)
                    }
                }
                .padding(.top, 80)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .sheet(isPresented: $showingAdd) {
            PantryItemEditor(item: nil)
        }
        .sheet(item: $editing) { item in
            PantryItemEditor(item: item)
        }
        .fullScreenCover(isPresented: $showingScanner) {
            ScanGroceriesView()
        }
        .sheet(item: $paywall) { reason in
            PlansView(reason: reason)
        }
        .toast($toast)
    }

    // MARK: Pieces

    private var header: some View {
        ScreenHeader(eyebrow: items.count == 1 ? "1 thing on hand" : "\(items.count) things on hand", title: "Kitchen") {
            HStack(spacing: 8) {
                RoundIconButton(symbol: "camera.viewfinder", label: "Scan groceries", action: openScanner)
                RoundIconButton(symbol: "plus", label: "Add item", filled: true) {
                    showingAdd = true
                }
            }
            .padding(.bottom, 4)
        }
        .padding(.top, 8)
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

    private var useSoonStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Use Soon")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(useSoon.count)")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.inkSecondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(useSoon) { item in
                        Button {
                            editing = item
                        } label: {
                            UseSoonCard(item: item)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func row(_ item: PantryItem) -> some View {
        Button {
            editing = item
        } label: {
            HStack(spacing: 12) {
                CategoryIcon(category: item.category, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.system(size: 17))
                        .foregroundStyle(Theme.ink)
                    Text("\(item.quantityText) · \(item.location.label)")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.inkSecondary)
                }
                Spacer(minLength: 8)
                if let label = item.freshness.label {
                    Text(label)
                        .font(.system(size: 14, weight: item.freshness.needsAttention ? .medium : .regular))
                        .foregroundStyle(item.freshness.labelColor)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Theme.card)
        .listRowSeparatorTint(Theme.line)
        .alignmentGuide(.listRowSeparatorLeading) { dimensions in
            dimensions[.leading] + 52
        }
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
            .tint(Theme.accent)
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
        toast = "\(item.name) is on your Groceries"
    }
}

/// White card in "Use Soon".
struct UseSoonCard: View {
    let item: PantryItem

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CategoryIcon(category: item.category, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(item.freshness.label ?? item.quantityText)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(item.freshness.labelColor)
                    .lineLimit(1)
            }
        }
        .frame(width: 128, alignment: .leading)
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
