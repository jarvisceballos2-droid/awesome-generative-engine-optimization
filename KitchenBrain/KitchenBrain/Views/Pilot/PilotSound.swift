// PilotSound.swift
// Kitchen Brain, direction "Pilot": the two quiet sounds (design-system.md 2.12), from handoff/pilot/Theme.swift.txt.
// Files: Resources/Sounds/pilot-tick.caf and pilot-seat.caf (the synchronized folder bundles them at the top level).

import AVFoundation
import Foundation

/// Two quiet sounds, played only when Effects is on (under Reduce Motion too: sound is not motion). Ambient session:
/// mixes with music and podcasts, silenced by the Ring/Silent switch. Never blocks the main thread: setting the audio
/// session, loading and playing happen in order on one background queue.
@MainActor
final class PilotSound {
    enum Cue: String, CaseIterable {
        case tick = "pilot-tick"
        case seat = "pilot-seat"
    }

    static let shared = PilotSound()

    private let player = PilotSoundPlayer()
    private var isPrepared = false

    private init() {}

    /// Call once at launch or when a screen with the pilot appears (or let the first `play` do it). Returns at once.
    func prepare() {
        guard !isPrepared else { return }
        isPrepared = true
        player.prepare(Cue.allCases.map(\.rawValue))
    }

    func play(_ cue: Cue) {
        guard Effects.isOn() else { return }
        prepare()
        player.play(cue.rawValue)
    }
}

/// The audio work behind `PilotSound`. Everything runs on `queue`, one call after another, so the session is set up
/// once and the players are only ever touched there.
private final class PilotSoundPlayer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "KitchenBrain.PilotSound", qos: .userInitiated)
    private var players: [String: AVAudioPlayer] = [:]
    private var sessionReady = false

    func prepare(_ names: [String]) {
        queue.async { [self] in
            for name in names {
                _ = loadedPlayer(name)
            }
        }
    }

    func play(_ name: String) {
        queue.async { [self] in
            guard let player = loadedPlayer(name) else { return }
            player.currentTime = 0
            if !player.play() {
                // A player can refuse after an audio interruption: build it again for the next cue.
                players[name] = nil
            }
        }
    }

    /// On `queue` only. One preloaded AVAudioPlayer per file, volume 1.
    private func loadedPlayer(_ name: String) -> AVAudioPlayer? {
        if !sessionReady {
            sessionReady = true
            try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [])
        }
        if let player = players[name] { return player }
        guard let url = Bundle.main.url(forResource: name, withExtension: "caf"),
              let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
        player.volume = 1
        player.prepareToPlay()
        players[name] = player
        return player
    }
}
