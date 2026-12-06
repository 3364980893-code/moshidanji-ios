import Foundation

/// 一次碰撞的对方是谁：目标、木牌、石台、地面或画布边界。
enum CollisionKind: Equatable {
    case target(Int), blocker(Int), platform, ground, bounds
}

/// 碰撞结果：接触类型、接触点、表面法线与本步内的接触比例。
struct Collision {
    let kind: CollisionKind
    let position: CGPoint
    let normal: CGPoint
    let fraction: CGFloat

    /// 命中的目标编号，非目标时为空。
    var targetID: Int? {
        if case let .target(id) = kind { return id }
        return nil
    }
}

/// 一颗飞行中的石子：位置、速度、弹跳次数、连击与已碰过的目标。
struct ShotState {
    let kind: StoneKind
    var position: CGPoint
    var velocity: CGPoint
    var steps = 0
    var isFinished = false
    var bounces = 0
    var combo = 0
    var touchedTargets: Set<Int> = []
    var brokeWood = false
}

/// 一个物理步产生的反馈，交给 GameModel 计分、播放音效和生成墨迹。
struct PhysicsImpact {
    let collision: Collision
    let targetKind: TargetKind?
    let targetPosition: CGPoint?
    let award: Int
    let didBreakWood: Bool
    let didBounce: Bool
}

/// 瞄准预览：墨点、首个接触点，以及沿途所有碰撞（用于显示预计命中目标）。
struct TrajectoryPreview {
    let dots: [CGPoint]
    let contact: Collision?
    let impacts: [PhysicsImpact]
}

/// 弹道与碰撞计算，逐条对应网页版 physics.js：同一套参数同时服务于预览与飞行。
enum PhysicsEngine {
    /// 把触点按最大拖拽距离收拢，得到石子实际停留的位置。
    static func pullPoint(_ point: CGPoint) -> CGPoint {
        let offset = CGPoint(x: point.x - GameRules.anchor.x, y: point.y - GameRules.anchor.y)
        let distance = hypot(offset.x, offset.y)
        let scale = distance > GameRules.maximumPull ? GameRules.maximumPull / distance : 1
        return CGPoint(x: GameRules.anchor.x + offset.x * scale, y: GameRules.anchor.y + offset.y * scale)
    }

    /// 触点到弹弓锚点的距离，用于判定是否抓中石子、是否拉回取消。
    static func distanceFromAnchor(_ point: CGPoint) -> CGFloat {
        hypot(point.x - GameRules.anchor.x, point.y - GameRules.anchor.y)
    }

    /// 按拉伸矢量换算初速度：方向与拉伸相反，大小成正比。
    static func launch(from point: CGPoint, kind: StoneKind) -> ShotState {
        ShotState(kind: kind, position: point, velocity: CGPoint(
            x: (GameRules.anchor.x - point.x) * GameRules.launchGain,
            y: (GameRules.anchor.y - point.y) * GameRules.launchGain
        ))
    }

    /// 瞄准点和实际飞行共用逐步碰撞计算，移动目标也按到达时间预测。
    static func preview(from shot: ShotState, level: LevelConfig, targets: [TargetState],
                        blockers: [WoodBlocker], time: TimeInterval) -> TrajectoryPreview {
        var simulated = shot
        var simulatedTargets = targets
        var simulatedBlockers = blockers
        var dots: [CGPoint] = []
        var impacts: [PhysicsImpact] = []
        let platforms = level.platforms

        let limit = level.isClassic ? GameRules.classicPreviewSteps : GameRules.maxFlightSteps
        for frame in 1...limit {
            let nextTime = time + Double(frame) * GameRules.step
            if let impact = step(&simulated, level: level, targets: &simulatedTargets,
                                 blockers: &simulatedBlockers, platforms: platforms, time: nextTime) {
                impacts.append(impact)
            }
            if simulated.isFinished { break }
            if frame.isMultiple(of: GameRules.previewDotSpacing) { dots.append(simulated.position) }
        }
        return TrajectoryPreview(dots: dots, contact: impacts.first?.collision, impacts: impacts)
    }

    /// 在 1/120 秒小步内求最先接触的物体，避免高速石子穿过目标。
    static func step(_ shot: inout ShotState, level: LevelConfig, targets: inout [TargetState],
                     blockers: inout [WoodBlocker], platforms: [StonePlatform],
                     time: TimeInterval) -> PhysicsImpact? {
        guard !shot.isFinished else { return nil }
        let dt = CGFloat(GameRules.step)
        let from = shot.position
        let velocity = shot.velocity
        let acceleration = CGPoint(x: level.wind, y: shot.kind.gravity)
        let to = CGPoint(x: from.x + velocity.x * dt + acceleration.x * dt * dt / 2,
                         y: from.y + velocity.y * dt + acceleration.y * dt * dt / 2)
        shot.steps += 1
        guard let hit = collision(from: from, to: to, radius: shot.kind.radius, targets: targets,
                                  blockers: blockers, platforms: platforms, time: time,
                                  ignoredTargets: shot.touchedTargets) else {
            shot.position = to
            shot.velocity = CGPoint(x: velocity.x + acceleration.x * dt, y: velocity.y + acceleration.y * dt)
            if shot.steps >= GameRules.maxFlightSteps { shot.isFinished = true }
            return nil
        }

        shot.position = hit.position
        shot.velocity = CGPoint(x: velocity.x + acceleration.x * dt * hit.fraction,
                                y: velocity.y + acceleration.y * dt * hit.fraction)
        var targetKind: TargetKind?
        var targetPosition: CGPoint?
        var award = 0
        var didBreakWood = false
        var didBounce = false

        switch hit.kind {
        case let .target(id):
            if let index = targets.firstIndex(where: { $0.id == id }) {
                let target = targets[index]
                let impactTime = time - GameRules.step * (1 - Double(hit.fraction))
                targetKind = target.kind
                targetPosition = target.spec.motion.position(around: target.spec.origin, at: impactTime)
                shot.touchedTargets.insert(id)
                targets[index].hitsRemaining -= 1
                if targets[index].hitsRemaining == 0 {
                    shot.combo += 1
                    award = GameRules.impactPoints(base: target.kind.points, chain: shot.combo)
                    targets.remove(at: index)
                }
            }
            if level.isClassic || targets.isEmpty { shot.isFinished = true }
            else { scaleVelocity(&shot, by: GameRules.targetSpeedRetention) }

        case let .blocker(id):
            if shot.kind == .heavy {
                blockers.removeAll { $0.id == id }
                scaleVelocity(&shot, by: GameRules.woodBreakSpeedRetention)
                didBreakWood = true
                shot.brokeWood = true
            } else {
                didBounce = bounce(&shot, against: hit.normal)
            }

        case .ground, .platform:
            if level.isClassic { shot.isFinished = true }
            else { didBounce = bounce(&shot, against: hit.normal) }

        case .bounds:
            shot.isFinished = true
        }

        if shot.steps >= GameRules.maxFlightSteps { shot.isFinished = true }
        return PhysicsImpact(collision: hit, targetKind: targetKind, targetPosition: targetPosition,
                             award: award, didBreakWood: didBreakWood, didBounce: didBounce)
    }

    /// 命中或落地后的速度缩放。
    private static func scaleVelocity(_ shot: inout ShotState, by scale: CGFloat) {
        shot.velocity = CGPoint(x: shot.velocity.x * scale, y: shot.velocity.y * scale)
    }

    /// 按表面法线反弹；速度太慢或次数用尽时直接停下。
    private static func bounce(_ shot: inout ShotState, against normal: CGPoint) -> Bool {
        let approach = shot.velocity.x * normal.x + shot.velocity.y * normal.y
        guard shot.bounces < GameRules.maxBounces, approach < -GameRules.minimumBounceSpeed else {
            shot.isFinished = true
            return false
        }
        shot.bounces += 1
        shot.position.x += normal.x * GameRules.surfaceSeparation
        shot.position.y += normal.y * GameRules.surfaceSeparation
        let restitution = normal.y == 0 ? GameRules.wallBounceRetention : GameRules.floorBounceRetention
        shot.velocity = CGPoint(
            x: (shot.velocity.x - (1 + restitution) * approach * normal.x)
                * (normal.x == 0 ? GameRules.floorSlideRetention : 1),
            y: (shot.velocity.y - (1 + restitution) * approach * normal.y)
                * (normal.y == 0 ? GameRules.wallSlideRetention : 1)
        )
        return true
    }

    /// 求本步内最先接触的对象。石子半径并入判定，避免高速穿过目标。
    private static func collision(from: CGPoint, to: CGPoint, radius: CGFloat, targets: [TargetState],
                                  blockers: [WoodBlocker], platforms: [StonePlatform], time: TimeInterval,
                                  ignoredTargets: Set<Int>) -> Collision? {
        let delta = CGPoint(x: to.x - from.x, y: to.y - from.y)
        var nearest: Collision?

        func consider(_ fraction: CGFloat?, kind: CollisionKind, normal: CGPoint = .zero) {
            guard let fraction, fraction >= 0, fraction <= 1,
                  fraction < (nearest?.fraction ?? .infinity) else { return }
            nearest = Collision(kind: kind,
                                position: CGPoint(x: from.x + delta.x * fraction, y: from.y + delta.y * fraction),
                                normal: normal, fraction: fraction)
        }

        let upward = CGPoint(x: 0, y: -1)
        if delta.y > 0 {
            consider((GameRules.ground - radius - from.y) / delta.y, kind: .ground, normal: upward)
            for platform in platforms {
                let fraction = (platform.y - radius - from.y) / delta.y
                if abs(from.x + delta.x * fraction - platform.x) <= platform.halfWidth + radius * GameRules.platformRadiusAllowance {
                    consider(fraction, kind: .platform, normal: upward)
                }
            }
        }

        for blocker in blockers {
            let extent = blocker.rect.insetBy(dx: -radius, dy: -radius)
            if let (fraction, normal) = rectangleEntry(from: from, delta: delta, rect: extent) {
                consider(fraction, kind: .blocker(blocker.id), normal: normal)
            }
        }

        for target in targets where !ignoredTargets.contains(target.id) {
            let motion = target.spec.motion
            let start = motion.position(around: target.spec.origin, at: time - GameRules.step)
            let end = motion.position(around: target.spec.origin, at: time)
            let relativeStart = CGPoint(x: from.x - start.x, y: from.y - start.y)
            let relativeEnd = CGPoint(x: to.x - end.x, y: to.y - end.y)
            consider(ellipseEntry(from: relativeStart, to: relativeEnd, rx: target.radiusX + radius,
                                  ry: target.radiusY + radius), kind: .target(target.id))
        }

        if to.x < -radius || to.x > GameRules.size.width + radius || to.y > GameRules.size.height + radius {
            consider(1, kind: .bounds)
        }
        return nearest
    }

    /// 线段进入椭圆的时刻：把椭圆缩放成单位圆后解一元二次方程。
    private static func ellipseEntry(from: CGPoint, to: CGPoint, rx: CGFloat, ry: CGFloat) -> CGFloat? {
        let x = from.x / rx
        let y = from.y / ry
        let dx = (to.x - from.x) / rx
        let dy = (to.y - from.y) / ry
        let c = x * x + y * y - 1
        if c <= 0 { return 0 }
        let a = dx * dx + dy * dy
        let b = 2 * (x * dx + y * dy)
        let discriminant = b * b - 4 * a * c
        guard a > 0, discriminant >= 0 else { return nil }
        return (-b - sqrt(discriminant)) / (2 * a)
    }

    /// 线段进入矩形的时刻与进入面的法线，用于木牌碰撞。
    private static func rectangleEntry(from: CGPoint, delta: CGPoint, rect: CGRect) -> (CGFloat, CGPoint)? {
        func slab(_ origin: CGFloat, _ movement: CGFloat, _ low: CGFloat, _ high: CGFloat)
            -> (near: CGFloat, far: CGFloat)? {
            if movement == 0 { return (low...high).contains(origin) ? (-.infinity, .infinity) : nil }
            let first = (low - origin) / movement
            let last = (high - origin) / movement
            return (min(first, last), max(first, last))
        }

        guard let x = slab(from.x, delta.x, rect.minX, rect.maxX),
              let y = slab(from.y, delta.y, rect.minY, rect.maxY) else { return nil }
        let enter = max(x.near, y.near)
        let exit = min(x.far, y.far)
        guard enter >= 0, enter <= 1, enter <= exit else { return nil }
        let normal = x.near > y.near ? CGPoint(x: delta.x > 0 ? -1 : 1, y: 0)
                                    : CGPoint(x: 0, y: delta.y > 0 ? -1 : 1)
        return (enter, normal)
    }
}
