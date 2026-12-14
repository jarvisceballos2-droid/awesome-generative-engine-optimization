// HouseholdEditorView.swift
// Kitchen Brain, direction "Pilot": the household editor (screens spec 11.2), 03 and 04 in edit mode, after setup.
// Package V4. Settings presents it (V6):
//
//     .sheet(isPresented: $showsHousehold) { HouseholdEditorView().presentationDetents([.large]).pilotSheet() }
//
// The root is 03 ("Settings" back, "Tap someone to change their age.", "Who eats what"), which pushes 04 ("Who's at
// the table" back, "Done"). Both edit one local copy of the household, read once when the editor opens, and nothing is
// written while it is open (PERF-07): no field binds into the stored household. It is saved once, on Done, on back from
// the root, on a swipe down, or when the app goes to the background, and only when the people changed. The save
// writes `members` into the household as it is stored then, so house rules changed elsewhere are kept. Tonight sees
// the stored household change and replans itself. People can't be reordered, so the cook stays first, and the last
// person can't be removed (KB-03).
// CEO round: the Plan tab's "Manage members" (admin only) opens this editor too; new people take the household's kind.
//
// SetupPage hides the system navigation bar, and UIKit does not start its edge swipe back while the bar is hidden, so
// both pages carry EditorSwipeBackProbe (design-system 5.4, open question 2; screens spec 1.3): a swipe from the left
// edge on 04 goes back to 03, as the bar's "Who's at the table" does.

import SwiftUI
import UIKit

struct HouseholdEditorView: View {
    @State private var household: Household
    @State private var showsDiet: Bool
    private let selected: UUID?
    /// False in the DEBUG shot, so showing the sample household never writes it.
    private let persists: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    init() {
        self.init(household: Household.current())
    }

    /// Shots and previews: a given household, optionally already on 04 with `selected` chosen; with `persists` false
    /// nothing is ever saved.
    init(household: Household, showsDiet: Bool = false, selected: UUID? = nil, persists: Bool = true) {
        _household = State(initialValue: household)
        _showsDiet = State(initialValue: showsDiet)
        self.selected = selected
        self.persists = persists
    }

    var body: some View {
        NavigationStack {
            TableSetupView(household: $household, mode: .editor(onClose: close, onNext: { showsDiet = true }))
                .background { EditorSwipeBackProbe.behindPage }
                .navigationDestination(isPresented: $showsDiet) {
                    DietSetupView(household: $household,
                                  mode: .editor(onBack: { showsDiet = false }, onDone: close),
                                  selected: selected)
                        .background { EditorSwipeBackProbe.behindPage }
                }
        }
        .onDisappear { save() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { save() }
        }
    }

    /// Done on 04, or "Settings" on 03.
    private func close() {
        save()
        dismiss()
    }

    /// Writes the people into the stored household when they changed; nothing otherwise.
    private func save() {
        guard persists else { return }
        var stored = Household.current()
        guard stored.members != household.members else { return }
        // CEO round: someone added here joins as the household's kind (family or roommate) and as a member; the
        // admin stays who it was (removing the admin hands the role to the first person, `Household.adminID`).
        let known = Set(stored.members.map(\.id))
        var members = household.members
        for index in members.indices where !known.contains(members[index].id) {
            members[index].kind = stored.kind.defaultMemberKind
            members[index].role = .member
        }
        stored.members = members
        Household.save(stored)
    }
}

// MARK: - Swipe back with the system bar hidden

/// A zero-size UIKit view behind each editor page. When it reaches the window it hands the editor's navigation stack's
/// edge swipe to EditorSwipeBack. It draws nothing, takes no touches and is hidden from VoiceOver.
private struct EditorSwipeBackProbe: UIViewRepresentable {
    /// The probe as a page background: no size, no touches, no accessibility element.
    static var behindPage: some View {
        EditorSwipeBackProbe()
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    func makeUIView(context: Context) -> EditorSwipeBackProbeView {
        let view = EditorSwipeBackProbeView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: EditorSwipeBackProbeView, context: Context) {}
}

private final class EditorSwipeBackProbeView: UIView {
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        EditorSwipeBack.shared.claim(from: self)
    }
}

/// The delegate of the editor stack's edge swipe: it lets the swipe start whenever there is a page to go back to and
/// no push or pop is running, and never on the root, where a swipe with nothing to pop would stall the stack. It keeps
/// no state (the stack is found from the swipe's own view) and lives for the whole run, so the gesture's weak
/// delegate never goes away under it.
@MainActor
private final class EditorSwipeBack: NSObject, UIGestureRecognizerDelegate {
    static let shared = EditorSwipeBack()

    /// Takes over the swipe of the navigation stack `view` is in; nothing when it is in none.
    func claim(from view: UIView) {
        guard let swipe = Self.stack(from: view)?.interactivePopGestureRecognizer else { return }
        swipe.delegate = self
        swipe.isEnabled = true
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let view = gestureRecognizer.view, let stack = Self.stack(from: view) else { return false }
        return stack.viewControllers.count > 1 && stack.transitionCoordinator == nil
    }

    /// The nearest navigation controller up the responder chain.
    private static func stack(from view: UIView) -> UINavigationController? {
        var responder: UIResponder? = view
        while let current = responder {
            if let stack = current as? UINavigationController { return stack }
            responder = current.next
        }
        return nil
    }
}
