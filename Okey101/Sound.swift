import AVFoundation
import UIKit

/// Kodla üretilen kısa oyun sesleri (ses dosyası yok, lisans derdi yok).
/// Sessiz moddaki telefonda çalmaz ve arkadaki müziği kesmez (ambient).
@MainActor
final class SoundEngine {
    static let shared = SoundEngine()

    enum Effect: CaseIterable {
        /// Taş ıstakaya oturur.
        case place
        /// Taş masaya atılır.
        case discard
        /// Desteden ya da yerden taş çekilir.
        case draw
        /// Perler masaya iner.
        case lay
        /// Sıra sana geldi.
        case turn
        /// Eli bitirdin.
        case win
        /// Hamle olmadı.
        case error
        /// Su balonu patladı, domates yapıştı, terlik çarptı.
        case splash, splat, slap
    }

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private var buffers: [Effect: AVAudioPCMBuffer] = [:]
    private var started = false
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!

    private init() {}

    func play(_ effect: Effect) {
        guard UserDefaults.standard.object(forKey: SettingsKey.sound) as? Bool ?? true else { return }
        guard startIfNeeded(), let buffer = buffers[effect] else { return }
        let player = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        player.stop()
        player.scheduleBuffer(buffer, at: nil)
        player.play()
    }

    private func startIfNeeded() -> Bool {
        if started { return true }
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            for _ in 0..<4 {
                let player = AVAudioPlayerNode()
                engine.attach(player)
                engine.connect(player, to: engine.mainMixerNode, format: format)
                players.append(player)
            }
            for effect in Effect.allCases { buffers[effect] = render(effect) }
            try engine.start()
            started = true
        } catch {
            started = false
        }
        return started
    }

    // MARK: - Ses üretimi

    private func render(_ effect: Effect) -> AVAudioPCMBuffer {
        switch effect {
        case .place:
            return buffer(seconds: 0.09) { t, noise in
                Self.tock(t, freq: 1150, decay: 0.012, gain: 0.55) + noise * Self.env(t, attack: 0, decay: 0.004) * 0.25
            }
        case .discard:
            return buffer(seconds: 0.16) { t, noise in
                Self.tock(t, freq: 620, decay: 0.022, gain: 0.7)
                    + Self.tock(t, freq: 1450, decay: 0.010, gain: 0.25)
                    + noise * Self.env(t, attack: 0, decay: 0.008) * 0.35
            }
        case .draw:
            return buffer(seconds: 0.18) { t, noise in
                // Kısa bir sürtünme, sonunda hafif bir tık.
                let slide = noise * Self.env(t, attack: 0.03, decay: 0.05) * 0.18
                let click = t > 0.11 ? Self.tock(t - 0.11, freq: 1300, decay: 0.008, gain: 0.35) : 0
                return slide + click
            }
        case .lay:
            return buffer(seconds: 0.3) { t, _ in
                [0.0, 0.07, 0.14].reduce(0) { sum, start in
                    sum + (t >= start ? Self.tock(t - start, freq: 760, decay: 0.018, gain: 0.45) : 0)
                }
            }
        case .turn:
            return buffer(seconds: 0.6) { t, _ in
                let first = Self.bell(t, freq: 880, decay: 0.22, gain: 0.18)
                let second = t > 0.12 ? Self.bell(t - 0.12, freq: 1318.5, decay: 0.28, gain: 0.16) : 0
                return first + second
            }
        case .win:
            return buffer(seconds: 1.0) { t, _ in
                [(0.0, 523.25), (0.11, 659.25), (0.22, 783.99), (0.33, 1046.5)].reduce(0) { sum, note in
                    sum + (t >= note.0 ? Self.bell(t - note.0, freq: note.1, decay: 0.35, gain: 0.17) : 0)
                }
            }
        case .error:
            return buffer(seconds: 0.18) { t, _ in
                sin(2 * .pi * 196 * t) * Self.env(t, attack: 0.005, decay: 0.05) * 0.22
            }
        case .splash:
            return buffer(seconds: 0.5) { t, noise in
                // Patlama, ardından saçılan su ve kalınlaşan bir "blop".
                let pop = noise * Self.env(t, attack: 0, decay: 0.012) * 0.9
                let spray = noise * Self.env(t, attack: 0.02, decay: 0.11) * 0.6
                let blop = sin(2 * .pi * (230 * t + 22 * exp(-t / 0.05))) * Self.env(t, attack: 0.01, decay: 0.07) * 0.3
                return pop + spray + blop
            }
        case .splat:
            return buffer(seconds: 0.3) { t, noise in
                Self.tock(t, freq: 150, decay: 0.045, gain: 0.6) + noise * Self.env(t, attack: 0.002, decay: 0.05) * 0.7
            }
        case .slap:
            return buffer(seconds: 0.2) { t, noise in
                noise * Self.env(t, attack: 0, decay: 0.014) * 1.3
                    + Self.tock(t, freq: 980, decay: 0.012, gain: 0.35) + Self.tock(t, freq: 240, decay: 0.03, gain: 0.4)
            }
        }
    }

    private func buffer(seconds: Double, _ sample: (Double, Double) -> Double) -> AVAudioPCMBuffer {
        let frames = AVAudioFrameCount(seconds * format.sampleRate)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        let data = buffer.floatChannelData![0]
        var generator = SystemRandomNumberGenerator()
        var lowPassed = 0.0
        for i in 0..<Int(frames) {
            let t = Double(i) / format.sampleRate
            // Hafif süzülmüş gürültü: daha yumuşak, ahşap gibi.
            lowPassed += (Double.random(in: -1...1, using: &generator) - lowPassed) * 0.35
            let fade = min(1, (seconds - t) / 0.01) // sonda tık olmasın
            data[i] = Float(max(-1, min(1, sample(t, lowPassed) * fade)))
        }
        return buffer
    }

    private static func env(_ t: Double, attack: Double, decay: Double) -> Double {
        if t < attack { return t / attack }
        return exp(-(t - attack) / decay)
    }

    /// Taşa vurma sesi: hızla sönen kısa bir ton.
    private static func tock(_ t: Double, freq: Double, decay: Double, gain: Double) -> Double {
        sin(2 * .pi * freq * t) * exp(-t / decay) * gain
    }

    /// Yumuşak zil: temel ton ve bir üst harmonik.
    private static func bell(_ t: Double, freq: Double, decay: Double, gain: Double) -> Double {
        (sin(2 * .pi * freq * t) + 0.3 * sin(4 * .pi * freq * t)) * env(t, attack: 0.004, decay: decay) * gain
    }
}

/// Dokunsal geri bildirim.
@MainActor
enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let notification = UINotificationFeedbackGenerator()

    private static var enabled: Bool { UserDefaults.standard.object(forKey: SettingsKey.haptics) as? Bool ?? true }

    static func tap() { if enabled { light.impactOccurred() } }
    static func thud() { if enabled { medium.impactOccurred() } }
    static func success() { if enabled { notification.notificationOccurred(.success) } }
    static func warning() { if enabled { notification.notificationOccurred(.warning) } }
}
