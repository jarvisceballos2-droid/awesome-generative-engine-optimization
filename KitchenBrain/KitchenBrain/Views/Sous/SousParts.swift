// SousParts.swift
// Kitchen Brain: the pieces Sous's screens are made of ("Sous" round, ask 4), all in the Pilot system: the mark, the
// sample prompt tiles, the messages, dish cards, receipts, follow-up chips, the thinking dots and the input bar.

import SwiftUI

// MARK: - The mark

/// Sous's face: the Pilot oven mark, lit (its window glowing, the red lamp on), on a soft surface tile.
struct SousMark: View {
    var size: CGFloat = 64
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let c = colorScheme == .dark ? OvenPalette.dark : OvenPalette.light
        PilotRadius.shape(size >= 48 ? 20 : 10)
            .fill(PilotColor.surface)
            .frame(width: size, height: size)
            .overlay {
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
                .frame(width: size * 0.62)
            }
            .accessibilityHidden(true)
    }
}

// MARK: - The household line

/// Who Sous cooks for, under the greeting: everyone at the table as a Pilot name tag in their colour, then the
/// spice-it-up night as a chip with the red flame. Not interactive; it reads as one line to VoiceOver.
struct SousHouseholdLine: View {
    let members: [HouseholdMember]
    let spiceDay: String?

    var body: some View {
        let ids = members.map(\.id)
        let tints = PersonTints.peek(ids, cook: ids.first)
        PilotFlowLayout(spacing: 6, lineSpacing: 8) {
            ForEach(members) { member in
                WhoPill(name: member.name, tint: tints[member.id] ?? .honey)
            }
            if let spiceDay {
                SousSpiceChip(day: spiceDay)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
    }

    private var label: String {
        var words = "Cooking for " + SousText.list(members.map(\.name))
        if let spiceDay { words += ". " + SousText.spiceNight(spiceDay) }
        return words
    }
}

/// "Spice night: Friday", the Pilot flame chip.
struct SousSpiceChip: View {
    let day: String

    var body: some View {
        SpiceNightChip(text: SousText.spiceNight(day))
    }
}

// MARK: - Sample prompts

/// One sample prompt: a surface tile 76 tall, its icon beside the words. Tap sends it. The spice-it-up prompt's icon
/// is the red flame.
struct SousPromptTile: View {
    let prompt: SousText.Prompt
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 10) {
                icon
                    .frame(width: 24, height: 24)
                Text(prompt.title)
                    .pilotText(.label)
                    .foregroundStyle(PilotColor.ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        }
        .buttonStyle(ShadeOnPressStyle())
        .accessibilityLabel(Text(prompt.title))
        .accessibilityHint(Text("Asks \(SousText.spokenName)"))
    }

    @ViewBuilder private var icon: some View {
        if prompt.icon == .spice {
            Flame()
                .fill(PilotColor.red)
                .aspectRatio(BrandBox.flameAspect, contentMode: .fit)
                .frame(height: 22)
                .accessibilityHidden(true)
        } else {
            PilotSymbol(Self.icon(prompt.icon))
                .foregroundStyle(PilotColor.ink)
        }
    }

    static func icon(_ icon: SousText.Prompt.Icon) -> PilotIcon {
        switch icon {
        case .tonight: return .forkKnife
        case .week: return .calendarCheck
        case .fridge: return .tabKitchen
        case .list: return .cart
        case .spice: return .sparkle
        case .quick: return .lightning
        }
    }
}

/// The six prompts in two columns, 12 apart: three rows that fit above the input on a 6.1-inch phone.
struct SousPromptGrid: View {
    let prompts: [SousText.Prompt]
    let send: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: PilotLayout.gridGap),
                            GridItem(.flexible(), spacing: PilotLayout.gridGap)],
                  spacing: PilotLayout.gridGap) {
            ForEach(prompts) { prompt in
                SousPromptTile(prompt: prompt) { send(prompt.title) }
            }
        }
    }
}

// MARK: - Messages

/// The cook's words: ink on a surface bubble, at the trailing side.
struct SousUserBubble: View {
    let text: String

    var body: some View {
        HStack {
            Spacer(minLength: 56)
            Text(text)
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(PilotRadius.shape(20).fill(PilotColor.surface))
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(SousText.spoken(isUser: true, text: text)))
    }
}

/// Sous's answer: plain text, then her dishes, then what she did.
struct SousAnswer: View {
    let message: SousMessage
    let session: SousSession
    let openDish: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(message.text)
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .accessibilityLabel(Text(SousText.spoken(isUser: false, text: message.text)))
            if !message.dishes.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: PilotLayout.railGap) {
                        ForEach(message.dishes, id: \.self) { dish in
                            SousDishCard(title: dish) { openDish(dish) }
                        }
                    }
                    .padding(.horizontal, PilotLayout.margin)
                }
                .padding(.horizontal, -PilotLayout.margin)
            }
            ForEach(message.receipts) { receipt in
                SousReceiptRow(receipt: receipt, canUndo: SousActions.shared.canUndo(receipt)) {
                    session.undo(receipt)
                }
            }
        }
    }
}

/// A dish Sous recommends: its photo (or Pilot tile), 148 x 112, and its name under it. Tap opens the recipe.
struct SousDishCard: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                DishPhoto(title: title)
                    .frame(width: 148, height: 112)
                    .clipShape(PilotRadius.shape(PilotRadius.card))
                Text(title)
                    .pilotText(.label)
                    .foregroundStyle(PilotColor.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 148, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(SqueezeOnPressStyle())
        .accessibilityLabel(Text(title))
        .accessibilityHint(Text("Opens the recipe"))
    }
}

/// "Added milk to your list" with a check, and Undo while it can be taken back.
struct SousReceiptRow: View {
    let receipt: SousReceipt
    let canUndo: Bool
    let undo: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            PilotSymbol(receipt.isNote ? .sparkle : .checkCircleFill)
                .foregroundStyle(receipt.isNote ? PilotColor.ink2 : PilotColor.ink)
            Text(receipt.text)
                .pilotText(.meta)
                .foregroundStyle(receipt.undone ? PilotColor.ink2 : PilotColor.ink)
                .strikethrough(receipt.undone, color: PilotColor.ink2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            if receipt.undone {
                Text(SousText.undone).pilotText(.meta).foregroundStyle(PilotColor.ink2)
            } else if canUndo {
                Button(SousText.undo, action: undo)
                    .buttonStyle(.pilotQuiet(.small))
                    .padding(.vertical, -6)
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, canUndo && !receipt.undone ? 0 : 12)
        .frame(minHeight: 48)
        .background(PilotRadius.shape(PilotRadius.small).fill(PilotColor.surface))
        .accessibilityElement(children: .combine)
    }
}

/// Up to three follow-ups under the newest answer: capsule chips that lift as they are pressed.
struct SousSuggestions: View {
    let suggestions: [String]
    let send: (String) -> Void

    var body: some View {
        PilotFlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(suggestions, id: \.self) { suggestion in
                Button { send(suggestion) } label: {
                    Text(suggestion)
                        .pilotText(.chip)
                        .foregroundStyle(PilotColor.ink)
                        .lineLimit(1)
                        .padding(.horizontal, 16)
                        .frame(minHeight: PilotLayout.minTarget)
                        .background(Capsule().fill(PilotColor.canvas))
                        .overlay(Capsule().stroke(PilotColor.hair, lineWidth: PilotLine.hairline))
                        .contentShape(Capsule())
                }
                .buttonStyle(LiftOnPressStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Thinking

/// Three dots that pulse one after another while Sous thinks; with Reduce Motion or Effects off, the words instead.
struct SousThinking: View {
    @AppStorage(Effects.settingKey) private var effectsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if PilotMotion.isFull(effectsOn: effectsOn, reduceMotion: reduceMotion) {
                TimelineView(.animation) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    HStack(spacing: 6) {
                        ForEach(0..<3, id: \.self) { i in
                            Circle()
                                .fill(PilotColor.ink)
                                .frame(width: 8, height: 8)
                                .opacity(Self.opacity(t: t, index: i))
                        }
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 40)
                    .background(Capsule().fill(PilotColor.surface))
                }
            } else {
                Text(SousText.thinking).pilotText(.meta).foregroundStyle(PilotColor.ink2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(SousText.thinking))
    }

    /// A soft wave: each dot 0.25 to 1, a third of a beat behind the one before.
    static func opacity(t: TimeInterval, index: Int) -> Double {
        let beat = 1.1
        let phase = (t / beat - Double(index) / 3).truncatingRemainder(dividingBy: 1)
        let wave = 0.5 - 0.5 * cos(2 * .pi * phase)
        return 0.25 + 0.75 * wave
    }
}

// MARK: - Input

/// The big friendly field: a 56 pt pill with the send key inside it. Return sends; while Sous thinks the key stops her.
struct SousInputBar: View {
    @Binding var text: String
    let isThinking: Bool
    var focus: FocusState<Bool>.Binding
    let onSend: () -> Void
    let onStop: () -> Void

    private var canSend: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isThinking }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(SousText.placeholder, text: $text, axis: .vertical)
                .pilotText(.body)
                .foregroundStyle(PilotColor.ink)
                .tint(PilotColor.ink)
                .lineLimit(1...5)
                .submitLabel(.send)
                .focused(focus)
                .padding(.vertical, 16)
                .padding(.leading, 20)
                .onChange(of: text) { _, new in
                    // Return sends: the vertical field would otherwise start a new line.
                    if new.hasSuffix("\n") {
                        text = String(new.dropLast())
                        if canSend { onSend() }
                    }
                }
                .accessibilityLabel(Text(SousText.placeholder))
            key
                .padding(.trailing, 6)
                .padding(.bottom, 6)
        }
        .frame(minHeight: 56)
        .background(PilotRadius.shape(28).fill(PilotColor.surface))
        .overlay(PilotRadius.shape(28).stroke(PilotColor.hair, lineWidth: PilotLine.hairline))
        .contentShape(PilotRadius.shape(28))
    }

    @ViewBuilder private var key: some View {
        if isThinking {
            Button(action: onStop) { keyFace(.stop, on: true) }
                .buttonStyle(DimOnPressStyle())
                .accessibilityLabel(Text(SousText.stop))
        } else {
            Button(action: onSend) { keyFace(.send, on: canSend) }
                .buttonStyle(DimOnPressStyle())
                .disabled(!canSend)
                .accessibilityLabel(Text(SousText.send))
        }
    }

    private func keyFace(_ icon: PilotIcon, on: Bool) -> some View {
        PilotSymbol(icon)
            .foregroundStyle(on ? PilotColor.onInk : PilotColor.ink2)
            .frame(width: 44, height: 44)
            .background(Circle().fill(on ? PilotColor.ink : PilotColor.surface2))
            .contentShape(Circle())
    }
}
