import Foundation
import Observation

/// What crosses tabs, and nothing else (screens spec 1.4), so no tab reaches into another's view tree.
/// `ContentView` owns one (`@State private var router = PilotRouter()`), puts it in the environment and binds the tab
/// bar to `tab`. Screens read it as `@Environment(PilotRouter.self) private var router: PilotRouter?`, so every view
/// still works without one (a preview or a screenshot shot).
@MainActor @Observable final class PilotRouter {
    /// The tab on screen. `ContentView` binds `FloatingTabBar` and `RecipesTabView(selection:)` to it. The app opens
    /// on Sous.
    var tab: AppTab = .sous
    /// Kitchen "use it" → Recipes opens Ask on this shortcut (6.1). Recipes sets it back to nil once taken.
    var pendingAsk: AskShortcut? = nil
    /// Tonight's pick on the Recipes tab, for Kitchen's use-first line (6.1). Recipes writes it whenever the pick changes.
    var tonightPick: RecipeDraft? = nil
    /// Ask and search hide the tab bar (4.1). `ContentView` leaves the bar out of its inset while it is true.
    var hidesTabBar = false
    /// A poll reminder opens the poll on this id (5.7): Plan takes it while the Plan tab shows, Recipes while Recipes shows.
    /// The screen that opens it sets it back to nil.
    var openPollID: UUID? = nil
    /// Added for the wave-2 brief: a screen asks the root to present `SettingsView()` (a sheet).
    var showsSettings = false
    /// Added for the wave-2 brief: a screen asks the root to present `ScanGroceriesView()` (a full-screen cover).
    var showsScan = false
    /// A question for Sous, sent once by the Sous home as it next shows (`askSous`). The home sets it back to nil.
    var pendingSousPrompt: String? = nil
    /// Sous as a sheet over whatever is on screen (`SousChatView`), for screens that want her without leaving.
    var showsSous = false
    /// The question the Sous sheet sends as it opens; nil opens the conversation as it is.
    var sousSheetPrompt: String? = nil
    /// Sous asks Groceries to open "Get it delivered" (Groceries takes it and sets it back to false).
    var showsDelivery = false
    /// Bumped when Sous leaves for another place (the camera, a tab): every recipe or cooking sheet that Sous was
    /// opened over closes itself, so the place she opens is not hidden behind them.
    var closeSheetsToken = 0

    /// "Ask Sous" from anywhere: brings up the Sous tab and, with a question, has her answer it there.
    func askSous(_ prompt: String? = nil) {
        let words = prompt?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        pendingSousPrompt = words.isEmpty ? nil : words
        hidesTabBar = false
        showsSous = false
        tab = .sous
    }

    /// Sous in a sheet over the current screen, optionally asking `prompt` as it opens.
    func presentSous(_ prompt: String? = nil) {
        let words = prompt?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        sousSheetPrompt = words.isEmpty ? nil : words
        showsSous = true
    }

    /// The router on screen (ContentView sets it as it appears), so a design switch can bring back its tab and an
    /// open Settings sheet after the app re-renders (KBDesign.set). Screens never use it.
    static weak var live: PilotRouter?

    init() {}
}
