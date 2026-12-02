import SwiftUI
import SwiftData
import PhotosUI
import UIKit

/// Photo of a receipt, haul or fridge → reviewed list → kitchen inventory.
struct ScanGroceriesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var photoItem: PhotosPickerItem?
    @State private var showingCamera = false
    @State private var image: UIImage?
    @State private var scanned: [ScannedItem] = []
    @State private var summary = ""
    @State private var isScanning = false
    @State private var errorMessage: String?

    private var membership: Membership { .shared }
    private var selectedCount: Int { scanned.filter(\.include).count }
    private var cameraAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 14) {
                        if let image {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(height: 200)
                                .frame(maxWidth: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        } else {
                            Text("Snap a receipt, your grocery haul or the inside of your fridge. Kitchen Brain lists what it sees and estimates how long each item keeps.")
                                .font(.subheadline)
                                .foregroundStyle(Theme.inkSecondary)
                        }

                        if cameraAvailable {
                            Button {
                                showingCamera = true
                            } label: {
                                Label("Take a photo", systemImage: "camera")
                            }
                            .buttonStyle(.primary)
                        }
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label("Choose from Photos", systemImage: "photo.on.rectangle")
                        }
                        .buttonStyle(.secondary)

                        Text("Each scan uses \(AIFeature.photoScan.credits) credits · \(membership.creditsRemaining) left")
                            .font(.caption)
                            .foregroundStyle(Theme.inkTertiary)
                    }
                    .surfaceCard()
                    .disabled(isScanning)

                    if isScanning {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Reading your photo…")
                                .foregroundStyle(Theme.inkSecondary)
                        }
                        .surfaceCard()
                    }

                    if !scanned.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionLabel(title: "Found", detail: "\(selectedCount) of \(scanned.count) selected")
                            VStack(spacing: 0) {
                                ForEach($scanned) { $item in
                                    ScannedItemRow(item: $item)
                                        .padding(.vertical, 10)
                                    if item.id != scanned.last?.id {
                                        Rectangle()
                                            .fill(Theme.hairline)
                                            .frame(height: 1)
                                    }
                                }
                            }
                            .surfaceCard(padding: 14)
                            if !summary.isEmpty {
                                Text(summary)
                                    .font(.footnote)
                                    .foregroundStyle(Theme.inkTertiary)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(Theme.paper)
            .navigationTitle("Scan Groceries")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(selectedCount == 0 ? "Add" : "Add \(selectedCount)") { addSelected() }
                        .fontWeight(.semibold)
                        .disabled(selectedCount == 0)
                }
            }
            .onChange(of: photoItem) { _, newItem in
                Task { await loadPhoto(newItem) }
            }
            .fullScreenCover(isPresented: $showingCamera) {
                CameraPicker(isPresented: $showingCamera) { photo in
                    scan(photo)
                }
                .ignoresSafeArea()
            }
            .alert("Couldn't scan that photo", isPresented: errorIsPresented) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    @MainActor
    private func loadPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        // Clear the selection so picking the same photo again (e.g. after an error) triggers a new scan.
        photoItem = nil
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let photo = UIImage(data: data) else {
                errorMessage = "That photo couldn't be opened."
                return
            }
            scan(photo)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func scan(_ photo: UIImage) {
        if let reason = membership.paywallReason(for: .photoScan) {
            errorMessage = reason.message
            return
        }
        image = photo
        scanned = []
        summary = ""
        guard let jpeg = ImagePrep.jpegForUpload(photo) else {
            errorMessage = "That photo couldn't be prepared for upload."
            return
        }
        isScanning = true
        Task {
            do {
                let ai = try KitchenAI.make()
                let result = try await ai.scanGroceries(jpeg: jpeg)
                membership.charge(.photoScan)
                withAnimation {
                    scanned = result.items
                    summary = result.summary
                }
                if result.items.isEmpty {
                    errorMessage = "No groceries found in that photo. Try a clearer shot."
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            isScanning = false
        }
    }

    private func addSelected() {
        for item in scanned where item.include {
            KitchenStore.stock(
                name: item.name,
                quantity: item.quantity > 0 ? item.quantity : 1,
                unit: item.unit,
                category: item.foodCategory,
                location: item.storage,
                shelfLifeDays: item.shelfLifeDays,
                in: context
            )
        }
        dismiss()
    }
}

struct ScannedItemRow: View {
    @Binding var item: ScannedItem

    private var detail: String {
        var parts = [Quantity.format(item.quantity, unit: item.unit), item.storage.label]
        if item.shelfLifeDays > 0 {
            parts.append("keeps ~\(item.shelfLifeDays) days")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Toggle(isOn: $item.include) {
            HStack(spacing: 12) {
                CategoryBadge(category: item.foodCategory, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(Theme.ink)
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSecondary)
                }
            }
        }
        .tint(Theme.basil)
    }
}

/// Wraps the system camera for SwiftUI.
struct CameraPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    var onCapture: (UIImage) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker

        init(parent: CameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let photo = info[.originalImage] as? UIImage {
                parent.onCapture(photo)
            }
            parent.isPresented = false
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.isPresented = false
        }
    }
}
