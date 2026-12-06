import AVFoundation
import Foundation

/// UI 与物理事件使用同一组音效标识。
enum AudioCue: Hashable {
    case launch, pot, kite, crack, wood, land, combo, clear, failed, tap
}

/// 在本地合成 PCM，并分别管理音效和循环音乐。
@MainActor
final class AudioManager {
    static let shared = AudioManager()

    private var effects: [AudioCue: AVAudioPlayer] = [:]
    private var music: AVAudioPlayer?
    private var soundEnabled = true
    private var musicEnabled = false
    private var appIsActive = true
    private var sessionConfigured = false

    private init() {}

    /// 更新音效偏好，并立即停止未播完的音效。
    func setSoundEnabled(_ enabled: Bool) {
        soundEnabled = enabled
        if !enabled { effects.values.forEach { $0.stop() } }
    }

    /// 更新音乐偏好，保留暂停时的播放位置。
    func setMusicEnabled(_ enabled: Bool) {
        musicEnabled = enabled
        updateMusic()
    }

    /// 场景退出活动状态时暂停播放。
    func setActive(_ active: Bool) {
        appIsActive = active
        if !active { effects.values.forEach { $0.stop() } }
        updateMusic()
    }

    /// 按需创建音效播放器，同种音效再次触发时从头播放。
    func play(_ cue: AudioCue) {
        guard soundEnabled, appIsActive else { return }
        configureSession()
        if effects[cue] == nil {
            effects[cue] = try? AVAudioPlayer(data: InkSynthesis.effect(cue))
        }
        guard let player = effects[cue] else { return }
        player.currentTime = 0
        player.play()
    }

    private func updateMusic() {
        guard musicEnabled, appIsActive else {
            music?.pause()
            return
        }
        configureSession()
        if music == nil, let player = try? AVAudioPlayer(data: InkSynthesis.music()) {
            player.numberOfLoops = -1
            player.volume = 0.40
            music = player
        }
        if music?.isPlaying == false { music?.play() }
    }

    private func configureSession() {
        guard !sessionConfigured else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient)
            try session.setActive(true)
            sessionConfigured = true
        } catch {
            // 音频会话暂不可用时，保持游戏输入、计分与画面可用。
        }
    }
}

/// 生成短暂敲击、纸声和五声音阶乐句。
private enum InkSynthesis {
    private static let sampleRate = 16_000

    /// 用多种振荡器与噪声包络区分不同事件。
    static func effect(_ cue: AudioCue) -> Data {
        let duration: Double
        switch cue {
        case .launch, .land: duration = 0.22
        case .pot: duration = 0.34
        case .kite: duration = 0.31
        case .crack, .wood: duration = 0.24
        case .combo: duration = 0.40
        case .clear: duration = 0.83
        case .failed: duration = 0.69
        case .tap: duration = 0.12
        }

        return wave(duration: duration) { time, noise in
            let attack = min(1, time * 420)
            let endFade = min(1, (duration - time) * 40)
            return attack * endFade * signal(for: cue, time: time, noise: noise)
        }
    }

    /// 各事件对应的瞬时波形信号；单独成函数，避免闭包表达式过长导致类型检查超时。
    private static func signal(for cue: AudioCue, time: Double, noise: Double) -> Double {
        switch cue {
        case .launch:
            let pop = sin(2 * Double.pi * (300 * time - 360 * time * time))
            return (0.45 * pop + 0.18 * noise) * exp(-17 * time)
        case .pot:
            let ringing = sin(2 * Double.pi * 573 * time) + 0.45 * sin(2 * Double.pi * 941 * time)
            return 0.31 * ringing * exp(-14 * time) + 0.43 * noise * exp(-23 * time)
        case .kite:
            let flutter = pow(sin(2 * Double.pi * 15 * time), 2)
            return 0.51 * noise * (0.42 + flutter) * exp(-12 * time)
        case .crack:
            return (0.29 * noise + 0.21 * sin(2 * Double.pi * 704 * time)) * exp(-22 * time)
        case .wood:
            return (0.47 * sin(2 * Double.pi * 208 * time) + 0.24 * noise) * exp(-20 * time)
        case .land:
            return 0.43 * sin(2 * Double.pi * 116 * time) * exp(-25 * time)
        case .combo:
            return chime(659, time) + chime(880, time - 0.09)
        case .clear:
            return chime(392, time) + chime(440, time - 0.13)
                + chime(523, time - 0.27) + chime(784, time - 0.40)
        case .failed:
            return chime(392, time) + chime(329.63, time - 0.15) + chime(261.63, time - 0.31)
        case .tap:
            return 0.29 * sin(2 * Double.pi * 580 * time) * exp(-41 * time)
        }
    }

    /// 短曲首尾渐弱，可由 AVAudioPlayer 无外部资源循环播放。
    static func music() -> Data {
        let notes: [Double] = [329.63, 392, 440, 523.25, 440, 392, 293.66, 261.63,
                               293.66, 329.63, 392, 329.63, 293.66, 261.63, 196, 261.63]
        let beat = 0.62
        let duration = Double(notes.count) * beat + 0.45
        return wave(duration: duration) { time, _ in
            let current = min(notes.count - 1, Int(time / beat))
            let timeInNote = time - Double(current) * beat
            var melody = 0.55 * chime(notes[current], timeInNote)
            if current > 0 {
                melody += 0.36 * chime(notes[current - 1], timeInNote + beat)
            }
            let bass = 0.054 * sin(2 * .pi * 130.81 * time) + 0.031 * sin(2 * .pi * 196 * time)
            let fade = min(1, time * 2.5) * min(1, (duration - time) * 2.0)
            return (melody + bass) * fade
        }
    }

    private static func chime(_ frequency: Double, _ time: Double) -> Double {
        guard time >= 0 else { return 0 }
        let phase = 2 * Double.pi * frequency * time
        let overtones = sin(phase) + 0.25 * sin(phase * 2.01) + 0.12 * sin(phase * 3.04)
        return 0.27 * overtones * min(1, time * 100) * exp(-5.3 * time)
    }

    /// 输出单声道 16 位小端 WAV。
    private static func wave(duration: Double, sample: (Double, Double) -> Double) -> Data {
        let count = Int(duration * Double(sampleRate))
        let byteCount = count * MemoryLayout<Int16>.size
        var output = Data(capacity: 44 + byteCount)
        func tag(_ value: String) { output.append(contentsOf: value.utf8) }
        func integer<T: FixedWidthInteger>(_ value: T) {
            var littleEndian = value.littleEndian
            withUnsafeBytes(of: &littleEndian) { output.append(contentsOf: $0) }
        }
        tag("RIFF")
        integer(UInt32(byteCount + 36))
        tag("WAVE")
        tag("fmt ")
        integer(UInt32(16))
        integer(UInt16(1))
        integer(UInt16(1))
        integer(UInt32(sampleRate))
        integer(UInt32(sampleRate * 2))
        integer(UInt16(2))
        integer(UInt16(16))
        tag("data")
        integer(UInt32(byteCount))

        var seed: UInt32 = 0x73a8d157
        var previousNoise = 0.0
        for index in 0..<count {
            seed = 1_664_525 &* seed &+ 1_013_904_223
            let white = Double(seed >> 16) / 32_767.5 - 1
            let noise = (white - previousNoise) * 0.65
            previousNoise = white
            let value = sample(Double(index) / Double(sampleRate), noise)
            integer(Int16((max(-1, min(1, value)) * 32_767).rounded()))
        }
        return output
    }
}
