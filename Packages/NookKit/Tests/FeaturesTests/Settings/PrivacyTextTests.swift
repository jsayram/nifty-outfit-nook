import Testing

@testable import Features

/// Privacy and terms ships in Release, so its top lines can't call this a test build or say
/// nothing is sent, the same claims as release blocker 11.
@MainActor
struct PrivacyTextTests {
    @Test func promisesNothingTheAppDoesNotKeep() {
        let words = [
            PrivacyText.summary, PrivacyText.summaryWithWeather, PrivacyText.laterNote,
            PrivacyTour.definition.steps[0].message,
        ].joined(separator: " ")
        for claim in ["test build", "no account", "sends nothing", "sent yet", "Nothing else is sent"] {
            #expect(!words.contains(claim), "\(claim)")
        }
    }

    @Test func saysWhereTheLocationGoesWhileLiveWeatherIsOn() {
        #expect(PrivacyText.summaryWithWeather.hasPrefix(PrivacyText.summary))
        #expect(PrivacyText.summaryWithWeather.contains("Apple Weather"))
    }

    /// With every feature in its own group there's nothing left to come, so the list goes.
    @Test func nothingIsListedForLaterOnceEveryFeatureHasItsGroup() {
        #expect(PrivacyText.later(includingWeather: false, includingStylist: false, includingTryOn: false).isEmpty)
    }

    /// N1: the other lines Jose left for later (9 November 2026). Help, Delete my data and the
    /// policies note ship in Release, so none of them may call this a test build.
    @Test func helpDeleteAndPoliciesPromiseNothingFalse() throws {
        let connection = try #require(HelpContent.topics.first { $0.id == "connection" })
        let words = [connection.answer, connection.note ?? "", DeleteDataText.nowhereElse, PrivacyText.policiesNote]
            .joined(separator: " ")
        for claim in ["test build", "no account", "sends nothing", "nothing you add is sent", "still being written"] {
            #expect(!words.contains(claim), "\(claim)")
        }
        #expect(DeleteDataText.nowhereElse.contains("Delete my account"))
    }

    /// N10 (D10): the stylist gets her measurements and weight when they help, so they're named
    /// under Style Me, in the switch's own words, and not under what stays on this iPhone.
    @Test func measurementsAndWeightAreNamedUnderStyleMeNotStays() throws {
        let stays = PrivacyText.stays.map(\.title).joined(separator: " ").lowercased()
        #expect(!stays.contains("measurements"))
        #expect(!stays.contains("weight"))
        let styleMe = try #require(PrivacyText.later.first { $0.systemImage == "sparkles" })
        #expect(styleMe.detail == StylistConsentText.switchDetail)
        #expect(styleMe.detail?.contains("measurements and weight") == true)
    }

    /// D33: AI requests in progress are kept on the iPhone for a day after they finish.
    @Test func staysSaysAIRequestsAreKeptForADay() throws {
        let jobs = try #require(PrivacyText.stays.first { $0.systemImage == "hourglass" })
        #expect(jobs.title == "AI requests in progress")
        #expect(jobs.detail?.contains("for a day") == true)
    }

    /// D30: no fabric is sent (the request has no such field), and the consent names what is.
    @Test func stylistConsentSaysOnlyWhatIsSent() {
        let sent = StylistConsentText.whatsSent
        #expect(!sent.contains("fabric"))
        for word in ["kind", "color", "fit", "dressy", "warm", "comfort", "measurements and weight"] {
            #expect(sent.contains(word), "\(word)")
        }
    }

    /// N10: sample weather ships in Release while WeatherKit is off, so its words can't call this
    /// a test build or offer the sample as a forecast.
    @Test func sampleWeatherIsCalledASample() {
        #expect(!WeatherText.sample.contains("test build"))
        #expect(WeatherText.sample.contains("sample"))
        let sample = WeatherAboutText.source(isSample: true, hasForecast: true)
        #expect(sample.contains("sample weather, not a forecast"))
        #expect(!sample.contains("Apple Weather"))
        #expect(WeatherAboutText.source(isSample: false, hasForecast: true).contains("Apple Weather"))
    }

    /// Since D1 only a copy without her face leaves the phone, so the later try-on line says what
    /// the try-on switch says.
    @Test func tryOnLaterLineMatchesTheSwitch() throws {
        let tryOn = try #require(PrivacyText.later.first { $0.systemImage == "camera" })
        #expect(tryOn.detail == TryOnConsentText.switchDetail)
        #expect(tryOn.detail?.contains("without your face") == true)
    }
}
