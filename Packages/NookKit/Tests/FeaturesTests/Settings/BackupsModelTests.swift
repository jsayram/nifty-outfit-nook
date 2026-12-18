import Foundation
import Models
import NookTestSupport
import Testing

@testable import Features

/// Backups' steps (Phase 21b) against a scripted service: export with either passphrase, a wrong
/// passphrase and a right one, Replace, Undo restore, and that nothing restores without a choice.
@MainActor
struct BackupsModelTests {
    @Test func exportWithTheGeneratedPassphrase() async {
        let service = ScriptedBackups()
        let model = BackupsModel(service: service)
        await model.load()
        #expect(model.summary?.counts.pieces == 21)
        model.startExport()
        #expect(model.flow == .export && model.generated == "TEST-PASS-PHRA-SE12-3456-7890")
        #expect(model.canExport)
        await model.export()
        guard case .saving(let file) = model.step else {
            Issue.record("expected the Files sheet, got \(model.step)")
            return
        }
        #expect(await service.exportedWith == ["TEST-PASS-PHRA-SE12-3456-7890"])
        await model.saved(file, as: "Nifty Outfit Nook 2026-10-14.nookbackup")
        #expect(model.step == .exported(name: "Nifty Outfit Nook 2026-10-14.nookbackup"))
        #expect(await service.discarded == 1)
    }

    @Test func herOwnPassphraseMustBeLongEnoughAndTypedTwice() async {
        let service = ScriptedBackups()
        let model = BackupsModel(service: service)
        model.startExport()
        model.passphraseKind = .own
        #expect(!model.canExport && model.passphraseProblem == nil)
        model.ownPassphrase = "too short"
        #expect(model.passphraseProblem == .tooShort && !model.canExport)
        model.ownPassphrase = "long enough to use"
        model.ownConfirmation = "long enough to us"
        #expect(model.passphraseProblem == .doesntMatch)
        model.ownConfirmation = "long enough to use"
        #expect(model.canExport)
        await model.export()
        #expect(await service.exportedWith == ["long enough to use"])
        #expect(model.ownPassphrase.isEmpty && model.ownConfirmation.isEmpty)
    }

    @Test func cancellingTheFilesSheetGoesBackAndDeletesTheFile() async {
        let service = ScriptedBackups()
        let model = BackupsModel(service: service)
        model.startExport()
        await model.export()
        guard case .saving(let file) = model.step else { return }
        await model.saved(file, as: nil)
        #expect(model.step == .passphrase)
        #expect(await service.discarded == 1)
    }

    @Test func aWrongPassphraseAsksAgainThenTheRightOneShowsThePreview() async {
        let service = ScriptedBackups()
        let model = BackupsModel(service: service)
        model.pick(for: .restore)
        #expect(model.isPicking)
        model.picked(URL(filePath: "/tmp/copy.nookbackup"))
        #expect(model.flow == .restore)
        model.unlockPassphrase = "the wrong one"
        await model.unlock()
        #expect(model.wrongPassphrase)
        #expect(model.step == .unlock(URL(filePath: "/tmp/copy.nookbackup")))
        model.unlockPassphrase = ScriptedBackups.passphrase
        await model.unlock()
        guard case .preview(let preview) = model.step else {
            Issue.record("expected the preview, got \(model.step)")
            return
        }
        #expect(model.unlockPassphrase.isEmpty)
        #expect(await service.restoredModes.isEmpty, "nothing restores before she chooses")

        await model.restore(preview, as: .replace)
        #expect(await service.restoredModes == [.replace])
        guard case .restored = model.step else {
            Issue.record("expected restored, got \(model.step)")
            return
        }
        #expect(model.needsReload)
    }

    @Test func closingAPreviewThrowsTheCheckedCopyAway() async {
        let service = ScriptedBackups()
        let model = BackupsModel(service: service)
        model.pick(for: .check)
        model.picked(URL(filePath: "/tmp/copy.nookbackup"))
        model.unlockPassphrase = ScriptedBackups.passphrase
        await model.unlock()
        await model.closed()
        #expect(await service.discardedChecks == 1)
        #expect(model.flow == nil && !model.needsReload)
    }

    @Test func aDamagedCopySaysSo() async {
        let service = ScriptedBackups(checkFails: .damaged)
        let model = BackupsModel(service: service)
        model.pick(for: .restore)
        model.picked(URL(filePath: "/tmp/copy.nookbackup"))
        model.unlockPassphrase = ScriptedBackups.passphrase
        await model.unlock()
        #expect(model.step == .failed(.damaged))
        #expect(
            BackupsText.failed(.damaged, in: .restore)
                == "This copy is damaged or incomplete, so nothing was restored.")
        // Check never restores, so it only says what it found.
        #expect(BackupsText.failed(.damaged, in: .check) == "This copy is damaged or incomplete.")
    }

    @Test func undoRestoreAsksTheRootToReload() async {
        let service = ScriptedBackups()
        let model = BackupsModel(service: service)
        await model.load()
        #expect(model.undo != nil)
        #expect(await model.undoRestore())
        #expect(model.needsReload)
    }

    // MARK: A stuck export (N11)

    /// Up to 30 seconds: the whole test run shares the main actor on a busy runner.
    private func eventually(_ condition: @MainActor () -> Bool) async -> Bool {
        for _ in 0..<3000 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }

    /// The first export never ends, as one did on a very busy Mac. After `slowAfter` the sheet
    /// says so and offers Try again, which exports again and reaches the save sheet. The stuck
    /// one's file is deleted when it finally ends, and nothing in her closet changes.
    @Test func aStuckExportSaysSoAndTryAgainReachesTheSaveSheet() async {
        let service = ScriptedBackups(stalledExports: 1)
        let clock = ManualClock()
        let model = BackupsModel(service: service, clock: clock)
        await model.load()
        model.startExport()
        let first = Task { await model.export() }
        await clock.waitForSleepers(1)
        #expect(await eventually { model.step == .exporting })
        let limit = BackupsModel.slowAfter(estimatedBytes: 112_000_000)
        clock.advance(by: limit - .seconds(1))
        #expect(!model.exportIsSlow)
        clock.advance(by: .seconds(1))
        #expect(await eventually { model.exportIsSlow })
        #expect(model.step == .exporting, "the work carries on while she decides")

        await model.tryAgain()
        guard case .saving(let file) = model.step else {
            Issue.record("expected the save sheet, got \(model.step)")
            return
        }
        #expect(!model.exportIsSlow)
        #expect(await service.exportedWith == ["TEST-PASS-PHRA-SE12-3456-7890", "TEST-PASS-PHRA-SE12-3456-7890"])

        // The first export ends at last: ignored, and its file deleted.
        await service.releaseStalledExports()
        await first.value
        #expect(model.step == .saving(file))
        #expect(await service.discardedNames == ["Copy 1.nookbackup"])
        #expect(await service.restoredModes.isEmpty, "exporting never changes her closet")
    }

    /// The copy is made but Apple's save sheet doesn't open: the same note and Try again. Once
    /// the save sheet is up, she can take as long as she likes.
    @Test func aSaveSheetThatDoesntOpenSaysSo() async {
        for isUp in [false, true] {
            let service = ScriptedBackups()
            let clock = ManualClock()
            let model = BackupsModel(service: service, clock: clock)
            model.saveSheetIsUp = { isUp }
            model.startExport()
            await model.export()
            guard case .saving(let file) = model.step else {
                Issue.record("expected the save sheet, got \(model.step)")
                return
            }
            await clock.waitForSleepers(1)
            clock.advance(by: BackupsModel.slowAfter(estimatedBytes: 0))
            if isUp {
                // The timer has ended without a note: no one is left asleep on the clock.
                #expect(await eventually { clock.sleeperCount == 0 })
                #expect(!model.exportIsSlow)
                continue
            }
            #expect(await eventually { model.exportIsSlow })
            await model.tryAgain()
            #expect(await service.discardedNames == ["Copy 1.nookbackup"], "the unsaved copy goes")
            #expect(model.step == .saving(BackupFile(url: ScriptedBackups.exportURL(2), bytes: 1_000)))
            // A late callback from the first save sheet changes nothing.
            await model.saved(file, as: nil)
            #expect(model.step == .saving(BackupFile(url: ScriptedBackups.exportURL(2), bytes: 1_000)))
        }
    }

    /// Her own passphrase is used once, so Try again asks for it again.
    @Test func tryAgainWithHerOwnPassphraseAsksForItAgain() async {
        let service = ScriptedBackups(stalledExports: 1)
        let model = BackupsModel(service: service, clock: ManualClock())
        model.startExport()
        model.passphraseKind = .own
        model.ownPassphrase = "long enough to use"
        model.ownConfirmation = "long enough to use"
        let first = Task { await model.export() }
        #expect(await eventually { model.step == .exporting })
        #expect(model.ownPassphrase.isEmpty && model.ownConfirmation.isEmpty)
        await model.tryAgain()
        #expect(model.step == .passphrase)
        #expect(await service.exportedWith == ["long enough to use"])
        await service.releaseStalledExports()
        await first.value
        #expect(model.step == .passphrase)
        #expect(await service.discardedNames == ["Copy 1.nookbackup"])
    }

    /// She closes the sheet while it's still making the copy: the copy is deleted when it ends.
    @Test func closingTheSheetMidExportDeletesTheLateCopy() async {
        let service = ScriptedBackups(stalledExports: 1)
        let model = BackupsModel(service: service, clock: ManualClock())
        model.startExport()
        let first = Task { await model.export() }
        #expect(await eventually { model.step == .exporting })
        await model.closed()
        await service.releaseStalledExports()
        await first.value
        #expect(model.step == .passphrase && model.flow == nil)
        #expect(await service.discardedNames == ["Copy 1.nookbackup"])
    }
}

/// A backup service that answers from a script and records what it was asked.
actor ScriptedBackups: BackupService {
    static let passphrase = "the right passphrase"
    private(set) var exportedWith: [String] = []
    private(set) var discarded = 0
    private(set) var discardedChecks = 0
    private(set) var restoredModes: [RestoreMode] = []
    /// The files `discard` was given, by name.
    private(set) var discardedNames: [String] = []
    let checkFails: BackupError?
    /// How many exports, the first first, wait for `releaseStalledExports` before they end.
    private var stalledExports: Int
    private var stalled: [CheckedContinuation<Void, Never>] = []

    init(checkFails: BackupError? = nil, stalledExports: Int = 0) {
        self.checkFails = checkFails
        self.stalledExports = stalledExports
    }

    /// The first export is "Copy 1", the second "Copy 2", and so on.
    static func exportURL(_ number: Int) -> URL {
        URL(filePath: "/tmp/Export/\(number)/Copy \(number).nookbackup")
    }

    func releaseStalledExports() {
        for continuation in stalled { continuation.resume() }
        stalled = []
    }

    static let preview = BackupPreview(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000021")!, createdAt: TestTime.day(-11),
        inCopy: BackupCounts(pieces: 21, recentlyDeleted: 2, looks: 6, suitcases: 6, pictures: 3, drafts: 1),
        onPhone: BackupCounts(pieces: 4, looks: 1), photos: 24, includesBodyData: true, includesTryOnPhoto: true,
        deletedForGood: 1, missingReferences: 0)

    func summary() async throws(BackupError) -> BackupSummary {
        BackupSummary(
            counts: BackupCounts(pieces: 21, recentlyDeleted: 2, looks: 6, suitcases: 6, pictures: 3, drafts: 1),
            photos: 24, estimatedBytes: 112_000_000, includesBodyData: true, includesTryOnPhoto: true)
    }

    nonisolated func makePassphrase() -> String { "TEST-PASS-PHRA-SE12-3456-7890" }

    func export(passphrase: String) async throws(BackupError) -> BackupFile {
        exportedWith.append(passphrase)
        let number = exportedWith.count
        if stalledExports > 0 {
            stalledExports -= 1
            await withCheckedContinuation { stalled.append($0) }
        }
        return BackupFile(url: Self.exportURL(number), bytes: 1_000)
    }

    func discard(_ file: BackupFile) async {
        discarded += 1
        discardedNames.append(file.url.lastPathComponent)
    }

    func check(_ url: URL, passphrase: String) async throws(BackupError) -> BackupPreview {
        if let checkFails { throw checkFails }
        guard passphrase == Self.passphrase else { throw .wrongPassphrase }
        return Self.preview
    }

    func restore(_ preview: BackupPreview, as mode: RestoreMode) async throws(BackupError) -> RestoreOutcome {
        restoredModes.append(mode)
        return RestoreOutcome(
            counts: preview.inCopy, added: 40, conflicts: 0, deletedForGood: 1, undoUntil: TestTime.day(7))
    }

    func discardChecked() async { discardedChecks += 1 }

    func undoAvailable() async -> UndoRestore? { UndoRestore(takenAt: TestTime.day(-1), until: TestTime.day(6)) }

    func undoRestore() async throws(BackupError) {}
}
