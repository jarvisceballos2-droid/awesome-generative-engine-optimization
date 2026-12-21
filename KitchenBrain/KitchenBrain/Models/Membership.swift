import Foundation
import Observation

/// The AI actions that cost credits.
enum AIFeature: String, CaseIterable, Identifiable {
    case recipeIdeas, photoScan, chat

    var id: String { rawValue }

    var name: String {
        switch self {
        case .recipeIdeas: return "Dinner ideas"
        case .photoScan: return "Photo scan"
        case .chat: return "Chat with Sous"
        }
    }

    /// Credits charged per use, weighted by roughly what each costs to run.
    var credits: Int {
        switch self {
        case .recipeIdeas: return 3
        case .photoScan: return 2
        case .chat: return 1
        }
    }

    var symbol: String {
        switch self {
        case .recipeIdeas: return "fork.knife"
        case .photoScan: return "camera.viewfinder"
        case .chat: return "text.bubble"
        }
    }

    /// The cheapest plan that includes this feature.
    var minimumPlan: Plan {
        Plan.allCases.first { $0.includes(self) } ?? .plus
    }
}

/// Subscription tiers, following the Mise deck. Prices and limits live here.
enum Plan: String, CaseIterable, Identifiable {
    case free, student, plus

    var id: String { rawValue }

    var name: String {
        switch self {
        case .free: return "Free"
        case .student: return "Student"
        case .plus: return "Plus"
        }
    }

    var tagline: String {
        switch self {
        case .free: return "Tonight and your fridge"
        case .student: return "Plus for 1–4 roommates"
        case .plus: return "The whole household"
        }
    }

    var priceLabel: String {
        switch self {
        case .free: return "$0"
        case .student: return "$4.99"
        case .plus: return "$9.99"
        }
    }

    var priceNote: String {
        switch self {
        case .free: return "forever"
        case .student: return "a month · .edu email"
        case .plus: return "a month · or $79.99 a year"
        }
    }

    /// Monthly AI credits. Generous enough to feel unlimited for normal use on the default model;
    /// see docs/MONTHLY-PLAN.md for the cost math.
    var monthlyCredits: Int {
        switch self {
        case .free: return 20
        case .student: return 200
        case .plus: return 500
        }
    }

    var features: Set<AIFeature> {
        switch self {
        case .free: return [.recipeIdeas, .photoScan]
        case .student, .plus: return Set(AIFeature.allCases)
        }
    }

    var profileLimit: Int {
        switch self {
        case .free: return 1
        case .student: return 4
        case .plus: return 12
        }
    }

    var includesHouseRules: Bool { self != .free }

    var recipesPerAsk: Int { self == .plus ? 5 : 3 }

    var savedRecipeLimit: Int? { self == .free ? 10 : nil }

    var rank: Int { Plan.allCases.firstIndex(of: self) ?? 0 }

    func includes(_ feature: AIFeature) -> Bool {
        features.contains(feature)
    }

    var perks: [String] {
        var list = ["\(monthlyCredits) AI credits a month", "Dinner ideas, \(recipesPerAsk) at a time", "Photo scan of fridge and receipts"]
        if includes(.chat) {
            list.append("Chat with Sous about anything")
        }
        list.append(profileLimit == 1 ? "1 household profile" : "Up to \(profileLimit) household profiles")
        if includesHouseRules {
            list.append("House rules: kosher, halal, budget")
        }
        list.append(savedRecipeLimit.map { "Save up to \($0) recipes" } ?? "Unlimited saved recipes and week plan")
        return list
    }
}

/// Why the plans screen is being shown.
enum PaywallReason: Identifiable, Equatable {
    case browse
    case locked(AIFeature)
    case outOfCredits(AIFeature)
    case recipeLimit(Int)
    case profileLimit(Int)
    case houseRules

    var id: String {
        switch self {
        case .browse: return "browse"
        case .locked(let feature): return "locked-\(feature.rawValue)"
        case .outOfCredits(let feature): return "credits-\(feature.rawValue)"
        case .recipeLimit: return "recipe-limit"
        case .profileLimit: return "profile-limit"
        case .houseRules: return "house-rules"
        }
    }

    var message: String? {
        switch self {
        case .browse:
            return nil
        case .locked(let feature):
            return "\(feature.name) comes with \(feature.minimumPlan.name) and up."
        case .outOfCredits(let feature):
            return "You're out of credits this month. \(feature.name) uses \(feature.credits)."
        case .recipeLimit(let limit):
            return "The Free plan keeps up to \(limit) saved recipes."
        case .profileLimit(let limit):
            return "Your plan includes \(limit == 1 ? "1 profile" : "\(limit) profiles")."
        case .houseRules:
            return "House rules come with Student and Plus."
        }
    }
}

/// The user's plan and this month's credit use, stored in UserDefaults.
@Observable
final class Membership {
    /// Demo build: everything unlocked and nothing counted, for the owner's own testing.
    /// Set to false to see the real Free / Student / Plus limits.
    static let demoAllAccess = true

    static let shared = Membership()

    private let defaults: UserDefaults
    private(set) var plan: Plan
    private(set) var creditsUsed: Int
    private(set) var periodStart: Date

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.plan = Plan(rawValue: defaults.string(forKey: Keys.plan) ?? "") ?? .free
        self.creditsUsed = defaults.integer(forKey: Keys.creditsUsed)
        self.periodStart = defaults.object(forKey: Keys.periodStart) as? Date ?? .now
        refreshPeriod()
        save()
    }

    /// The plan whose limits apply right now.
    var effectivePlan: Plan {
        Self.demoAllAccess ? .plus : plan
    }

    var creditsRemaining: Int {
        max(0, effectivePlan.monthlyCredits - creditsUsed)
    }

    var renewsOn: Date {
        Calendar.current.date(byAdding: .month, value: 1, to: periodStart) ?? periodStart
    }

    /// Nil when the feature can run now; otherwise why it can't.
    func paywallReason(for feature: AIFeature) -> PaywallReason? {
        if Self.demoAllAccess { return nil }
        refreshPeriod()
        guard plan.includes(feature) else { return .locked(feature) }
        guard creditsRemaining >= feature.credits else { return .outOfCredits(feature) }
        return nil
    }

    /// Call after a successful AI response, so failed requests are free.
    func charge(_ feature: AIFeature) {
        guard !Self.demoAllAccess else { return }
        creditsUsed += feature.credits
        save()
    }

    /// Demo only: switches plan without a purchase and starts a fresh month.
    func switchTo(_ newPlan: Plan) {
        plan = newPlan
        creditsUsed = 0
        periodStart = .now
        save()
    }

    private func refreshPeriod() {
        let now = Date.now
        guard now >= renewsOn else { return }
        var start = periodStart
        while let next = Calendar.current.date(byAdding: .month, value: 1, to: start), next <= now {
            start = next
        }
        periodStart = start
        creditsUsed = 0
        save()
    }

    private func save() {
        defaults.set(plan.rawValue, forKey: Keys.plan)
        defaults.set(creditsUsed, forKey: Keys.creditsUsed)
        defaults.set(periodStart, forKey: Keys.periodStart)
    }

    private enum Keys {
        static let plan = "membership.plan"
        static let creditsUsed = "membership.creditsUsed"
        static let periodStart = "membership.periodStart"
    }
}
