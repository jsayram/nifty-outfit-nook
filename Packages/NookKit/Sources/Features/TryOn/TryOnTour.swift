import Models

/// The Try it on sheet's quick tour (Stage A audit; the mockups have none): what the picture is,
/// and Make a picture. It's on a sheet, so the sheet draws it (`TourOverlay`).
enum TryOnTour {
    enum Anchor {
        static let about = TourAnchorID("tryOn.about")
        static let make = TourAnchorID("tryOn.make")
    }

    static func definition(simulated: Bool) -> TourDefinition {
        .gotIt(
            .tryOn, isInSheet: true,
            steps: [
                TourStep(
                    Anchor.about,
                    title: simulated
                        ? String(
                            localized: "A simulated picture", bundle: .module,
                            comment: "Try it on tour, step 1 title, while pictures are simulated")
                        : String(
                            localized: "A picture of you", bundle: .module,
                            comment: "Try it on tour, step 1 title, with real try-on pictures"),
                    // The last line is Your looks' tour's (RD-06, LR-12).
                    message: simulated
                        ? String(
                            localized:
                                "The person in your try-on photo wearing the look, or your pieces on their own. It shows the style, not the exact fit.",
                            bundle: .module, comment: "Try it on tour, step 1, while pictures are simulated")
                        : String(
                            localized:
                                "It’s made from your try-on photo, with you wearing the look. It shows the style, not the exact fit.",
                            bundle: .module, comment: "Try it on tour, step 1, with real try-on pictures")),
                TourStep(
                    Anchor.make,
                    title: String(
                        localized: "Only when you ask", bundle: .module, comment: "Try it on tour, step 2 title"),
                    message: String(
                        localized: "Tap Make a picture when you’re ready. Nothing is made until you do.",
                        bundle: .module, comment: "Try it on tour, step 2")),
            ])
    }
}
