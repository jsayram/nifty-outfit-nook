#if DEBUG
    import Foundation

    /// N11, debug builds only: Export a copy as it was seen stuck on a very busy Mac, with the
    /// copy never made. With `-fake-stuck-export <seconds>` the first export waits forever and
    /// the sheet says it's stuck after that many seconds; Try again then exports as usual.
    enum DebugStuckExport {
        static let launchArgument = "-fake-stuck-export"

        /// The seconds from the flag, or nil without it.
        static var slowAfter: Double? {
            let arguments = ProcessInfo.processInfo.arguments
            guard let index = arguments.firstIndex(of: launchArgument), arguments.indices.contains(index + 1)
            else { return nil }
            return Double(arguments[index + 1])
        }

        @MainActor private static var hasStalled = false

        /// Waits forever on the first export, with the flag. Later ones go straight on.
        @MainActor static func stallIfAsked() async {
            guard slowAfter != nil, !hasStalled else { return }
            hasStalled = true
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3_600))
            }
        }
    }
#endif
