// PilotIcons.swift
// Kitchen Brain, direction "Pilot": every icon in the app (design-system.md section 4), from
// handoff/pilot/Theme.swift.txt. All SF Symbols below exist in SF Symbols 5 (iOS 17); the newest are frying.pan,
// refrigerator and their .fill forms (iOS 16).
// One change from the sketch, because the mockups win: the Tonight tab draws the mockups' cooking pot (Phosphor
// cooking-pot, regular when off and fill when on, MIT; Assets.xcassets/Brand/brand-tab-pot and brand-tab-pot-fill),
// not the frying pan of DECISION 3.17. `assetName` names the drawing; `name` keeps the SF Symbol as the fallback.

import SwiftUI

// MARK: - Icons (4)

/// Every icon in the app. All exist in SF Symbols 5 (iOS 17). A unit test checks each with UIImage(systemName:).
enum PilotIcon: String, CaseIterable {
    case chevronForward, chevronForwardSmall, back, check, plusLarge, plus, plusSmall, remove, close, copy, search
    case camera, cameraSmall, people, clear, pencil
    case tabTonight, tabTonightOn, tabKitchen, tabKitchenOn, tabPlan, tabPlanOn, tabGroceries, tabGroceriesOn
    case settings, share, more, timer, delete, minus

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
        case .people: return "person.3"
        case .clear: return "xmark.circle.fill"
        case .pencil: return "pencil"
        case .tabTonight: return "frying.pan"
        case .tabTonightOn: return "frying.pan.fill"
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
        }
    }

    var weight: Font.Weight {
        switch self {
        case .chevronForward, .chevronForwardSmall, .plusLarge, .minus, .tabPlanOn: return .semibold
        case .check, .plusSmall, .remove: return .bold
        case .back, .plus, .close, .copy, .search, .cameraSmall, .pencil: return .medium
        default: return .regular
        }
    }

    /// Symbol point size (about 0.83 x the mockup's Phosphor box).
    var size: CGFloat {
        switch self {
        case .chevronForwardSmall, .check: return 12
        case .plusSmall, .remove: return 11
        case .plus: return 13
        case .chevronForward, .plusLarge, .copy, .minus: return 15
        case .search, .cameraSmall, .clear: return 17
        case .pencil, .people: return 18
        case .close: return 19
        case .back, .camera, .settings, .share, .more, .timer, .delete: return 20
        case .tabTonight, .tabTonightOn, .tabKitchen, .tabKitchenOn, .tabPlan, .tabPlanOn, .tabGroceries, .tabGroceriesOn:
            return 21
        }
    }

    /// A bundled template drawing shown instead of the SF Symbol `name`, for an icon SF Symbols does not have: the
    /// Tonight tab's cooking pot (05, 05b, 05c, 07; screens.html `data-ph="cooking-pot"`). nil for every other icon.
    var assetName: String? {
        switch self {
        case .tabTonight: return "brand-tab-pot"
        case .tabTonightOn: return "brand-tab-pot-fill"
        default: return nil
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
        case .tabTonight, .tabTonightOn, .tabKitchen, .tabKitchenOn, .tabPlan, .tabPlanOn, .tabGroceries, .tabGroceriesOn:
            return CGSize(width: 26, height: 26)
        default: return CGSize(width: 24, height: 24)
        }
    }
}

/// `PilotSymbol(.camera)`: the symbol at its size and weight, in its box, taking the context's foreground colour.
/// An icon with an `assetName` draws that template image at 24 x 24 pt in its box instead (pilot.css
/// `.tabbar .tab .ic`: 24 x 24 with a 1 pt margin in the 26 pt box).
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
                .frame(width: 24, height: 24)
        } else {
            Image(systemName: icon.name)
                .font(.system(size: icon.size, weight: icon.weight))
        }
    }
}
