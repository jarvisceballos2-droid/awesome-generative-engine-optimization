// PilotFonts.swift
// Kitchen Brain, direction "Pilot": registers the bundled Figtree faces and names them for SwiftUI.
//
// Figtree 2.002 by Erik Kennedy, SIL Open Font License 1.1 (Figtree-OFL.txt ships next to the .ttf files).
// The project has no Info.plist (GENERATE_INFOPLIST_FILE = YES), so the fonts cannot be listed under UIAppFonts.
// Instead every Figtree file found in the app bundle is registered for this process at launch with
// CTFontManagerRegisterFontsForURL(_:_:_:) and scope .process.
//
// Wiring: call PilotFont.register() as the first line of KitchenBrainApp.init(). It runs its work once; calling it
// again, from anywhere, does nothing, and a face that is already registered counts as registered.
//
// PostScript names (the name Font.custom(_:size:relativeTo:) and UIFont(name:size:) take). Each equals the file name:
//   Figtree-Regular    400   Figtree-Regular.ttf
//   Figtree-Medium     500   Figtree-Medium.ttf
//   Figtree-SemiBold   600   Figtree-SemiBold.ttf
//   Figtree-Bold       700   Figtree-Bold.ttf
//   Figtree-ExtraBold  800   Figtree-ExtraBold.ttf   (optional: the design system does not bundle it)

import CoreText
import SwiftUI
import UIKit

enum PilotFont {
    /// A bundled Figtree face. The raw value is the PostScript name and the file name without ".ttf".
    enum Face: String, CaseIterable {
        case regular = "Figtree-Regular"
        case medium = "Figtree-Medium"
        case semibold = "Figtree-SemiBold"
        case bold = "Figtree-Bold"
        case extraBold = "Figtree-ExtraBold"

        /// The name to pass to Font.custom(_:size:relativeTo:) or UIFont(name:size:).
        var postScriptName: String { rawValue }

        /// The CSS weight of the face.
        var cssWeight: Int {
            switch self {
            case .regular: return 400
            case .medium: return 500
            case .semibold: return 600
            case .bold: return 700
            case .extraBold: return 800
            }
        }

        /// The matching system weight, used when the face is not available.
        var systemWeight: Font.Weight {
            switch self {
            case .regular: return .regular
            case .medium: return .medium
            case .semibold: return .semibold
            case .bold: return .bold
            case .extraBold: return .heavy
            }
        }

        /// The face to draw with when Bold Text is on (`legibilityWeight == .bold`): 400 becomes 600, 500 and 600
        /// become 700 (design-system.md 1.8). 700 and 800 stay as they are.
        func resolved(for legibilityWeight: LegibilityWeight?) -> Face {
            guard legibilityWeight == .bold else { return self }
            switch self {
            case .regular: return .semibold
            case .medium, .semibold: return .bold
            case .bold, .extraBold: return self
            }
        }
    }

    /// The faces the design system uses. `isAvailable` is true only when all of them are registered.
    static let requiredFaces: [Face] = [.regular, .medium, .semibold, .bold]

    /// Registers every Figtree file in the app bundle for this process and returns the faces that can be used.
    /// The work runs once (a static let is initialised exactly once, thread-safely); later calls return the result.
    @discardableResult
    static func register() -> Set<Face> {
        registeredFaces
    }

    /// True when every face in `requiredFaces` is registered. When false, `Font.pilot` falls back to the system font.
    static var isAvailable: Bool {
        requiredFaces.allSatisfy { registeredFaces.contains($0) }
    }

    /// True when `face` is registered and its PostScript name resolves.
    static func isRegistered(_ face: Face) -> Bool {
        registeredFaces.contains(face)
    }

    private static let registeredFaces: Set<Face> = {
        var usable = Set<Face>()
        for face in Face.allCases {
            if let url = fileURL(for: face) {
                var error: Unmanaged<CFError>?
                if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error), let cfError = error?.takeRetainedValue() {
                    // 105 (alreadyRegistered) means an earlier registration in this process: the face is there.
                    if CFErrorGetCode(cfError) != CTFontManagerError.alreadyRegistered.rawValue {
                        #if DEBUG
                        print("PilotFont: \(face.rawValue).ttf was not registered: \(cfError)")
                        #endif
                    }
                }
            }
            // Count a face only if its PostScript name now resolves (also true if it was registered some other way).
            if UIFont(name: face.postScriptName, size: 17) != nil {
                usable.insert(face)
            }
        }
        return usable
    }()

    /// Synchronized folders copy resources to the bundle's top level; a "Fonts" folder reference is checked too.
    private static func fileURL(for face: Face) -> URL? {
        Bundle.main.url(forResource: face.rawValue, withExtension: "ttf")
            ?? Bundle.main.url(forResource: face.rawValue, withExtension: "ttf", subdirectory: "Fonts")
    }
}

extension Font {
    /// Figtree `face` at `size` pt that scales with Dynamic Type like `style`, e.g.
    /// `.pilot(.semibold, size: 28, relativeTo: .title)`.
    /// If the face is not registered this is the system font for `style` in the face's weight, at the style's default
    /// size (Apple's defaults are the Pilot sizes: 34 .largeTitle, 28 .title, 22 .title2, 17 .headline and .body,
    /// 15 .subheadline, 13 .footnote), so a missing font changes the letters but not the layout.
    static func pilot(_ face: PilotFont.Face, size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        guard PilotFont.isRegistered(face) else {
            return .system(style, weight: face.systemWeight)
        }
        return .custom(face.postScriptName, size: size, relativeTo: style)
    }

    /// Figtree `face` at a size that does not follow Dynamic Type (the 11 pt tab labels).
    static func pilot(_ face: PilotFont.Face, fixedSize size: CGFloat) -> Font {
        guard PilotFont.isRegistered(face) else {
            return .system(size: size, weight: face.systemWeight)
        }
        return .custom(face.postScriptName, fixedSize: size)
    }
}

// Usage with Bold Text and tabular figures:
//
//     struct PollCount: View {
//         let count: Int
//         @Environment(\.legibilityWeight) private var legibilityWeight
//
//         var body: some View {
//             Text("\(count)")
//                 .font(.pilot(PilotFont.Face.semibold.resolved(for: legibilityWeight), size: 28, relativeTo: .title)
//                     .monospacedDigit())
//         }
//     }
