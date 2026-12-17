import Foundation
import Models
import Observation

/// Your looks, the Style Me results (LR-05a, LR-05b, LR-06, RD-06).
///
/// One request gives one outfit in up to three versions (Simple, Dressed up, Something new).
/// The Today tab shows the selected version; the Saved tab lists the looks she saved for the same
/// source and occasion, and opening it sends nothing (LR-06.1). Try a different outfit sends
/// exactly one more request and replaces all three versions (LR-05a.4). Every result is kept in
/// the look store as background history, unsaved (LR-06).
///
/// Only `start`, `retry` and `tryDifferentOutfit` call the stylist. With Stage A's stylist on the
/// phone, leaving the screen cancels a request that's still running. A cloud request is a job in
/// `AIJobs` (27c): leaving doesn't stop it, its looks land in her history, and coming back (or
/// the banner, or a notification) shows them here.
///
/// Phase 28: with the cloud stylist set up, `StylistRouter` picks who answers each request. The
/// cloud stylist (as an `AIJobs` job) when she agreed and the phone is online; otherwise, or when
/// the cloud refuses or fails, Quick ideas made on the phone, labelled with the reason
/// (`quickIdeasReason`), so Style Me always gives her looks from her own pieces.
///
/// Swap a piece changes a version by hand (Phase 11, LR-07, LR-08): the changed look takes the
/// version's place on Today, marked "Swapped", and Undo steps back through the changes to the
/// stylist's look exactly. Changes stay on this screen until she saves the look; a new result
/// starts clean.
@Observable
final class YourLooksModel {
    enum Tab: String, Hashable, CaseIterable {
        case today
        case saved
    }

    /// Why styling didn't give a result. None of these claims the closet is too small (LR-05a).
    enum Failure: Hashable {
        /// No connection.
        case offline
        /// The stylist didn't finish, or its answer didn't pass `ResultCheck`.
        case notCompleted
        /// She left while it was styling, so it stopped.
        case stopped
        /// Her closet or looks couldn't be read, so nothing was sent.
        case closetUnavailable
        /// The suitcase or starting piece changed since she asked (`StylingContextError`).
        case requestChanged
        /// 27a: she hasn't agreed to send requests to the stylist's provider. Nothing was sent.
        case needsConsent
        /// 27a: a server limit stopped it (too many at once, an allowance used up, paused).
        case limited(CloudLimitProblem)
        /// Release: she reported the result and hid it.
        case hidden
    }

    enum Status: Equatable {
        /// Nothing sent yet. The screen starts styling when it first appears.
        case notStarted
        case styling(StylingStep)
        /// A result is on screen: all three versions, or fewer with `missing` saying why.
        case showing
        /// No valid outfit in this source (InsufficientWardrobe).
        case insufficient(InsufficientWardrobe)
        /// No result to show. A failure while an earlier result stays on screen is `problem`.
        case failed(Failure)
    }

    /// Where styling has got to, for the progress steps.
    enum StylingStep: Int, Equatable, Comparable {
        /// Reading the closet and building the request's context, on the phone.
        case checking
        /// Waiting for the stylist.
        case choosing

        static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    private(set) var status: Status = .notStarted
    /// The request on screen. Try a different outfit replaces it with a copy with a new ID.
    private(set) var request: StyleRequest
    private(set) var result: StyleResult?
    /// Versions the stylist couldn't make, with why (a partial result).
    private(set) var missing: [MissingVersion] = []
    /// A failure while the earlier result stays on screen, such as Try a different outfit offline.
    private(set) var problem: Failure?
    var tab: Tab = .today
    /// The version on the Today tab. Switching sends nothing (LR-05a.2).
    var version: LookVersion = .simple

    /// Everything in her closet, by ID, for drawing and naming pieces.
    private(set) var garments: [Garment.ID: Garment] = [:]
    /// Every look in the store, newest first: saved ones and background history.
    private(set) var looks: [Look] = []
    /// The suitcase's name when the source is a suitcase.
    private(set) var suitcaseName: String?
    /// Her suitcases, for Swap's See all filter.
    private(set) var suitcases: [Suitcase] = []
    /// Her usual fit, for ranking swaps when the request has no comfort for today.
    private(set) var usualFit: Comfort?
    /// Versions she changed with Swap a piece, as they are now (Phase 11).
    private(set) var edits: [LookVersion: Look] = [:]
    /// Each changed version's earlier looks, for Undo (LR-08.2).
    private var histories: [LookVersion: EditHistory<Look>] = [:]
    /// Pieces the stylist could use for this request, for the progress step.
    private(set) var usablePieces = 0
    /// 27c: the cloud job behind this screen, once there is one.
    private(set) var jobID: AIJob.ID?
    /// Phase 28: why the looks on screen were made on the phone instead of by the cloud stylist.
    /// `nil` when the cloud answered, or with no cloud stylist set up.
    private(set) var quickIdeasReason: QuickIdeasReason?
    /// 27c: the job's answer is late, so it's asking again with the same key. Observed through
    /// `AIJobs`, so the progress line changes on its own.
    var isTakingLong: Bool {
        guard isStyling, let jobID else { return false }
        return services.aiJobs.job(jobID)?.state == .stillRunning
    }
    /// 27c: whether to offer a note when the looks are ready. Shown while a cloud job runs.
    private(set) var notificationOffer: AIJobNotificationOffer = .off
    /// 27c: the screen is on show, so its job needs no banner.
    private var isVisible = false
    /// How many times the stylist was asked, for tests and the checkpoint.
    private(set) var requestsSent = 0
    /// True when the looks couldn't be read, so the Saved tab shows its error state.
    private(set) var looksUnavailable = false

    /// Main-piece combinations already shown for this request.
    private var shown: Set<Set<Garment.ID>> = []
    /// 27a: after New ideas she wants the stylist, not her history, for the rest of this screen.
    private var wantsFreshIdeas = false
    private var services: NookServices = .unavailable
    /// Release: asks her to sign in before the first cloud request. The screen sets it from the
    /// environment; tests leave it saying yes.
    @ObservationIgnored var signIn = SignInCheck.notNeeded
    /// Phase 28: whether the phone is online, for the router. Unknown counts as online.
    private var connection: ConnectionStatus = .unreported
    private var styling: Task<Void, Never>?
    /// Bumped by every new run and by cancelling, so a stale answer is never shown.
    private var run = 0
    /// Numbers the Saved tab's reloads, which run apart from styling.
    @ObservationIgnored private var lookLoads = LoadGeneration()
    private let now: () -> Date
    private let calendar: Calendar
    private let makeID: () -> StyleRequest.ID
    private let makeLookID: () -> Look.ID

    init(
        request: StyleRequest,
        now: @escaping () -> Date = { .now },
        calendar: Calendar = .current,
        makeID: @escaping () -> StyleRequest.ID = { .random() },
        makeLookID: @escaping () -> Look.ID = { .random() }
    ) {
        self.request = request
        self.now = now
        self.calendar = calendar
        self.makeID = makeID
        self.makeLookID = makeLookID
    }

    // MARK: Styling

    /// Sends the request the first time the screen appears. Coming back to the screen never
    /// sends it again on its own.
    func start(with services: NookServices, connection: ConnectionStatus = .unreported) {
        appear()
        self.connection = connection
        guard status == .notStarted else { return }
        self.services = services
        style(attaching: true)
    }

    /// 27c: the screen is showing again (it was pushed over, or another tab was in front).
    func appear() {
        guard !isVisible else { return }
        isVisible = true
        if let jobID { services.aiJobs.showing(jobID) }
    }

    /// 27c: whether this is the cloud stylist, so the progress says leaving is fine.
    var isCloud: Bool { services.cloudStyling }

    /// Whether this is Stage A's stand-in on the phone, the only stylist the progress calls simulated.
    var isSimulatedStylist: Bool { !isCloud }

    /// Phase 28: what the router decides from, as things are now.
    var stylistConditions: StylistConditions {
        StylistConditions(
            cloudSetUp: services.cloudStyling, hasConsent: services.stylistConsent.current()?.isCurrent == true,
            connection: connection.state, onDeviceModel: services.onDeviceModel.status(),
            hasOnDeviceStylist: services.onDeviceStylist != nil)
    }

    /// Phase 28: whether the next request (Try a different outfit) would go to the cloud stylist
    /// and use a styling request. Stage A's stand-in counts as one, as before; Quick ideas don't.
    var nextRequestUsesStyling: Bool {
        if services.cloudStyling { return StylistRouter.route(stylistConditions).lane == .cloud }
        return result?.madeBy == nil
    }

    /// 27c: she said yes to a note when her looks are ready: iOS asks next.
    func allowNotifications() async {
        await services.aiJobs.notifier.requestPermission()
        notificationOffer = await services.aiJobs.notifier.offer()
        if notificationOffer == .offer { notificationOffer = .off }
    }

    /// 27c: Not now. It isn't offered again.
    func declineNotifications() async {
        notificationOffer = .off
        await services.aiJobs.notifier.declineOffer()
    }

    /// Tries the same request again after a failure. Sends one request.
    func retry() {
        guard !isStyling else { return }
        style()
    }

    /// F1c: Styling access closed. The stylist is asked again only if access came through.
    func stylingAccessClosed(accessArrived: Bool) {
        if accessArrived { retry() }
    }

    /// Asks for a new base outfit (LR-05a.4): one more request with the same choices. The
    /// versions on screen stay until the new ones arrive, and come back if it fails.
    func tryDifferentOutfit() {
        guard !isStyling, let result else { return }
        let categories = garments.mapValues(\.category)
        for look in result.versions {
            let main = WearRules.mainPieces(of: look, categories: categories)
            if !main.isEmpty { shown.insert(main) }
        }
        request = request.again(id: makeID(), createdAt: now())
        wantsFreshIdeas = true
        style()
    }

    /// 27a, FR-58: the result on screen came from her own history, not a new request.
    var isFromHistory: Bool {
        result?.notes.contains(.fromHistory) == true
    }

    /// 27a: she said yes to the stylist's consent text. Keeps it, then sends the request.
    func agreeToStylist() {
        services.stylistConsent.save(StylistConsent(agreedAt: now()))
        retry()
    }

    /// Stops a request that's still running: Cancel, or leaving the screen. Its answer, if it
    /// comes, is dropped. With a result on screen she's back on it; without one, it's stopped.
    func cancel() {
        guard isStyling else { return }
        // Her Cancel stops a cloud job too; leaving the screen doesn't (`leave()`).
        if services.cloudStyling, let jobID { services.aiJobs.cancel(jobID) }
        run += 1
        styling?.cancel()
        styling = nil
        status = result == nil ? .failed(.stopped) : .showing
    }

    /// The screen went away. Stage A's stylist on the phone stops, as before; a cloud request
    /// keeps going in `AIJobs`, and this model shows its looks if the screen comes back.
    func leave() {
        if isVisible, let jobID { services.aiJobs.stoppedShowing(jobID) }
        isVisible = false
        guard !services.cloudStyling else { return }
        cancel()
    }

    /// Release (guideline 1.2): she reported the stylist's result and chose to hide it. Its looks
    /// leave her history (a saved one stays saved), its pieces aren't suggested again on this
    /// screen, and the screen says it's hidden, with Try a different outfit. Nothing is sent.
    func hideResult() async {
        guard let result, !isStyling else { return }
        let categories = garments.mapValues(\.category)
        for look in result.versions {
            let main = WearRules.mainPieces(of: look, categories: categories)
            if !main.isEmpty { shown.insert(main) }
            if !isSaved(look) { try? await services.looks.delete(look.id) }
        }
        self.result = nil
        missing = []
        problem = nil
        quickIdeasReason = nil
        request = request.again(id: makeID(), createdAt: now())
        wantsFreshIdeas = true
        status = .failed(.hidden)
        await reloadLooks()
    }

    /// Waits for the running request, for tests.
    func settle() async {
        await styling?.value
    }

    var isStyling: Bool {
        if case .styling = status { true } else { false }
    }

    private func style(attaching: Bool = false) {
        run += 1
        let thisRun = run
        problem = nil
        status = .styling(.checking)
        requestsSent += 1
        let request = request
        styling = Task { [weak self] in
            await self?.perform(request, run: thisRun, attaching: attaching)
        }
    }

    /// - Parameter attaching: 27c, the screen's first start. A job already exists for this request
    ///   when the screen was opened from the banner or a notification, or after a relaunch: the
    ///   screen shows it instead of asking again.
    private func perform(_ request: StyleRequest, run thisRun: Int, attaching: Bool) async {
        let context: StylingContext
        var looks: [Look] = []
        do {
            async let garmentList = services.closet.garments()
            async let suitcaseList = services.suitcases.suitcases()
            async let lookList = services.looks.looks()
            async let profile = services.profile.profile()
            let (garments, suitcases, storedLooks) = try await (garmentList, suitcaseList, lookList)
            looks = storedLooks
            let loaded = try await profile
            let usualFit = loaded.usualFit
            guard thisRun == run else { return }
            self.usualFit = usualFit
            show(garments: garments, suitcases: suitcases, looks: looks)
            // D10: her measurements go only to the cloud stylist, and only under a consent that
            // names them (`StyleCall`). The stylist on the phone doesn't use them.
            context = try StylingContext.make(
                request: request, garments: garments, suitcases: suitcases, looks: looks, usualFit: usualFit,
                shown: shown, now: now(), calendar: calendar,
                measurements: services.cloudStyling ? StyleCall.Measurements(loaded.measurements) : nil)
        } catch is StylingContextError {
            return finish(.requestChanged, run: thisRun)
        } catch {
            // The Saved tab reads the same stores, so it says so too instead of looking empty.
            if thisRun == run { looksUnavailable = true }
            return finish(.closetUnavailable, run: thisRun)
        }
        usablePieces = context.eligibleGarments.count
        if services.cloudStyling, attaching, let existing = services.aiJobs.job(forStyleRequest: request.id) {
            return await follow(existing.id, context: context, run: thisRun)
        }
        // 27a, FR-58: before a paid request, an earlier result from her own history that still
        // fits today's request. Nothing is sent and nothing is used.
        if services.cloudStyling && !wantsFreshIdeas,
            let earlier = StyleHistory.match(for: context, in: looks)
        {
            show(.complete(earlier))
            styling = nil
            return
        }
        status = .styling(.choosing)

        // 27a, 27c: the cloud stylist runs as an app-level job, not in this screen, so leaving
        // doesn't stop it and its looks are kept in her history either way. Phase 28: only when
        // the router picks it; otherwise the phone answers at once.
        if services.cloudStyling {
            let conditions = stylistConditions
            let route = StylistRouter.route(conditions)
            guard route.lane == .cloud else { return await styleOnPhone(context, route: route, run: thisRun) }
            // Release: the cloud stylist needs her signed in. The first time, the sign-in sheet asks
            // and her request carries on once she's in; Not now gives her Quick ideas instead, with
            // a Sign in button beside them. Nothing is sent either way until she's signed in.
            guard await signIn(.styling) else {
                guard thisRun == run else { return }
                let signedOut = StylistRouter.onPhone(.limited(.account(.signedOut)), conditions)
                return await styleOnPhone(context, route: signedOut, run: thisRun)
            }
            guard thisRun == run else { return }
            let job: AIJob
            do {
                job = try services.aiJobs.startStyling(context, services: services)
            } catch {
                if let fallback = StylistRouter.fallback(after: error, conditions) {
                    return await styleOnPhone(context, route: fallback, run: thisRun)
                }
                return finish(Self.failure(for: error), run: thisRun)
            }
            return await follow(job.id, context: context, run: thisRun)
        }

        let outcome: StyleOutcome
        do {
            outcome = try await services.stylist.style(context)
        } catch {
            return finish(Self.failure(for: error), run: thisRun)
        }
        guard thisRun == run else { return }
        if let result = outcome.result, !ResultCheck.problems(in: result, for: context).isEmpty {
            return finish(.notCompleted, run: thisRun)
        }
        await keep(outcome, services: services)
        guard thisRun == run else { return }
        show(outcome)
        styling = nil
    }

    /// 27c: shows the job's state now, and its result when it comes. Phase 28: a job that was
    /// refused or failed gives way to Quick ideas, with the reason.
    private func follow(_ id: AIJob.ID, context: StylingContext, run thisRun: Int) async {
        if let previous = jobID, previous != id, isVisible { services.aiJobs.stoppedShowing(previous) }
        if jobID != id {
            jobID = id
            if isVisible { services.aiJobs.showing(id) }
        }
        if services.aiJobs.job(id)?.state.isActive == true {
            status = .styling(.choosing)
            // Asked on the side: iOS's answer about notifications must never hold up her looks. On
            // the iOS 27.0 simulator on Jose's Mac it never comes (SpringBoard's notification
            // server waits on a deadlocked dasd), and the looks stayed on "Choose one outfit".
            if notificationOffer == .off {
                let notifier = services.aiJobs.notifier
                Task {
                    let offer = await notifier.offer()
                    if notificationOffer == .off { notificationOffer = offer }
                }
            }
            _ = await services.aiJobs.finished(id)
        }
        guard thisRun == run else { return }
        guard let job = services.aiJobs.job(id) else { return finish(.stopped, run: thisRun) }
        switch job.state {
        case .done:
            guard let outcome = job.outcome else { return finish(.notCompleted, run: thisRun) }
            await reloadLooks()
            guard thisRun == run else { return }
            show(outcome)
            styling = nil
            if isVisible { services.aiJobs.markSeen(id) }
        case .failed:
            let failure = job.failure ?? .notCompleted
            if let reason = StylistRouter.reason(after: failure) {
                await styleOnPhone(context, route: StylistRouter.onPhone(reason, stylistConditions), run: thisRun)
            } else {
                finish(Self.failure(for: failure), run: thisRun)
            }
        case .cancelled, .queued, .running, .stillRunning:
            finish(.stopped, run: thisRun)
        }
    }

    /// Phase 28: styles on the phone, with the on-device model when the route says so and Quick
    /// ideas otherwise (and if the model fails). Nothing is sent and nothing is charged.
    private func styleOnPhone(_ context: StylingContext, route: StylistRoute, run thisRun: Int) async {
        let quickIdeas = services.quickIdeas ?? QuickIdeasStylist.standard
        var lane = route.lane
        var outcome: StyleOutcome?
        if lane == .onDevice, let onDevice = services.onDeviceStylist {
            outcome = try? await onDevice.style(context)
            if let result = outcome?.result, !ResultCheck.problems(in: result, for: context).isEmpty { outcome = nil }
            if outcome == nil { lane = .rules }
        } else {
            lane = .rules
        }
        guard thisRun == run else { return }
        if outcome == nil {
            do {
                outcome = try await quickIdeas.style(context)
            } catch {
                return finish(Self.failure(for: error), run: thisRun)
            }
        }
        guard thisRun == run, let outcome else { return }
        if let result = outcome.result, !ResultCheck.problems(in: result, for: context).isEmpty {
            return finish(.notCompleted, run: thisRun)
        }
        let marked = Self.marked(outcome, lane)
        await keep(marked, services: services)
        guard thisRun == run else { return }
        show(marked)
        quickIdeasReason = route.reason
        styling = nil
    }

    /// The outcome with the stylist that made it.
    private static func marked(_ outcome: StyleOutcome, _ lane: StylistLane) -> StyleOutcome {
        switch outcome {
        case .complete(var result):
            result.madeBy = lane
            return .complete(result)
        case .partial(var result, let missing):
            result.madeBy = lane
            return .partial(result, missing: missing)
        case .insufficient:
            return outcome
        }
    }

    private static func failure(for failure: AIJob.Failure) -> Failure {
        switch failure {
        case .offline: .offline
        case .notCompleted: .notCompleted
        case .needsConsent: .needsConsent
        case .requestChanged: .requestChanged
        case .limited(let problem): .limited(problem)
        }
    }

    /// Keeps the versions as unsaved background history (LR-06) and marks a suitcase as used
    /// (RD-09.2). Neither failing stops the result from showing.
    private func keep(_ outcome: StyleOutcome, services: NookServices) async {
        for look in outcome.result?.versions ?? [] {
            try? await services.looks.save(look)
        }
        if let suitcaseID = request.source.suitcaseID {
            try? await services.suitcases.markUsed(suitcaseID, at: now())
        }
        await reloadLooks()
    }

    private func show(_ outcome: StyleOutcome) {
        quickIdeasReason = nil
        switch outcome {
        case .complete(let result):
            self.result = result
            missing = []
            status = .showing
        case .partial(let result, let missing):
            self.result = result
            self.missing = missing
            status = .showing
        case .insufficient(let wardrobe):
            result = nil
            missing = []
            status = .insufficient(wardrobe)
        }
        version = .simple
        tab = .today
        edits = [:]
        histories = [:]
    }

    /// Ends a run that failed. With a result already on screen, it stays and the failure becomes
    /// a note above it.
    private func finish(_ failure: Failure, run thisRun: Int) {
        guard thisRun == run else { return }
        styling = nil
        if result != nil {
            problem = failure
            status = .showing
        } else {
            status = .failed(failure)
        }
    }

    private static func failure(for error: StylistError) -> Failure {
        switch error {
        case .offline: .offline
        case .cancelled: .stopped
        case .notCompleted, .timedOut: .notCompleted
        case .invalidRequest: .requestChanged
        case .needsConsent: .needsConsent
        case .limited(let problem): .limited(problem)
        }
    }

    private func show(garments: [Garment], suitcases: [Suitcase], looks: [Look]) {
        self.garments = Dictionary(garments.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.looks = looks
        self.suitcases = suitcases
        looksUnavailable = false
        suitcaseName = request.source.suitcaseID.flatMap { id in suitcases.first { $0.id == id }?.name }
    }

    // MARK: Saved tab

    /// Looks she saved for this source and occasion, newest first (LR-06.1). Unsaved earlier
    /// results are never listed (LR-06.4).
    var savedLooks: [Look] {
        looks.filter { $0.isSaved && $0.source == request.source && $0.occasion == request.occasion }
    }

    /// Reads the looks again, for the Saved tab, and her pieces if they haven't been read: the
    /// saved looks are drawn from them. Sends nothing.
    func reloadLooks() async {
        let load = lookLoads.begin()
        do {
            let looks = try await services.looks.looks()
            let pieces = garments.isEmpty ? try await services.closet.garments() : nil
            guard lookLoads.isCurrent(load) else { return }
            if let pieces {
                garments = Dictionary(pieces.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            }
            self.looks = looks
            looksUnavailable = false
        } catch {
            guard lookLoads.isCurrent(load) else { return }
            looksUnavailable = true
        }
    }

    // MARK: Today tab

    /// The versions on screen, in switch order.
    var versions: [LookVersion] {
        result?.versions.compactMap(\.version) ?? []
    }

    /// The selected version's look as it is now (changed by Swap, or as the stylist made it),
    /// or Simple if the selected one isn't in this result.
    var currentLook: Look? {
        guard let result else { return nil }
        let shown = result.look(for: version) != nil ? version : .simple
        return edits[shown] ?? result.look(for: shown)
    }

    /// The version actually shown.
    var shownVersion: LookVersion {
        currentLook?.version ?? .simple
    }

    // MARK: Swap a piece

    /// The stylist's look for the version on screen, before any swap.
    var originalLook: Look? {
        result?.look(for: shownVersion) ?? result?.simple
    }

    /// True when the version on screen has a change Undo can take back.
    var canUndoChange: Bool {
        histories[shownVersion]?.canUndo ?? false
    }

    /// What Swap a piece needs for the look on screen. Gathered from what this screen already
    /// loaded, so Swap reads nothing and sends nothing (LR-07.1).
    func swapSetup(sourceName: String) -> SwapSetup? {
        guard let look = currentLook else { return nil }
        let members = request.source.suitcaseID.flatMap { id in suitcases.first { $0.id == id }?.garmentIDs }
        let recent = WearRules.recentCombinations(
            in: looks, categories: garments.mapValues(\.category), window: request.preferences.repeatWindow,
            now: now(), calendar: calendar)
        return SwapSetup(
            look: look,
            simple: result?.simple,
            garments: garments,
            suitcases: suitcases,
            situation: SwapSituation(
                source: request.source,
                members: members,
                occasion: request.occasion,
                weather: request.weatherToUse,
                fit: (request.comfort ?? usualFit)?.matchingFit,
                tracksLaundry: request.preferences.tracksLaundry,
                recentCombinations: recent,
                date: now(),
                calendar: calendar
            ),
            sourceName: sourceName,
            allowsFindOne: request.allowsNewPieceIdea,
            layoutSeed: originalLook?.id.rawValue
        )
    }

    /// A model for Swap a piece on the look on screen, with this screen's clock and IDs.
    func swapModel(sourceName: String) -> SwapModel? {
        swapSetup(sourceName: sourceName).map { SwapModel(setup: $0, makeLookID: makeLookID, now: now) }
    }

    /// Puts a look changed in Swap in its version's place, keeping the one before for Undo.
    func apply(_ changed: Look) {
        let version = changed.version ?? shownVersion
        guard let before = edits[version] ?? result?.look(for: version) else { return }
        histories[version, default: EditHistory()].record(before)
        edits[version] = changed
        self.version = version
    }

    /// Undo for the latest swap or removal on the version on screen. Gives back exactly the look
    /// before it (LR-08.2). Returns false when there was nothing to undo.
    @discardableResult
    func undoChange() -> Bool {
        let version = shownVersion
        guard let current = currentLook, let earlier = histories[version]?.undo(from: current) else { return false }
        edits[version] = earlier.id == result?.look(for: version)?.id ? nil : earlier
        return true
    }

    func isSaved(_ look: Look) -> Bool {
        looks.first { $0.id == look.id }?.isSaved ?? false
    }

    // MARK: Saving

    /// What Save look did, for the toast and its Undo.
    enum SaveChange: Equatable {
        case saved(Look.ID)
        case unsaved(Look.ID)
    }

    /// Saves the look on screen, or takes it out of Saved Looks if it's saved. Saving names it
    /// (LR-08) and never makes an idea piece owned (LR-05b.3).
    func toggleSave(_ look: Look, name: String) async throws(StoreError) -> SaveChange {
        if isSaved(look) {
            try await setSaved(false, look: look, name: nil)
            return .unsaved(look.id)
        }
        try await setSaved(true, look: look, name: name)
        return .saved(look.id)
    }

    /// Saves the look for Try it on, which needs a saved look to link its picture to (Phase 12b),
    /// and returns it as stored. A saved look is returned as it is.
    func saveForPicture(_ look: Look, name: String) async throws(StoreError) -> Look {
        if !isSaved(look) {
            try await setSaved(true, look: look, name: name)
        }
        return looks.first { $0.id == look.id } ?? look
    }

    /// The look as stored, when it is: saved looks carry their name.
    func stored(_ look: Look) -> Look? {
        looks.first { $0.id == look.id }
    }

    /// Undo for a save or unsave.
    func undo(_ change: SaveChange, name: String) async throws(StoreError) {
        let id: Look.ID
        let saved: Bool
        switch change {
        case .saved(let lookID): (id, saved) = (lookID, false)
        case .unsaved(let lookID): (id, saved) = (lookID, true)
        }
        guard let look = looks.first(where: { $0.id == id }) ?? result?.versions.first(where: { $0.id == id })
        else { return }
        try await setSaved(saved, look: look, name: saved ? name : nil)
    }

    private func setSaved(_ saved: Bool, look: Look, name: String?) async throws(StoreError) {
        var updated = looks.first { $0.id == look.id } ?? look
        updated.isSaved = saved
        updated.name = saved ? (updated.name ?? name) : nil
        updated.savedAt = saved ? (updated.savedAt ?? now()) : nil
        try await services.looks.save(updated)
        if let index = looks.firstIndex(where: { $0.id == updated.id }) {
            looks[index] = updated
        } else {
            looks.insert(updated, at: 0)
        }
    }
}
