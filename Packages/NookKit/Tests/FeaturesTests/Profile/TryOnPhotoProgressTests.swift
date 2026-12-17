import Testing

@testable import Features

/// N5 (screen 2.3.2): a photo that couldn't be read or saved says so on the step the sheet goes
/// back to. The message used to be cleared by that move, so it never showed.
struct TryOnPhotoProgressTests {
    @Test func aFailureSurvivesTheMoveBack() {
        var progress = TryOnPhotoProgress()
        progress.go(to: .checking)
        progress.fail(backTo: .main)
        #expect(progress.step == .main)
        #expect(progress.didFail)
    }

    @Test func movingOnClearsAnOldFailure() {
        var progress = TryOnPhotoProgress()
        progress.fail(backTo: .main)
        progress.go(to: .checking)
        #expect(!progress.didFail)
        progress.go(to: .review)
        #expect(!progress.didFail)
    }

    /// Failing again on the same step counts again, so it's announced again.
    @Test func everyFailureCounts() {
        var progress = TryOnPhotoProgress(step: .remove)
        progress.fail(backTo: .remove)
        progress.fail(backTo: .remove)
        #expect(progress.failures == 2)
        #expect(progress.step == .remove)
    }
}
