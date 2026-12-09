import Foundation

/// "Building your kitchen brain" (00-brief.md:64), for the questionnaire's last step and Settings.
enum BrainLines {
    /// Exactly, in order:
    /// 1. "Cooking for <headcountLabel>." ("Cooking for 5 people.")
    /// 2. The members with any rule, in household order, each as one sentence, then "Noted.", all joined by spaces:
    ///    "<name> is <eating label lowercased>." when the eating style is the only rule, otherwise "<name>: " plus the
    ///    parts of `HouseholdMember.summary` lowercased and joined by ", " with "everything" left out, then ".".
    ///    Example (sample): "Rosa is pescatarian. Lucy: vegetarian, no mushrooms. Dad: no pork. Noted."
    ///    The line is left out when nobody has a rule.
    /// 3. "<N> dinners work for everyone, as written." (`dinnerCount(everyoneUnchanged: true)`, maxMinutes nil);
    ///    "1 dinner works for everyone, as written." for one.
    /// 4. When `weeknightMinutes` W is set, with M = `dinnerCount(maxMinutes: W, everyoneUnchanged: true)`:
    ///    "<M> of them fit a <W>-minute weeknight." when M ≥ 20, else
    ///    "Only <M> of them fit a <W>-minute weeknight, so we'll loosen the time first on busy nights."
    static func lines(household: Household, index: CookbookIndex) -> [String] {
        var lines = ["Cooking for \(household.headcountLabel)."]

        let sentences = household.members.compactMap(sentence(for:))
        if !sentences.isEmpty {
            lines.append((sentences + ["Noted."]).joined(separator: " "))
        }

        let dinners = index.dinnerCount(for: household, maxMinutes: nil, everyoneUnchanged: true)
        lines.append(dinners == 1 ? "1 dinner works for everyone, as written." : "\(dinners) dinners work for everyone, as written.")

        if let minutes = household.rules.weeknightMinutes {
            let quick = index.dinnerCount(for: household, maxMinutes: minutes, everyoneUnchanged: true)
            if quick >= 20 {
                lines.append("\(quick) of them fit a \(minutes)-minute weeknight.")
            } else {
                lines.append("Only \(quick) of them fit a \(minutes)-minute weeknight, so we'll loosen the time first on busy nights.")
            }
        }
        return lines
    }

    /// One member's sentence, or nil when the member has no rule (their summary is "Everything" alone).
    private static func sentence(for member: HouseholdMember) -> String? {
        let everything = EatingStyle.everything.label.lowercased()
        let parts = member.summary
            .components(separatedBy: " · ")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty && $0 != everything }
        guard !parts.isEmpty else { return nil }
        let trimmed = member.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? "Someone" : trimmed
        if member.eating != .everything, parts == [member.eating.label.lowercased()] {
            return "\(name) is \(parts[0])."
        }
        return "\(name): \(parts.joined(separator: ", "))."
    }
}
