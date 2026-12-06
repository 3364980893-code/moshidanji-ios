import Foundation
import Observation

/// 单关的最佳成绩。星数与最高分各自取历史最大值，可以来自两次不同的游玩。
struct LevelRecord: Codable, Equatable {
    let bestStars: Int
    let bestScore: Int

    /// 有过通关记录（至少一星）即为已解锁来源。
    var isCleared: Bool { bestStars > 0 }
}

/// 本机存档与音频偏好。数据写入 UserDefaults，重启应用后自动恢复。
@MainActor
@Observable
final class ProgressStore {
    static let levelCount = GameConfig.levels.count

    private enum Key {
        static let records = "moshi.level-records.v1"
        static let sound = "moshi.sound-effects"
        static let music = "moshi.background-music"
    }

    private let defaults: UserDefaults
    private var records: [Int: LevelRecord]

    /// 音效开关。只能通过 setSoundEnabled(_:) 修改，保证同时写入本机。
    private(set) var soundEnabled: Bool

    /// 背景音乐开关。只能通过 setMusicEnabled(_:) 修改，保证同时写入本机。
    private(set) var musicEnabled: Bool

    /// 读取本机存档；没有记录时按首次游玩处理（音效开、音乐关）。
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.data(forKey: Key.records)
        records = saved.flatMap { try? JSONDecoder().decode([Int: LevelRecord].self, from: $0) } ?? [:]
        soundEnabled = defaults.object(forKey: Key.sound) == nil || defaults.bool(forKey: Key.sound)
        musicEnabled = defaults.bool(forKey: Key.music)
    }

    /// 切换音效并立即保存偏好。
    func setSoundEnabled(_ enabled: Bool) {
        guard enabled != soundEnabled else { return }
        soundEnabled = enabled
        defaults.set(enabled, forKey: Key.sound)
    }

    /// 切换背景音乐并立即保存偏好。
    func setMusicEnabled(_ enabled: Bool) {
        guard enabled != musicEnabled else { return }
        musicEnabled = enabled
        defaults.set(enabled, forKey: Key.music)
    }

    /// 读取某关记录，没有纪录时返回零星零分。
    func record(for level: Int) -> LevelRecord {
        records[level] ?? LevelRecord(bestStars: 0, bestScore: 0)
    }

    /// 第一关始终可玩，其余关卡在上一关通关后解锁。
    func isUnlocked(_ level: Int) -> Bool {
        guard (1...Self.levelCount).contains(level) else { return false }
        return level == 1 || record(for: level - 1).isCleared
    }

    /// 合并一次通关成绩并写入本机；重复提交同一次结算不会叠加纪录。
    func recordCompletion(level: Int, score: Int, stars: Int) {
        guard isUnlocked(level), (1...3).contains(stars), score >= 0 else { return }
        let previous = record(for: level)
        let best = LevelRecord(bestStars: max(previous.bestStars, stars),
                               bestScore: max(previous.bestScore, score))
        guard best != previous else { return }
        records[level] = best
        if let data = try? JSONEncoder().encode(records) {
            defaults.set(data, forKey: Key.records)
        }
    }
}
