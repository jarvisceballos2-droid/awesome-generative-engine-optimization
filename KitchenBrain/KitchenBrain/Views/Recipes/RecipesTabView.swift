import SwiftUI

/// The Recipes tab (second in the bar; Kitchen opens first). One scrolling page, top to bottom:
/// 1. Tonight's pick: the dish, its facts, "Cook this", "Ask the table" and the other ideas (`TonightView`/`TonightHome`).
///    Just under it, "Search 1,509 recipes" (drawn like the cookbook's field) scrolls down to the cookbook.
/// 2. The ask box pinned at the top (`AskPill`): Ask "What's for dinner?" and, from it, the chat with the kitchen.
/// 3. "The cookbook": search across the 1,509-recipe library (`RecipesLibrarySections`).
/// 4. "For you": dishes ranked from how the household cooks and rates and what is in the kitchen, the seat of the
///    future feed (`RecipesFinder.forYou`).
/// `selection` is the root tab binding (`PilotRouter.tab`), passed through to `TonightView`.
struct RecipesTabView: View {
    @Binding var selection: AppTab

    var body: some View {
        TonightView(selection: $selection)
    }
}
