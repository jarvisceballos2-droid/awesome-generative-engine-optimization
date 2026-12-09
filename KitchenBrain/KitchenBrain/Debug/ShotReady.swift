#if DEBUG
import Foundation

extension ShotHarness {
    /// Tells the CI screenshot step that the first screen is drawn and its animations have settled.
    /// Runs only when the app was launched with KB_SHOT (the CI step sets it); a normal debug run does nothing.
    /// The step waits for Library/Caches/kbshot-ready.txt to hold the shot's name, then takes the screenshot.
    @MainActor static func signalReady() async {
        guard let shot = ProcessInfo.processInfo.environment["KB_SHOT"], !shot.isEmpty else { return }
        try? await Task.sleep(nanoseconds: 3_500_000_000)
        guard !Task.isCancelled,
              let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        try? FileManager.default.createDirectory(at: caches, withIntermediateDirectories: true)
        try? shot.write(to: caches.appendingPathComponent("kbshot-ready.txt"), atomically: true, encoding: .utf8)
        print("KBSHOT-READY \(shot)")
    }
}
#endif
