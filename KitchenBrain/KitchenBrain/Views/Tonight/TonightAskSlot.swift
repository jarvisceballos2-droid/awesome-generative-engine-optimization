// TonightAskSlot.swift
// Kitchen Brain, direction "Pilot": where Ask 05b (screens.md 4.1, 4.2) plugs into the Tonight home. Package V1.
// TonightView keeps the open request (`TonightAskRequest`), hands Ask what it needs from the home (`TonightAskHooks`)
// and shows `TonightAskOverlay`, which is AskView (AskView.swift) over the home. TonightView sets
// `router.hidesTabBar` while it is up and clears the planner's ask when it closes. The ask pill and the search field
// share one frame (`TonightAskMorph`), so the pill grows into the field as Ask opens and back as it closes (4.1).

import SwiftData
import SwiftUI

/// Ask is open. `shortcut` is run at once: Kitchen's use-first tap arrives through `router.pendingAsk` (4.1).
/// `text` goes into the field as Ask opens and is searched as typed words (the DEBUG "search" shot, x6, 4.2).
struct TonightAskRequest: Identifiable, Equatable {
    let id = UUID()
    var shortcut: AskShortcut? = nil
    var text: String? = nil
}

/// What Ask needs from the home.
struct TonightAskHooks {
    let request: TonightAskRequest
    /// The home's planner: Ask runs `ask`, `askAI` and `clearAsk` on it (4.2).
    let planner: TonightPlanner
    /// The planner inputs of this moment (screens.md 1.8). It reads MealHistory: call it in actions and tasks only.
    let inputs: () -> PlanInputs
    /// Tonight's pick first, then the other ideas, at most 8 (5.1).
    let tonightIdeas: [RecipeDraft]
    /// The field's camera: sets `router?.showsScan` (4.1).
    let scan: () -> Void
    /// Opens a dish's recipe over the home (`RecipeDetailView`, with the saved recipe of the same title).
    let openRecipe: (RecipeDraft) -> Void
    /// The ask-the-table card: starts a poll with these dishes, or opens today's poll when one is running (5.1).
    let askTable: ([RecipeDraft]) -> Void
    /// Cancel: closes Ask, clears the planner's ask and brings the tab bar back.
    let close: () -> Void
    /// The table, the kitchen and the people's colours, as the home has them.
    let household: Household
    let pantry: [PantryItem]
    let tints: [UUID: PersonTint]
    /// Dishes loved last time (empty until the home's first `.task` has touched MealHistory).
    let loved: Set<String>
    /// The home's pictures and table fits, so Ask loads and works out nothing twice.
    let images: TonightImages
    let fits: TonightFits
    /// The cards' counts and first answers, kept while the kitchen and the table stay the same (4.1 "Counts").
    let cache: AskCardCache
    /// "Open Settings" under a typed "ask the table" with one person at the table (4.2).
    let settings: () -> Void
    /// A fixed clock for screenshots; nil reads the time.
    let fixedNow: Date?
    /// The pill-to-field morph's namespace; nil with Effects off or Reduce Motion (the overlay fades instead).
    let morph: Namespace.ID?
}

/// Ask over the home: the canvas, with the search row where the ask pill was (y 67).
struct TonightAskOverlay: View {
    let hooks: TonightAskHooks

    var body: some View {
        AskView(hooks: hooks)
    }
}

/// The ask pill and Ask's search field share this frame, so one grows into the other (4.1). With no namespace (Effects
/// off or Reduce Motion) it does nothing.
struct TonightAskMorph: ViewModifier {
    static let id = "tonight.ask.field"
    let space: Namespace.ID?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let space {
            content.matchedGeometryEffect(id: Self.id, in: space, properties: .frame)
        } else {
            content
        }
    }
}
