import SwiftUI
import SwiftData
import PhotosUI
import UIKit

/// Photo of a receipt, haul or fridge → items pinned on the photo → reviewed → added to the kitchen.
/// Present it full screen.
struct ScanGroceriesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var photoItem: PhotosPickerItem?
    @State private var showingCamera = false
    @State private var image: UIImage?
    @State private var usingSample = false
    @State private var scanned: [ScannedItem] = []
    @State private var summary = ""
    @State private var isScanning = false
    @State private var showPins = false
    @State private var expanded = false
    @State private var errorMessage: String?

    private var membership: Membership { .shared }
    private var selectedCount: Int { scanned.filter(\.include).count }
    private var cameraAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }
    private var hasPhoto: Bool { image != nil || usingSample }

    var body: some View {
        Group {
            if hasPhoto {
                photoScreen
            } else {
                startScreen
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

    // MARK: Start

    private var startScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 40, height: 40)
                        .background(Theme.card, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                Spacer()
            }

            SmallCaps("Photo scan")
                .padding(.top, 24)
            Text("Scan groceries")
                .font(Theme.title())
                .foregroundStyle(Theme.ink)
            Text("Snap a receipt, your haul on the counter, or the inside of the fridge. Kitchen Brain lists what it finds and how long each thing keeps.")
                .font(.system(size: 16))
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)

            HStack(spacing: 10) {
                ScanKindTile(symbol: "doc.text", title: "Receipt")
                ScanKindTile(symbol: "bag", title: "Haul")
                ScanKindTile(symbol: "refrigerator", title: "Fridge")
            }
            .padding(.top, 24)

            Spacer(minLength: 24)

            VStack(spacing: 10) {
                if cameraAvailable {
                    Button {
                        showingCamera = true
                    } label: {
                        Label("Take a Photo", systemImage: "camera")
                    }
                    .buttonStyle(.accentPill)
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Choose from Photos", systemImage: "photo.on.rectangle")
                }
                .buttonStyle(.outlinePill)
                Button("Try the Sample Fridge", action: scanSample)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.accentText)
                    .frame(height: 44)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(Theme.bg.ignoresSafeArea())
    }

    // MARK: Photo and results

    private var photoScreen: some View {
        VStack(spacing: 0) {
            ScanPhotoArea(
                image: image,
                items: scanned,
                showPins: showPins && !isScanning,
                isScanning: isScanning
            )
            .ignoresSafeArea(edges: .top)
            .overlay(alignment: .topLeading) {
                GlassCircleButton(symbol: "xmark", label: "Close") { dismiss() }
                    .padding(.leading, 16)
                    .padding(.top, 4)
            }

            if !isScanning && !scanned.isEmpty {
                resultsSheet
                    .padding(.top, -26)
                    .transition(.move(edge: .bottom))
            }
        }
        .background(Color.black.ignoresSafeArea())
        .animation(.spring(duration: 0.35), value: isScanning)
        .animation(.spring(duration: 0.35), value: expanded)
    }

    private var resultsSheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule()
                .fill(Theme.inkTertiary.opacity(0.5))
                .frame(width: 36, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)

            HStack(alignment: .firstTextBaseline) {
                Text("\(scanned.count) Items Found")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button(expanded ? "Done" : "Review") { expanded.toggle() }
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Theme.accentText)
            }
            .padding(.top, 10)
            Text(subtitle)
                .font(.system(size: 15))
                .foregroundStyle(Theme.inkSecondary)
                .padding(.top, 2)

            ScrollView {
                VStack(spacing: 0) {
                    ForEach($scanned) { $item in
                        Button {
                            item.include.toggle()
                        } label: {
                            ScannedItemRow(item: item)
                        }
                        .buttonStyle(.plain)
                        if item.id != scanned.last?.id {
                            Rectangle()
                                .fill(Theme.line)
                                .frame(height: 1)
                                .padding(.leading, 70)
                        }
                    }
                }
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.top, 14)
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)

            Button(selectedCount == 0 ? "Choose Items to Add" : "Add \(selectedCount) to Kitchen", action: addSelected)
                .buttonStyle(.darkPill)
                .disabled(selectedCount == 0)
                .padding(.top, 4)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .containerRelativeFrame(.vertical) { length, _ in
            length * (expanded ? 0.8 : 0.5)
        }
        .background(
            Theme.bg,
            in: UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous)
        )
        .background(alignment: .bottom) {
            Theme.bg
                .frame(height: 60)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var subtitle: String {
        let soon = scanned.filter { (1...2).contains($0.shelfLifeDays) }.count
        if soon > 0 {
            return soon == 1 ? "1 needs using soon. Tap any item to leave it out." : "\(soon) need using soon. Tap any item to leave it out."
        }
        return summary.isEmpty ? "Tap any item to leave it out." : summary
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    // MARK: Actions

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

    private func scan(_ photo: UIImage) {
        guard let jpeg = ImagePrep.jpegForUpload(photo) else {
            errorMessage = "That photo couldn't be prepared for upload."
            return
        }
        image = photo
        usingSample = false
        runScan(jpeg: jpeg, pinsAllowed: true)
    }

    private func scanSample() {
        image = nil
        usingSample = true
        // The sample photo already has its labels, so no pins on top. With a real key, Claude reads it too.
        let jpeg = KitchenAI.isUsingDemo ? nil : UIImage(named: ScanPhotoArea.sampleAsset).flatMap { ImagePrep.jpegForUpload($0) }
        runScan(jpeg: jpeg, pinsAllowed: false)
    }

    private func runScan(jpeg: Data?, pinsAllowed: Bool) {
        if let reason = membership.paywallReason(for: .photoScan) {
            errorMessage = reason.message
            return
        }
        scanned = []
        summary = ""
        expanded = false
        showPins = false
        isScanning = true
        Task {
            do {
                let ai = KitchenAI.make()
                let result = try await ai.scanGroceries(jpeg: jpeg)
                if !ai.isDemo {
                    membership.charge(.photoScan)
                }
                scanned = result.items
                summary = result.summary
                // Demo answers describe the sample photo, so their positions don't fit the user's own photo.
                showPins = pinsAllowed && !ai.isDemo
                if result.items.isEmpty {
                    errorMessage = "No groceries found in that photo. Try a clearer shot."
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            isScanning = false
            if scanned.isEmpty {
                image = nil
                usingSample = false
            }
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

/// The scanned photo filling the screen, with a pin on each item Claude located.
struct ScanPhotoArea: View {
    static let sampleAsset = "scan-sample-fridge"

    let image: UIImage?
    let items: [ScannedItem]
    let showPins: Bool
    let isScanning: Bool

    private var pixelSize: CGSize {
        image?.size ?? UIImage(named: Self.sampleAsset)?.size ?? CGSize(width: 1, height: 1)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                photo
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()

                if showPins {
                    ForEach(items) { item in
                        if let point = item.pinPosition, let placed = place(point, in: proxy.size) {
                            ScanPin(item: item)
                                .fixedSize()
                                .position(placed)
                                .opacity(item.include ? 1 : 0.45)
                        }
                    }
                }

                if isScanning {
                    Color.black.opacity(0.35)
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(Theme.ink)
                        Text("Reading your groceries…")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial, in: Capsule())
                }
            }
        }
        .background(Color.black)
    }

    @ViewBuilder
    private var photo: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            Image(Self.sampleAsset)
                .resizable()
                .scaledToFill()
        }
    }

    /// Maps a 0–1 point in the photo to the screen, accounting for the aspect-fill crop.
    private func place(_ point: CGPoint, in frame: CGSize) -> CGPoint? {
        let size = pixelSize
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = max(frame.width / size.width, frame.height / size.height)
        let shown = CGSize(width: size.width * scale, height: size.height * scale)
        let x = (frame.width - shown.width) / 2 + point.x * shown.width
        let y = (frame.height - shown.height) / 2 + point.y * shown.height
        guard x >= 24, x <= frame.width - 24, y >= 60, y <= frame.height - 40 else { return nil }
        return CGPoint(x: x, y: y)
    }
}

/// "Salmon · use tomorrow" label on the photo.
struct ScanPin: View {
    let item: ScannedItem

    private var urgent: Bool { (1...2).contains(item.shelfLifeDays) }

    private var text: String {
        if item.shelfLifeDays == 1 {
            return "\(item.name) · use tomorrow"
        }
        if item.quantity > 1 && item.unit.isEmpty {
            return "\(item.name) · \(Quantity.format(item.quantity, unit: ""))"
        }
        return item.name
    }

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(urgent ? Theme.accent : Color.white)
                .frame(width: 10, height: 10)
                .overlay(Circle().strokeBorder(Color.white, lineWidth: urgent ? 2 : 0))
            Text(text)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.white)
        }
        .padding(.leading, 7)
        .padding(.trailing, 11)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.5), in: Capsule())
    }
}

/// One found item in the results sheet.
struct ScannedItemRow: View {
    let item: ScannedItem

    private var urgent: Bool { (1...2).contains(item.shelfLifeDays) }

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: item.foodCategory, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Theme.ink)
                Text(item.detailLine)
                    .font(.system(size: 13))
                    .foregroundStyle(urgent ? Theme.accentText : Theme.inkSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            CheckCircle(isOn: item.include)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(item.include ? .isSelected : [])
    }
}

/// Small white tile on the scan start screen.
struct ScanKindTile: View {
    let symbol: String
    let title: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(Theme.accentText)
                .frame(width: 44, height: 44)
                .background(Theme.accentSoft, in: Circle())
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.ink)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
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
