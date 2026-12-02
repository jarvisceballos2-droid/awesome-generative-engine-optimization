import SwiftUI
import SwiftData

/// Add a new kitchen item (`item == nil`) or edit an existing one.
struct PantryItemEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let item: PantryItem?

    @State private var name = ""
    @State private var quantity = 1.0
    @State private var unit = ""
    @State private var category: FoodCategory = .other
    @State private var location: StorageLocation = .pantry
    @State private var hasExpiry = false
    @State private var expiresOn = Calendar.current.date(byAdding: .day, value: 7, to: .now) ?? .now
    @State private var notes = ""
    /// Fill in details from the name until the user sets category, storage or expiry themselves.
    @State private var autoFill = true
    @State private var loaded = false

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        CategoryBadge(category: category, size: 40)
                        TextField("What is it?", text: $name)
                            .font(.title3.weight(.medium))
                            .onChange(of: name) { _, newValue in
                                guessDetails(from: newValue)
                            }
                    }
                    .padding(.vertical, 4)
                    HStack {
                        Text("Amount")
                            .foregroundStyle(Theme.inkSecondary)
                        Spacer()
                        TextField("1", value: $quantity, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 56)
                        TextField("unit", text: $unit)
                            .textInputAutocapitalization(.never)
                            .frame(width: 70)
                        Stepper("Amount", value: $quantity, in: 0...999, step: 1)
                            .labelsHidden()
                    }
                }
                .listRowBackground(Theme.surface)

                Section {
                    Picker("Category", selection: userEdit($category)) {
                        ForEach(FoodCategory.allCases) { category in
                            Label(category.label, systemImage: category.symbol).tag(category)
                        }
                    }
                    Picker("Stored in", selection: userEdit($location)) {
                        ForEach(StorageLocation.allCases) { location in
                            Label(location.label, systemImage: location.symbol).tag(location)
                        }
                    }
                } header: {
                    SectionLabel(title: "Where it goes")
                }
                .listRowBackground(Theme.surface)

                Section {
                    Toggle("Expiration date", isOn: userEdit($hasExpiry).animation())
                        .tint(Theme.basil)
                    if hasExpiry {
                        DatePicker("Good until", selection: userEdit($expiresOn), displayedComponents: .date)
                    }
                } header: {
                    SectionLabel(title: "Freshness")
                } footer: {
                    if item == nil && autoFill && hasExpiry {
                        Text("Estimated from the kind of food. Adjust it if you know better.")
                            .foregroundStyle(Theme.inkTertiary)
                    }
                }
                .listRowBackground(Theme.surface)

                Section {
                    TextField("Optional", text: $notes, axis: .vertical)
                } header: {
                    SectionLabel(title: "Notes")
                }
                .listRowBackground(Theme.surface)

                if let item {
                    Section {
                        Button("Remove from kitchen", role: .destructive) {
                            context.delete(item)
                            dismiss()
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .listRowBackground(Theme.surface)
                }
            }
            .paperBackground()
            .navigationTitle(item == nil ? "Add to Kitchen" : "Edit Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                        .disabled(trimmedName.isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let item else { return }
        name = item.name
        quantity = item.quantity
        unit = item.unit
        category = item.category
        location = item.location
        hasExpiry = item.expiresOn != nil
        if let date = item.expiresOn {
            expiresOn = date
        }
        notes = item.notes
    }

    /// Wraps a binding so a change made by the user turns off auto-fill.
    private func userEdit<Value>(_ binding: Binding<Value>) -> Binding<Value> {
        Binding(
            get: { binding.wrappedValue },
            set: { newValue in
                binding.wrappedValue = newValue
                autoFill = false
            }
        )
    }

    /// While adding, fill in category, storage and a typical expiry from the name.
    private func guessDetails(from newName: String) {
        guard item == nil, autoFill else { return }
        let guess = CategoryGuesser.guess(newName)
        category = guess
        location = guess.defaultLocation
        if let days = guess.typicalShelfLifeDays,
           let date = Calendar.current.date(byAdding: .day, value: days, to: .now) {
            hasExpiry = true
            expiresOn = date
        } else {
            hasExpiry = false
        }
    }

    private func save() {
        let expiry = hasExpiry ? expiresOn : nil
        if let item {
            item.name = trimmedName
            item.quantity = quantity
            item.unit = unit
            item.category = category
            item.location = location
            item.expiresOn = expiry
            item.notes = notes
        } else {
            let newItem = PantryItem(
                name: trimmedName,
                quantity: quantity,
                unit: unit,
                category: category,
                location: location,
                expiresOn: expiry,
                notes: notes
            )
            context.insert(newItem)
        }
        dismiss()
    }
}
