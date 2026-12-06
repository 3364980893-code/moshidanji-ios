import Foundation
import Observation

/// 一局的阶段：待发、瞄准、飞行、落定、结算。
enum GamePhase: Equatable {
    case ready, aim, flight, settle, result
}

/// 一次结算的结果快照，交给 ResultView 展示，也用于写入存档。
struct GameResult: Equatable {
    let didClear: Bool
    let levelNumber: Int
    let score: Int
    let levelScore: Int
    let bestCombo: Int
    let stars: Int
    let shotsUsed: Int
    let hits: Int
    let remainingTargets: Int
    let isFinal: Bool

    var hitRate: Double { shotsUsed == 0 ? 0 : Double(hits) / Double(shotsUsed) }

    var title: String {
        if !didClear { return "石子用尽" }
        if isFinal { return "五关皆清" }
        switch levelNumber {
        case 1: return "山溪已过"
        case 2: return "竹影已过"
        default: return "关卡完成"
        }
    }

    var message: String {
        if didClear { return "本关 \(levelScore) 分，累计 \(score) 分。" }
        return "还有 \(remainingTargets) 个目标，累计 \(score) 分。"
    }

    var actionTitle: String {
        if isFinal { return "返回选关" }
        return didClear ? "下一关" : "重新开始"
    }
}

/// 供音效和界面反馈使用的事件（视图层当前主要用 onAudio，事件保留给扩展）。
enum GameEvent {
    case launch(StoneKind)
    case hit(kind: TargetKind, award: Int)
    case land, bounce, combo(Int), brokeWood
    case stageClear(currentLevel: Int, score: Int, isFinal: Bool)
    case failed(currentLevel: Int, score: Int)
    case restarted
}

/// 命中处的一团墨迹粒子：位置、年龄、分值飘字和目标类型。
struct InkBurst: Identifiable {
    let seed: UInt64
    let position: CGPoint
    var age: TimeInterval = 0
    let award: Int
    let kind: TargetKind?
    let isWood: Bool

    var id: UInt64 { seed }
}

/// 单局状态与固定步长循环。视图只负责传入手势和实际经过的时间。
@MainActor @Observable final class GameModel {
    private static let defaultHint = "拖动左侧石子，朝目标反方向拉，松手发射。"

    private(set) var level: LevelConfig
    private(set) var phase: GamePhase = .ready
    private(set) var score: Int
    private(set) var remainingShots: Int
    private(set) var targets: [TargetState]
    private(set) var blockers: [WoodBlocker]
    private(set) var stone: CGPoint = GameRules.anchor
    private(set) var stoneKind: StoneKind = .regular
    private(set) var trajectory: TrajectoryPreview?
    private(set) var trail: [CGPoint] = []
    private(set) var bursts: [InkBurst] = []
    private(set) var result: GameResult?
    private(set) var sceneTime: TimeInterval = 0
    private(set) var combo = 0
    private(set) var bestCombo = 0
    private(set) var hint: String = GameModel.defaultHint

    @ObservationIgnored var onEvent: ((GameEvent) -> Void)?
    @ObservationIgnored var onAudio: ((AudioCue) -> Void)?

    @ObservationIgnored private var entryScore: Int
    @ObservationIgnored private var platforms: [StonePlatform]
    @ObservationIgnored private var projectile: ShotState?
    @ObservationIgnored private var debt: TimeInterval = 0
    @ObservationIgnored private var settleFor: TimeInterval = 0
    @ObservationIgnored private var effectiveShots = 0
    @ObservationIgnored private var burstSeed: UInt64 = 0
    @ObservationIgnored private var trailSample = 0
    @ObservationIgnored private var lastPreviewTime: TimeInterval = 0

    var remainingTargets: Int { targets.count }
    var availableStoneKinds: [StoneKind] { level.stoneKinds }
    var canAim: Bool { phase == .ready && remainingShots > 0 }
    var levelScore: Int { score - entryScore }

    init(startingLevel: Int = 1, startingScore: Int = 0) {
        let configuration = GameConfig.level(startingLevel)
        level = configuration
        score = startingScore
        entryScore = startingScore
        remainingShots = configuration.shots
        targets = configuration.targets.map(TargetState.init(spec:))
        blockers = configuration.blockers
        platforms = configuration.platforms
    }

    /// 装填指定关卡，可带入上一关的累计分。
    func startLevel(_ number: Int, carryingScore: Int = 0) {
        level = GameConfig.level(number)
        entryScore = carryingScore
        score = carryingScore
        remainingShots = level.shots
        targets = level.targets.map(TargetState.init(spec:))
        blockers = level.blockers
        platforms = level.platforms
        stone = GameRules.anchor
        stoneKind = .regular
        phase = .ready
        trail.removeAll()
        bursts.removeAll()
        trajectory = nil
        projectile = nil
        result = nil
        sceneTime = 0
        debt = 0
        settleFor = 0
        effectiveShots = 0
        combo = 0
        bestCombo = 0
        trailSample = 0
        lastPreviewTime = 0
        hint = Self.defaultHint
    }

    /// 重玩本关，累计分恢复到进入本关时的数值。
    func restart() {
        startLevel(level.number, carryingScore: entryScore)
        onEvent?(.restarted)
    }

    func retryLevel() { restart() }

    /// 结算面板上的“下一关”逻辑：通关进入下一关，失败则重开。
    func continueFromResult() {
        guard let result else { return }
        if result.didClear && !result.isFinal {
            startLevel(level.number + 1, carryingScore: score)
        } else if !result.didClear {
            restart()
        }
    }

    /// 切换当前石子类型，只在本关允许且处于待发状态时生效。
    func selectStone(_ kind: StoneKind) {
        guard canAim, availableStoneKinds.contains(kind) else { return }
        stoneKind = kind
    }

    /// 按下石子开始瞄准，触点必须落在弹弓判定圈内。
    @discardableResult func beginAim(at point: CGPoint) -> Bool {
        guard canAim, PhysicsEngine.distanceFromAnchor(point) <= GameRules.grabRadius else { return false }
        phase = .aim
        combo = 0
        hint = "沿虚线检查弹道。松开发射，拉回弹弓可取消。"
        updateAim(to: point)
        return true
    }

    /// 拖动中更新石子位置并重算预览。
    func updateAim(to point: CGPoint) {
        guard phase == .aim, point.x.isFinite, point.y.isFinite else { return }
        stone = PhysicsEngine.pullPoint(point)
        refreshPreview()
    }

    /// 拉回弹弓或切后台时取消本次发射，不消耗石子。
    func cancelAim() {
        guard phase == .aim else { return }
        stone = GameRules.anchor
        phase = .ready
        trajectory = nil
        hint = Self.defaultHint
    }

    /// 松手发射：拉伸足够才扣石子并进入飞行，否则视为取消。
    func releaseAim(at point: CGPoint) {
        guard phase == .aim else { return }
        guard point.x.isFinite, point.y.isFinite else {
            cancelAim()
            return
        }
        stone = PhysicsEngine.pullPoint(point)
        guard PhysicsEngine.distanceFromAnchor(stone) >= GameRules.minimumPull else {
            cancelAim()
            return
        }
        projectile = PhysicsEngine.launch(from: stone, kind: stoneKind)
        trajectory = nil
        trail.removeAll()
        trailSample = 0
        phase = .flight
        remainingShots -= 1
        hint = "石子飞行中。"
        onAudio?(.launch)
        onEvent?(.launch(stoneKind))
    }

    /// 由视图按真实时间调用，按 1/120 秒固定步长推进物理与动画。
    func advance(by elapsed: TimeInterval) {
        guard elapsed.isFinite, elapsed > 0, phase != .result else { return }
        // App 从后台切回后不会一次推进很长的时间。
        debt += min(elapsed, GameRules.maxFrameTime)
        while debt >= GameRules.step && phase != .result {
            debt -= GameRules.step
            sceneTime += GameRules.step
            fixedStep()
        }
        if phase == .aim && trajectory != nil && sceneTime - lastPreviewTime >= GameRules.movingAimRefresh
            && level.hasMovingTargets && targets.contains(where: { $0.spec.motion.isMoving }) {
            refreshPreview()
        }
    }

    /// 依据当前拉伸与石种重算落点预览。
    private func refreshPreview() {
        guard PhysicsEngine.distanceFromAnchor(stone) >= GameRules.minimumPull else {
            trajectory = nil
            return
        }
        lastPreviewTime = sceneTime
        trajectory = PhysicsEngine.preview(from: PhysicsEngine.launch(from: stone, kind: stoneKind), level: level,
                                           targets: targets, blockers: blockers, time: sceneTime)
    }

    /// 每个固定步长执行一次：移动目标、老化墨迹、推进飞行或落定。
    private func fixedStep() {
        for index in targets.indices where targets[index].spec.motion.isMoving {
            let spec = targets[index].spec
            let next = spec.motion.position(around: spec.origin, at: sceneTime)
            if next != targets[index].position { targets[index].position = next }
        }
        for index in bursts.indices { bursts[index].age += GameRules.step }
        if (bursts.first?.age ?? 0) >= GameRules.inkLifetime {
            bursts.removeAll { $0.age >= GameRules.inkLifetime }
        }

        switch phase {
        case .flight:
            advanceFlight()
        case .settle:
            settleFor -= GameRules.step
            if settleFor <= 0 {
                if targets.isEmpty || remainingShots == 0 { showResult() }
                else {
                    phase = .ready
                    stone = GameRules.anchor
                }
            }
        case .ready, .aim, .result:
            break
        }
    }

    /// 飞行阶段：推进一步物理、更新拖尾，结束后进入落定。
    private func advanceFlight() {
        guard var shot = projectile else { return }
        let impact = PhysicsEngine.step(&shot, level: level, targets: &targets, blockers: &blockers,
                                        platforms: platforms, time: sceneTime)
        stone = shot.position
        if let impact { handle(impact, shot: shot) }
        if shot.isFinished {
            projectile = nil
            trail.removeAll()
            phase = .settle
            let didHit = !shot.touchedTargets.isEmpty
            if didHit { effectiveShots += 1 }
            else if !shot.brokeWood { hint = "这次没有命中。" }
            if level.isClassic {
                settleFor = didHit ? GameRules.classicHitRest : GameRules.classicMissRest
            } else {
                let latestHit = bursts.last(where: { $0.kind != nil })
                settleFor = max(GameRules.enhancedRest, latestHit.map { GameRules.inkLifetime - $0.age } ?? 0)
            }
        } else {
            projectile = shot
            trailSample += 1
            if trailSample.isMultiple(of: GameRules.trailSampleSpacing) {
                trail.append(stone)
                if trail.count > GameRules.trailPointLimit { trail.removeFirst() }
            }
        }
    }

    /// 统一处理一次碰撞：计分、连击、音效、墨迹与提示文字。
    private func handle(_ impact: PhysicsImpact, shot: ShotState) {
        let contact = impact.collision
        let kind = impact.targetKind
        if let kind {
            if impact.award == 0 {
                hint = "双纹陶罐出现裂纹，再击中一次可击碎。"
                onAudio?(.crack)
            } else {
                score += impact.award
                combo = shot.combo
                bestCombo = max(bestCombo, combo)
                onAudio?(kind == .kite ? .kite : .pot)
                if combo > 1 {
                    hint = "连击 ×\(combo)，\(kind.title)加 \(impact.award) 分。"
                    onAudio?(.combo)
                    onEvent?(.combo(combo))
                } else {
                    hint = "击中\(kind.title)，加 \(impact.award) 分。"
                }
            }
            onEvent?(.hit(kind: kind, award: impact.award))
        } else if impact.didBreakWood {
            hint = "重墨石击碎木挡板。"
            onAudio?(.wood)
            onEvent?(.brokeWood)
        } else if impact.didBounce {
            onAudio?(contact.kind == .ground || contact.kind == .platform ? .land : .wood)
            onEvent?(.bounce)
        } else if contact.kind != .bounds {
            onAudio?(.land)
            onEvent?(.land)
        }

        guard contact.kind != .bounds else { return }
        burstSeed &+= 1
        bursts.append(InkBurst(seed: burstSeed, position: impact.targetPosition ?? contact.position,
                               award: impact.award, kind: kind, isWood: impact.didBreakWood))
    }

    /// 生成结算快照：胜负、星级、连击、命中率，并触发通关或失败音效。
    private func showResult() {
        let didClear = targets.isEmpty
        let shotsUsed = level.shots - remainingShots
        let hitRate = shotsUsed == 0 ? 0 : Double(effectiveShots) / Double(shotsUsed)
        let stars = GameRules.stars(clear: didClear, unused: remainingShots, hitRate: hitRate)
        let isFinal = didClear && level.number == GameConfig.levels.count
        result = GameResult(didClear: didClear, levelNumber: level.number, score: score, levelScore: levelScore,
                            bestCombo: bestCombo, stars: stars, shotsUsed: shotsUsed, hits: effectiveShots,
                            remainingTargets: remainingTargets, isFinal: isFinal)
        phase = .result
        if didClear {
            onAudio?(.clear)
            onEvent?(.stageClear(currentLevel: level.number, score: score, isFinal: isFinal))
        } else {
            onAudio?(.failed)
            onEvent?(.failed(currentLevel: level.number, score: score))
        }
    }
}
