// SetupText.swift
// Kitchen Brain, direction "Pilot": every word on 03 "Who's at the table?", 04 "Who eats what?", 09 "How long on a
// weeknight?", 04's two sheets and the household editor (screens spec 2.2, 2.3, 2.4 and 11.2). Package V4.
// Foundation only, so the copy is tested on Linux (eng/tests/V4b). Apostrophes and quotes are typographic, as on the
// stills.
//
// `isYou` is true for the cook while they are still called "Me" (they have not given their name yet): 04 then says
// "You eat", not "Me eats".

import Foundation

enum SetupText {
    // MARK: - 03 Who's at the table?

    static let tableTitle = "Who\u{2019}s at the table?"
    static let tableSubtitle = "Everyone you cook for."
    /// The household editor's 03 (11.2).
    static let tableEditSubtitle = "Tap someone to change their age."
    static let cookDetail = "You, the cook"
    /// The cook's card while the cook is still called "Me".
    static let unnamedCookDetail = "You, the cook. Tap to add your name."
    static let unnamedCookHint = "Adds your name"
    /// A resting card's VoiceOver hint (design-system 3.4).
    static let cardHint = "Edit"
    static let addSomeone = "Add someone"
    static let continueKey = "Continue"
    /// The editor's 03 key, which opens 04.
    static let dietKey = "Who eats what"
    /// The editor's 03 back button.
    static let settingsBack = "Settings"

    /// A resting card's detail for everyone but the cook: the life stage in words.
    static func stageDetail(_ stage: LifeStage) -> String {
        switch stage {
        case .senior: return "65 or older"
        case .baby: return "Baby, eats their own food"
        case .adult, .teen, .kid, .toddler: return stage.label
        }
    }

    /// The asking card's question.
    static func question(_ name: String) -> String { "How old is \(name)?" }

    // MARK: 03 alerts and the card menu

    static let addTitle = "Who else is at the table?"
    static let addMessage = "A first name or a nickname."
    static let namePlaceholder = "Name"
    static let addButton = "Add"
    static let cancel = "Cancel"
    static let cookNameTitle = "What should I call you?"
    static let cookNamePlaceholder = "Your name"
    static let notNow = "Not now"
    static let save = "Save"
    static let rename = "Rename"
    static func renameTitle(_ name: String) -> String { "Rename \(name)" }
    static let remove = "Remove from the table"

    // MARK: 03 in Yolk (kbweb js/screens/setup.js yolkTableStep)

    static let yolkTableSubtitle = "Everyone you cook for, you included."
    static let yolkTableEditSubtitle = "Tap a name to rename or remove."
    static let yolkTableKey = "Next: how everyone eats"
    static let addYourName = "Add your name"
    static let yolkBabyChoice = "A baby, eats their own food"
    static let yolkToddlerChoice = "A toddler"
    static let yolkNameHint = "Rename, change the age or remove"

    /// The cook still called "Me" is "You" on Yolk's name tags.
    static func yolkDisplayName(_ name: String) -> String {
        SetupRules.isUnnamedCook(name) ? "You" : name
    }

    /// Yolk's inline segment: Kid, Teen, Adult, 65+; for a baby or toddler the Kid slot shows their stage.
    static func yolkStages(for stage: LifeStage) -> [LifeStage] {
        let little = stage == .baby || stage == .toddler
        return [little ? stage : .kid, .teen, .adult, .senior]
    }

    // MARK: - 04 Who eats what?

    static let dietTitle = "Who eats what?"
    /// The person pills' row, a container for VoiceOver (design-system 3.5).
    static let pillsLabel = "Who eats what"
    /// The editor's 04 back button.
    static let tableBack = "Who\u{2019}s at the table"
    static let doneKey = "Done"

    static func eats(_ name: String, isYou: Bool) -> String { isYou ? "You eat" : "\(name) eats" }

    static func sameAs(_ cook: String, isYou: Bool) -> String { isYou ? "Same as you" : "Same as \(cook)" }

    static func sameAsHint(_ cook: String, isYou: Bool) -> String {
        isYou ? "Copies what you eat" : "Copies what \(cook) eats"
    }

    static let kosher = "Kosher"
    static let halal = "Halal"
    static let noPork = "No pork"
    static let noBeef = "No beef"
    static let more = "More"
    static let moreHint = "Shows No beef"

    static func doesntEat(_ name: String, isYou: Bool) -> String {
        isYou ? "You don\u{2019}t eat" : "\(name) doesn\u{2019}t eat"
    }

    static let addChip = "Add"

    static func addDislikeLabel(_ name: String, isYou: Bool) -> String {
        isYou ? "Add something you don\u{2019}t eat" : "Add something \(name) doesn\u{2019}t eat"
    }

    static let allergies = "Allergies"
    static let noAllergies = "None"

    // MARK: 04 in Yolk (kbweb js/screens/setup.js yolkDietStep)

    static let yolkHowDoes = "How does"
    static let yolkEatQuestion = "eat?"
    static func yolkDietTitle(_ name: String) -> String {
        name == "You" ? "How do you eat?" : "How does \(name) eat?"
    }
    static let yolkSameAs = "Same as"
    static let yolkWontEat = "Won\u{2019}t eat"
    static let yolkNext = "Next:"
    static func yolkNextLabel(_ name: String) -> String { "Next: \(name)" }
    static let yolkMoreAllergiesHint = "Shows every allergy and a field for others"

    static func yolkSkipPrompt(_ name: String) -> String {
        name == "You" ? "Add a food you skip" : "Add a food \(name) skips"
    }

    static func yolkSkipLabel(_ name: String) -> String {
        name == "You" ? "Foods you won\u{2019}t eat" : "Foods \(name) won\u{2019}t eat"
    }

    /// The eating style as Yolk's chip says it.
    static func yolkStyleChip(_ style: EatingStyle) -> String {
        switch style {
        case .everything: return "Everything"
        case .meatLover: return "Meat-lover"
        case .noRedMeat: return "No red meat"
        case .pescatarian: return "Pescatarian"
        case .vegetarian: return "Vegetarian"
        case .vegan: return "Vegan"
        }
    }

    // MARK: 04 sheets (2.3.1 and 2.3.2)

    static func dislikeNote(_ name: String, isYou: Bool) -> String {
        "I\u{2019}ll suggest a swap, or tell you it\u{2019}s not for \(isYou ? "you" : name)."
    }

    static let somethingElse = "Something else"
    static let dislikePlaceholder = "Like raisins or blue cheese"
    static let allergiesNote = "Anything here stays out of every recipe."
    static let allergiesPlaceholder = "Like kiwi or mustard"
    static let labelsFootnote = "We filter by ingredient. For allergies, always check labels."

    /// KB-02: one line under a field for each term `AllergyText.parse(text).unmatched` lists.
    static func unmatchedWarning(_ term: String) -> String {
        "Kitchen Brain couldn\u{2019}t match \u{201C}\(term)\u{201D} to its food list. "
            + "It still leaves out dishes that name it."
    }

    // MARK: - 09 How long on a weeknight?

    static let weeknightTitle = "How long on a weeknight?"
    static let weeknightSubtitle = "Monday to Thursday. I\u{2019}ll still show longer dinners when you ask for them."

    /// The time chips, for `HouseRules.weeknightChoices` (30, 45, 60, nil).
    static func weeknightChoice(_ minutes: Int?) -> String {
        switch minutes {
        case .some(30): return "30 minutes or less"
        case .some(45): return "About 45 minutes"
        case .some(60): return "About an hour"
        default: return "As long as it takes"
        }
    }

    static let lovesHead = "What does your table love?"
    static let lovesDetail = "Pick a few. I\u{2019}ll still slip in something new."
    static let surpriseUs = "Surprise us"
    /// CEO round: the setup ends on the Kitchen tab, the first thing the app shows.
    static let finishKey = "Open my kitchen"
}

extension EatingStyle {
    /// 04's style card (screens spec 2.3). The design wins on this card only ("Loves meat"); summaries, BrainLines and
    /// the AI prompt keep `label` ("Meat with every dinner").
    var pilotCard: (title: String, detail: String) {
        switch self {
        case .everything: return ("Everything", "Meat, fish, all of it")
        case .meatLover: return ("Loves meat", "Meat, and lots of it")
        case .noRedMeat: return ("No red meat", "Chicken and fish")
        case .pescatarian: return ("Pescatarian", "Fish, but no meat")
        case .vegetarian: return ("Vegetarian", "No meat or fish")
        case .vegan: return ("Vegan", "No animal foods")
        }
    }
}
