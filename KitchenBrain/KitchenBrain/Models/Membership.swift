import Foundation
import Observation

/// The AI actions that cost credits.
enum AIFeature: String, CaseIterable, Identifiable {
    case recipeIdeas, photoScan, chat

    var id: String { rawValue }

    var name: String {
        switch self {
        case .recipeIdeas: return "Recipe ideas"
        case .photoScan: return "Photo scan"
        case .chat: return "Ask Kitchen Brain"
        }
    }

    /// Credits charged per use. Weighted by roughly how much each costs to run on Claude.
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
        Plan.allCases.first { $0.includes(self) } ?? .pro
    }
}

/// Subscription tiers. Prices and limits live here so they are easy to change.
enum Plan: String, CaseIterable, Identifiable {
    case free, plus, pro

    var id: String { rawValue }

    var name: String {
        switch self {
        case .free: return "Free"
        case .plus: return "Plus"
        case .pro: return "Pro"
        }
    }

    var tagline: String {
        switch self {
        case .free: return "Try it in your kitchen"
        case .plus: return "For everyday cooking"
        case .pro: return "For busy households"
        }
    }

    var priceLabel: String {
        switch self {
        case .free: return "$0"
        case .plus: return "$4.99"
        case .pro: return "$9.99"
        }
    }

    var monthlyCredits: Int {
        switch self {
        case .free: return 15
        case .plus: return 120
        case .pro: return 250
        }
    }

    var features: Set<AIFeature> {
        switch self {
        case .free: return [.recipeIdeas]
        case .plus, .pro: return Set(AIFeature.allCases)
        }
    }

    /// How many recipes one "Suggest recipes" returns.
    var recipesPerAsk: Int {
        self == .pro ? 5 : 3
    }

    /// Maximum saved recipes, or nil for unlimited.
    var savedRecipeLimit: Int? {
        self == .free ? 10 : nil
    }

    var rank: Int {
        Plan.allCases.firstIndex(of: self) ?? 0
    }

    func includes(_ feature: AIFeature) -> Bool {
        features.contains(feature)
    }

    /// What the plan includes, for the plans screen.
    var perks: [String] {
        var list = ["\(monthlyCredits) AI credits every month", "Recipe ideas, \(recipesPerAsk) per ask"]
        if includes(.photoScan) {
            list.append("Photo scan for receipts and fridges")
        }
        if includes(.chat) {
            list.append("Ask Kitchen Brain anything")
        }
        if let limit = savedRecipeLimit {
            list.append("Save up to \(limit) recipes")
        } else {
            list.append("Unlimited saved recipes")
        }
        list.append("Kitchen inventory and grocery list")
        return list
    }

    /// Features this plan doesn't include, shown greyed out.
    var excluded: [String] {
        AIFeature.allCases.filter { !includes($0) }.map(\.name)
    }
}

/// Why the plans screen is being shown.
enum PaywallReason: Identifiable, Equatable {
    case browse
    case locked(AIFeature)
    case outOfCredits(AIFeature)
    case recipeLimit(Int)

    var id: String {
        switch self {
        case .browse: return "browse"
        case .locked(let feature): return "locked-\(feature.rawValue)"
        case .outOfCredits(let feature): return "credits-\(feature.rawValue)"
        case .recipeLimit: return "recipe-limit"
        }
    }

    var message: String? {
        switch self {
        case .browse:
            return nil
        case .locked(let feature):
            return "\(feature.name) is included with \(feature.minimumPlan.name) and up."
        case .outOfCredits(let feature):
            return "You're out of credits for this month. \(feature.name) uses \(feature.credits)."
        case .recipeLimit(let limit):
            return "The Free plan keeps up to \(limit) saved recipes."
        }
    }
}

/// The user's plan and how many credits they've used this month. Stored in UserDefaults.
///
/// Demo build: `switchTo(_:)` changes plan without charging. Real purchases need StoreKit.
@Observable
final class Membership {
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

    var creditsRemaining: Int {
        max(0, plan.monthlyCredits - creditsUsed)
    }

    var renewsOn: Date {
        Calendar.current.date(byAdding: .month, value: 1, to: periodStart) ?? periodStart
    }

    /// Nil when the feature can run now; otherwise why it can't.
    func paywallReason(for feature: AIFeature) -> PaywallReason? {
        refreshPeriod()
        guard plan.includes(feature) else { return .locked(feature) }
        guard creditsRemaining >= feature.credits else { return .outOfCredits(feature) }
        return nil
    }

    /// Call after a successful AI response, so failed requests are free.
    func charge(_ feature: AIFeature) {
        creditsUsed += feature.credits
        save()
    }

    /// Demo only: switches plan without a purchase and starts a fresh month of credits.
    func switchTo(_ newPlan: Plan) {
        plan = newPlan
        creditsUsed = 0
        periodStart = .now
        save()
    }

    /// Starts a new month of credits once the current one has ended.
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
