import DesignSystem
import Models
import SwiftUI

/// A screen Profile pushes.
nonisolated enum ProfileDestination: Hashable, Identifiable, Sendable {
    /// Fit and measurements (Phase 14a).
    case fit
    /// The styling subscription (Phase 30a).
    case stylingAccess
    // Phase 14b.
    case accessibility
    case help
    case feedback
    case privacy
    /// Private iCloud sync (Phase 21b). Only in a build with iCloud on (`NookServices.iCloud`).
    case iCloud
    /// Export a copy and Restore (Phase 21b). Only where there's a store to back up.
    case backups
    case deleteData

    /// The Help and privacy group, in order.
    static let helpAndPrivacy: [ProfileDestination] = [.accessibility, .help, .feedback, .privacy, .deleteData]

    /// The group with iCloud and Backups before Delete my data, when they're there.
    static func helpAndPrivacy(showsBackups: Bool, showsICloud: Bool = false) -> [ProfileDestination] {
        var destinations: [ProfileDestination] = [.accessibility, .help, .feedback, .privacy]
        if showsICloud { destinations.append(.iCloud) }
        if showsBackups { destinations.append(.backups) }
        return destinations + [.deleteData]
    }

    var id: Self { self }

    var title: String {
        switch self {
        case .fit: ProfileText.fitRow
        case .stylingAccess: StylingAccessText.title
        case .accessibility: ProfileText.accessibilityRow
        case .help: ProfileText.helpRow
        case .feedback: ProfileText.feedbackRow
        case .privacy: ProfileText.privacyRow
        case .iCloud: ICloudText.title
        case .backups: BackupsText.title
        case .deleteData: ProfileText.deleteDataRow
        }
    }

    var systemImage: String {
        switch self {
        case .fit: "ruler"
        case .stylingAccess: "sparkles"
        case .accessibility: "accessibility"
        case .help: "questionmark.circle"
        case .feedback: "bubble.left"
        case .privacy: "hand.raised"
        case .iCloud: "icloud"
        case .backups: "externaldrive"
        case .deleteData: "trash"
        }
    }

    /// A stable name for UI tests.
    var identifier: String {
        switch self {
        case .fit: "fit"
        case .stylingAccess: "stylingAccess"
        case .accessibility: "accessibility"
        case .help: "help"
        case .feedback: "feedback"
        case .privacy: "privacy"
        case .iCloud: "iCloud"
        case .backups: "backups"
        case .deleteData: "deleteData"
        }
    }
}

/// A sheet Profile opens over itself.
nonisolated enum ProfileSheet: String, Identifiable, Hashable, Sendable {
    case name
    case preferences
    case repeatWindow
    case tryOnPhoto
    /// App tours (Phase 16b): replay any screen's tour, and the tips switch.
    case appTours

    var id: String { rawValue }

    var title: String {
        switch self {
        case .name: ProfileText.nameRow
        case .preferences: ProfileText.preferencesRow
        case .repeatWindow: ProfileText.repeatRow
        case .tryOnPhoto: ProfileText.photoRow
        case .appTours: AppToursText.row
        }
    }

    var subtitle: String? {
        switch self {
        case .name: ProfileText.nameSheetLine
        case .appTours: AppToursText.sheetLine
        case .preferences, .repeatWindow, .tryOnPhoto: nil
        }
    }
}

/// Profile (Phase 14a, `settings.html`), pushed from Home's name sign and Profile button, and
/// from the Profile link on Laundry and the laundry sheet.
///
/// Name on your sign, Preferences and Avoid repeating outfits for open small sheets and save
/// when she picks. Fit and measurements is pushed. Your try-on photo is a sheet that explains
/// the photo and opens the system photo picker for her own (Phase 22a), or offers an example
/// where photos are a stand-in (the debug sample closet and the tests). Track
/// laundry is a switch (Phase 14b). Accessibility, Help, Send feedback, Privacy and terms and
/// Delete my data are pushed (14b). Home reloads when Profile closes, so a new name is on the
/// sign and the hamper follows Track laundry straight away (RD-03.1, RD-11).
///
/// App tours (Phase 16b) is a sheet. Choosing a screen there closes it, then opens the screen:
/// Profile's own screens are pushed here, and the root view opens the rest on their tabs.
struct ProfileScreen: View {
    @Environment(\.services) private var services
    @Environment(\.locale) private var locale
    @State private var model = ProfileModel()
    @State private var pushed: ProfileDestination?
    @State private var sheet: ProfileSheet?
    @State private var toast: NookToastMessage?
    /// The tour chosen in App tours, opened once the sheet has gone.
    @State private var replaying: TourID?
    /// "Show tips on new screens", read when App tours opens.
    @State private var showsTips: Bool?

    @Environment(\.tourCenter) private var tours
    @Environment(\.openForTour) private var openForTour
    @Environment(\.signInAgain) private var signInAgain
    /// Release: Sign out, asked first.
    @State private var asksSignOut = false

    var body: some View {
        ProfilePage(
            model: model,
            showsBackups: services.backups != nil,
            showsICloud: services.iCloud != nil,
            hasRealTryOn: services.tryOnPipeline != nil,
            actions: ProfileActions(
                retry: { Task { await model.load(from: services, locale: locale) } },
                editName: { sheet = .name },
                open: { pushed = $0 },
                openSheet: { sheet in
                    // Profile's own tour doesn't start as App tours closes (Phase 16b).
                    if sheet == .appTours { tours?.holdBack(.profile) }
                    self.sheet = sheet
                },
                setTracksLaundry: { isOn in Task { await setTracksLaundry(isOn) } },
                account: account
            )
        )
        .confirmationDialog(
            ProfileText.signOutQuestion, isPresented: $asksSignOut, titleVisibility: .visible
        ) {
            Button(SignInText.signOut, role: .destructive) {
                Task {
                    await model.signOut(in: services)
                    toast = NookToastMessage(SignInText.signedOutNote, systemImage: "person.crop.circle")
                }
            }
            .accessibilityIdentifier("profile.signOut.confirm")
        } message: {
            Text(ProfileText.signOutMessage)
        }
        .navigationTitle(ProfileText.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The title is on the wall, as on Laundry.
            ToolbarItem(placement: .principal) {
                Text(verbatim: "").accessibilityHidden(true)
            }
        }
        .navigationDestination(item: $pushed) { destination in
            switch destination {
            case .fit: FitScreen(model: model)
            case .stylingAccess: StylingAccessScreen()
            case .accessibility: AccessibilityScreen()
            case .help: HelpScreen()
            case .feedback: FeedbackScreen()
            case .privacy: PrivacyScreen()
            case .iCloud: ICloudScreen()
            case .backups: BackupsScreen()
            case .deleteData: DeleteDataScreen()
            }
        }
        .nookSheet(
            item: $sheet, title: { $0.title }, subtitle: { $0.subtitle },
            detents: sheetDetents, onDismiss: openReplay
        ) { sheet in
            sheetContent(sheet)
        }
        .overlay {
            Color.clear
                .nookToast($toast)
        }
        .task { await model.load(from: services, locale: locale) }
        // Profile's quick tour (Phase 16b), once its rows are on screen.
        .screenTour(
            ProfileTour.definition,
            isReady: model.phase == .loaded && sheet == nil && pushed == nil && replaying == nil && toast == nil)
    }

    /// Release: the account row. Signed in, it asks before signing out; signed out, it opens the
    /// sign-in sheet, and the row changes once she's in.
    private func account() {
        switch model.account {
        case .signedIn:
            asksSignOut = true
        case .signedOut:
            Task {
                _ = await signInAgain(.account)
                await model.loadAccount(from: services)
            }
        case .unavailable, nil:
            break
        }
    }

    /// The try-on photo sheet and App tours open full height, so nothing in them is cut off
    /// (playbook, Phase 12b).
    private var sheetDetents: Set<PresentationDetent> {
        sheet == .tryOnPhoto || sheet == .appTours ? [.large] : [.medium, .large]
    }

    /// After App tours closes on a choice: the tour waits for its screen (`TourCenter.replay`),
    /// and the screen opens. Profile's own tour starts here as soon as the sheet has gone.
    private func openReplay() {
        guard let tour = replaying else { return }
        replaying = nil
        tours?.replay(tour)
        switch tour {
        case .profile: break
        case .fit: pushed = .fit
        case .help: pushed = .help
        case .feedback: pushed = .feedback
        case .privacy: pushed = .privacy
        case .accessibility: pushed = .accessibility
        case .deleteData: pushed = .deleteData
        default: openForTour(tour)
        }
    }

    @ViewBuilder
    private func sheetContent(_ sheet: ProfileSheet) -> some View {
        switch sheet {
        case .name:
            NameSignSheet(name: model.profile.signName, problem: model.nameProblem) { text in
                guard let saved = await model.saveName(text, in: services) else { return false }
                self.sheet = nil
                toast = NookToastMessage(ProfileText.signSays(SignName.shown(saved)), systemImage: "checkmark")
                return true
            }
        case .preferences:
            ProfileChoices(
                options: PieceMode.allCases.map { mode in
                    ProfileChoice(
                        value: mode, title: mode.title, detail: mode.detail,
                        systemImage: mode == .mineAndOneIdea ? "sparkles" : "hanger",
                        identifier: "profile.preferences.\(mode.rawValue)")
                },
                selected: model.profile.preferences.pieceMode, note: ProfileText.preferencesNote
            ) { mode in
                await closing { await model.setPieceMode(mode, in: services) }
            }
        case .repeatWindow:
            ProfileChoices(
                options: RepeatWindow.allCases.map { window in
                    ProfileChoice(
                        value: window, title: window.title, detail: window.detail,
                        systemImage: window == .noLimit ? "infinity" : "calendar",
                        identifier: "profile.repeat.\(window.rawValue)")
                },
                selected: model.profile.preferences.repeatWindow, note: ProfileText.repeatNote
            ) { window in
                await closing { await model.setRepeatWindow(window, in: services) }
            }
        case .tryOnPhoto:
            TryOnPhotoSheet(
                hasPhoto: model.hasTryOnPhoto,
                ownPhoto: services.photos.usesSystemPicker
                    ? OwnTryOnPhoto(
                        photo: model.tryOnPhoto, frames: services.frameAnalyzer,
                        prepare: { await model.prepareTryOnPhoto($0, in: services) },
                        check: { await model.checkTryOnPhoto($0, in: services) },
                        save: { await model.saveTryOnPhoto($0, in: services) },
                        discard: { await model.discardTryOnPhoto($0, in: services) }) : nil
            ) {
                await model.useExamplePhoto(in: services)
            } remove: {
                await model.removePhoto(in: services)
            }
        case .appTours:
            AppToursSheet(
                tracksLaundry: model.profile.preferences.tracksLaundry, showsTips: showsTips,
                replay: { tour in
                    replaying = tour
                    self.sheet = nil
                },
                setShowsTips: { isOn in
                    guard let tours, await tours.setShowsTips(isOn) else { return false }
                    showsTips = isOn
                    return true
                },
                resetAll: { await tours?.resetAllTips(keeping: [.profile]) ?? false }
            )
            .task { showsTips = await tours?.showsTips() }
        }
    }

    /// Track laundry: saves the switch and says what happened to her dirty marks (RD-11). When it
    /// doesn't save, the switch stays as it was and a toast says so.
    private func setTracksLaundry(_ isOn: Bool) async {
        let saved = await model.setTracksLaundry(isOn, in: services)
        toast =
            saved
            ? NookToastMessage(
                ProfileText.laundryToast(isOn: isOn, kept: model.keptDirtyCount),
                systemImage: isOn ? "basket" : "checkmark")
            : NookToastMessage(ProfileText.failed, systemImage: "exclamationmark.triangle")
    }

    /// Closes the sheet once its change is saved. When it isn't, the sheet stays and says so.
    private func closing(_ change: () async -> Bool) async -> Bool {
        let saved = await change()
        if saved { sheet = nil }
        return saved
    }
}
