import Foundation
import GameCore

/// The web game's chiptune synth (`js/10-audio.js`), rendered to samples ahead of time.
nonisolated enum Synth {
    static let sampleRate = 44_100.0

    enum Wave { case square, triangle, sine, saw }

    struct Tone {
        var pitch: Double
        var wave = Wave.square
        var length: Double
        var volume: Double
        var start = 0.0
        /// Pitch at the end, as a multiple of the start.
        var slide = 1.0
        var attack = 0.004
    }

    struct Noise {
        var pitch: Double
        var sweep: Double?
        var length: Double
        var volume: Double
        var start = 0.0
    }

    /// C major pentatonic over four octaves.
    private static let scale: [Int] = (0..<4).flatMap { octave in [0, 2, 4, 7, 9].map { 48 + octave * 12 + $0 } }

    static func hertz(_ note: Int) -> Double { 440 * pow(2, Double(note - 69) / 12) }

    // MARK: Effects

    static func renderAll() -> [SoundCue: [Float]] {
        var cues: [SoundCue] = [.launch, .wall, .gold, .burn, .drop, .lose, .clear, .over, .pull, .denied, .charged, .squash]
        cues += (-4...4).map { .paddle(step: $0) }
        cues += scale.indices.map { .brickHit(note: $0) }
        cues += scale.indices.flatMap { note in (1...4).map { .brickBreak(note: note, strength: $0) } }
        cues += (0..<5).map { .rest(step: $0) }
        cues += PowerUp.allCases.map { .powerUp($0) }
        return Dictionary(uniqueKeysWithValues: cues.map { ($0, render($0)) })
    }

    static func render(_ cue: SoundCue) -> [Float] {
        switch cue {
        case .launch:
            return mix([Tone(pitch: 400, length: 0.12, volume: 0.09, slide: 2.2)])
        case .wall:
            return mix([Tone(pitch: 660, wave: .triangle, length: 0.035, volume: 0.06)])
        case .paddle(let step):
            return mix([
                Tone(pitch: 300 + Double(step) * 15, length: 0.06, volume: 0.12),
                Tone(pitch: 150, wave: .triangle, length: 0.1, volume: 0.22),
            ])
        case .brickHit(let note):
            return mix([Tone(pitch: hertz(scale[note] + 12), length: 0.07, volume: 0.09)])
        case .brickBreak(let note, let strength):
            let pitch = hertz(scale[note] + 12)
            let s = Double(strength)
            return mix([
                Tone(pitch: pitch, length: 0.1, volume: 0.1),
                Tone(pitch: pitch * 2, wave: .triangle, length: 0.16, volume: 0.09, start: 0.025),
            ], [Noise(pitch: 2400 + s * 500, length: 0.07 + s * 0.015, volume: 0.06 + s * 0.012)])
        case .burn:
            return mix(
                [Tone(pitch: 110, wave: .saw, length: 0.08, volume: 0.05)],
                [Noise(pitch: 900, sweep: 300, length: 0.12, volume: 0.12)]
            )
        case .gold:
            return mix(run([72, 76, 79, 84, 88], every: 0.05, length: 0.12, volume: 0.09),
                       [Noise(pitch: 5000, length: 0.3, volume: 0.08)])
        case .rest(let step):
            let note = scale[10 + step] + 12
            return mix([
                Tone(pitch: hertz(note), wave: .sine, length: 0.16, volume: 0.1),
                Tone(pitch: hertz(note + 12), wave: .sine, length: 0.12, volume: 0.04, start: 0.03),
            ])
        case .charged:
            return mix(run([76, 83], every: 0.06, length: 0.14, volume: 0.07, wave: .triangle))
        case .pull:
            return mix(
                [Tone(pitch: 620, wave: .triangle, length: 0.28, volume: 0.2, slide: 0.3)],
                [Noise(pitch: 2600, sweep: 500, length: 0.26, volume: 0.07)]
            )
        case .denied:
            return mix(run([48, 47], every: 0.08, length: 0.07, volume: 0.07))
        case .drop:
            return mix(run([88, 93], every: 0.05, length: 0.1, volume: 0.05, wave: .triangle))
        case .powerUp(let kind):
            let notes = switch kind {
            case .multiball: [72, 79, 84, 91]
            case .fireball: [60, 67, 72, 79]
            case .widePaddle: [67, 71, 74, 79]
            case .extraLife: [72, 76, 79, 84]
            }
            let whoosh = kind == .fireball ? [Noise(pitch: 600, sweep: 2600, length: 0.5, volume: 0.14)] : []
            return mix(run(notes, every: 0.055, length: 0.1, volume: 0.1), whoosh)
        case .squash:
            return mix(run([55, 60, 64, 67, 72], every: 0.07, length: 0.16, volume: 0.09, wave: .triangle),
                       [Noise(pitch: 400, sweep: 3200, length: 0.5, volume: 0.06)])
        case .lose:
            return mix([
                Tone(pitch: 520, wave: .saw, length: 0.7, volume: 0.12, slide: 0.18),
                Tone(pitch: 260, length: 0.7, volume: 0.08, start: 0.04, slide: 0.18),
            ], [Noise(pitch: 400, sweep: 80, length: 0.6, volume: 0.12)])
        case .clear:
            return mix(run([72, 76, 79, 84, 79, 84, 88, 91], every: 0.085, length: 0.14, volume: 0.1)
                + [60, 64, 67, 72].map {
                    Tone(pitch: hertz($0), wave: .triangle, length: 1.2, volume: 0.08, start: 0.7, attack: 0.02)
                })
        case .over:
            return mix(run([67, 63, 60, 55], every: 0.22, length: 0.3, volume: 0.1)
                + [Tone(pitch: hertz(43), wave: .triangle, length: 1.2, volume: 0.2, start: 0.88)])
        }
    }

    private static func run(
        _ notes: [Int], every gap: Double, length: Double, volume: Double, wave: Wave = .square
    ) -> [Tone] {
        notes.enumerated().map { index, note in
            Tone(pitch: hertz(note), wave: wave, length: length, volume: volume, start: Double(index) * gap)
        }
    }

    // MARK: Music

    /// Four bars: A minor, F, C, G at 116 beats a minute. Loops without a seam.
    static func musicLoop() -> [Float] {
        let bars = [(45, [57, 60, 64]), (41, [57, 60, 65]), (48, [55, 60, 64]), (43, [55, 59, 62])]
        let arpeggio = [0, 1, 2, 3, 2, 1, 2, 3]
        let step = 60.0 / 116 / 4
        var tones: [Tone] = []
        var noises: [Noise] = []
        for index in 0..<64 {
            let (bass, chord) = bars[index / 16]
            let beat = index % 16
            let time = Double(index) * step
            if beat % 2 == 0 {
                tones.append(Tone(pitch: hertz(bass + (beat % 8 == 6 ? 12 : 0)), wave: .triangle,
                                  length: step * 1.7, volume: 0.34, start: time))
            }
            let notes = chord.map { $0 + 12 } + [chord[0] + 24]
            tones.append(Tone(pitch: hertz(notes[arpeggio[beat % 8]]), length: step * 0.85, volume: 0.05, start: time))
            if beat % 8 == 0 {
                tones.append(Tone(pitch: 150, wave: .sine, length: 0.16, volume: 0.5, start: time, slide: 0.28))
            }
            if beat % 8 == 4 { noises.append(Noise(pitch: 1800, length: 0.12, volume: 0.16, start: time)) }
            if beat % 2 == 1 { noises.append(Noise(pitch: 8000, length: 0.03, volume: 0.07, start: time)) }
        }
        let length = Int((64 * step * sampleRate).rounded())
        let samples = mix(tones, noises)
        // Fold the tail of the last notes back onto the start.
        var loop = Array(samples.prefix(length)) + Array(repeating: 0, count: max(0, length - samples.count))
        for index in length..<max(length, samples.count) { loop[index - length] += samples[index] }
        return loop
    }

    // MARK: Rendering

    private static func mix(_ tones: [Tone], _ noises: [Noise] = []) -> [Float] {
        let end = max(tones.map { $0.start + $0.length }.max() ?? 0, noises.map { $0.start + $0.length }.max() ?? 0)
        var samples = [Float](repeating: 0, count: Int((end + 0.01) * sampleRate) + 1)
        for tone in tones { add(tone, to: &samples) }
        for noise in noises { add(noise, to: &samples) }
        return samples
    }

    private static func add(_ tone: Tone, to samples: inout [Float]) {
        let first = Int(tone.start * sampleRate)
        let count = Int(tone.length * sampleRate)
        var phase = 0.0
        for i in 0..<count where first + i < samples.count {
            let time = Double(i) / sampleRate
            let share = time / tone.length
            phase += tone.pitch * pow(tone.slide, share) / sampleRate
            let position = phase - phase.rounded(.down)
            let value = switch tone.wave {
            case .square: position < 0.5 ? 1.0 : -1.0
            case .triangle: 1 - 4 * abs(position - 0.5)
            case .sine: sin(2 * .pi * position)
            case .saw: 2 * position - 1
            }
            samples[first + i] += Float(value * envelope(time, tone.length, tone.attack, tone.volume))
        }
    }

    /// White noise through a band-pass filter whose center can sweep.
    private static func add(_ noise: Noise, to samples: inout [Float]) {
        let first = Int(noise.start * sampleRate)
        let count = Int(noise.length * sampleRate)
        var random = SeededRandom(seed: UInt32(noise.pitch) &+ UInt32(first))
        var low = 0.0
        var band = 0.0
        for i in 0..<count where first + i < samples.count {
            let time = Double(i) / sampleRate
            let share = time / noise.length
            let pitch = noise.pitch * pow((noise.sweep ?? noise.pitch) / noise.pitch, share)
            let f = min(1.2, 2 * sin(.pi * min(pitch, sampleRate / 6) / sampleRate))
            let high = random.next(in: -1...1) - low - band
            band += f * high
            low += f * band
            samples[first + i] += Float(band * noise.volume * pow(0.0005, share))
        }
    }

    private static func envelope(_ time: Double, _ length: Double, _ attack: Double, _ volume: Double) -> Double {
        let floor = 0.0001
        if time < attack { return floor * pow(volume / floor, time / attack) }
        return volume * pow(floor / volume, (time - attack) / max(0.001, length - attack))
    }
}
