// PilotIcons.swift
// Kitchen Brain, direction "Pilot": every icon in the app (design-system.md section 4), from
// handoff/pilot/Theme.swift.txt. All SF Symbols below exist in SF Symbols 5 (iOS 17); the newest are frying.pan,
// refrigerator and their .fill forms (iOS 16).
// The mockups win over the sketch: they draw every icon with Phosphor (MIT, @phosphor-icons/core 2.1.1) at the size of
// its box, and the Kitchen tab with their own fridge, where the SF Symbols drew larger and heavier. So every icon
// shows its mockup drawing (`assetName`: template vector imagesets in Assets.xcassets/Icons, the tab pot in Brand),
// at its mockup size (`drawn`). `name` keeps the SF Symbol for menus and swipe actions
// (`Label(_:systemImage:)`, which take only a symbol) and as the fallback; `size` and `weight` go with it.

import SwiftUI

// MARK: - Icons (4)

/// Every icon in the app: its mockup drawing, and its SF Symbol (all in SF Symbols 5, iOS 17). A unit test checks each
/// symbol with UIImage(systemName:).
enum PilotIcon: String, CaseIterable {
    case chevronForward, chevronForwardSmall, back, check, plusLarge, plus, plusSmall, remove, close, copy, search
    case camera, cameraSmall, people, clear, pencil
    case tabRecipes, tabRecipesOn, tabKitchen, tabKitchenOn, tabPlan, tabPlanOn, tabGroceries, tabGroceriesOn
    case settings, share, more, timer, delete, minus
    // Sous (the chat-first home) and the screens around her.
    case tabSous, tabSousOn, send, stop, sparkle, sparkleFill, truck, images, checkCircle, checkCircleFill, undo
    case forkKnife, calendarCheck, cart, smiley, lightning, pot, newChat

    var name: String {
        switch self {
        case .chevronForward, .chevronForwardSmall: return "chevron.forward"
        case .back: return "chevron.backward"
        case .check: return "checkmark"
        case .plusLarge, .plus, .plusSmall: return "plus"
        case .remove, .close: return "xmark"
        case .copy: return "square.on.square"
        case .search: return "magnifyingglass"
        case .camera, .cameraSmall: return "camera"
        // person.2, not the sketch's person.3: at 18 pt person.3 draws about 33 pt wide and spills about 3.5 pt out of
        // each side of its 26 pt box, off the 20 pt margin of the facts rows. person.2 draws about 26 x 17, the
        // footprint of the mockups' Phosphor users-three (about 25 x 18).
        case .people: return "person.2"
        case .clear: return "xmark.circle.fill"
        case .pencil: return "pencil"
        case .tabRecipes: return "frying.pan"
        case .tabRecipesOn: return "frying.pan.fill"
        case .tabKitchen: return "refrigerator"
        case .tabKitchenOn: return "refrigerator.fill"
        case .tabPlan, .tabPlanOn: return "calendar"
        case .tabGroceries: return "basket"
        case .tabGroceriesOn: return "basket.fill"
        case .settings: return "gearshape"
        case .share: return "square.and.arrow.up"
        case .more: return "ellipsis"
        case .timer: return "timer"
        case .delete: return "trash"
        case .minus: return "minus"
        case .tabSous: return "message"
        case .tabSousOn: return "message.fill"
        case .send: return "arrow.up"
        case .stop: return "stop.fill"
        case .sparkle: return "sparkles"
        case .sparkleFill: return "sparkles"
        case .truck: return "box.truck"
        case .images: return "photo.on.rectangle"
        case .checkCircle: return "checkmark.circle"
        case .checkCircleFill: return "checkmark.circle.fill"
        case .undo: return "arrow.uturn.backward"
        case .forkKnife: return "fork.knife"
        case .calendarCheck: return "calendar.badge.checkmark"
        case .cart: return "cart"
        case .smiley: return "face.smiling"
        case .lightning: return "bolt"
        case .pot: return "frying.pan"
        case .newChat: return "square.and.pencil"
        }
    }

    /// The SF Symbol's weight, for the symbol fallback.
    var weight: Font.Weight {
        switch self {
        case .chevronForwardSmall, .plusLarge, .minus, .tabPlanOn: return .semibold
        case .check, .remove, .send: return .bold
        case .back, .plus, .plusSmall, .close, .search, .cameraSmall, .pencil: return .medium
        // .chevronForward and .copy are regular: the screenshot round measured the mockups' Phosphor caret-right
        // (03's person cards) and copy (04's "Same as Elena") with a thinner line than semibold and medium draw.
        // .plusSmall is medium 12, not bold 11: 05's plus in "+ Add lemon to list" is about 11 pt with a 1.25 pt line.
        default: return .regular
        }
    }

    /// The SF Symbol's point size (about 0.83 x the mockup's Phosphor box), for the symbol fallback.
    var size: CGFloat {
        switch self {
        case .chevronForwardSmall, .check, .plusSmall: return 12
        case .remove: return 11
        case .plus, .copy: return 13
        case .plusLarge, .minus: return 15
        case .chevronForward: return 16
        case .search, .cameraSmall, .clear: return 17
        case .pencil, .people: return 18
        case .close: return 19
        case .back, .camera, .settings, .share, .more, .timer, .delete: return 20
        case .tabRecipes, .tabRecipesOn, .tabKitchen, .tabKitchenOn, .tabPlan, .tabPlanOn, .tabGroceries, .tabGroceriesOn,
             .tabSous, .tabSousOn:
            return 21
        case .send, .stop, .undo: return 16
        case .sparkle, .sparkleFill, .checkCircle, .checkCircleFill: return 17
        case .truck, .images, .forkKnife, .calendarCheck, .cart, .smiley, .lightning, .pot, .newChat: return 20
        }
    }

    /// The bundled template drawing PilotSymbol shows instead of the SF Symbol `name`: the mockups' own drawing
    /// (screens.html `data-ph` and its weight `data-w`; KitchenBrain/tools/make_icons.py makes them).
    /// Icons the mockups do not show take the Phosphor drawing nearest their SF Symbol, in the regular weight.
    var assetName: String? {
        switch self {
        case .chevronForward, .chevronForwardSmall: return "ph-caret-right"
        case .back: return "ph-caret-left"
        case .check: return "ph-check-bold"
        case .plusLarge, .plusSmall: return "ph-plus-bold"
        case .plus: return "ph-plus"
        case .minus: return "ph-minus-bold"
        case .remove: return "ph-x-bold"
        case .close: return "ph-x"
        case .clear: return "ph-x-circle-fill"
        case .copy: return "ph-copy"
        case .search: return "ph-magnifying-glass"
        case .camera, .cameraSmall: return "ph-camera"
        case .people: return "ph-users-three"
        case .pencil: return "ph-pencil-simple"
        case .settings: return "ph-gear"
        case .share: return "ph-export"
        case .more: return "ph-dots-three"
        case .timer: return "ph-timer"
        case .delete: return "ph-trash"
        case .tabRecipes: return "brand-tab-pot"
        case .tabRecipesOn: return "brand-tab-pot-fill"
        case .tabKitchen: return "brand-tab-fridge"
        case .tabKitchenOn: return "brand-tab-fridge-fill"
        case .tabPlan: return "ph-calendar-blank"
        case .tabPlanOn: return "ph-calendar-blank-fill"
        case .tabGroceries: return "ph-basket"
        case .tabGroceriesOn: return "ph-basket-fill"
        case .tabSous: return "ph-chat-circle-dots"
        case .tabSousOn: return "ph-chat-circle-dots-fill"
        case .send: return "ph-arrow-up-bold"
        case .stop: return "ph-stop-fill"
        case .sparkle: return "ph-sparkle"
        case .sparkleFill: return "ph-sparkle-fill"
        case .truck: return "ph-truck"
        case .images: return "ph-images"
        case .checkCircle: return "ph-check-circle"
        case .checkCircleFill: return "ph-check-circle-fill"
        case .undo: return "ph-arrow-counter-clockwise"
        case .forkKnife: return "ph-fork-knife"
        case .calendarCheck: return "ph-calendar-check"
        case .cart: return "ph-shopping-cart"
        case .smiley: return "ph-smiley"
        case .lightning: return "ph-lightning"
        case .pot: return "ph-cooking-pot"
        case .newChat: return "ph-note-pencil"
        }
    }

    /// The size the drawing is drawn at, centred in `box`: the mockup's icon size, which is the box itself except on
    /// the tabs (24 in the 26 pt box, pilot.css `.tabbar .tab .ic`), the people (26 in the facts row's 28 pt height)
    /// and the stepper's minus (18 in its 20 pt box, the size of the plus beside it).
    var drawn: CGSize {
        switch self {
        case .tabRecipes, .tabRecipesOn, .tabKitchen, .tabKitchenOn, .tabPlan, .tabPlanOn, .tabGroceries, .tabGroceriesOn,
             .tabSous, .tabSousOn:
            return CGSize(width: 24, height: 24)
        case .people: return CGSize(width: 26, height: 26)
        case .minus: return CGSize(width: 18, height: 18)
        default: return box
        }
    }

    /// The frame the symbol is drawn in: the mockup's icon box.
    var box: CGSize {
        switch self {
        case .chevronForwardSmall, .check, .plus: return CGSize(width: 16, height: 16)
        case .plusSmall, .remove: return CGSize(width: 14, height: 14)
        case .copy, .plusLarge: return CGSize(width: 18, height: 18)
        case .chevronForward, .search, .cameraSmall, .clear, .minus: return CGSize(width: 20, height: 20)
        case .pencil: return CGSize(width: 22, height: 22)
        case .people: return CGSize(width: 26, height: 28)
        case .tabRecipes, .tabRecipesOn, .tabKitchen, .tabKitchenOn, .tabPlan, .tabPlanOn, .tabGroceries, .tabGroceriesOn,
             .tabSous, .tabSousOn:
            return CGSize(width: 26, height: 26)
        case .send, .stop, .undo: return CGSize(width: 18, height: 18)
        case .sparkle, .sparkleFill, .checkCircle, .checkCircleFill: return CGSize(width: 20, height: 20)
        default: return CGSize(width: 24, height: 24)
        }
    }
}

/// `PilotSymbol(.camera)`: the icon's drawing at its `drawn` size, centred in its box, taking the context's foreground
/// colour. An icon without a drawing shows its SF Symbol at its size and weight instead.
struct PilotSymbol: View {
    let icon: PilotIcon
    init(_ icon: PilotIcon) { self.icon = icon }

    var body: some View {
        glyph
            .frame(width: icon.box.width, height: icon.box.height)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var glyph: some View {
        if let asset = icon.assetName {
            Image(asset)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: icon.drawn.width, height: icon.drawn.height)
        } else {
            Image(systemName: icon.name)
                .font(.system(size: icon.size, weight: icon.weight))
        }
    }
}
