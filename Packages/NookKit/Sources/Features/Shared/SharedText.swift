import Foundation
import Models

/// Words more than one feature shows, kept in one place so they stay the same everywhere.
enum SharedText {
    /// 32b (L9): the heading of every cloud feature in a build with no backend settings.
    static var notAvailableNow: String {
        String(
            localized: "Not available right now", bundle: .module,
            comment: "Heading when a cloud feature can't run in this build (no backend settings)")
    }

    /// The badge on anything simulated in Stage A: the stylist while it works, and every try-on
    /// picture (RD-06.4).
    static var simulated: String {
        String(localized: "Simulated", bundle: .module, comment: "Badge: a stand-in, not the real thing")
    }

    /// The fine print under the results buttons and on a saved look (RD-06).
    static var tryOnPicturesSimulated: String {
        String(
            localized: "Try-on pictures are simulated.", bundle: .module,
            comment: "Fine print under the results buttons and on a saved look (RD-06)")
    }

    /// Any Undo that didn't work. The toast keeps its Undo button, so she can try again.
    static var undoFailed: String {
        String(
            localized: "Couldn’t undo that. Try again.", bundle: .module,
            comment: "Toast when Undo fails; its button says Undo")
    }

    /// The button on an empty list of her pieces.
    static var addPiece: String {
        String(localized: "Add a piece", bundle: .module, comment: "Button: adds a piece to her closet")
    }

    /// VoiceOver's hint on Try it on, under a result and on a saved look.
    static func tryOnHint(simulated: Bool) -> String {
        simulated
            ? String(
                localized: "Makes a simulated picture of this look.", bundle: .module,
                comment: "VoiceOver hint on Try it on, while pictures are simulated")
            : String(
                localized: "Makes a picture of you wearing this look.", bundle: .module,
                comment: "VoiceOver hint on Try it on, with real try-on pictures")
    }

    /// The name of Command-F, which goes to search on Closet and Saved Looks, in the keyboard's
    /// shortcut list (iPad, Stage A).
    static var searchShortcut: String {
        String(localized: "Search", bundle: .module, comment: "Keyboard shortcut (Command-F) that goes to search")
    }
}

nonisolated extension NookServices {
    /// Whether Try it on makes Stage A's simulated pictures, so the words around it say so. A build
    /// where the cloud is unavailable makes none, and isn't simulated either.
    var simulatesTryOn: Bool { tryOnPipeline == nil && !cloudUnavailable }
}
