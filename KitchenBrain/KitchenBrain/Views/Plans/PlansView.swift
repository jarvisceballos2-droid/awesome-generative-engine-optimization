import SwiftUI

/// Plan comparison and upgrade screen. Shown from Settings, the credit pill,
/// and whenever a locked feature or empty credit balance blocks an action.
struct PlansView: View {
    @Environment(\.dismiss) private var dismiss

    var reason: PaywallReason = .browse

    private var membership: Membership { .shared }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Plans")
                            .font(Theme.display(34))
                            .foregroundStyle(Theme.ink)
                        if let message = reason.message {
                            Label(message, systemImage: "exclamationmark.circle")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Theme.tomato)
                        } else {
                            Text("Your kitchen and grocery list are always free. Plans add AI features and monthly credits.")
                                .font(.subheadline)
                                .foregroundStyle(Theme.inkSecondary)
                        }
                    }

                    ForEach(Plan.allCases) { plan in
                        PlanCard(
                            plan: plan,
                            currentPlan: membership.plan,
                            highlighted: plan == highlightedPlan
                        ) {
                            membership.switchTo(plan)
                            dismiss()
                        }
                    }

                    creditGuide

                    Text("Demo build: choosing a plan doesn't charge anything. Real subscriptions will go through the App Store.")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkTertiary)
                }
                .padding(20)
            }
            .background(Theme.paper)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }

    /// The plan to draw attention to: the one that unlocks what the user just tried.
    private var highlightedPlan: Plan {
        switch reason {
        case .locked(let feature):
            return feature.minimumPlan
        case .outOfCredits, .recipeLimit:
            return membership.plan == .pro ? .pro : (membership.plan == .free ? .plus : .pro)
        case .browse:
            return .plus
        }
    }

    private var creditGuide: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: "What credits buy")
            ForEach(AIFeature.allCases) { feature in
                HStack(spacing: 12) {
                    Image(systemName: feature.symbol)
                        .foregroundStyle(Theme.basil)
                        .frame(width: 24)
                    Text(feature.name)
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Text(feature.credits == 1 ? "1 credit" : "\(feature.credits) credits")
                        .font(.subheadline.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(Theme.inkSecondary)
                }
                .font(.subheadline)
            }
            Text("Credits reset every month. Failed requests don't use any.")
                .font(.caption)
                .foregroundStyle(Theme.inkTertiary)
        }
        .surfaceCard()
    }
}

struct PlanCard: View {
    let plan: Plan
    let currentPlan: Plan
    let highlighted: Bool
    let choose: () -> Void

    private var isCurrent: Bool { plan == currentPlan }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(plan.name)
                            .font(Theme.display(24))
                            .foregroundStyle(Theme.ink)
                        if highlighted && !isCurrent {
                            Text("Recommended")
                                .font(.caption2.weight(.bold))
                                .textCase(.uppercase)
                                .tracking(0.6)
                                .foregroundStyle(Theme.onBasil)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Theme.basil, in: Capsule())
                        }
                    }
                    Text(plan.tagline)
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSecondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(plan.priceLabel)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Text(plan == .free ? "forever" : "per month")
                        .font(.caption)
                        .foregroundStyle(Theme.inkTertiary)
                }
            }

            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 9) {
                ForEach(plan.perks, id: \.self) { perk in
                    Label {
                        Text(perk)
                            .foregroundStyle(Theme.ink)
                    } icon: {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.basil)
                    }
                }
                ForEach(plan.excluded, id: \.self) { feature in
                    Label {
                        Text(feature)
                            .foregroundStyle(Theme.inkTertiary)
                            .strikethrough(color: Theme.inkTertiary)
                    } icon: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.inkTertiary)
                    }
                }
            }
            .font(.subheadline)

            if isCurrent {
                Text("Your current plan")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.basil)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Theme.basilSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else if plan.rank > currentPlan.rank {
                Button("Upgrade to \(plan.name)", action: choose)
                    .buttonStyle(.primary)
            } else {
                Button("Switch to \(plan.name)", action: choose)
                    .buttonStyle(.secondary)
            }
        }
        .surfaceCard(padding: 18)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                .strokeBorder(highlighted && !isCurrent ? Theme.basil : Color.clear, lineWidth: 1.5)
        )
    }
}
