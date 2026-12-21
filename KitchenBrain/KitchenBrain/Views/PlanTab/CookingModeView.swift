// CookingModeView.swift
// Kitchen Brain, direction "Pilot": cooking mode (08b), screens spec 8.2. Package V3a.
// Moved out of RecipeDetailView.swift. The old StepTimer is gone: the engine's CookTimes finds each step's time
// (spec (d9) accept 3), and CookTimer rings when the phone is locked.
// Built from the V0 components and tokens. Local pieces, reported: the step text (DECISION 8.2: 22/30 regular, the
// head size at body weight, made from PilotTextStyle.head) and the timer bar's row around PilotMeter.

import SwiftUI
import UIKit

/// One step at a time, readable from the counter. Page 0 is the ingredients (KB-05), then one page per step. The
/// timer lives here (KB-14), so it survives page changes. "We cooked this" opens 08c; once it is done, cooking mode
/// hands its toast to `onFinished` and closes.
struct CookingModeView: View {
    let dish: RecipeDraft
    let onFinished: (PilotToastItem) -> Void

    /// `dish` is the dish as the recipe shows it: fresh kitchen marks, at the chosen servings.
    init(dish: RecipeDraft, onFinished: @escaping (PilotToastItem) -> Void = { _ in }) {
        self.dish = dish
        self.onFinished = onFinished
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(PilotRouter.self) private var router: PilotRouter?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Effects.settingKey) private var effectsOn = true

    @State private var page = 0
    @State private var timer: CookTimerRun? = nil
    /// A second timer waiting for "Replace the 4:07 timer?" (DECISION 8.2).
    @State private var asking: CookTimerAsk? = nil
    /// The last notification request, so two quick timers are scheduled in the order they were started.
    @State private var scheduling: Task<Void, Never>? = nil
    @State private var showsCooked = false
    /// Sous over cooking mode (a sheet), asked about this dish; the page and the timer stay as they are.
    @State private var showsSous = false
    @State private var finishedToast: PilotToastItem? = nil

    var body: some View {
        let steps = RecipeScreenText.cookSteps(dish.steps)
        VStack(spacing: 0) {
            PilotNavBar(.back(RecipeScreenText.recipeBack,
                              middle: RecipeScreenText.pageTitle(page: page, stepCount: steps.count),
                              onBack: close)) {
                Button(RecipeScreenText.askSous) { showsSous = true }
                    .buttonStyle(.pilotQuiet(.small))
            }
            if KBDesign.isYolk {
                CookYolkBars(current: page, total: RecipeScreenText.pageCount(stepCount: steps.count))
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.bottom, PilotSpace.s)
            }
            if let timer {
                CookTimerBar(run: timer, onClear: clearTimer)
                    .transition(.opacity)
            }
            TabView(selection: $page) {
                ingredientsPage
                    .tag(0)
                ForEach(steps.indices, id: \.self) { index in
                    stepPage(steps[index], step: index + 1)
                        .tag(index + 1)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) { footer(stepCount: steps.count) }
        .alert(replaceTitle, isPresented: askingShown, presenting: asking) { ask in
            Button(RecipeScreenText.replace) { begin(step: ask.step, minutes: ask.minutes) }
            Button(RecipeScreenText.keepIt, role: .cancel) {}
        }
        .sheet(isPresented: $showsSous) { SousChatView(startPrompt: RecipeScreenText.askSousPrompt(dish.title)) }
        // Sous, opened over cooking, is going somewhere else (the camera, a tab): step out of her way.
        .onChange(of: router?.closeSheetsToken) { _, _ in
            showsSous = false
            dismiss()
        }
        .sheet(isPresented: $showsCooked, onDismiss: cookedClosed) {
            CookedSheet(dish: dish) { toast in
                finishedToast = toast
            }
        }
        .task(id: timer?.endsAt) { await ringWhenDone() }
        // DECISION 8.2: the screen stays on while the cover is up.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            CookTimer.cancel()
        }
        .pilotRoot()
    }

    // MARK: Pages

    /// The 8.1 rows at the chosen servings, without the add buttons.
    private var ingredientsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(dish.ingredients) { ingredient in
                    RecipeIngredientRow(ingredient: ingredient)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotLayout.contentTopUnderBar)
            .padding(.bottom, PilotSpace.xl)
        }
    }

    /// The step in 22/30 regular, then its timer button at +24 when CookTimes finds a time in it.
    private func stepPage(_ text: String, step: Int) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(text)
                    .modifier(CookStepText())
                    .foregroundStyle(PilotColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                timerButton(for: text, step: step)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PilotLayout.margin)
            .padding(.top, PilotLayout.contentTopUnderBar)
            .padding(.bottom, PilotSpace.xl)
        }
    }

    /// `.pilotSecondary` "Start a 20 min timer", or quiet small "Stop" while this step's timer runs.
    @ViewBuilder private func timerButton(for text: String, step: Int) -> some View {
        if let minutes = CookTimes.minutes(in: text), minutes > 0 {
            if let run = timer, run.step == step, !run.rang {
                Button(RecipeScreenText.stopTimer, action: stopTimer)
                    .buttonStyle(.pilotQuiet(.small))
                    .padding(.leading, -PilotSpace.m)
                    .padding(.top, PilotSpace.xl)
            } else {
                Button {
                    startTimer(step: step, minutes: minutes)
                } label: {
                    Label {
                        Text(RecipeScreenText.timerButton(minutes: minutes))
                    } icon: {
                        PilotSymbol(.timer)
                    }
                }
                .buttonStyle(.pilotSecondary)
                .padding(.top, PilotSpace.xl)
            }
        }
    }

    // MARK: Footer

    /// Key "Next step" ("We cooked this" on the last page); quiet small "Previous step" leading from page 1 on.
    /// At accessibility sizes the two stack.
    private func footer(stepCount: Int) -> some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: PilotSpace.s))
                             : AnyLayout(HStackLayout(spacing: PilotSpace.s))
        return PinnedFooter {
            layout {
                if page > 0 {
                    Button(RecipeScreenText.previousStep, action: previous)
                        .buttonStyle(.pilotQuiet(.small))
                        .padding(.leading, -PilotSpace.m)
                }
                Button(RecipeScreenText.nextLabel(page: page, stepCount: stepCount)) {
                    next(stepCount: stepCount)
                }
                .buttonStyle(.pilotKey)
            }
        }
    }

    private var pageAnimation: Animation? {
        PilotMotion.gated(PilotMotion.select, effectsOn: effectsOn, reduceMotion: reduceMotion)
    }

    private func next(stepCount: Int) {
        if page >= RecipeScreenText.pageCount(stepCount: stepCount) - 1 {
            showsCooked = true
        } else {
            withAnimation(pageAnimation) { page += 1 }
        }
    }

    private func previous() {
        guard page > 0 else { return }
        withAnimation(pageAnimation) { page -= 1 }
    }

    // MARK: Timer (KB-14)

    private var replaceTitle: String {
        guard let asking else { return "" }
        return RecipeScreenText.replaceQuestion(seconds: asking.secondsLeft)
    }

    private var askingShown: Binding<Bool> {
        Binding(
            get: { asking != nil },
            set: { if !$0 { asking = nil } }
        )
    }

    /// One timer at a time: a running one is replaced only after "Replace the 4:07 timer?".
    private func startTimer(step: Int, minutes: Int) {
        if let run = timer, !run.rang {
            let left = RecipeScreenText.secondsLeft(until: run.endsAt, now: Date())
            if left > 0 {
                asking = CookTimerAsk(step: step, minutes: minutes, secondsLeft: left)
                return
            }
        }
        begin(step: step, minutes: minutes)
    }

    /// The on-screen countdown at once; the notification (which asks for permission the first time) after it.
    private func begin(step: Int, minutes: Int) {
        let total = minutes * 60
        let endsAt = Date().addingTimeInterval(TimeInterval(total))
        withAnimation(pageAnimation) {
            timer = CookTimerRun(endsAt: endsAt, total: total, step: step, rang: false)
        }
        let body = RecipeScreenText.notificationBody(title: dish.title, step: step)
        let previous = scheduling
        scheduling = Task {
            _ = await previous?.value
            guard timer?.endsAt == endsAt else { return }          // stopped or replaced before its turn
            _ = await CookTimer.schedule(after: max(endsAt.timeIntervalSinceNow, 1), title: RecipeScreenText.timesUp,
                                         body: body)
            // Stopped while the permission prompt was up: take the notification back off. A replacement waits for
            // this task and schedules its own after it.
            if timer?.endsAt != endsAt {
                CookTimer.cancel()
            }
        }
    }

    private func stopTimer() {
        withAnimation(pageAnimation) { timer = nil }
        CookTimer.cancel()
    }

    /// A tap on "Time's up" clears the bar (and the delivered notification).
    private func clearTimer() {
        stopTimer()
    }

    /// At zero: "Time's up" stays until tapped, with the success haptic (Effects off: none). When the phone was
    /// locked, the notification has already rung, so a late wake-up stays quiet.
    private func ringWhenDone() async {
        guard let run = timer, !run.rang else { return }
        let wait = run.endsAt.timeIntervalSinceNow
        if wait > 0 {
            try? await Task.sleep(for: .seconds(wait))
        }
        guard !Task.isCancelled, let now = timer, now.endsAt == run.endsAt, !now.rang else { return }
        timer?.rang = true
        if Date().timeIntervalSince(run.endsAt) < 3 {
            Effects.play(.success)
        }
    }

    // MARK: Closing

    /// Back: stops the timer and closes cooking mode (the recipe is under it).
    private func close() {
        timer = nil
        CookTimer.cancel()
        dismiss()
    }

    /// 08c closed: after Done, cooking mode closes too and the recipe gets the toast (DECISION 8.3).
    private func cookedClosed() {
        guard let toast = finishedToast else { return }
        finishedToast = nil
        timer = nil
        CookTimer.cancel()
        onFinished(toast)
        dismiss()
    }
}

// MARK: - Timer state

/// The running timer: when it ends, its length, the step that started it, and whether it has rung.
private struct CookTimerRun: Equatable {
    var endsAt: Date
    var total: Int
    var step: Int
    var rang: Bool
}

/// A timer waiting for the replace question.
private struct CookTimerAsk {
    let step: Int
    let minutes: Int
    let secondsLeft: Int
}

// MARK: - Parts

/// Under the bar while a timer exists, on every page (KB-14): `PilotMeter` (remaining over total, ink) across the
/// content width and "4:07 left" in meta trailing; "Time's up" once it has rung, and then a tap clears it.
private struct CookTimerBar: View {
    let run: CookTimerRun
    let onClear: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = run.rang ? 0 : RecipeScreenText.secondsLeft(until: run.endsAt, now: context.date)
            let words = run.rang ? RecipeScreenText.timesUp : RecipeScreenText.timerLeft(seconds: left)
            if run.rang {
                Button(action: onClear) {
                    row(left: left, words: words)
                }
                .buttonStyle(DimOnPressStyle())
                .accessibilityLabel(Text(RecipeScreenText.timerSpoken))
                .accessibilityValue(Text(words))
                .accessibilityHint(Text(RecipeScreenText.clearTimerHint))
            } else {
                row(left: left, words: words)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(RecipeScreenText.timerSpoken))
                    .accessibilityValue(Text(words))
            }
        }
    }

    private func row(left: Int, words: String) -> some View {
        HStack(spacing: PilotSpace.m) {
            PilotMeter(value: CGFloat(left) / CGFloat(max(run.total, 1)))
            Text(words)
                .monospacedDigit()
                .pilotText(.meta)
                .foregroundStyle(PilotColor.ink)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, PilotLayout.margin)
        .padding(.vertical, PilotSpace.s)
        .frame(maxWidth: .infinity, minHeight: PilotLayout.minTarget)
        .background(PilotColor.canvas)
        .contentShape(Rectangle())
    }
}

/// Yolk's cooking progress (yolk.css .cook-bars): one 4 pt bar per page across the width, 4 apart; the pages done in
/// ink, the page on screen in yolk, the rest surface 2. `current` is the 0-based page. Decorative: the bar's middle
/// title already says "Step 2 of 6".
private struct CookYolkBars: View {
    let current: Int
    let total: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<max(total, 1), id: \.self) { i in
                RoundedRectangle(cornerRadius: PilotRadius.bar)
                    .fill(i == current ? YolkPalette.yolk : (i < current ? PilotColor.ink : PilotColor.surface2))
                    .frame(maxWidth: .infinity)
                    .frame(height: 4)
            }
        }
        .accessibilityHidden(true)
    }
}

/// DECISION 8.2: a step is read from arm's length, so it is set at the head size (22) in the regular face, on a
/// 30 pt line; it scales with `.title2` like the head style and keeps the head's tracking.
private struct CookStepText: ViewModifier {
    /// The step's line height from the spec (22/30).
    private static let lineHeight: CGFloat = 30

    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        let style = PilotTextStyle.head
        let k = style.scale(at: typeSize)
        let natural = style.size * PilotTextStyle.naturalLine      // Figtree 1.2, Schibsted Grotesk 1.234
        return content
            .font(.pilot(PilotFont.Face.regular.resolved(for: legibilityWeight), size: style.size, relativeTo: .title2))
            .tracking(style.tracking * k)
            .lineSpacing(max(0, Self.lineHeight - natural) * k)
            .padding(.vertical, (Self.lineHeight - natural) / 2 * k)
    }
}
