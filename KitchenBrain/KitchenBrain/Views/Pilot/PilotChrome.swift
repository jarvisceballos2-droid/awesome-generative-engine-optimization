// PilotChrome.swift
// Kitchen Brain, direction "Pilot": the frame around every screen (design-system.md 3.17 to 3.25). The tab bar, the
// navigation bars and step bars, section headers, the pinned footer, toasts, sheets, empty states and inline errors,
// the Effects switch and the value row. Package V0b.
//
//     FloatingTabBar's body: PilotTabBar(selection: $selection)
//     PilotNavBar(.flow(step: 1, of: 3, onSkip: skip))
//     PilotNavBar(.root(title: "Kitchen")) { Button { scan() } label: { ... }.buttonStyle(.pilotKey(.small)) }
//     SectionHeader("Other ideas")
//     .safeAreaInset(edge: .bottom) { PinnedFooter { Button("Continue") { ... }.buttonStyle(.pilotKey) } }
//     .pilotToast($toast)
//     .sheet(isPresented: $scanning) { ScanSheet().pilotSheet() }
//     PilotEmptyState(title: "Nothing here yet.", message: "...", primary: .init("Scan the fridge", icon: .camera, action: scan)) { SlotGrid() }
//     PilotInlineError(message: "Couldn't reach the recipes. Check the connection and try again.") { reload() }
//     EffectsRow()
//     PilotValueRow(title: "Allergies", value: "None") { pickAllergies() }
//
// Haptics (2.11): tabs, bars, toasts and sheets have none. An inline error plays `.error` once as it appears; turning
// Effects on plays `.light`. No sounds.

import Accessibility
import SwiftUI

// MARK: - 3.17 Tab bar

/// FloatingTabBar's body: `var body: some View { PilotTabBar(selection: $selection) }`. Equal tabs on a 49 pt bar
/// (plus the bottom safe area): regular material under a #FAFAFA gradient, a 1 pt top line. Inactive: ink 2, label
/// 500; active: ink, label 600 and the filled symbol. No pressed look, no haptic, no animation. Each tab is a Button
/// with its title (`.isSelected` on the active one); the 11 pt labels show in the large content viewer.
struct PilotTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                tabButton(tab)
            }
        }
        .padding(.horizontal, 4)
        .frame(height: PilotLayout.tabBarHeight, alignment: .top)
        .frame(maxWidth: .infinity)
        .background(alignment: .top) { PilotTabBarBackground() }
        .accessibilityElement(children: .contain)
    }

    private func tabButton(_ tab: AppTab) -> some View {
        let on = selection == tab
        let traits: AccessibilityTraits = on ? [.isButton, .isSelected] : [.isButton]
        return Button { selection = tab } label: { item(tab, on: on) }
            .buttonStyle(PilotStillPressStyle())
            .accessibilityLabel(Text(tab.title))
            .accessibilityAddTraits(traits)
            .accessibilityShowsLargeContentViewer {
                PilotSymbol(Self.icon(tab, on: on))
                Text(tab.title)
            }
    }

    @ViewBuilder
    private func item(_ tab: AppTab, on: Bool) -> some View {
        if KBDesign.isYolk {
            // Yolk: words only, 12/16, ink 3 at 500, the active tab ink at 700, centred in the bar (yolk.css .tabs).
            Text(tab.title).pilotText(on ? .tabOn : .tab).lineLimit(1)
                .foregroundStyle(on ? PilotColor.ink : PilotColor.ink3)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .contentShape(Rectangle())
        } else {
            pilotItem(tab, on: on)
        }
    }

    private func pilotItem(_ tab: AppTab, on: Bool) -> some View {
        VStack(spacing: 3) {
            PilotSymbol(Self.icon(tab, on: on))
            Text(tab.title).pilotText(on ? .tabOn : .tab).lineLimit(1)
        }
        .foregroundStyle(on ? PilotColor.ink : PilotColor.ink2)
        .padding(.top, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
    }

    /// Recipes draws the mockups' cooking pot (Phosphor, the brand-tab-pot and brand-tab-pot-fill imagesets) through
    /// PilotSymbol; SF Symbols' frying pan is only its fallback (PilotIcons.swift).
    static func icon(_ tab: AppTab, on: Bool) -> PilotIcon {
        switch tab {
        case .sous: return on ? .tabSousOn : .tabSous
        case .recipes: return on ? .tabRecipesOn : .tabRecipes
        case .kitchen: return on ? .tabKitchenOn : .tabKitchen
        case .plan: return on ? .tabPlanOn : .tabPlan
        case .groceries: return on ? .tabGroceriesOn : .tabGroceries
        }
    }
}

/// Material, then #FAFAFA at 82% (top), 96% at 36 pt and 100% from 60 pt down, then the 1 pt top line (1.13).
private struct PilotTabBarBackground: View {
    var body: some View {
        ZStack(alignment: .top) {
            Rectangle().fill(.regularMaterial)
            VStack(spacing: 0) {
                LinearGradient(stops: [Gradient.Stop(color: PilotColor.tabBar.opacity(0.82), location: 0),
                                       Gradient.Stop(color: PilotColor.tabBar.opacity(0.96), location: 36.0 / 60.0),
                                       Gradient.Stop(color: PilotColor.tabBar, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 60)
                PilotColor.tabBar
            }
            Rectangle().fill(PilotColor.tabBarLine).frame(height: PilotLine.hairline)
        }
        // At least the bar plus the home-indicator strip, drawn down from the bar's top: the simulator showed the
        // safe-area extension alone stopping about 12 pt short of the screen's edge, with content showing below.
        .frame(minHeight: PilotLayout.tabBarHeight + 48, alignment: .top)
        .ignoresSafeArea(edges: .bottom)
        .accessibilityHidden(true)
    }
}

// MARK: - 3.18 Step bars

/// 20 x 4 bars, radius 2, gap 4: on in ink, off in surface 2. One element: "Step 1 of 3".
struct StepBars: View {
    let current: Int          // 1-based
    let total: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...max(total, 1), id: \.self) { i in
                RoundedRectangle(cornerRadius: PilotRadius.bar)
                    .fill(fill(i))
                    .frame(width: 20, height: 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Step \(current) of \(total)"))
    }

    /// Done steps in ink; Yolk lights the current one in yolk.
    private func fill(_ i: Int) -> Color {
        if KBDesign.isYolk && i == current { return YolkPalette.yolk }
        return i <= current ? PilotColor.ink : PilotColor.surface2
    }
}

// MARK: - 3.18 Navigation bars

/// The bar variants (3.18): `.flow(step: 1, of: 3, onSkip: skip)`, `.back("Tonight", middle: "Dinner poll", onBack:)`,
/// `.asking(name: "Elena", tint: .honey, onClose:)`, `.root(title: "Kitchen")`.
enum PilotNavVariant {
    case flow(step: Int, of: Int, onSkip: (() -> Void)? = nil)
    case back(String, middle: String? = nil, onBack: () -> Void)
    case asking(name: String, tint: PersonTint, onClose: () -> Void)
    case root(title: String)
}

/// 44 tall under the status bar, opaque canvas, no line; the system bar is hidden. The trailing view is used by
/// `.back` (at 8) and `.root` (at 20): `PilotNavBar(.root(title: "Kitchen")) { Button { scan() } label: { ... } }`.
/// DECISION: 44 is a minimum, so the root title and the middle titles keep their full height at large text sizes;
/// middle titles stay inside 96 pt insets (the back middle title per 3.18, and "Elena is asking" too) and truncate.
struct PilotNavBar<Trailing: View>: View {
    let variant: PilotNavVariant
    let trailing: Trailing

    init(_ variant: PilotNavVariant, @ViewBuilder trailing: () -> Trailing) {
        self.variant = variant
        self.trailing = trailing()
    }

    var body: some View {
        ZStack {
            switch variant {
            case let .flow(step, total, onSkip):
                StepBars(current: step, total: total)
                flowEdges(onSkip: onSkip)
            case let .back(title, middle, onBack):
                if let middle { middleTitle(middle) }
                backEdges(title: title, onBack: onBack)
            case let .asking(name, tint, onClose):
                askingTitle(name: name, tint: tint)
                askingEdges(onClose: onClose)
            case let .root(title):
                rootRow(title: title)
            }
        }
        .foregroundStyle(PilotColor.ink)
        .frame(minHeight: PilotLayout.navHeight)
        .padding(.top, isRoot ? PilotLayout.rootTitleTop : 0)
        .background(PilotColor.canvas)
    }

    private var isRoot: Bool {
        if case .root = variant { return true }
        return false
    }

    private func flowEdges(onSkip: (() -> Void)?) -> some View {
        HStack {
            KBHeaderMark().padding(.leading, PilotLayout.margin)
            Spacer()
            if let onSkip {
                Button("Skip", action: onSkip)
                    .buttonStyle(.pilotQuiet(weight: .regular, tone: .secondary))
                    .padding(.trailing, 8)
            }
        }
    }

    private func middleTitle(_ middle: String) -> some View {
        Text(middle).pilotText(.label).lineLimit(1)
            .padding(.horizontal, PilotLayout.navMiddleInset)
            .accessibilityAddTraits(.isHeader)
    }

    private func backEdges(title: String, onBack: @escaping () -> Void) -> some View {
        HStack {
            PilotBackButton(title: title, action: onBack).padding(.leading, 8)
            Spacer()
            trailing.padding(.trailing, 8)
        }
    }

    private func askingTitle(name: String, tint: PersonTint) -> some View {
        HStack(spacing: 8) {
            Circle().fill(tint.mid).frame(width: 10, height: 10).accessibilityHidden(true)
            Text("\(name) is asking").pilotText(.label).lineLimit(1)
        }
        .padding(.horizontal, PilotLayout.navMiddleInset)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func askingEdges(onClose: @escaping () -> Void) -> some View {
        HStack {
            KBHeaderMark().padding(.leading, PilotLayout.margin)
            Spacer()
            PilotIconButton(.close, label: "Close", action: onClose).padding(.trailing, 8)
        }
    }

    private func rootRow(title: String) -> some View {
        HStack {
            Text(title).pilotText(.title).lineLimit(1).accessibilityAddTraits(.isHeader)
            Spacer()
            trailing
        }
        .padding(.horizontal, PilotLayout.margin)
    }
}

extension PilotNavBar where Trailing == EmptyView {
    init(_ variant: PilotNavVariant) {
        self.init(variant) { EmptyView() }
    }
}

// MARK: - 3.19 Section header

/// `.head` (600 22/28) or `.label` (600 17/22) at the margin, a header for VoiceOver, with an optional trailing small
/// quiet button on the same centre line (pulled 12 pt toward the edge, so its words end at the margin) and an
/// optional meta line 2 below. The caller sets the space above and below.
struct SectionHeader<Trailing: View>: View {
    enum Kind { case head, label }
    let title: String
    var kind: Kind = .head
    var detail: String? = nil
    let trailing: Trailing

    init(_ title: String, kind: Kind = .head, detail: String? = nil) where Trailing == EmptyView {
        self.title = title; self.kind = kind; self.detail = detail; self.trailing = EmptyView()
    }

    init(_ title: String, kind: Kind = .head, detail: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title; self.kind = kind; self.detail = detail; self.trailing = trailing()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .center) {
                Text(title).pilotText(kind == .head ? .head : .label).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if Trailing.self != EmptyView.self {
                    trailing.padding(.trailing, -12)    // a quiet button's own 12 pt padding ends at the margin
                }
            }
            if let detail { Text(detail).pilotText(.meta).foregroundStyle(PilotColor.ink2) }
        }
        .foregroundStyle(PilotColor.ink)
        .padding(.horizontal, PilotLayout.margin)
    }
}

// MARK: - 3.20 Pinned footer

/// `.safeAreaInset(edge: .bottom) { PinnedFooter { ... } }` on screens without the tab bar: a 1 pt hair line, then
/// the content with 12 on top (16 when it starts with a head line, 10 with a centred meta line), 20 at the sides and
/// 12 above the home indicator, on an opaque canvas.
struct PinnedFooter<Content: View>: View {
    enum Lead { case control, headLine, metaLine }
    var lead: Lead = .control
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(PilotColor.hair).frame(height: PilotLine.hairline).accessibilityHidden(true)
            content()
                .padding(.top, lead == .headLine ? 16 : (lead == .metaLine ? 10 : 12))
                .padding(.horizontal, PilotLayout.margin)
                .padding(.bottom, 12)
        }
        .background { PilotColor.canvas.ignoresSafeArea(edges: .bottom) }
    }
}

// MARK: - 3.21 Toasts

struct PilotToastItem: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var icon: PilotIcon? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    static func == (a: PilotToastItem, b: PilotToastItem) -> Bool { a.id == b.id }
}

/// An ink capsule, min 44, padding 0 16 (0 16 0 12 with a symbol): 600 15/20 white with an optional 16 pt symbol
/// (gap 8) and an optional white action 12 after the words. The action's target is the full 44 pt height and runs
/// to the capsule's end. One element for VoiceOver: "Removed milk, Undo".
struct PilotToast: View {
    let item: PilotToastItem

    /// A capsule in Pilot; Yolk's toast is a radius-14 slab (yolk.css .toast).
    private var toastShape: AnyShape {
        KBDesign.isYolk ? AnyShape(RoundedRectangle(cornerRadius: 14, style: .continuous)) : AnyShape(Capsule())
    }

    var body: some View {
        let hasAction = item.actionTitle != nil && item.action != nil
        // The 8 pt gap is the symbol's only; the action's own 12 pt leading padding is its whole gap from the words.
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                if let icon = item.icon { PilotSymbol(icon).frame(width: 16, height: 16) }
                Text(item.text).pilotText(.tag).lineLimit(2)
            }
            if let title = item.actionTitle, let action = item.action {
                Button(action: action) {
                    Text(title).pilotText(.tag).lineLimit(1)
                        .padding(.leading, 12)
                        .padding(.trailing, 16)
                        .frame(minHeight: PilotLayout.minTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(DimOnPressStyle())
                .foregroundStyle(KBDesign.isYolk ? YolkPalette.yolk : PilotColor.onInk)
            }
        }
        .foregroundStyle(PilotColor.onInk)
        .padding(.leading, item.icon == nil ? 16 : 12)
        .padding(.trailing, hasAction ? 0 : 16)
        .frame(minHeight: PilotLayout.minTarget)
        .background(toastShape.fill(PilotColor.ink))
        .pilotShadow(KBDesign.isYolk ? .e3 : .toast, in: toastShape, fill: PilotColor.ink)
        .accessibilityElement(children: .combine)
    }
}

/// `.pilotToast($toast)`: one at a time, 12 above the bar or footer, 2.2 s (4 s with an action). A new toast replaces
/// the old one at once. A finger on it keeps it; with an action, so does VoiceOver focus on it (3.21). Posts the text
/// as an announcement. In from 8 pt below on `select`, out 4 pt down on `leave`; otherwise 150 ms fades (2.9).
/// The finger is gesture state, so it lets go by itself when the touch ends or is cancelled (an alert, a call, the
/// app going to the background), when SwiftUI never calls onEnded, and the toast still leaves.
struct PilotToastModifier: ViewModifier {
    @Binding var item: PilotToastItem?
    @GestureState private var holding = false
    @AccessibilityFocusState private var voiceOverOnIt: Bool
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let full = PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion)
        content.overlay(alignment: .bottom) {
            if let current = item {
                PilotToast(item: current)
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.bottom, 12)
                    .simultaneousGesture(DragGesture(minimumDistance: 0)
                        .updating($holding) { _, held, _ in held = true })
                    .accessibilityFocused($voiceOverOnIt)
                    .transition(Self.transition(full: full))
                    .id(current.id)
                    .task(id: current.id) { await run(current) }
            }
        }
    }

    private static func transition(full: Bool) -> AnyTransition {
        guard full else { return AnyTransition.opacity.animation(PilotMotion.fade) }
        let insertion: AnyTransition = AnyTransition.offset(y: 8).combined(with: .opacity).animation(PilotMotion.select)
        let removal: AnyTransition = AnyTransition.offset(y: 4).combined(with: .opacity).animation(PilotMotion.leave())
        return .asymmetric(insertion: insertion, removal: removal)
    }

    private func run(_ toast: PilotToastItem) async {
        AccessibilityNotification.Announcement(toast.text).post()
        try? await Task.sleep(for: .seconds(toast.action == nil ? 2.2 : 4))
        while !Task.isCancelled && (holding || (toast.action != nil && voiceOverOnIt)) {
            try? await Task.sleep(for: .milliseconds(200))
        }
        guard !Task.isCancelled, item?.id == toast.id else { return }
        item = nil                                          // the transition carries its own animation
    }
}

extension View {
    /// Shows `item` as a Pilot toast over the bottom of this view (3.21). Set it to show one; it clears itself.
    func pilotToast(_ item: Binding<PilotToastItem?>) -> some View { modifier(PilotToastModifier(item: item)) }
}

// MARK: - 3.22 Sheets

extension View {
    /// Corner 24, opaque canvas (also on iOS 26), drag indicator for detent sheets, light only.
    func pilotSheet(showsIndicator: Bool = true) -> some View {
        self
            .presentationCornerRadius(PilotRadius.sheet)
            .presentationBackground(PilotColor.canvas)
            .presentationDragIndicator(showsIndicator ? .visible : .hidden)
            .pilotRoot()
    }
}

// MARK: - 3.23 Empty states and errors

/// x4: the outline of what will be there (20 below the title row), the head at +28 (a header), the body in ink 2 at
/// +6, the key at +24 and the secondary at +10.
struct PilotEmptyState<Outline: View>: View {
    struct Action {
        let title: String
        let icon: PilotIcon?
        let run: () -> Void
        init(_ title: String, icon: PilotIcon? = nil, action: @escaping () -> Void) {
            self.title = title; self.icon = icon; self.run = action
        }
    }

    let title: String
    let message: String
    var primary: Action? = nil
    var secondary: Action? = nil
    @ViewBuilder var outline: () -> Outline

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            outline()
            Text(title).pilotText(.head).foregroundStyle(PilotColor.ink).padding(.top, 28).accessibilityAddTraits(.isHeader)
            Text(message).pilotText(.body).foregroundStyle(PilotColor.ink2).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            if let p = primary {
                Button(action: p.run) { label(p) }.buttonStyle(.pilotKey).padding(.top, 24)
            }
            if let s = secondary {
                Button(action: s.run) { label(s) }.buttonStyle(.pilotSecondary).padding(.top, 10)
            }
        }
        .padding(.horizontal, PilotLayout.margin)
        .padding(.top, PilotLayout.emptyContentTop)
    }

    @ViewBuilder private func label(_ a: Action) -> some View {
        if let icon = a.icon {
            Label { Text(a.title) } icon: { PilotSymbol(icon) }
        } else {
            Text(a.title)
        }
    }
}

extension PilotEmptyState where Outline == EmptyView {
    /// An empty state with no outline above the head.
    init(title: String, message: String, primary: Action? = nil, secondary: Action? = nil) {
        self.init(title: title, message: message, primary: primary, secondary: secondary) { EmptyView() }
    }
}

/// The x4 outline: columns x rows of 72 pt surface slots, radius 12, gap 10.
struct SlotGrid: View {
    var columns = 4
    var rows = 2

    var body: some View {
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            ForEach(0..<max(0, rows), id: \.self) { _ in
                GridRow {
                    ForEach(0..<max(0, columns), id: \.self) { _ in
                        PilotRadius.shape(PilotRadius.small).fill(PilotColor.surface).frame(height: 72)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// An error in the place where the content would be: what happened, then what to do, in ink (never red, no icon),
/// and a secondary "Try again" 16 below. Plays the .error haptic once, when it appears (3.23).
struct PilotInlineError: View {
    let message: String
    var retryTitle: String = "Try again"
    let retry: () -> Void

    @State private var shown = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(message).pilotText(.body).foregroundStyle(PilotColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button(retryTitle, action: retry).buttonStyle(.pilotSecondary).padding(.top, 16)
        }
        .padding(.horizontal, PilotLayout.margin)
        .onAppear { shown += 1 }
        .sensoryFeedback(trigger: shown) { _, _ in Effects.feedback(.error) }
    }
}

// MARK: - 3.24 Effects row

/// The one Effects switch (Settings): "Effects and haptics", its subtitle (the hint for VoiceOver) and the Settings switch,
/// stored in `Effects.settingKey`. Turning it on plays `.light`; turning it off is silent (2.11, 2.13).
struct EffectsRow: View {
    @AppStorage(Effects.settingKey) private var effectsOn = true

    private var subtitle: String {
        effectsOn ? "Lifts, pops, kicks and clicks" : "Off: everything still works, just quieter."
    }

    var body: some View {
        Toggle(isOn: $effectsOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Effects and haptics").pilotText(.label).foregroundStyle(PilotColor.ink)
                Text(subtitle).pilotText(.meta).foregroundStyle(PilotColor.ink2).accessibilityHidden(true)
            }
        }
        .settingsSwitchStyle()
        .padding(.horizontal, PilotLayout.margin)
        .padding(.vertical, 12)
        .frame(minHeight: 64)
        .accessibilityHint(Text(subtitle))
        // Turning it on plays .light; turning it off is silent (Effects.feedback is nil once it is off).
        .sensoryFeedback(trigger: effectsOn) { _, on in on ? Effects.feedback(.light) : nil }
    }
}

// MARK: - 3.25 Value row

/// 04 "Allergies  None >": a 44 pt row under a 1 pt hair line, for a setting whose value opens a picker. Place it in
/// the content column (it does not add the margins). Pressed: the row shades to surface. Reads "Allergies, None".
struct PilotValueRow: View {
    let title: String
    let value: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title).pilotText(.label).foregroundStyle(PilotColor.ink)
                Spacer(minLength: 8)
                HStack(spacing: 4) {
                    Text(value).pilotText(.body).lineLimit(1)
                    PilotSymbol(.chevronForwardSmall)
                }
                .foregroundStyle(PilotColor.ink2)
            }
            .frame(maxWidth: .infinity, minHeight: PilotLayout.minTarget)
            .overlay(alignment: .top) { Rectangle().fill(PilotColor.hair).frame(height: PilotLine.hairline) }
        }
        .buttonStyle(ShadeOnPressStyle(shape: AnyShape(Rectangle()), rest: PilotColor.canvas, pressed: PilotColor.surface,
                                       outlined: false))
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(value))
    }
}
