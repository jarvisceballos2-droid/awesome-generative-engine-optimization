// KitchenCheckView.swift
// Kitchen Brain, direction "Pilot": "Check my kitchen brain" (screens spec 11.4, spec (d7) and (h9), PERF-16, KB-10),
// package V6. Pushed inside Settings' NavigationStack.
//
// What Kitchen Brain knows (`BrainLines`, worked out off the main thread once the cookbook is loaded), the cookbook and
// its load time, "Test my AI key", the `PerfLog` timings and the build. Opening the screen sends no request: only a tap
// on "Test my AI key" runs `KeyCheck`, once per tap.

import SwiftUI

struct KitchenCheckView: View {
    /// Set by the DEBUG shot init: the lines and the cookbook value are given, nothing is loaded.
    private let preset: Bool

    @Environment(\.dismiss) private var dismiss
    @AppStorage(Household.storageKey) private var household = Household()
    @State private var lines: [String]?
    @State private var cookbook: String?
    @State private var timings: [SettingsTimingRow] = []
    @State private var build = ""

    init() {
        preset = false
    }

    #if DEBUG
    /// Screenshot shots: the BrainLines and the "Cookbook" value as worked out beforehand (no async state).
    init(shotLines: [String], shotCookbook: String?) {
        preset = true
        _lines = State(initialValue: shotLines)
        _cookbook = State(initialValue: shotCookbook)
        _timings = State(initialValue: Self.readTimings())
        _build = State(initialValue: Self.readBuild())
    }
    #endif

    var body: some View {
        VStack(spacing: 0) {
            PilotNavBar(.back(SettingsText.checkBack, middle: SettingsText.checkMiddle, onBack: { dismiss() }))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(SettingsText.checkHead)
                        .pilotText(.title)
                        .foregroundStyle(PilotColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, PilotLayout.margin)
                        .padding(.top, PilotLayout.contentTopUnderBar)
                    knows.padding(.top, 16)
                    // Cookbook and the key test are one list: row on row, each with its hair line (no gap between).
                    VStack(spacing: 0) {
                        SettingsInfoRow(title: SettingsText.cookbook, value: cookbook ?? SettingsText.cookbookLoading)
                        SettingsKeyTestRow()
                    }
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, 32)
                    // A section head (600 22/28), so "Speed" reads above its rows, not as one more row.
                    SectionHeader(SettingsText.speedHead, kind: .head).padding(.top, 32)
                    VStack(spacing: 0) {
                        ForEach(timings, id: \.title) { row in
                            SettingsInfoRow(title: row.title, value: row.value)
                        }
                    }
                    .padding(.horizontal, PilotLayout.margin)
                    .padding(.top, PilotSpace.m)        // value rows sit 12 under a head (3.19, 3.25)
                    SettingsInfoRow(title: SettingsText.build, value: build)
                        .padding(.horizontal, PilotLayout.margin)
                        .padding(.top, 32)
                }
                .padding(.bottom, 32)
            }
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .task(id: household) { await load() }
    }

    /// The BrainLines, one body line each, 8 apart; "Reading the cookbook…" until they are worked out.
    private var knows: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let lines {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line).pilotText(.body).foregroundStyle(PilotColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(SettingsText.knowsLoading).pilotText(.body).foregroundStyle(PilotColor.ink2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PilotLayout.margin)
    }

    // MARK: Loading

    /// Timings and the build now; then, off the main thread, the cookbook (loaded once per process, never fetched)
    /// and the BrainLines for the current household.
    private func load() async {
        timings = Self.readTimings()
        if build.isEmpty { build = Self.readBuild() }
        guard !preset else { return }
        if let index = RecipeLibrary.loadedIndex {
            cookbook = SettingsText.cookbookValue(count: index.recipes.count, milliseconds: RecipeLibrary.loadMilliseconds)
        }
        let table = household
        let worked = await Task.detached(priority: .userInitiated) { () async -> (lines: [String], count: Int, ms: Double?) in
            let index = await RecipeLibrary.ready()
            return (BrainLines.lines(household: table, index: index), index.recipes.count, RecipeLibrary.loadMilliseconds)
        }.value
        guard !Task.isCancelled else { return }
        lines = worked.lines
        cookbook = SettingsText.cookbookValue(count: worked.count, milliseconds: worked.ms)
        timings = Self.readTimings()                  // "cookbook.load" may have been logged meanwhile
    }

    private static func readTimings() -> [SettingsTimingRow] {
        SettingsText.timings { PerfLog.shared.last($0)?.milliseconds }
    }

    private static func readBuild() -> String {
        SettingsText.buildValue(version: Bundle.main.appVersion, build: PerfLog.buildDescription)
    }
}

/// "Test my AI key": "Not tested" until tapped; each tap runs one `KeyCheck` with the key that answers, then shows the
/// KB-10 words ("Connected", the refusal, "Not checked: …") and "Took <n> ms." under the row, and VoiceOver hears the
/// words. Taps while a test is running are ignored. A failed test plays the error haptic once.
struct SettingsKeyTestRow: View {
    private enum Phase: Equatable {
        case idle
        case testing
        case done(SettingsKeyResult, Double)
    }

    @State private var phase: Phase = .idle

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: test) {
                SettingsRowContent(title: SettingsText.testKey, value: value, strongValue: failed)
            }
            .buttonStyle(ShadeOnPressStyle(shape: AnyShape(Rectangle()), rest: PilotColor.canvas,
                                           pressed: PilotColor.surface, outlined: false))
            .accessibilityLabel(Text(SettingsText.testKey))
            .accessibilityValue(Text(value))
            if let milliseconds = tookMilliseconds {
                SettingsNoteLine(text: SettingsText.testTime(milliseconds: milliseconds)).padding(.top, 2)
            }
        }
    }

    private var value: String {
        switch phase {
        case .idle:
            return SettingsText.notTested
        case .testing:
            return SettingsText.testing
        case .done(let result, _):
            return SettingsText.curly(SettingsText.testValue(result))
        }
    }

    /// An outcome that is not "Connected" reads in ink (errors are words in ink, never red).
    private var failed: Bool {
        if case .done(let result, _) = phase { return !result.isConnected }
        return false
    }

    private var tookMilliseconds: Double? {
        if case .done(_, let milliseconds) = phase { return milliseconds }
        return nil
    }

    private func test() {
        guard phase != .testing else { return }
        phase = .testing
        Task {
            let tested = await SettingsKeyState.test()
            phase = .done(tested.result, tested.milliseconds)
            Effects.play(tested.result.isConnected ? .success : .error)
            // The outcome arrives seconds after the tap and only changes the row's value: VoiceOver hears it.
            AccessibilityNotification.Announcement(SettingsText.curly(SettingsText.testValue(tested.result))).post()
        }
    }
}
