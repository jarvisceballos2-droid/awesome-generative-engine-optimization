// PilotGallery.swift
// Kitchen Brain, direction "Pilot": the component gallery, five still 393 x 852 light screens for CI's screenshot job
// (KB_SHOT=gallery-1 ... gallery-5, through ShotHarness). Package V0b. DEBUG only.
//
//   gallery-1  the black key at rest and pressed, secondary and quiet buttons, icon and back buttons, and the pilot at
//              rest, at 60% with two ticks lit, and seated
//   gallery-2  chips off and on, quick answers, person cards and pills, a who pill, the selected and lit treatments,
//              choice cards, and a vote card at rest and selected
//   gallery-3  the 05c hero with its crop, a DishRow, a 164 x 124 rail card, and DishTile for every DishMotif (72 pt
//              while they fit; past 14 motifs the rows under the card shrink together, 48 pt for 27)
//   gallery-4  a nav bar with step bars, a section header, freshness meters at each level and a fridge item, poll result
//              rows with plates, an empty state, EffectsRow, a toast and the tab bar
//   gallery-5  every PilotTextStyle by name, OvenMark at 28 and 120 pt, OvenGlow, Wordmark, Flame, and whether PilotFont
//              registered the four Figtree faces
//
// Nothing scrolls. Every pressed, selected and seated state comes from a flag or an initial value, never from a touch,
// so a shot is the same on every run. Photos and fridge crops are decoded off the main thread; until they land, the
// same frames show the photo-less tiles (dishes: their dish motif; kitchen items: their kitchen-item art).

#if DEBUG
import SwiftUI
import UIKit

struct PilotGallery: View {
    enum Page: String, CaseIterable {
        case controls = "gallery-1"
        case choices = "gallery-2"
        case dishes = "gallery-3"
        case chrome = "gallery-4"
        case type = "gallery-5"

        /// The pages that show a dish photo or a fridge crop.
        var usesArt: Bool {
            switch self {
            case .choices, .dishes, .chrome: return true
            case .controls, .type: return false
            }
        }
    }

    let page: Page
    @State private var art = GalleryArt()

    init(page: Page) {
        self.page = page
    }

    var body: some View {
        pageView
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(PilotColor.canvas.ignoresSafeArea())
            .pilotRoot()
            .task {
                guard page.usesArt else { return }
                art = await GalleryArt.load()
            }
    }

    @ViewBuilder private var pageView: some View {
        switch page {
        case .controls: GalleryControlsPage()
        case .choices: GalleryChoicesPage(art: art)
        case .dishes: GalleryDishesPage(art: art)
        case .chrome: GalleryChromePage(art: art)
        case .type: GalleryTypePage()
        }
    }
}

// MARK: - gallery-1: keys, buttons and the pilot

private struct GalleryControlsPage: View {
    @State private var seated = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            GallerySection("gallery-1 \u{00B7} The black key: at rest, pressed") {
                HStack(spacing: 12) {
                    Button("Continue") {}.buttonStyle(.pilotKey)
                    Button("Continue") {}.buttonStyle(PilotButtonStyle(kind: .key, showsPressed: true))
                }
            }
            GallerySection("Secondary") {
                Button("Ask the table") {}.buttonStyle(.pilotSecondary)
            }
            GallerySection("Small key, quiet, quiet secondary") {
                HStack(spacing: 8) {
                    Button {} label: { Label { Text("Scan") } icon: { PilotSymbol(.cameraSmall) } }
                        .buttonStyle(.pilotKey(.small))
                    Button("Same as Elena") {}.buttonStyle(.pilotQuiet(.small))
                    Button("Skip") {}.buttonStyle(.pilotQuiet(weight: .regular, tone: .secondary))
                }
            }
            GallerySection("Back and icon buttons") {
                HStack(spacing: 0) {
                    PilotBackButton(title: "Tonight") {}
                    Spacer(minLength: 8)
                    PilotIconButton(.share, label: "Share") {}
                    PilotIconButton(.more, label: "More") {}
                    PilotIconButton(.close, label: "Close") {}
                }
            }
            GallerySection("The pilot at rest") {
                PilotSlider("Cook this", seatedLabel: "Cooking", isSeated: $seated)
            }
            GallerySection("At 60%, two ticks lit") {
                PilotSliderStill("Cook this", seatedLabel: "Cooking", progress: 0.6)
            }
            GallerySection("Seated") {
                PilotSliderStill("Cook this", seatedLabel: "Cooking", progress: 1, isSeated: true)
            }
        }
        .padding(.horizontal, PilotLayout.margin)
        .padding(.top, 8)
    }
}

// MARK: - gallery-2: chips, people, selection and votes

private struct GalleryChoicesPage: View {
    let art: GalleryArt

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GallerySection("gallery-2 \u{00B7} Chips: off, on, removable, add, more") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        PilotChip("Kid") {}
                        PilotChip("Teen") {}
                        PilotChip("Adult", isOn: true) {}
                        PilotChip("65+") {}
                    }
                    HStack(spacing: 8) {
                        PilotChip("Mushrooms", kind: .removable) {}
                        PilotChip("Add", kind: .add) {}
                        PilotChip("More", kind: .more) {}
                    }
                }
            }
            GallerySection("Quick answers: off, on") {
                HStack(spacing: 8) {
                    QuickAnswerChip(.notEating, isOn: false) {}
                    QuickAnswerChip(.alreadyAte, isOn: true) {}
                }
            }
            GallerySection("Person cards") {
                HStack(alignment: .top, spacing: 12) {
                    PersonCard(name: "Rosa", detail: "65 or older", tint: GalleryPeople.rosa.tint) {}
                    PersonCard(name: "Mateo", detail: "16 years old", tint: GalleryPeople.mateo.tint) {}
                }
            }
            GallerySection("Person pills, a who pill, selected, lit") {
                HStack(spacing: 8) {
                    PersonPill(name: "Elena", tint: GalleryPeople.elena.tint, isSelected: false) {}
                    PersonPill(name: "Lucy", tint: GalleryPeople.lucy.tint, isSelected: true) {}
                    WhoPill(name: "Dad", tint: GalleryPeople.dad.tint)
                    Spacer(minLength: 0)
                    GallerySelectedSwatch()
                    GalleryLitSwatch()
                }
            }
            GallerySection("Choice cards: selected, at rest") {
                HStack(alignment: .top, spacing: 12) {
                    ChoiceCard("Vegetarian", detail: "No meat or fish", isSelected: true) {}
                    ChoiceCard("Pescatarian", detail: "Fish, but no meat", isSelected: false) {}
                }
            }
            GallerySection("Vote cards: at rest, mine") {
                GalleryVotes(beef: art.beefMedia)
            }
        }
        .padding(.horizontal, PilotLayout.margin)
        .padding(.top, 4)
    }
}

/// 06b: Rosa's dish at rest, and Mateo's vote, the one selected card (it starts selected, so nothing plays).
private struct GalleryVotes: View {
    let beef: DishMedia

    var body: some View {
        VStack(spacing: 10) {
            VoteCard(title: "Spinach & chickpea stew", note: "No meat in this one.", media: .tile(.chickpeas),
                     voters: [GalleryPeople.rosa], me: GalleryPeople.mateo, isMine: false,
                     burst: ["\u{1F924}", DishMotif.chickpeas.pilotEmoji, "\u{1F60B}"]) {}
            VoteCard(title: "Beef & broccoli", note: "Flank steak, a lot of it.", media: beef,
                     voters: [], me: GalleryPeople.mateo, isMine: true,
                     burst: ["\u{1F924}", "\u{1F969}", "\u{1F60B}"]) {}
        }
    }
}

/// `.pilotSelected(true)` on a bare 44 pt square: the canvas fill, the 2 pt ink ring, the .selected shadow.
private struct GallerySelectedSwatch: View {
    var body: some View {
        Color.clear
            .frame(width: 44, height: 44)
            .pilotSelected(true, cornerRadius: PilotRadius.small)
            .accessibilityHidden(true)
    }
}

/// `.pilotLit(true)` on a 44 pt tile: 2 pt canvas, then 2 pt red, outside it.
private struct GalleryLitSwatch: View {
    var body: some View {
        DishTile(.tomato, cornerRadius: PilotRadius.small)
            .frame(width: 44, height: 44)
            .pilotLit(true, cornerRadius: PilotRadius.small)
    }
}

// MARK: - gallery-3: the hero, a dish row, the rail card and every tile

private struct GalleryDishesPage: View {
    let art: GalleryArt

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 05c: the photo-less shakshuka hero, its motif moved left for the "From your fridge" crop.
            DishHero(media: .tile(.shakshuka), time: "25 min",
                     fromFridge: DishHero.FromFridge(crop: art.crop(.eggs), ingredient: "eggs"))
            DishRow(title: "Spinach & chickpea stew", detail: "Uses your kale", media: .tile(.chickpeas), style: .plain) {}
            GalleryTileWall(beef: art.beefMedia)
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, 8)
        }
        .ignoresSafeArea(edges: .top)
    }
}

/// The 164 x 124 rail card with four tiles beside it, then the other tiles in rows of four, all 16 apart, so every
/// column lines up. When more motifs exist than fit at 72 (27 do: 23 under the card), the rows below shrink together
/// (GalleryTileFit: 48 pt in rows of six, 12 apart) and the caption says the size.
private struct GalleryTileWall: View {
    let beef: DishMedia

    var body: some View {
        let motifs: [DishMotif] = DishMotif.allCases
        let beside = Array(motifs.prefix(4))
        let rest = Array(motifs.dropFirst(4))
        let fit = GalleryTileFit.fit(count: rest.count, width: GalleryTileFit.wallWidth, height: GalleryTileFit.restHeight)
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                DishCard(title: "Beef & broccoli", detail: "Needs flank steak", media: beef, tag: "35 min") {}
                GalleryTiles(motifs: beside, size: 72, columns: 2, gap: 16)
            }
            GalleryTiles(motifs: rest, size: fit.size, columns: fit.columns, gap: fit.gap)
            // Under the tiles, never over the last one.
            Text(verbatim: "gallery-3 \u{00B7} \(motifs.count) motifs at \(Int(fit.size)) pt")
                .pilotText(.caption)
                .foregroundStyle(PilotColor.ink2)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, -8)
        }
    }
}

/// Tiles in rows of `columns`, `gap` apart both ways.
private struct GalleryTiles: View {
    let motifs: [DishMotif]
    let size: CGFloat
    let columns: Int
    let gap: CGFloat

    private var rows: [[DishMotif]] {
        let n = max(1, columns)
        return stride(from: 0, to: motifs.count, by: n).map { start in
            Array(motifs[start ..< min(start + n, motifs.count)])
        }
    }

    var body: some View {
        let rows = self.rows
        VStack(alignment: .leading, spacing: gap) {
            ForEach(0 ..< rows.count, id: \.self) { r in
                HStack(spacing: gap) {
                    ForEach(rows[r], id: \.self) { motif in
                        DishTile(motif, cornerRadius: PilotRadius.small)
                            .frame(width: size, height: size)
                    }
                }
            }
        }
        .frame(width: GalleryTileFit.blockWidth(size: size, columns: columns, gap: gap), alignment: .leading)
    }
}

/// gallery-3's numbers. The wall starts at 376 (hero 288, plain DishRow 80, 8) and must end by 816, above the home
/// indicator: the card row is 176 tall, 16 under it leaves 248 for the other rows.
private enum GalleryTileFit {
    struct Fit: Equatable {
        var size: CGFloat
        var columns: Int
        var gap: CGFloat
    }

    static let wallWidth: CGFloat = 353
    static let restHeight: CGFloat = 248

    /// The largest size from 72 down, in 4 pt steps, at which `count` tiles fit `width` x `height` in rows: 16 apart at
    /// 64 and over, 12 from 48, 8 below. 14 motifs (10 in the rows) fit at 72 in four columns; 27 (23) at 48 in six.
    static func fit(count: Int, width: CGFloat, height: CGFloat) -> Fit {
        var size: CGFloat = 72
        while size >= 24 {
            let gap: CGFloat = size >= 64 ? 16 : (size >= 48 ? 12 : 8)
            let columns = max(1, Int(((width + gap) / (size + gap)).rounded(.down)))
            let rows = count <= 0 ? 0 : (count + columns - 1) / columns
            let needed = rows == 0 ? 0 : CGFloat(rows) * size + CGFloat(rows - 1) * gap
            if needed <= height { return Fit(size: size, columns: columns, gap: gap) }
            size -= 4
        }
        let columns = max(1, Int(((width + 8) / 28).rounded(.down)))
        return Fit(size: 20, columns: columns, gap: 8)
    }

    /// The width of a block of `columns` tiles.
    static func blockWidth(size: CGFloat, columns: Int, gap: CGFloat) -> CGFloat {
        let n = CGFloat(max(1, columns))
        return n * size + (n - 1) * gap
    }
}

// MARK: - gallery-4: bars, meters, poll rows, empty state, Effects, toast, tab bar

private struct GalleryChromePage: View {
    let art: GalleryArt

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PilotNavBar(.flow(step: 2, of: 4, onSkip: {}))
            SectionHeader("Use the kale today.", detail: "It goes in tonight\u{2019}s stew.")
                .padding(.top, 8)
            GalleryMeters(eggs: art.crop(.eggs))
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, 12)
            GalleryPollRows(stew: art.stewMedia)
                .padding(.horizontal, PilotLayout.margin)
                .padding(.top, 14)
            PilotEmptyState(title: "Nothing here yet.", message: "Open the fridge and take one photo.")
            EffectsRow()
            Spacer(minLength: 0)
            PilotToast(item: PilotToastItem(text: "Removed milk", actionTitle: "Undo", action: {}))
                .frame(maxWidth: .infinity)
                .padding(.bottom, 12)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PilotTabBar(selection: .constant(.kitchen))
        }
    }
}

/// The meter at each level (past its date, today, 1 and 3 days left, 5, and 8 or more, which is full) beside a fridge item.
private struct GalleryMeters: View {
    let eggs: UIImage

    private static let levels: [Freshness] = [
        .expired(daysAgo: 1), .today, .soon(daysLeft: 1), .soon(daysLeft: 3), .fresh(daysLeft: 5), .fresh(daysLeft: 8),
    ]

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                GridRow { cell(0); cell(1) }
                GridRow { cell(2); cell(3) }
                GridRow { cell(4); cell(5) }
            }
            FridgeItem(name: "Eggs", crop: eggs, count: "12")
        }
    }

    private func cell(_ index: Int) -> some View {
        let freshness = Self.levels[index]
        return VStack(alignment: .leading, spacing: 4) {
            FreshnessMeter(freshness: freshness)
            if let status = freshness.pilotStatus {
                Text(status.text)
                    .pilotText(status.strong ? .metaStrong : .meta)
                    .foregroundStyle(status.strong ? PilotColor.ink : PilotColor.ink2)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The closed 06 poll: the winner lifted and lit, the other row dimmed, and four plates filled with the stew.
private struct GalleryPollRows: View {
    let stew: DishMedia

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PollResultRow(title: "Spinach & chickpea stew", media: stew,
                          voters: [GalleryPeople.rosa, GalleryPeople.elena], count: 2, emphasis: .winner)
            PollResultRow(title: "Bandeja paisa", media: .tile(.bandeja),
                          voters: [GalleryPeople.mateo], count: 1, emphasis: .dimmed)
            PlatesLine(text: "4 plates, 1 saved for Dad.", total: 4, filled: 4, media: stew, style: .closed)
                .padding(.top, 2)
        }
    }
}

// MARK: - gallery-5: type and brand

private struct GalleryTypePage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GallerySection("gallery-5 \u{00B7} Every PilotTextStyle: size/line, weight") {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(PilotTextStyle.allCases, id: \.self) { style in
                        GalleryTypeRow(style: style)
                    }
                }
            }
            if KBDesign.isYolk {
                GallerySection("YolkMark at 32 and 120 pt, then with its yolk") {
                    HStack(alignment: .bottom, spacing: 16) {
                        YolkMark().frame(width: 32)
                        YolkMark().frame(width: 120)
                        YolkMark(yolk: true).frame(width: 120)
                    }
                }
                GallerySection("YolkWordmark at 24 and 40 pt, YolkDot") {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .lastTextBaseline, spacing: 16) {
                            YolkWordmark(size: 24)
                            YolkDot(size: 12)
                        }
                        YolkWordmark(size: 40)
                    }
                }
            } else {
                GallerySection("OvenMark at 28 and 120 pt, then lit with OvenGlow") {
                    HStack(alignment: .bottom, spacing: 16) {
                        OvenMark().frame(width: 28)
                        OvenMark().frame(width: 120)
                        GalleryGlowingOven().frame(width: 120)
                    }
                }
                GallerySection("Wordmark at 40 pt, Flame") {
                    HStack(alignment: .bottom, spacing: 16) {
                        Wordmark().frame(height: 40)
                        Flame()
                            .fill(PilotColor.red)
                            .aspectRatio(BrandBox.flameAspect, contentMode: .fit)
                            .frame(height: 40)
                            .accessibilityHidden(true)
                    }
                }
            }
            GalleryFontLine()
        }
        .padding(.horizontal, PilotLayout.margin)
        .padding(.top, 8)
    }
}

/// "display" in its own style, then "34/40 600 -0.6" in caption.
private struct GalleryTypeRow: View {
    let style: PilotTextStyle

    private var spec: String {
        var s = "\(Int(style.size))/\(Int(style.lineHeight)) \(style.face.cssWeight)"
        if style.tracking != 0 { s += " \((Double(style.tracking) * 1000).rounded() / 1000)" }
        return s
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: String(describing: style))
                .pilotText(style)
                .foregroundStyle(PilotColor.ink)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(verbatim: spec)
                .pilotText(.caption)
                .monospacedDigit()
                .foregroundStyle(PilotColor.ink2)
        }
    }
}

/// The oven as the intro's lit beat paints it: OvenGlow between the handle and the window, as PilotBrandShapes says.
private struct GalleryGlowingOven: View {
    var body: some View {
        let c = OvenPalette.light
        ZStack {
            OvenBody().fill(c.body)
            OvenKnobs().fill(c.knob)
            OvenLamp().fill(c.lamp)
            OvenHandle().fill(c.handle)
            OvenGlow(amount: 1)
            OvenWindow().fill(c.window)
            OvenPot().fill(c.pot)
        }
        .aspectRatio(BrandBox.ovenAspect, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Whether PilotFont registered the current design's faces (Figtree for Pilot, Schibsted Grotesk for Yolk).
/// Registration reads the font files, so it runs off the main thread (once per launch; later calls return at once).
private struct GalleryFontLine: View {
    @State private var names: Set<String>? = nil

    var body: some View {
        Text(verbatim: Self.sentence(names))
            .pilotText(.metaStrong)
            .foregroundStyle(PilotColor.ink)
            .fixedSize(horizontal: false, vertical: true)
            .task {
                names = await Task.detached(priority: .userInitiated) { PilotFont.register() }.value
            }
    }

    static func sentence(_ names: Set<String>?) -> String {
        let family = KBDesign.isYolk ? "Schibsted Grotesk" : "Figtree"
        let required = PilotFont.requiredFaces
        guard let names else { return "\(family): checking the \(required.count) faces\u{2026}" }
        let missing = required.filter { !names.contains($0.postScriptName) }
        let name: (PilotFont.Face) -> String = { String($0.postScriptName.split(separator: "-").last ?? "") }
        if missing.isEmpty {
            return "\(family) registered: " + required.map(name).joined(separator: ", ") + " (\(required.count) of \(required.count))."
        }
        return "\(family): \(required.count - missing.count) of \(required.count) faces registered. Missing: "
            + missing.map(name).joined(separator: ", ") + ". The system font stands in."
    }
}

// MARK: - Shared pieces

/// A caption in ink 2, then the components 6 below it.
private struct GallerySection<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: title)
                .pilotText(.caption)
                .foregroundStyle(PilotColor.ink2)
                .lineLimit(1)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The sample table in the colours PersonTints gives a new household: the cook first (honey), then sage, sky, lilac, sea.
private enum GalleryPeople {
    static let elena = PersonRef(id: UUID(), name: "Elena", tint: .honey)
    static let rosa = PersonRef(id: UUID(), name: "Rosa", tint: .sage)
    static let mateo = PersonRef(id: UUID(), name: "Mateo", tint: .sky)
    static let lucy = PersonRef(id: UUID(), name: "Lucy", tint: .lilac)
    static let dad = PersonRef(id: UUID(), name: "Dad", tint: .sea)
}

/// The two fridge crops the gallery shows, as the mockups cut them: a square at (x, y) of side `side`, in the units of a
/// 1056 pt wide copy of scan-sample-fridge (screens.html).
private enum GalleryCrop: CaseIterable {
    case eggs

    var box: (x: CGFloat, y: CGFloat, side: CGFloat) {
        switch self {
        case .eggs: return (310, 835, 200)
        }
    }
}

/// Dish photos and fridge crops, decoded and scaled off the main thread.
private struct GalleryArt: @unchecked Sendable {
    var stew: UIImage? = nil
    var beef: UIImage? = nil
    var crops: [GalleryCrop: UIImage] = [:]

    /// No crop yet: until the crop lands, the item's frame shows its kitchen-item art (KitchenItemPicture:
    /// `DishMotif.forItem(named:)`, else the `.pantry` ground with the category glyph), never a dish's motif.
    private static let blank = UIImage()

    func crop(_ which: GalleryCrop) -> UIImage { crops[which] ?? Self.blank }

    var stewMedia: DishMedia { stew.map { DishMedia.photo($0) } ?? .tile(.chickpeas) }
    var beefMedia: DishMedia { beef.map { DishMedia.photo($0) } ?? .tile(DishMotif.forDish(title: "Beef & broccoli")) }

    static func load() async -> GalleryArt {
        await Task.detached(priority: .userInitiated) { make() }.value
    }

    private static func make() -> GalleryArt {
        var art = GalleryArt()
        art.stew = photo("dish-chickpea-stew")
        art.beef = photo("dish-beef-broccoli")
        if let fridge = UIImage(named: "scan-sample-fridge")?.cgImage {
            let k = CGFloat(fridge.width) / 1056
            for which in GalleryCrop.allCases {
                let b = which.box
                let rect = CGRect(x: b.x * k, y: b.y * k, width: b.side * k, height: b.side * k).integral
                guard let cut = fridge.cropping(to: rect) else { continue }
                let image = UIImage(cgImage: cut)
                art.crops[which] = image.preparingThumbnail(of: CGSize(width: 240, height: 240)) ?? image
            }
        }
        return art
    }

    /// 2370 x 1600 photos, scaled for a card of at most 164 x 124 pt at 3x.
    private static func photo(_ name: String) -> UIImage? {
        guard let image = UIImage(named: name) else { return nil }
        return image.preparingThumbnail(of: CGSize(width: 711, height: 480)) ?? image
    }
}

#Preview("gallery-1") { PilotGallery(page: .controls) }
#Preview("gallery-2") { PilotGallery(page: .choices) }
#Preview("gallery-3") { PilotGallery(page: .dishes) }
#Preview("gallery-4") { PilotGallery(page: .chrome) }
#Preview("gallery-5") { PilotGallery(page: .type) }
#endif
