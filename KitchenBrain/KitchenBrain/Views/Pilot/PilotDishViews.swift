// PilotDishViews.swift
// Kitchen Brain, direction "Pilot": dish pictures in use (design-system.md 3.12 and 3.14). The photo tag, the hero
// (05, 05c), the rail card and its rail (05, 07), dish rows (05b, x6), the ingredient card and the ask-the-table
// card (05b). Package V0b. DishMedia, DishMediaView and DishTile are V0a's.
//
//     DishHero(media: .photo(image, focus: UnitPoint(x: 0.5, y: 0.58)), time: "35 min")
//     DishHero(media: .tile(.shakshuka), time: "25 min",
//              fromFridge: .init(label: "From your fridge", crop: eggsCrop, ingredient: "eggs"))
//     PilotRail { ForEach(ideas) { d in DishCard(title: d.title, detail: d.detail, media: d.media, tag: d.tag) { open(d) } } }
//     DishRow(title: "Ready by 6:00", detail: "35 minutes or less", count: "14 dinners", media: m) { open() }
//     IngredientCard(title: "Use the kale", count: "6 dinners", tag: "Best today", crop: kaleCrop, dishes: thumbs) { openKale() }
//     AskTableCard(people: people) { ask() }
//
// None of them makes a haptic or a sound (2.11: presses and navigation have none). Pictures are hidden from
// VoiceOver; every card is one Button whose label reads its lines as sentences.

import SwiftUI
import UIKit

// MARK: - 3.12 Photo tag

/// "35 min", "Best today": 28 tall, padding 0 8, radius 8, canvas, 600 15/20 ink, `.tag` shadow. The small tag
/// (counts on 80 pt crops) is 22 tall, padding 0 6, radius 6, 600 13/16.
struct PhotoTag: View {
    enum Size { case regular, small }
    let text: String
    var size: Size = .regular

    init(_ text: String, size: Size = .regular) { self.text = text; self.size = size }

    var body: some View {
        if KBDesign.isYolk { yolkBody } else { pilotBody }
    }

    /// Yolk (yolk.css .photo-tag): a white pill, radius 16 (small 12), a 10 pt yolk dot then 700 ink words, e1.
    private var yolkBody: some View {
        let small = size == .small
        let shape = RoundedRectangle(cornerRadius: small ? 12 : 16, style: .continuous)
        return HStack(spacing: small ? 5 : 6) {
            YolkDot(size: small ? 8 : 10)
            Text(text)
                .monospacedDigit()
                .pilotText(small ? .tagSmall : .tag)
                .lineLimit(1)
                .foregroundStyle(YolkPalette.ink)
        }
        .padding(.leading, small ? 6 : 8)
        .padding(.trailing, small ? 8 : 10)
        .frame(minHeight: small ? 24 : 32)
        .background(shape.fill(YolkPalette.canvas))
        .pilotShadow(.e1, in: shape)
    }

    private var pilotBody: some View {
        let r = size == .regular ? PilotRadius.tag : PilotRadius.tagSmall
        return Text(text)
            .monospacedDigit()
            .pilotText(size == .regular ? .tag : .tagSmall)
            .lineLimit(1)
            .foregroundStyle(PilotColor.ink)
            .padding(.horizontal, size == .regular ? 8 : 6)
            .frame(minHeight: size == .regular ? 28 : 22)
            .background(PilotRadius.shape(r).fill(PilotColor.canvas))
            .pilotShadow(.tag, in: PilotRadius.shape(r))
    }
}

// MARK: - 3.12 Dish hero

/// 05 / 05c. The picture and the time tag are hidden from VoiceOver (the title below says the dish and its time);
/// only the fridge group is an element: "From your fridge: eggs".
struct DishHero: View {
    struct FromFridge {
        var label: String = "From your fridge"
        let crop: UIImage
        let ingredient: String
    }

    let media: DishMedia
    let time: String
    var fromFridge: FromFridge? = nil
    /// What a photo fades in over: the dish's tint ground (`DishArt.of(draft).tint.background`), so no grey shows.
    var placeholder: Color = PilotColor.surface

    var body: some View {
        ZStack(alignment: .bottom) {
            // The hero placement (0.30, 0.58, 0.92) only when the fridge group needs the right side (1.6, 3.12).
            DishMediaView(media, cornerRadius: 0, placement: fromFridge == nil ? nil : .heroWithCrop,
                          placeholder: placeholder)
            if isPhoto {
                LinearGradient(colors: [PilotColor.photoScrim, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: PilotLayout.photoScrimHeight)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            HStack(alignment: .bottom, spacing: 8) {
                PhotoTag(time).accessibilityHidden(true)
                Spacer(minLength: 0)
                if let f = fromFridge { fridgeGroup(f) }
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.bottom, 12)
        }
        .frame(height: PilotLayout.heroHeight)
        .frame(maxWidth: .infinity)
        .clipped()
    }

    private var isPhoto: Bool {
        if case .photo = media { return true }
        return false
    }

    /// Tag, then the 64 pt crop: radius 12, a 2 pt canvas ring outside it, the `.crop` shadow (3.12). The crop is
    /// scaled down off the main thread; with no crop (an empty UIImage) it is the ingredient's kitchen-item art.
    private func fridgeGroup(_ f: FromFridge) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            PhotoTag(f.label)
            KitchenItemPicture(name: f.ingredient, crop: f.crop, cornerRadius: PilotRadius.small)
                .frame(width: 64, height: 64)
                .overlay(PilotRadius.shape(PilotRadius.small + 1).stroke(PilotColor.canvas, lineWidth: PilotLine.ring).padding(-1))
                .pilotShadow(.crop, in: PilotRadius.shape(PilotRadius.small))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(f.label): \(f.ingredient)"))
    }
}

// MARK: - 3.14 Dish card and rail

/// The 05 "Other ideas" card: 164 wide, media 164 x 124 (radius 16) with an optional tag at top 8, leading 8, then
/// the title at +8 and the meta at +2 (two lines each at most). Pressed: the card squeezes to 0.98 (full motion);
/// otherwise a black 6% wash on the media only. Reads "Mediterranean grain bowls, 25 min. Needs feta."
struct DishCard: View {
    let title: String
    let detail: String
    let media: DishMedia
    var tag: String? = nil
    /// What a photo fades in over: the dish's tint ground.
    var placeholder: Color = PilotColor.surface
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DishCardBody(title: title, detail: detail, media: media, tag: tag, placeholder: placeholder)
        }
        .buttonStyle(SqueezeOnPressStyle())
        .accessibilityLabel(Text(pilotSentence(title + (tag.map { ", \($0)" } ?? "")) + " " + pilotSentence(detail)))
    }
}

private struct DishCardBody: View {
    let title: String
    let detail: String
    let media: DishMedia
    let tag: String?
    let placeholder: Color
    @Environment(\.pilotPressed) private var pressed
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let full = PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion)
        VStack(alignment: .leading, spacing: 0) {
            DishMediaView(media, cornerRadius: PilotRadius.card, placeholder: placeholder)
                .frame(width: 164, height: 124)
                .overlay {
                    if pressed && !full {                      // Effects off: a black 6% wash on the media only
                        PilotRadius.shape(PilotRadius.card).fill(Color.black.opacity(0.06))
                    }
                }
                .overlay(alignment: .topLeading) { if let tag { PhotoTag(tag).padding(8) } }
            Text(title).pilotText(.label).foregroundStyle(PilotColor.ink).lineLimit(2).padding(.top, 8)
            Text(detail).pilotText(.meta).foregroundStyle(PilotColor.ink2).lineLimit(2).padding(.top, 2)
        }
        .frame(width: 164, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// A horizontal rail: edge to edge, content margins 20, snaps to its items (05 "Other ideas", 07 fridge rail).
struct PilotRail<Content: View>: View {
    var spacing: CGFloat
    let content: Content

    init(spacing: CGFloat = PilotLayout.railGap, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: spacing) { content }
                .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .contentMargins(.horizontal, PilotLayout.margin, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
    }
}

// MARK: - 3.14 Dish rows

/// `.card` (05b results): surface card, radius 16, min 96, padding 12 16 12 12, media 72 (radius 12), the three lines
/// with no gaps; pressed: surface 2. `.plain` (x6 search): no card, min 80, padding 8 20, media 64, meta at +2;
/// pressed: the whole row shades to surface. Reads "Ready by 6:00. 35 minutes or less. 14 dinners."
struct DishRow: View {
    enum Style { case card, plain }
    let title: String
    let detail: String
    var count: String? = nil
    let media: DishMedia
    var style: Style = .card
    /// What a photo fades in over: the dish's tint ground.
    var placeholder: Color = PilotColor.surface
    /// The household's spice-it-up night: a flame chip under the detail.
    var spice: Bool = false
    let action: () -> Void

    var body: some View {
        let card = style == .card
        Button(action: action) {
            HStack(spacing: 12) {
                DishMediaView(media, cornerRadius: PilotRadius.small, placeholder: placeholder)
                    .frame(width: card ? 72 : 64, height: card ? 72 : 64)
                VStack(alignment: .leading, spacing: card ? 0 : 2) {
                    Text(title).pilotText(.label).foregroundStyle(PilotColor.ink)
                    Text(detail).pilotText(.meta).foregroundStyle(PilotColor.ink2)
                    if let count { Text(count).pilotText(.metaStrong).foregroundStyle(PilotColor.ink) }
                    if spice { SpiceNightChip().padding(.top, 4) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(card ? EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 16)
                          : EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
            .frame(minHeight: card ? 96 : 80)
        }
        .buttonStyle(ShadeOnPressStyle(shape: card ? AnyShape(PilotRadius.shape(PilotRadius.card)) : AnyShape(Rectangle()),
                                       rest: card ? PilotColor.surface : PilotColor.canvas,
                                       pressed: card ? PilotColor.surface2 : PilotColor.surface,
                                       outlined: card))
        .accessibilityLabel(Text([title, detail, count, spice ? SpiceNightChip.defaultText : nil].compactMap { $0 }
            .map(pilotSentence).joined(separator: " ")))
    }
}

/// The spice-it-up night: a 28 pt surface capsule led by the red pilot flame, ink words ("Spice night", or
/// "Spice night: Friday" on the Sous home). Not a button.
struct SpiceNightChip: View {
    static let defaultText = "Spice night"
    var text: String = SpiceNightChip.defaultText

    var body: some View {
        HStack(spacing: 6) {
            Flame()
                .fill(PilotColor.red)
                .aspectRatio(BrandBox.flameAspect, contentMode: .fit)
                .frame(height: 15)
                .accessibilityHidden(true)
            Text(text).pilotText(.tag).lineLimit(1)
        }
        .foregroundStyle(PilotColor.ink)
        .padding(.horizontal, 10)
        .frame(minHeight: 28)
        .background(Capsule().fill(PilotColor.surface))
        .fixedSize()
    }
}

// MARK: - 3.14 The 05b cards

/// 05b "Use the kale": a 120 pt crop with a tag, then the title, the count and three 44 pt thumbnails.
/// Pressed: surface 2 under the row and a black 6% wash on the crop. Reads "Use the kale. 6 dinners. Best today."
/// The crop fills the card's width whatever its shape (a leek or a baguette is far wider than 353 x 120) and is scaled
/// down off the main thread; with no crop (an empty UIImage) the band shows the kitchen-item art for the title.
struct IngredientCard: View {
    let title: String
    let count: String
    var tag: String? = nil
    let crop: UIImage
    var dishes: [DishMedia] = []
    /// What each dish photo fades in over, by index into `dishes`: its tint ground (surface when missing).
    var dishPlaceholders: [Color] = []
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            IngredientCardBody(title: title, count: count, tag: tag, crop: crop, dishes: dishes,
                               dishPlaceholders: dishPlaceholders)
        }
        .buttonStyle(PilotPressReaderStyle())
        .accessibilityLabel(Text([title, count, tag].compactMap { $0 }.map(pilotSentence).joined(separator: " ")))
    }
}

private struct IngredientCardBody: View {
    let title: String
    let count: String
    let tag: String?
    let crop: UIImage
    let dishes: [DishMedia]
    let dishPlaceholders: [Color]
    @Environment(\.pilotPressed) private var pressed
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = PilotRadius.shape(PilotRadius.card)
        VStack(spacing: 0) {
            KitchenItemPicture(name: title, crop: crop, cornerRadius: 0)      // the card's clip rounds its top
                .frame(maxWidth: .infinity)
                .frame(height: 120)
                .overlay { if pressed { Color.black.opacity(0.06) } }
                .overlay(alignment: .bottomLeading) { if let tag { PhotoTag(tag).padding(8) } }
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).pilotText(.label).foregroundStyle(PilotColor.ink)
                    Text(count).pilotText(.metaStrong).foregroundStyle(PilotColor.ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) {
                    ForEach(Array(dishes.prefix(3).enumerated()), id: \.offset) { index, media in
                        DishMediaView(media, cornerRadius: PilotRadius.thumb,
                                      placeholder: dishPlaceholders.indices.contains(index)
                                          ? dishPlaceholders[index] : PilotColor.surface)
                            .frame(width: 44, height: 44)
                    }
                }
            }
            .padding(EdgeInsets(top: 12, leading: 16, bottom: 14, trailing: 12))
            .background(pressed ? PilotColor.surface2 : PilotColor.surface)
        }
        .clipShape(shape)
        .overlay { if contrast == .increased { shape.strokeBorder(PilotColor.hair, lineWidth: PilotLine.hairline) } }
        .contentShape(shape)
    }
}

/// 05b: surface card, radius 16, min 96, padding 16 12 16 16; "Ask the table", then who pills at +8 (gap 6) and a
/// trailing chevron. Pressed: surface 2. Reads "Ask the table: Rosa, Mateo, Lucy and Dad."
/// DECISION: the pills wrap onto a second line (PilotFlowLayout) instead of squeezing when a big table or large
/// text does not fit one line; one line looks exactly like the HStack of the mockup.
struct AskTableCard: View {
    let people: [PersonRef]
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Ask the table").pilotText(.label).foregroundStyle(PilotColor.ink)
                    PilotFlowLayout(spacing: 6, lineSpacing: 6) {
                        ForEach(people) { WhoPill(name: $0.name, tint: $0.tint) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PilotSymbol(.chevronForward).foregroundStyle(PilotColor.ink2)
            }
            .padding(EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 12))
            .frame(minHeight: 96)
        }
        .buttonStyle(ShadeOnPressStyle())
        .accessibilityLabel(Text(spokenLabel))
    }

    private var spokenLabel: String {
        guard !people.isEmpty else { return "Ask the table." }
        return "Ask the table: " + ListFormatter.localizedString(byJoining: people.map(\.name)) + "."
    }
}
