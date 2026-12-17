import DesignSystem
import Models
import SwiftUI
import Testing

@testable import Features

/// N5: an Undo that fails says so, on every screen the same way, and can be tried again.
@MainActor
struct UndoToastTests {
    /// Holds a toast as a screen's `@State` would.
    @MainActor
    private final class Screen {
        var toast: NookToastMessage?
        var storeFails = true
        var undone = 0
        var refreshed = 0

        var binding: Binding<NookToastMessage?> {
            Binding(get: { self.toast }, set: { self.toast = $0 })
        }

        func undo() -> Task<Void, Never> {
            binding.undoing {
                if self.storeFails { throw StoreError.unavailable }
                self.undone += 1
            } finally: {
                self.refreshed += 1
            }
        }
    }

    @Test func aFailedUndoSaysSoAndKeepsItsButton() async throws {
        let screen = Screen()
        await screen.undo().value
        let toast = try #require(screen.toast)
        #expect(toast.message == "Couldn’t undo that. Try again.")
        #expect(toast.actionTitle == "Undo")
        #expect(screen.undone == 0)
        // The screen is read again either way, since part of the change may have gone through.
        #expect(screen.refreshed == 1)
    }

    @Test func undoOnTheFailureTriesAgain() async throws {
        let screen = Screen()
        await screen.undo().value
        let retry = try #require(screen.toast?.action)
        screen.storeFails = false
        screen.toast = nil
        retry()
        for _ in 0..<2_000 where screen.refreshed < 2 { try await Task.sleep(for: .milliseconds(1)) }
        #expect(screen.undone == 1)
        #expect(screen.toast == nil)
    }

    @Test func anUndoThatWorksShowsNothing() async {
        let screen = Screen()
        screen.storeFails = false
        await screen.undo().value
        #expect(screen.undone == 1)
        #expect(screen.toast == nil)
    }
}
