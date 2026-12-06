import SwiftUI

/// Plan comparison and upgrade screen.
struct PlansView: View {
    @Environment(\.dismiss) private var dismiss

    var reason: PaywallReason = .browse

    private var membership: Membership { .shared }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        SmallCaps("Kitchen Brain")
                        Text("Plans")
                            .font(Theme.title())
                            .foregroundStyle(Theme.ink)
                    }

                    if Membership.demoAllAccess {
                        Label("Your demo has everything unlocked. This is what customers will choose from.", systemImage: "lock.open")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Theme.accentText)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    } else if let message = reason.message {
                        Text(message)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Theme.accentText)
                    } else {
                        Text("Your kitchen and grocery list are always free. Plans add AI and more of your household.")
                            .font(.system(size: 15))
                            .foregroundStyle(Theme.inkSecondary)
                    }

                    ForEach(Plan.allCases) { plan in
                        PlanCard(plan: plan, currentPlan: membership.plan) {
                            membership.switchTo(plan)
                            dismiss()
                        }
                    }

                    creditGuide

                    Text("Demo build: choosing a plan doesn't charge anything. Real subscriptions will go through the App Store.")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.inkTertiary)
                }
                .padding(20)
            }
            .background(Theme.bg)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .presentationBackground(Theme.bg)
    }

    private var creditGuide: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What credits buy")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Theme.ink)
            ForEach(AIFeature.allCases) { feature in
                HStack(spacing: 12) {
                    Image(systemName: feature.symbol)
                        .foregroundStyle(Theme.accentText)
                        .frame(width: 24)
                    Text(feature.name)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Text(feature.credits == 1 ? "1 credit" : "\(feature.credits) credits")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.inkSecondary)
                }
            }
            Text("Credits reset every month. Failed requests don't use any.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.inkTertiary)
        }
        .card(padding: 18, radius: 22)
    }
}

struct PlanCard: View {
    let plan: Plan
    let currentPlan: Plan
    let choose: () -> Void

    private var isCurrent: Bool { plan == currentPlan && !Membership.demoAllAccess }

    /// Plus is the black card; the others are white.
    private var isFeatured: Bool { plan == .plus }
    private var ink: Color { isFeatured ? .white : Theme.ink }
    private var secondary: Color { isFeatured ? Color.white.opacity(0.7) : Theme.inkSecondary }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    if isFeatured {
                        SmallCaps("Most households", color: Theme.accent)
                    }
                    Text(plan.name)
                        .font(Theme.serif(30))
                        .foregroundStyle(ink)
                    Text(plan.tagline)
                        .font(.system(size: 14))
                        .foregroundStyle(secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(plan.priceLabel)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(ink)
                    Text(plan.priceNote)
                        .font(.system(size: 12))
                        .foregroundStyle(secondary)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(plan.perks, id: \.self) { perk in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.accent)
                            .padding(.top, 3)
                        Text(perk)
                            .font(.system(size: 15))
                            .foregroundStyle(ink)
                    }
                }
            }

            if isCurrent {
                Text("Your plan")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .overlay(Capsule().strokeBorder(secondary, lineWidth: 1.5))
            } else {
                Button(plan.rank > currentPlan.rank ? "Get \(plan.name)" : "Switch to \(plan.name)", action: choose)
                    .buttonStyle(isFeatured ? FilledPillStyle() : FilledPillStyle(fill: Theme.ink, ink: .white))
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isFeatured ? Theme.ink : Theme.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
