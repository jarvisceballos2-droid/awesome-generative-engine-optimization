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
                    Text("Plans")
                        .font(Brand.font(46, .heavy))
                        .tracking(-1.6)
                        .foregroundStyle(Theme.text)

                    if Membership.demoAllAccess {
                        Label("Your demo has everything unlocked. This is what customers will choose from.", systemImage: "lock.open.fill")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Theme.onButter)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.butter, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    } else if let message = reason.message {
                        Text(message)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Theme.coral)
                    } else {
                        Text("Your fridge and grocery list are always free. Plans add AI and more of your household.")
                            .font(.system(size: 15))
                            .foregroundStyle(Theme.textSecondary)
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
                        .foregroundStyle(Theme.textTertiary)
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
            SectionTitle(title: "What credits buy")
            ForEach(AIFeature.allCases) { feature in
                HStack(spacing: 12) {
                    Image(systemName: feature.symbol)
                        .foregroundStyle(Theme.coral)
                        .frame(width: 24)
                    Text(feature.name)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Text(feature.credits == 1 ? "1 credit" : "\(feature.credits) credits")
                        .font(Brand.font(14, .semibold))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Text("Credits reset every month. Failed requests don't use any.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textTertiary)
        }
        .surfaceCard()
    }
}

struct PlanCard: View {
    let plan: Plan
    let currentPlan: Plan
    let choose: () -> Void

    private var isCurrent: Bool { plan == currentPlan && !Membership.demoAllAccess }

    private var fill: Color {
        switch plan {
        case .free: return Theme.surface
        case .student: return Theme.sky
        case .plus: return Theme.coral
        }
    }

    private var ink: Color {
        switch plan {
        case .free: return Theme.text
        case .student: return Theme.onSky
        case .plus: return Theme.onCoral
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.name)
                        .font(Brand.font(30, .heavy))
                        .tracking(-0.8)
                    Text(plan.tagline)
                        .font(.system(size: 14, weight: .medium))
                        .opacity(0.8)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(plan.priceLabel)
                        .font(Brand.font(30, .heavy))
                    Text(plan.priceNote)
                        .font(.system(size: 12))
                        .opacity(0.75)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(plan.perks, id: \.self) { perk in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .heavy))
                            .padding(.top, 3)
                        Text(perk)
                            .font(.system(size: 15))
                    }
                }
            }

            if isCurrent {
                Text("Your plan")
                    .font(Brand.font(16, .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .overlay(Capsule().strokeBorder(ink, lineWidth: 2))
            } else {
                Button(plan.rank > currentPlan.rank ? "Get \(plan.name)" : "Switch to \(plan.name)", action: choose)
                    .buttonStyle(.pill(fill: plan == .free ? Theme.text : ink, ink: plan == .free ? Theme.bg : fill))
            }
        }
        .foregroundStyle(ink)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(fill, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}
