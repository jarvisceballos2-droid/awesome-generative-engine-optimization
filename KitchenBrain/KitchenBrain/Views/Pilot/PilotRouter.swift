import Foundation
import Observation

/// What crosses tabs, and nothing else (screens spec 1.4), so no tab reaches into another's view tree.
/// `ContentView` owns one (`@State private var router = PilotRouter()`), puts it in the environment and binds the tab
/// bar to `tab`. Screens read it as `@Environment(PilotRouter.self) private var router: PilotRouter?`, so every view
/// still works without one (a preview or a screenshot shot).
@MainActor @Observable final class PilotRouter {
    /// The tab on screen. `ContentView` binds `FloatingTabBar` and `TonightView(selection:)` to it.
    var tab: AppTab = .tonight
    /// Kitchen "use it" → Tonight opens Ask on this shortcut (6.1). Tonight sets it back to nil once taken.
    var pendingAsk: AskShortcut? = nil
    /// Tonight's hero, for Kitchen's use-first line (6.1). Tonight writes it whenever the hero changes.
    var tonightPick: RecipeDraft? = nil
    /// Ask and search hide the tab bar (4.1). `ContentView` leaves the bar out of its inset while it is true.
    var hidesTabBar = false
    /// A poll reminder, or the Tonight poll row, opens the poll on this id (5.7). The screen that opens it sets it back to nil.
    var openPollID: UUID? = nil
    /// Added for the wave-2 brief: a screen asks the root to present `SettingsView()` (a sheet).
    var showsSettings = false
    /// Added for the wave-2 brief: a screen asks the root to present `ScanGroceriesView()` (a full-screen cover).
    var showsScan = false

    init() {}
}
