import DesignSystem
import SwiftUI

extension Binding where Value == NookToastMessage? {
    /// Runs the Undo of a toast. When it fails, the toast says so and keeps its Undo button, so
    /// nothing she took back looks done when it isn't.
    ///
    /// - Parameters:
    ///   - undo: puts things back. What belongs only to an Undo that worked goes at its end.
    ///   - finally: runs either way, such as reading the screen again after part of it changed.
    @discardableResult
    func undoing(
        _ undo: @escaping @MainActor () async throws -> Void,
        finally: @escaping @MainActor () async -> Void = {}
    ) -> Task<Void, Never> {
        Task { @MainActor in
            do {
                try await undo()
            } catch {
                wrappedValue = NookToastMessage(
                    SharedText.undoFailed, systemImage: "exclamationmark.circle", actionTitle: YourLooksText.undo
                ) {
                    undoing(undo, finally: finally)
                }
            }
            await finally()
        }
    }
}
