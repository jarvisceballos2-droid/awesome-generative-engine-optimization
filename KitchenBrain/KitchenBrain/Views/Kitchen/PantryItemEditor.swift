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
    /// The category last picked automatically from the name; once the user picks another, we stop guessing.
    @State private var autoCategory: FoodCategory = .other
    @State private var loaded = false

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .onChange(of: name) { _, newValue in
                            guessDetails(from: newValue)
                        }
                    HStack {
                        TextField("Qty", value: $quantity, format: .number)
                            .keyboardType(.decimalPad)
                            .frame(width: 70)
                        Stepper("Quantity", value: $quantity, in: 0...999, step: 1)
                            .labelsHidden()
                        TextField("Unit (lb, pack…)", text: $unit)
                            .textInputAutocapitalization(.never)
                    }
                }

                Section {
                    Picker("Category", selection: $category) {
                        ForEach(FoodCategory.allCases) { category in
                            Text("\(category.emoji) \(category.label)").tag(category)
                        }
                    }
                    Picker("Stored in", selection: $location) {
                        ForEach(StorageLocation.allCases) { location in
                            Label(location.label, systemImage: location.symbol).tag(location)
                        }
                    }
                }

                Section {
                    Toggle("Expiration date", isOn: $hasExpiry.animation())
                    if hasExpiry {
                        DatePicker("Good until", selection: $expiresOn, displayedComponents: .date)
                    }
                }

                Section("Notes") {
                    TextField("Optional", text: $notes, axis: .vertical)
                }

                if let item {
                    Section {
                        Button("Delete Item", role: .destructive) {
                            context.delete(item)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(item == nil ? "Add to Kitchen" : "Edit Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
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

    /// While adding, fill in category, storage and a typical expiry from the name.
    private func guessDetails(from newName: String) {
        guard item == nil, category == autoCategory else { return }
        let guess = CategoryGuesser.guess(newName)
        autoCategory = guess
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
