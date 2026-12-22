import CoreHaptics

/// Short, sharp taps that make bricks feel solid. Silent on devices without a haptic engine.
final class Haptics {
    enum Cue: Hashable {
        case tap, paddle, brickHit, brickBreak(strength: Int), gold, rest
        case pull, denied, powerUp, lose, clear
    }

    private var engine: CHHapticEngine?
    private var players: [Cue: CHHapticPatternPlayer] = [:]
    private var isRunning = false
    private var lastPlayed = 0.0

    func start() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        if engine == nil { makeEngine() }
        guard !isRunning, let engine else { return }
        // Starting takes a moment, so it must not hold up a frame.
        engine.start { [weak self] error in
            let started = error == nil
            Task { @MainActor in self?.isRunning = started }
        }
    }

    func stop() {
        isRunning = false
        engine?.stop()
    }

    private func makeEngine() {
        engine = try? CHHapticEngine()
        engine?.playsHapticsOnly = true
        engine?.stoppedHandler = { [weak self] _ in
            Task { @MainActor in self?.isRunning = false }
        }
        engine?.resetHandler = { [weak self] in
            Task { @MainActor in
                // Players made before a reset no longer work.
                self?.players = [:]
                self?.isRunning = false
                self?.start()
            }
        }
    }

    func play(_ cue: Cue) {
        guard let engine else { return }
        guard isRunning else {
            start()
            return
        }
        // With twelve balls in play, separate taps would blur into a buzz.
        let now = engine.currentTime
        if case .brickHit = cue, now - lastPlayed < 0.035 { return }
        if case .brickBreak = cue, now - lastPlayed < 0.025 { return }
        lastPlayed = now
        // A failed tap is never worth interrupting the game for.
        try? player(for: cue, engine)?.start(atTime: CHHapticTimeImmediate)
    }

    private func player(for cue: Cue, _ engine: CHHapticEngine) -> CHHapticPatternPlayer? {
        if let player = players[cue] { return player }
        guard let pattern = try? CHHapticPattern(events: events(for: cue), parameters: []) else { return nil }
        let player = try? engine.makePlayer(with: pattern)
        players[cue] = player
        return player
    }

    private func events(for cue: Cue) -> [CHHapticEvent] {
        switch cue {
        case .tap: [tap(0.5, 0.6)]
        case .paddle: [tap(0.55, 0.25)]
        case .brickHit: [tap(0.4, 0.8)]
        case .brickBreak(let strength): [tap(0.5 + 0.1 * Float(min(strength, 4)), 0.65)]
        case .gold: [tap(1, 0.9), tap(0.6, 1, at: 0.06), tap(0.8, 1, at: 0.12)]
        case .rest: [tap(0.22, 0.95)]
        case .pull: [hum(0.55, 0.3, from: 0, lasting: 0.22), tap(0.6, 0.2)]
        case .denied: [tap(0.35, 0.1), tap(0.35, 0.1, at: 0.09)]
        case .powerUp: [tap(0.7, 0.5), tap(0.9, 0.8, at: 0.08)]
        case .lose: [tap(1, 0.15), hum(0.6, 0.05, from: 0.02, lasting: 0.35)]
        case .clear: (0..<5).map { tap(0.5 + 0.1 * Float($0), 0.7, at: 0.085 * Double($0)) } + [tap(1, 0.4, at: 0.6)]
        }
    }

    private func tap(_ intensity: Float, _ sharpness: Float, at time: TimeInterval = 0) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            .init(parameterID: .hapticIntensity, value: intensity),
            .init(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: time)
    }

    private func hum(_ intensity: Float, _ sharpness: Float, from time: TimeInterval, lasting: TimeInterval) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [
            .init(parameterID: .hapticIntensity, value: intensity),
            .init(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: time, duration: lasting)
    }
}
