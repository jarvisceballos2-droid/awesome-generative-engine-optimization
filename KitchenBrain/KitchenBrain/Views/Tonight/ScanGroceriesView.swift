import SwiftUI
import SwiftData
import PhotosUI
import UIKit

/// Photo of a receipt, haul or fridge → reviewed list → fridge.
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
    private var isDemo: Bool { KitchenAI.isUsingDemo }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Snap it,\nwe'll sort it.")
                        .font(Brand.font(40, .heavy))
                        .tracking(-1.4)
                        .foregroundStyle(Theme.text)

                    Text("A receipt, your grocery haul, or the inside of the fridge. Kitchen Brain lists what it sees and how long each thing keeps.")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.textSecondary)

                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 200)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }

                    VStack(spacing: 10) {
                        if cameraAvailable {
                            Button {
                                showingCamera = true
                            } label: {
                                Label("Take a photo", systemImage: "camera.fill")
                            }
                            .buttonStyle(.pill)
                        }
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label("Choose from Photos", systemImage: "photo.on.rectangle")
                        }
                        .buttonStyle(.outlinePill)
                        if isDemo {
                            Button {
                                runScan(jpeg: nil)
                            } label: {
                                Label("Try a sample scan", systemImage: "sparkles")
                            }
                            .buttonStyle(.pill(fill: Theme.sky, ink: Theme.onSky))
                        }
                    }
                    .disabled(isScanning)

                    if isScanning {
                        HStack(spacing: 12) {
                            ProgressView()
                                .tint(Theme.text)
                            Text("Reading your groceries…")
                                .font(Brand.font(16, .semibold))
                                .foregroundStyle(Theme.text)
                        }
                        .surfaceCard()
                    }

                    if !scanned.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionTitle(title: "Found", detail: "\(selectedCount) of \(scanned.count) selected")
                            VStack(spacing: 0) {
                                ForEach($scanned) { $item in
                                    ScannedItemRow(item: $item)
                                        .padding(.vertical, 10)
                                    if item.id != scanned.last?.id {
                                        Rectangle()
                                            .fill(Theme.line)
                                            .frame(height: 1)
                                    }
                                }
                            }
                            .surfaceCard(padding: 14)
                            if !summary.isEmpty {
                                Text(summary)
                                    .font(.system(size: 13))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(Theme.bg)
            .navigationTitle("Scan groceries")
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
            .alert("Couldn't scan that", isPresented: errorIsPresented) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .presentationBackground(Theme.bg)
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
        image = photo
        guard let jpeg = ImagePrep.jpegForUpload(photo) else {
            errorMessage = "That photo couldn't be prepared for upload."
            return
        }
        runScan(jpeg: jpeg)
    }

    @MainActor
    private func runScan(jpeg: Data?) {
        if let reason = membership.paywallReason(for: .photoScan) {
            errorMessage = reason.message
            return
        }
        scanned = []
        summary = ""
        isScanning = true
        Task {
            do {
                let ai = KitchenAI.make()
                let result = try await ai.scanGroceries(jpeg: jpeg)
                if !ai.isDemo {
                    membership.charge(.photoScan)
                }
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
                CategoryBadge(category: item.foodCategory, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(Brand.font(16, .semibold))
                        .foregroundStyle(Theme.text)
                    Text(detail)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .tint(Theme.coral)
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
