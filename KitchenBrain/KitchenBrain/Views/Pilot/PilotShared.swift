// PilotShared.swift
// Kitchen Brain, direction "Pilot": the bits every Pilot component shares (Components-API.swift.txt "Shared bits",
// design-system.md 1.4, 2.1, 2.2, 2.5, 2.9). Package V0b. The tokens (PilotColor, PilotMotion, PilotShadow, PilotLine,
// PersonTint ...) are V0a's.
//
// The motion gate (2.1): `full` = Effects on and Reduce Motion off. Things that pop as they appear use
// `pilotPopIn(_:delay:anchor:play:)`, which plays only when `play` was true at insertion; each component passes
// `full && appeared`, so nothing pops when a screen first shows a state it already had.

import SwiftUI

// MARK: - People

/// A person as the components need them: a name and a colour (PersonTints.resolve, 1.5).
struct PersonRef: Identifiable, Hashable {
    let id: UUID
    let name: String
    let tint: PersonTint
}

extension PersonRef {
    /// `PersonRef(member, tint: tints[member.id] ?? .honey)`, with `tints` from `PersonTints.resolve(_:cook:)`.
    init(_ member: HouseholdMember, tint: PersonTint) {
        self.init(id: member.id, name: member.name, tint: tint)
    }
}

// MARK: - Surfaces and shadows

/// Surface fill for cards and chips, with the 1 pt hair border that Increase Contrast adds to surface cards (1.4).
/// `outlined: false` for canvas and ink fills.
struct PilotSurface: View {
    let shape: AnyShape
    let color: Color
    var outlined: Bool = true
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        shape.fill(color)
            .overlay {
                if outlined && contrast == .increased {
                    // Inset by half the line, so it sits inside the shape like strokeBorder (AnyShape cannot inset).
                    shape.stroke(PilotColor.hair, lineWidth: PilotLine.hairline).padding(PilotLine.hairline / 2)
                }
            }
    }
}

extension View {
    /// Layer `index` of a PilotShadow token as one plain `.shadow`, scaled by `amount` (0 = none, 1 = the token).
    /// `pilotShadow(_:in:fill:)` draws a whole token; this draws one layer on a shape the component already has, and
    /// follows a morph value as well as a token change (key rest -> pressed, knob -> grabbed, the vote card's
    /// selected shadow, 2.5). Put it on a filled shape that sits behind the content, one shape per layer.
    func pilotShadowLayer(_ token: PilotShadow, _ index: Int = 0, amount: Double = 1) -> some View {
        let layers = token.layers
        let has = layers.indices.contains(index)
        let k = CGFloat(max(0, amount))
        let opacity: Double = has ? layers[index].opacity * max(0, amount) : 0
        let radius: CGFloat = has ? layers[index].radius * k : 0
        let y: CGFloat = has ? layers[index].y * k : 0
        return shadow(color: Color.black.opacity(opacity), radius: radius, x: 0, y: y)
    }
}

// MARK: - Spoken text

/// "Use today" -> "Use today."; text that already ends in . ! ? ... or an emoji is left alone. For spoken labels
/// ("Spinach and chickpea stew. 1 vote: Rosa.").
func pilotSentence(_ text: String) -> String {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let last = t.last else { return t }
    if ".!?\u{2026}".contains(last) || last.pilotIsEmoji { return t }
    return t + "."
}

private extension Character {
    /// An emoji as a reader sees one: emoji presentation by default (🍲), or an emoji made of several scalars
    /// (🍽️ with its variation selector, 👍🏽, flags). A plain digit or # is not one.
    var pilotIsEmoji: Bool {
        guard let first = unicodeScalars.first else { return false }
        if first.properties.isEmojiPresentation { return true }
        return first.properties.isEmoji && unicodeScalars.count > 1
    }
}

// MARK: - Press state in the environment

private struct PilotPressedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True while the enclosing Pilot press style's button is held (SqueezeOnPressStyle, PilotPressReaderStyle).
    /// Read it in a view inside the button's label to shade only part of a component.
    var pilotPressed: Bool {
        get { self[PilotPressedKey.self] }
        set { self[PilotPressedKey.self] = newValue }
    }
}

// MARK: - Pops and rises (2.2, 2.5, 2.9)

/// A pop's animated values.
struct PilotPopFrame {
    var scale: Double
    var opacity: Double
}

/// Plays `pop` once as the view is inserted: from the pop's start size at opacity 0, held for `delay`, then the spring
/// to its end size (`pop.to`, overshooting to `pop.peak` with the pop's start speed) while the opacity rises over
/// `pop.fadeIn`. With `play` false at insertion the view simply sits at `pop.to`. `play` is read once.
///
/// The pop is two state flags animated from onAppear rather than a keyframe animator, so the view always rests on its
/// end values and keeps following `pop.to` afterwards (the voter's pill goes 1.2 -> 1.0 when Effects is turned off).
struct PilotPopIn: ViewModifier {
    let pop: PilotMotion.Pop
    let delay: TimeInterval
    let anchor: UnitPoint
    @State private var grown: Bool
    @State private var shown: Bool

    init(_ pop: PilotMotion.Pop, delay: TimeInterval = 0, anchor: UnitPoint = .center, play: Bool) {
        self.pop = pop
        self.delay = delay
        self.anchor = anchor
        _grown = State(initialValue: !play)
        _shown = State(initialValue: !play)
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(CGFloat(frame.scale), anchor: anchor)
            .opacity(frame.opacity)
            .onAppear {
                guard !grown else { return }
                withAnimation(spring.delay(max(0, delay))) { grown = true }
                withAnimation(.linear(duration: pop.fadeIn).delay(max(0, delay))) { shown = true }
            }
    }

    private var frame: PilotPopFrame {
        PilotPopFrame(scale: grown ? pop.to : pop.from, opacity: shown ? 1 : 0)
    }

    /// The pop's spring with its start speed. `startVelocity` is in value units per second; SwiftUI wants it relative
    /// to the distance the spring covers (as PilotMotion.springBack does).
    private var spring: Animation {
        let distance = pop.to - pop.from
        let relative = abs(distance) > 0.000_1 ? pop.startVelocity / distance : 0
        return Animation.interpolatingSpring(pop.spring, initialVelocity: relative)
    }
}

/// Rises `distance` pt into place and fades in on `soft(duration)` after `delay`, once, at insertion ("+1", 2.5).
struct PilotRiseIn: ViewModifier {
    let distance: CGFloat
    let duration: TimeInterval
    let delay: TimeInterval
    @State private var shown: Bool

    init(distance: CGFloat = 6, duration: TimeInterval = 0.22, delay: TimeInterval = 0, play: Bool) {
        self.distance = distance
        self.duration = duration
        self.delay = delay
        _shown = State(initialValue: !play)
    }

    func body(content: Content) -> some View {
        content
            .offset(y: shown ? 0 : distance)
            .opacity(shown ? 1 : 0)
            .onAppear {
                guard !shown else { return }
                withAnimation(PilotMotion.soft(duration).delay(max(0, delay))) { shown = true }
            }
    }
}

extension View {
    /// `SelectionCheck().pilotPopIn(PilotMotion.checkPop, delay: 0.04, play: full && appeared)`
    func pilotPopIn(_ pop: PilotMotion.Pop, delay: TimeInterval = 0, anchor: UnitPoint = .center, play: Bool) -> some View {
        modifier(PilotPopIn(pop, delay: delay, anchor: anchor, play: play))
    }

    /// `Text("+1").pilotRiseIn(delay: 0.14 + rowWait, play: full && appeared)`
    func pilotRiseIn(distance: CGFloat = 6, duration: TimeInterval = 0.22, delay: TimeInterval = 0, play: Bool) -> some View {
        modifier(PilotRiseIn(distance: distance, duration: duration, delay: delay, play: play))
    }
}

extension AnyTransition {
    /// For things that pop in and leave (check, my vote row, chip check). Full motion: the insertion is the pop
    /// (pilotPopIn), the removal is opacity 0 at 0.9 on `leave` (140 ms). Reduce Motion with Effects on: both fade
    /// 150 ms. Effects off: no animation.
    static func pilotPop(full: Bool, effectsOn: Bool) -> AnyTransition {
        if full {
            return .asymmetric(insertion: .identity,
                               removal: AnyTransition.scale(scale: 0.9).combined(with: .opacity).animation(PilotMotion.leave()))
        }
        return effectsOn ? AnyTransition.opacity.animation(PilotMotion.fade) : .identity
    }
}
