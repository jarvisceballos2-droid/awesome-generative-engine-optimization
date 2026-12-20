// YolkStickers.swift
// Kitchen Brain, design Yolk: the photo-less food art (the web app's js/stickers.js and js/design.js yolkArt).
// ONE hero ingredient per tile, an upright die-cut sticker: the drawing, a white die-cut edge (the drawing again under
// itself, fattened), one soft contact shadow, on the hero ingredient's pale food tint. Pilot's linocut tiles are
// untouched: DishTile and KitchenItemPicture ask for these only under Yolk.
//
//     YolkTile(motif: .chicken)                          // the tint ground and the sticker, filling its frame
//     YolkTile(motif: .tomato, name: "Crushed tomatoes") // canned tomatoes wear the can
//     YolkSticker(hero: .drumstick)                      // the sticker alone (transparent ground), e.g. on a hero
//     YolkFoodTint.of(.fish).field / .deep               // the pale ground and the deep tone that carries words
//
// The art is YolkStickerData (generated from stickers.js); it is parsed once into Paths and cached.

import SwiftUI
import UIKit

// MARK: - Tints

/// A sticker's pale food ground and its deep tone (words on the tile, 7:1+). None sits near a person's colour or the yolk.
enum YolkFoodTint: String, CaseIterable {
    case fish, meat, squash, legumes, grain, tomato, greens, dairy, wheat, pantry

    var fieldHex: UInt32 {
        switch self {
        case .fish: return 0xFFE1D6
        case .meat: return 0xF1DDCE
        case .squash: return 0xFFE7C7
        case .legumes: return 0xEDE4D3
        case .grain: return 0xF2EEE6
        case .tomato: return 0xFFDFD8
        case .greens: return 0xE2EDD8
        case .dairy: return 0xE6ECF2
        case .wheat: return 0xF6E9D2
        case .pantry: return 0xF4F4F5
        }
    }

    var deepHex: UInt32 {
        switch self {
        case .fish: return 0x7A3424
        case .meat: return 0x6B3420
        case .squash: return 0x6E4208
        case .legumes: return 0x57452A
        case .grain: return 0x55503F
        case .tomato: return 0x7A2A20
        case .greens: return 0x2E5A2A
        case .dairy: return 0x2F4256
        case .wheat: return 0x5E4718
        case .pantry: return 0x5C5C5C
        }
    }

    /// The pale ground. Tiles are pictures: the same in light and dark (yolk.css dims them 8% in the dark).
    var field: Color { Color(uiColor: UIColor(pilotHex: fieldHex)) }
    /// The deep tone: the dish name on a photo-less hero, the "Not tonight" link over it.
    var deep: Color { Color(uiColor: UIColor(pilotHex: deepHex)) }

    static func of(_ motif: DishMotif) -> YolkFoodTint { YolkHero.of(motif).tint }
}

// MARK: - Heroes

/// The 27 stickers (stickers.js `S`), by name.
enum YolkHero: String, CaseIterable {
    case squash, chorizo, blackbeans, chickpeas, ricebowl, tomatocan, salmon, egg, skillet, drumstick, steak, broccoli
    case loaf, potato, dumpling, farfalle, noodles, pancakes, shrimp, cheese, mushroom, avocado, lemon, garlic, corn
    case tomato, cocotte

    /// stickers.js MOTIF: the sticker and tint each dish motif wears. `name` helps: canned tomatoes wear the can.
    static func of(_ motif: DishMotif, name: String = "") -> (hero: YolkHero, tint: YolkFoodTint) {
        switch motif {
        case .kaddo, .pumpkin: return (.squash, .squash)
        case .bandeja: return (.chorizo, .meat)
        case .beans: return (.blackbeans, .legumes)
        case .chickpeas: return (.chickpeas, .legumes)
        case .rice: return (.ricebowl, .grain)
        case .tomato: return (isCanned(name) ? .tomatocan : .tomato, .tomato)
        case .fish: return (.salmon, .fish)
        case .egg: return (.egg, .dairy)
        case .shakshuka: return (.skillet, .tomato)
        case .chicken: return (.drumstick, .meat)
        case .steak: return (.steak, .meat)
        case .greens: return (.broccoli, .greens)
        case .bread: return (.loaf, .wheat)
        case .potato: return (.potato, .wheat)
        case .dumplings: return (.dumpling, .wheat)
        case .pasta: return (.farfalle, .wheat)
        case .noodles: return (.noodles, .grain)
        case .pancakes: return (.pancakes, .wheat)
        case .shrimp: return (.shrimp, .fish)
        case .cheese: return (.cheese, .dairy)
        case .mushroom: return (.mushroom, .legumes)
        case .avocado: return (.avocado, .greens)
        case .lemon: return (.lemon, .dairy)
        case .garlic: return (.garlic, .legumes)
        case .corn: return (.corn, .wheat)
        case .cocotte: return (.cocotte, .grain)
        }
    }

    private static func isCanned(_ name: String) -> Bool {
        let words = Set(name.lowercased().split { !$0.isLetter }.map(String.init))
        return !words.isDisjoint(with: ["can", "cans", "canned", "tinned", "crushed", "diced", "passata", "paste", "puree",
                                        "sauce"])
    }
}

// MARK: - Views

/// A sticker tile: the food tint filling the frame, the sticker centred in it (stickers.js stickerSvg, design.js
/// yolkArt). Clip it yourself, or use `DishMediaView(.tile(motif), cornerRadius:)`, which draws this under Yolk.
struct YolkTile: View {
    let motif: DishMotif
    var name: String = ""
    /// Overrides the tint (a kitchen item whose food family is known).
    var tint: YolkFoodTint? = nil

    var body: some View {
        let pick = YolkHero.of(motif, name: name)
        ZStack {
            (tint ?? pick.tint).field
            YolkSticker(hero: pick.hero)
        }
        .accessibilityHidden(true)
    }
}

/// The die-cut sticker alone, on a clear ground, in the 200 box scaled to fit the frame (meet, centred). The share of
/// the box the drawing fills and the die-cut edge follow stickers.js: under 60 pt 86% and a 2.5 pt edge, under 90 pt
/// 78% and 2.5, under 140 pt 78% and 3, else 70% and 3. `fill` overrides the share (the 05c hero draws it larger).
struct YolkSticker: View {
    let hero: YolkHero
    var fill: CGFloat? = nil
    /// The contact shadow (yolk.css .yk-art drop-shadows). Off for art that sits inside a tiny glyph.
    var shadow: Bool = true

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            guard side > 1 else { return }
            let share = fill ?? (side < 60 ? 0.86 : side < 140 ? 0.78 : 0.7)
            let edge: CGFloat = side < 90 ? 2.5 : 3
            let k = side / 200 * share                             // box units -> points
            let origin = CGPoint(x: (size.width - 200 * k) / 2, y: (size.height - 200 * k) / 2)
            let ops = YolkStickerCache.ops(for: hero)
            var art = context
            if shadow {
                // drop-shadow(0 1.5 1.5 rgba(42,22,6,.16)) drop-shadow(0 4 6 rgba(42,22,6,.10)), in points.
                let brown = Color(red: 42 / 255, green: 22 / 255, blue: 6 / 255)
                art.addFilter(.shadow(color: brown.opacity(0.10), radius: 3, x: 0, y: 4))
                art.addFilter(.shadow(color: brown.opacity(0.16), radius: 0.75, x: 0, y: 1.5))
            }
            art.drawLayer { layer in
                layer.translateBy(x: origin.x, y: origin.y)
                layer.scaleBy(x: k, y: k)
                // The die-cut edge: every shape again in white, stroked 2 x edge wide, under the art.
                let under = StrokeStyle(lineWidth: 2 * edge / k, lineCap: .round, lineJoin: .round)
                for op in ops {
                    if op.isFill { layer.fill(op.path, with: .color(.white)) }
                    layer.stroke(op.path, with: .color(.white), style: under)
                }
                for op in ops {
                    if op.isFill {
                        layer.fill(op.path, with: .color(op.color))
                    } else {
                        layer.stroke(op.path, with: .color(op.color),
                                     style: StrokeStyle(lineWidth: op.width, lineCap: .round, lineJoin: .round))
                    }
                }
            }
        }
        .accessibilityHidden(true)
        .accessibilityIgnoresInvertColors()
    }
}

// MARK: - Parsing (once per sticker)

struct YolkStickerOp {
    let isFill: Bool
    let color: Color
    let width: CGFloat
    let path: Path
}

/// Parses YolkStickerData once per sticker and keeps the paths. Safe from any thread.
enum YolkStickerCache {
    private static let lock = NSLock()
    private static var parsed: [YolkHero: [YolkStickerOp]] = [:]

    static func ops(for hero: YolkHero) -> [YolkStickerOp] {
        lock.lock()
        if let hit = parsed[hero] { lock.unlock(); return hit }
        lock.unlock()
        let made = parse(YolkStickerData.ops[hero.rawValue] ?? YolkStickerData.ops["cocotte"] ?? "")
        lock.lock()
        parsed[hero] = made
        lock.unlock()
        return made
    }

    static func parse(_ text: String) -> [YolkStickerOp] {
        var out: [YolkStickerOp] = []
        for raw in text.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard let space = line.firstIndex(of: " "), let kind = line.first, kind == "F" || kind == "S" else { continue }
            let head = line[line.index(after: line.startIndex)..<space]
            let parts = head.split(separator: ",")
            guard let hexText = parts.first, let hex = UInt32(hexText, radix: 16) else { continue }
            let width = parts.count > 1 ? CGFloat(Double(parts[1]) ?? 1) : 0
            let path = pathFrom(line[line.index(after: space)...])
            out.append(YolkStickerOp(isFill: kind == "F", color: Color(uiColor: UIColor(pilotHex: hex)), width: width,
                                     path: path))
        }
        return out
    }

    /// Absolute M, L, C and Z, numbers separated by spaces (the generator writes nothing else).
    private static func pathFrom(_ d: Substring) -> Path {
        var path = Path()
        var numbers: [CGFloat] = []
        var command: Character = " "
        var token = ""

        func flushToken() {
            if !token.isEmpty, let v = Double(token) { numbers.append(CGFloat(v)) }
            token = ""
        }
        func emit() {
            switch command {
            case "M" where numbers.count >= 2:
                path.move(to: CGPoint(x: numbers[0], y: numbers[1]))
            case "L" where numbers.count >= 2:
                path.addLine(to: CGPoint(x: numbers[0], y: numbers[1]))
            case "C" where numbers.count >= 6:
                path.addCurve(to: CGPoint(x: numbers[4], y: numbers[5]), control1: CGPoint(x: numbers[0], y: numbers[1]),
                              control2: CGPoint(x: numbers[2], y: numbers[3]))
            case "Z":
                path.closeSubpath()
            default:
                break
            }
            numbers.removeAll(keepingCapacity: true)
        }

        for ch in d {
            if ch == "M" || ch == "L" || ch == "C" || ch == "Z" {
                flushToken()
                emit()
                command = ch
            } else if ch == " " {
                flushToken()
            } else {
                token.append(ch)
            }
        }
        flushToken()
        emit()
        return path
    }
}
