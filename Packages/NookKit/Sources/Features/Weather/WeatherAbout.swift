import DesignSystem
import Models
import SwiftUI

/// Where the weather comes from (D32, N10): today's weather in words with Apple Weather's credit
/// right under it, then a line on where it comes from. Home's window opens it as a sheet, and
/// Style Me's Weather sheet ends with it.
///
/// The credit shows only when there is one, which in a Release build means the forecast really is
/// Apple's (`AppWeather.sampleCredit`). Sample weather says it's a sample.
struct WeatherAbout: View {
    /// Today's weather, or `nil` when there's none to show.
    let snapshot: WeatherSnapshot?
    /// False where the weather in words is already on screen, as in Style Me's Weather sheet.
    var showsForecast = true
    let isSample: Bool
    let credit: WeatherCredit?
    /// Opens Privacy and terms. `nil` says where to find it instead.
    var openSettings: (() -> Void)?

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: NookSpacing.small) {
            if showsForecast {
                Text(snapshot.map { WeatherWords.detail($0, locale: locale) } ?? WeatherAboutText.noForecast)
                    .nookTextStyle(.body)
                    .foregroundStyle(.nook.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("weather.about.forecast")
            }
            if let credit {
                WeatherCreditView(credit: credit)
            }
            Text(WeatherAboutText.source(isSample: isSample, hasForecast: snapshot != nil))
                .nookTextStyle(.note)
                .foregroundStyle(.nook.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("weather.about.source")
            if let openSettings {
                Button(action: openSettings) {
                    NookRow(WeatherAboutText.settings, systemImage: "gearshape", accessory: .chevron)
                }
                .buttonStyle(.nookRow)
                .accessibilityIdentifier("weather.about.settings")
            } else {
                Text(WeatherAboutText.whereToChange)
                    .nookTextStyle(.note)
                    .foregroundStyle(.nook.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The words for `WeatherAbout`, from `closet/compliance/IN_APP_PRIVACY_TEXT.md` (N10).
nonisolated enum WeatherAboutText {
    static var title: String {
        String(localized: "Today’s weather", bundle: .module, comment: "Sheet title: where the weather comes from")
    }

    static var noForecast: String {
        String(
            localized: "There’s no forecast right now.", bundle: .module,
            comment: "Weather sheet: no weather to show")
    }

    static func source(isSample: Bool, hasForecast: Bool) -> String {
        if isSample {
            return String(
                localized:
                    "This is sample weather, not a forecast. The app can’t get real forecasts yet, and nothing is sent.",
                bundle: .module, comment: "Weather sheet: the weather is made up in this build")
        }
        guard hasForecast else {
            return String(
                localized: "Live weather might be off, or you might be offline.", bundle: .module,
                comment: "Weather sheet: why there's no forecast")
        }
        return String(
            localized:
                "From Apple Weather, for your city or a rough location. Only the weather itself, like “cool and rainy”, goes into Style Me.",
            bundle: .module, comment: "Weather sheet: where the forecast comes from")
    }

    static var whereToChange: String {
        String(
            localized: "You can change this in Privacy and terms, under Weather.", bundle: .module,
            comment: "Weather sheet: where the weather settings are")
    }

    static var settings: String {
        String(localized: "Weather settings", bundle: .module, comment: "Weather sheet: opens Privacy and terms")
    }

    /// VoiceOver hint on Home's window.
    static var windowHint: String {
        String(
            localized: "Shows today’s weather and where it comes from.", bundle: .module,
            comment: "VoiceOver hint on Home's window")
    }
}

/// Opens the weather sheet from Home's window (N10). Home sets it while the window shows weather.
struct OpenRoomWindowAction: Sendable {
    let open: @MainActor @Sendable () -> Void

    @MainActor func callAsFunction() {
        open()
    }
}

extension EnvironmentValues {
    /// `nil` leaves the window a drawing, as in snapshot tests and while it shows no weather.
    @Entry var openRoomWindow: OpenRoomWindowAction?
}
