import AVFoundation
import GameCore

nonisolated enum SoundCue: Hashable, Sendable {
    case launch, wall, gold, burn, drop, lose, clear, over, pull, denied, charged, squash
    case paddle(step: Int)
    case brickHit(note: Int)
    case brickBreak(note: Int, strength: Int)
    case rest(step: Int)
    case powerUp(PowerUp)
}

/// Plays the synthesized effects and music. Every sound is rendered once in the background,
/// so playing one during a busy frame costs almost nothing.
final class SoundPlayer {
    private let engine = AVAudioEngine()
    private let effects = AVAudioMixerNode()
    private let echo = AVAudioUnitDelay()
    private let music = AVAudioPlayerNode()
    private var voices: [AVAudioPlayerNode] = []
    private var nextVoice = 0
    private var buffers: [SoundCue: AVAudioPCMBuffer] = [:]
    private var musicLoop: AVAudioPCMBuffer?
    private let format = AVAudioFormat(standardFormatWithSampleRate: Synth.sampleRate, channels: 1)!
    private var isPrepared = false

    /// Safe to call at any time. Also brings sound back after a call or unplugged headphones.
    func start() {
        prepare()
        let session = AVAudioSession.sharedInstance()
        // Ambient respects the silent switch and lets the player's own music keep going.
        try? session.setCategory(.ambient, mode: .default)
        try? session.setActive(true)
        if !engine.isRunning {
            guard (try? engine.start()) != nil else { return }
            // Whatever was scheduled before the engine stopped is stale.
            for voice in voices {
                voice.stop()
                voice.play()
            }
            music.stop()
        }
        updateMusic()
    }

    /// The player's own music or podcast always wins over ours.
    private func updateMusic() {
        guard engine.isRunning, let musicLoop else { return }
        if AVAudioSession.sharedInstance().isOtherAudioPlaying {
            music.stop()
        } else if !music.isPlaying {
            music.scheduleBuffer(musicLoop, at: nil, options: .loops)
            music.play()
        }
    }

    private func observeInterruptions() {
        let center = NotificationCenter.default
        center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.start() }
        }
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard type == AVAudioSession.InterruptionType.ended.rawValue else { return }
            MainActor.assumeIsolated { self?.start() }
        }
        center.addObserver(
            forName: AVAudioSession.silenceSecondaryAudioHintNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateMusic() }
        }
    }

    func play(_ cue: SoundCue) {
        guard engine.isRunning, let buffer = buffers[cue] else { return }
        let voice = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        voice.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !voice.isPlaying { voice.play() }
    }

    func setMusicQuiet(_ quiet: Bool) {
        music.volume = quiet ? 0.06 : 0.17
    }

    private func prepare() {
        guard !isPrepared else { return }
        isPrepared = true
        observeInterruptions()
        for node in [effects, echo, music] { engine.attach(node) }
        // A short slapback gives the bleeps some arcade-cabinet room.
        echo.delayTime = 0.16
        echo.feedback = 28
        echo.wetDryMix = 14
        engine.connect(effects, to: echo, format: format)
        engine.connect(echo, to: engine.mainMixerNode, format: format)
        engine.connect(music, to: engine.mainMixerNode, format: format)
        effects.outputVolume = 0.5
        setMusicQuiet(false)
        voices = (0..<10).map { _ in
            let voice = AVAudioPlayerNode()
            engine.attach(voice)
            engine.connect(voice, to: effects, format: format)
            return voice
        }
        Task {
            let effects = await Task.detached(priority: .userInitiated) { Synth.renderAll() }.value
            for (cue, samples) in effects { buffers[cue] = buffer(samples) }
            let loop = await Task.detached(priority: .utility) { Synth.musicLoop() }.value
            musicLoop = buffer(loop)
            updateMusic()
        }
    }

    private func buffer(_ samples: [Float]) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0]
        else { return nil }
        buffer.frameLength = buffer.frameCapacity
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }
        return buffer
    }
}
