// PilotPersonTints.swift
// Kitchen Brain, direction "Pilot": the eight person colours and who has which (design-system.md 1.5).
// Foundation-only, so the assignment rule is tested on Linux. The SwiftUI colours (`tint`, `deep`, `mid`) are in
// PilotTheme.swift.

import Foundation

/// Eight person colours. Names are always written out; there are never initials. No tint is red or pink.
enum PersonTint: Int, CaseIterable, Codable {
    case honey, sage, sky, lilac, sea, sand, slate, olive

    /// sRGB 0xRRGGBB: the card and pill fill, the words and glyphs on it, and the 10 pt dot and 24 x 3 rule.
    var hex: (tint: UInt32, deep: UInt32, mid: UInt32) {
        switch self {
        case .honey: return (0xF9E2A7, 0x5A3D00, 0xB07F10)
        case .sage: return (0xD6E7D0, 0x284A2A, 0x4E9A5B)
        case .sky: return (0xD2E2F7, 0x1C4679, 0x3F7FD1)
        case .lilac: return (0xEBDCF4, 0x55296E, 0x9B5CC6)
        case .sea: return (0xCFE6E2, 0x1E4B45, 0x2E8B80)
        case .sand: return (0xEEDFCB, 0x4D3519, 0xA0743F)
        case .slate: return (0xDDE3EA, 0x27374A, 0x5F7A99)
        case .olive: return (0xE6E9C5, 0x3D4410, 0x7E8C25)
        }
    }
}

/// The view layer's colour for each household member (HouseholdMember has no colour field). DECISION 1.5:
/// the cook gets honey; everyone else the lowest free index, in household order; leaving frees an index; nobody's
/// colour ever moves; a ninth person reuses index n mod 8. Stored as [uuidString: index] in UserDefaults.
///
/// Pass the whole household (`household.members.map(\.id)`). A member missing from one call keeps their stored
/// colour until someone new takes that index, so a call with only some members (the voters, say) moves nobody.
/// Defaults are written only when a colour was given or a stale entry dropped, never for an empty list.
enum PersonTints {
    static let defaultsKey = "pilot.personTints"

    static func resolve(_ memberIDs: [UUID], cook: UUID?, defaults: UserDefaults = .standard) -> [UUID: PersonTint] {
        guard !memberIDs.isEmpty else { return [:] }
        let stored = storedMap(defaults)
        let assigned = assign(memberIDs.map(\.uuidString), cook: cook?.uuidString, stored: stored)
        if assigned != stored {
            defaults.set(assigned, forKey: defaultsKey)
        }
        return tints(memberIDs, from: assigned)
    }

    /// The colours `resolve` would give, read without writing: for a view's first frame (its init, which runs again
    /// on every parent update). Call `resolve` once on appear to store them.
    static func peek(_ memberIDs: [UUID], cook: UUID?, defaults: UserDefaults = .standard) -> [UUID: PersonTint] {
        guard !memberIDs.isEmpty else { return [:] }
        let assigned = assign(memberIDs.map(\.uuidString), cook: cook?.uuidString, stored: storedMap(defaults))
        return tints(memberIDs, from: assigned)
    }

    private static func tints(_ memberIDs: [UUID], from assigned: [String: Int]) -> [UUID: PersonTint] {
        var out: [UUID: PersonTint] = [:]
        for id in memberIDs {
            out[id] = PersonTint(rawValue: assigned[id.uuidString] ?? 0) ?? .honey
        }
        return out
    }

    /// The stored map, keeping only entries whose value is a whole number.
    static func storedMap(_ defaults: UserDefaults) -> [String: Int] {
        guard let raw = defaults.dictionary(forKey: defaultsKey) else { return [:] }
        var map: [String: Int] = [:]
        for (key, value) in raw {
            if let index = value as? Int { map[key] = index }
        }
        return map
    }

    /// The rule on plain keys (uuidStrings), so it can be tested anywhere. Returns the map to store: every member in
    /// `memberKeys` has an index in 0..<8; entries of people not in this call are kept unless someone new took their
    /// index (then they had left, and leaving frees an index).
    static func assign(_ memberKeys: [String], cook: String?, stored: [String: Int]) -> [String: Int] {
        let count = PersonTint.allCases.count
        var map = stored.filter { $0.value >= 0 && $0.value < count }

        var present: [String] = []
        var seen = Set<String>()
        for key in memberKeys where seen.insert(key).inserted {
            present.append(key)
        }
        // The cook is given a colour first, so a new household's cook gets honey.
        var order = present
        if let cook, let at = order.firstIndex(of: cook) {
            order.remove(at: at)
            order.insert(cook, at: 0)
        }

        var used = Set<Int>()
        var holders = 0
        for key in present {
            if let index = map[key] {
                used.insert(index)
                holders += 1
            }
        }
        for key in order where map[key] == nil {
            let index = (0..<count).first { !used.contains($0) } ?? (holders % count)
            for (other, value) in map where value == index && !seen.contains(other) {
                map[other] = nil
            }
            map[key] = index
            used.insert(index)
            holders += 1
        }
        return map
    }
}
