import Foundation

/// 全局规则与物理常量，包含前两关沿用的原版参数及后三关的扩展参数。
enum GameRules {
    /// 逻辑画布尺寸，所有关卡坐标都在 1200 × 550 的坐标系内。
    static let size = CGSize(width: 1_200, height: 550)
    /// 弹弓锚点（石子静止位置），与网页版一致。
    static let anchor = CGPoint(x: 183, y: 380)
    /// 地面高度，用于落点与碰撞判定。
    static let ground: CGFloat = 475
    /// 普通墨石半径。
    static let stoneRadius: CGFloat = 13
    /// 小于该拉伸距离视为取消发射。
    static let minimumPull: CGFloat = 12
    /// 最大拖拽距离，决定初速度上限。
    static let maximumPull: CGFloat = 115
    /// 按下石子时的判定半径。
    static let grabRadius: CGFloat = 35
    /// 拉伸矢量到初速度的换算系数。
    static let launchGain: CGFloat = 8.5
    /// 物理固定步长，与预览共用。
    static let step: TimeInterval = 1 / 120
    /// 单帧最多推进的时间，避免切后台后跳帧。
    static let maxFrameTime: TimeInterval = 0.06
    /// 单次飞行最多模拟步数。
    static let maxFlightSteps = 600
    /// 前两关预览只算 360 步，保持与网页版一致。
    static let classicPreviewSteps = 360
    /// 预览墨点间隔步数。
    static let previewDotSpacing = 9
    /// 移动目标在场时，瞄准线的刷新间隔。
    static let movingAimRefresh: TimeInterval = 4 * step

    /// 石子命中目标后保留的速度比例。
    static let targetSpeedRetention: CGFloat = 0.9
    /// 重石击碎木牌后保留的速度比例。
    static let woodBreakSpeedRetention: CGFloat = 0.78
    /// 单次飞行最多反弹次数。
    static let maxBounces = 2
    /// 低于该接近速度不再反弹，直接停住。
    static let minimumBounceSpeed: CGFloat = 70
    /// 反弹时把石子推出表面的距离。
    static let surfaceSeparation: CGFloat = 0.1
    /// 撞墙后的速度保留。
    static let wallBounceRetention: CGFloat = 0.62
    /// 落地后的速度保留。
    static let floorBounceRetention: CGFloat = 0.46
    /// 地面滑行摩擦。
    static let floorSlideRetention: CGFloat = 0.83
    /// 墙面滑行摩擦。
    static let wallSlideRetention: CGFloat = 0.85
    /// 石台半宽。
    static let platformHalfWidth: CGFloat = 53
    /// 石台判定额外容差（相对石子半径）。
    static let platformRadiusAllowance: CGFloat = 0.5

    /// 飞行拖尾采样间隔步数。
    static let trailSampleSpacing = 3
    /// 拖尾最多保留的点数。
    static let trailPointLimit = 13
    /// 墨迹粒子存活时间。
    static let inkLifetime: TimeInterval = 0.86
    /// 前两关命中后的停顿。
    static let classicHitRest: TimeInterval = 0.87
    /// 前两关未命中后的停顿。
    static let classicMissRest: TimeInterval = 0.33
    /// 扩展关卡的最短停顿。
    static let enhancedRest: TimeInterval = 0.24

    /// 三星要求的命中率。
    static let starHitRate = 0.75
    /// 两星要求的最少剩余石子。
    static let twoStarUnused = 1
    /// 三星要求的最少剩余石子。
    static let threeStarUnused = 2

    /// 连击计分：同一颗石子的第 n 个目标按 n 倍基础分计算。
    static func impactPoints(base: Int, chain: Int) -> Int { base * chain }

    /// 结算星级：未通关 0 星；通关后按剩余石子与命中率给 1~3 星。
    static func stars(clear: Bool, unused: Int, hitRate: Double) -> Int {
        if !clear { return 0 }
        let accurate = hitRate >= starHitRate
        if unused >= threeStarUnused && accurate { return 3 }
        if unused >= twoStarUnused || accurate { return 2 }
        return 1
    }
}

/// 石子类型。半径与重力决定弹道手感，重石还能击碎木牌。
enum StoneKind: String, CaseIterable, Identifiable {
    case regular, heavy, light

    var id: Self { self }

    /// 界面显示名称。
    var title: String {
        switch self {
        case .regular: "普通墨石"
        case .heavy: "重墨石"
        case .light: "轻墨石"
        }
    }

    /// 切换栏里的一句话说明。
    var details: String {
        switch self {
        case .regular: "兼顾距离和下坠速度"
        case .heavy: "下坠快，能击碎木挡板"
        case .light: "下坠慢，适合追击高处纸鸢"
        }
    }

    /// 碰撞半径：重石更大，轻石更小。
    var radius: CGFloat {
        switch self {
        case .regular: GameRules.stoneRadius
        case .heavy: 16
        case .light: 10
        }
    }

    /// 重力加速度：重石下坠最快，轻石最慢。
    var gravity: CGFloat {
        switch self {
        case .regular: 592
        case .heavy: 760
        case .light: 430
        }
    }
}

/// 可计分的目标类型。分值、耐久都集中在枚举里，方便调整。
enum TargetKind: String {
    case pot, kite, markedPot

    /// 结算提示里使用的名称。
    var title: String {
        switch self {
        case .pot: "陶罐"
        case .kite: "纸鸢"
        case .markedPot: "双纹陶罐"
        }
    }

    /// 基础分值；连击时按倍数放大。
    var points: Int {
        switch self {
        case .pot: 100
        case .kite: 150
        case .markedPot: 200
        }
    }

    /// 需要命中的次数：双纹陶罐要两次。
    var totalHits: Int { self == .markedPot ? 2 : 1 }
}

/// 目标运动方式。摆幅是移动范围，周期是摆动速度，相位用来错开同类目标。
enum TargetMotion {
    case still
    case horizontal(amplitude: CGFloat, period: TimeInterval, phase: CGFloat)
    case vertical(amplitude: CGFloat, period: TimeInterval, phase: CGFloat)

    /// 是否为本关的移动目标。
    var isMoving: Bool {
        if case .still = self { return false }
        return true
    }

    /// 按场景时间计算目标当前位置，飞行与绘制共用。
    func position(around origin: CGPoint, at time: TimeInterval) -> CGPoint {
        switch self {
        case .still:
            return origin
        case let .horizontal(amplitude, period, phase):
            return CGPoint(x: origin.x + amplitude * sin(CGFloat(Double.pi * 2 * time / period) + phase), y: origin.y)
        case let .vertical(amplitude, period, phase):
            return CGPoint(x: origin.x, y: origin.y + amplitude * sin(CGFloat(Double.pi * 2 * time / period) + phase))
        }
    }
}

/// 关卡配置里的一个目标，描述初始位置、椭圆碰撞尺寸和运动方式。
struct TargetSpec: Identifiable {
    let id: Int
    let kind: TargetKind
    let origin: CGPoint
    let radiusX: CGFloat
    let radiusY: CGFloat
    let motion: TargetMotion

    init(_ id: Int, _ kind: TargetKind, x: CGFloat, y: CGFloat, rx: CGFloat, ry: CGFloat,
         motion: TargetMotion = .still) {
        self.id = id
        self.kind = kind
        origin = CGPoint(x: x, y: y)
        radiusX = rx
        radiusY = ry
        self.motion = motion
    }
}

/// 运行时目标状态：当前位置与剩余耐久。
struct TargetState: Identifiable {
    let spec: TargetSpec
    var position: CGPoint
    var hitsRemaining: Int

    init(spec: TargetSpec) {
        self.spec = spec
        position = spec.motion.position(around: spec.origin, at: 0)
        hitsRemaining = spec.kind.totalHits
    }

    var id: Int { spec.id }
    var kind: TargetKind { spec.kind }
    var radiusX: CGFloat { spec.radiusX }
    var radiusY: CGFloat { spec.radiusY }
    var totalHits: Int { kind.totalHits }
    /// 双纹陶罐被命中一次后显示裂纹。
    var isCracked: Bool { hitsRemaining < totalHits }
}

/// 目标脚下的石台。陶罐落在石台上，石子可以落在台面并反弹。
struct StonePlatform {
    let x: CGFloat
    let y: CGFloat
    var halfWidth: CGFloat = GameRules.platformHalfWidth
}

/// 木牌障碍：矩形碰撞，普通石和轻石会反弹，重石可以击碎。
struct WoodBlocker: Identifiable {
    let id: Int
    let rect: CGRect

    init(_ id: Int, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        self.id = id
        rect = CGRect(x: x, y: y, width: width, height: height)
    }
}

/// 一个关卡的完整数据：背景、石子数、风力、可用石种、目标与障碍。
struct LevelConfig: Identifiable {
    let number: Int
    let name: String
    let sceneAsset: String
    let shots: Int
    let wind: CGFloat
    let stoneKinds: [StoneKind]
    let targets: [TargetSpec]
    var blockers: [WoodBlocker] = []

    var id: Int { number }
    /// 前两关沿用网页版规则：命中即结束、不反弹、不加风。
    var isClassic: Bool { number <= 2 }
    var hasMovingTargets: Bool { targets.contains { $0.motion.isMoving } }

    /// 由目标位置生成石台：陶罐、双纹陶罐落地，纸鸢悬空。
    var platforms: [StonePlatform] {
        targets.filter { $0.kind != .kite }.map {
            StonePlatform(x: $0.origin.x, y: $0.origin.y + $0.radiusY)
        }
    }
}

/// 五关配置表。改关卡、换背景、调风力或石子数只需要改这个数组。
enum GameConfig {
    /// 关卡顺序即解锁顺序，第一关保持网页版原样。
    static let levels: [LevelConfig] = [
        LevelConfig(number: 1, name: "山溪初试", sceneAsset: "landscape", shots: 6, wind: 0,
                    stoneKinds: [.regular], targets: [
            TargetSpec(1, .pot, x: 699, y: 425, rx: 24, ry: 31),
            TargetSpec(2, .kite, x: 841, y: 249, rx: 30, ry: 26),
            TargetSpec(3, .pot, x: 994, y: 407, rx: 25, ry: 32)
        ]),
        LevelConfig(number: 2, name: "竹影逐风", sceneAsset: "bamboo", shots: 7, wind: 0,
                    stoneKinds: [.regular], targets: [
            TargetSpec(1, .kite, x: 567, y: 236, rx: 31, ry: 27),
            TargetSpec(2, .pot, x: 734, y: 412, rx: 24, ry: 31),
            TargetSpec(3, .kite, x: 841, y: 171, rx: 32, ry: 27),
            TargetSpec(4, .kite, x: 1_010, y: 266, rx: 31, ry: 28),
            TargetSpec(5, .pot, x: 1_050, y: 431, rx: 25, ry: 32)
        ]),
        // 第三关：移动纸鸢与微风，测试轻石。
        LevelConfig(number: 3, name: "流岚追鸢", sceneAsset: "landscape", shots: 7, wind: 80,
                    stoneKinds: [.regular, .light], targets: [
            TargetSpec(1, .kite, x: 547, y: 234, rx: 31, ry: 27,
                       motion: .vertical(amplitude: 18, period: 4.8, phase: 0)),
            TargetSpec(2, .kite, x: 787, y: 181, rx: 31, ry: 27,
                       motion: .horizontal(amplitude: 31, period: 5.4, phase: 0.8)),
            TargetSpec(3, .pot, x: 760, y: 421, rx: 25, ry: 31),
            TargetSpec(4, .kite, x: 1_005, y: 253, rx: 32, ry: 28,
                       motion: .vertical(amplitude: 18, period: 4.2, phase: 1.4))
        ]),
        // 第四关：木牌遮挡与逆风，重石破障。
        LevelConfig(number: 4, name: "竹关破阵", sceneAsset: "bamboo", shots: 7, wind: -90,
                    stoneKinds: [.regular, .heavy, .light], targets: [
            TargetSpec(1, .pot, x: 666, y: 425, rx: 24, ry: 31),
            TargetSpec(2, .pot, x: 820, y: 397, rx: 25, ry: 32),
            TargetSpec(3, .kite, x: 800, y: 196, rx: 31, ry: 27),
            TargetSpec(4, .markedPot, x: 1_029, y: 421, rx: 30, ry: 33)
        ], blockers: [
            WoodBlocker(1, x: 521, y: 311, width: 19, height: 102),
            WoodBlocker(2, x: 923, y: 353, width: 20, height: 93)
        ]),
        // 第五关：混合机关，石子偏少，需要连击与破障配合。
        LevelConfig(number: 5, name: "墨谷终卷", sceneAsset: "landscape", shots: 7, wind: 110,
                    stoneKinds: [.regular, .heavy, .light], targets: [
            TargetSpec(1, .kite, x: 617, y: 211, rx: 32, ry: 27,
                       motion: .horizontal(amplitude: 26, period: 5.6, phase: 0.6)),
            TargetSpec(2, .kite, x: 835, y: 208, rx: 32, ry: 29,
                       motion: .vertical(amplitude: 19, period: 4.8, phase: 0.4)),
            TargetSpec(3, .pot, x: 658, y: 419, rx: 25, ry: 31),
            TargetSpec(4, .pot, x: 820, y: 416, rx: 25, ry: 32),
            TargetSpec(5, .markedPot, x: 1_054, y: 407, rx: 30, ry: 33)
        ], blockers: [
            WoodBlocker(1, x: 496, y: 321, width: 21, height: 85),
            WoodBlocker(2, x: 946, y: 313, width: 19, height: 90)
        ])
    ]

    /// 按关卡号取配置，越界时夹到有效范围。
    static func level(_ number: Int) -> LevelConfig {
        levels[min(max(number, 1), levels.count) - 1]
    }
}
