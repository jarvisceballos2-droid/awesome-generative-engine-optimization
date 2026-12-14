// ScanMotion.swift
// Kitchen Brain, CEO round, package SCAN: how fast the phone turns while a video records, for "Slow down".
//
// CoreMotion's device motion (gyroscope) at 10 Hz on the main queue, smoothed by `ScanMotionSmoother`. Reading device
// motion asks for no permission. On a device without it (the simulator) the rate stays 0 and only the timed cues
// show.

import Combine
import CoreMotion
import Foundation

/// An ObservableObject only so a view can own one with `@StateObject` (made once); it publishes nothing, the view
/// reads `rate` on its own clock.
@MainActor final class ScanMotionWatcher: ObservableObject {
    private let manager = CMMotionManager()
    private var smoother = ScanMotionSmoother()

    /// The smoothed rotation rate, radians a second.
    var rate: Double { smoother.rate }

    func start() {
        smoother.reset()
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 0.1
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let rotation = motion?.rotationRate else { return }
            MainActor.assumeIsolated {
                self?.smoother.add(x: rotation.x, y: rotation.y, z: rotation.z)
            }
        }
    }

    func stop() {
        if manager.isDeviceMotionActive { manager.stopDeviceMotionUpdates() }
        smoother.reset()
    }
}
