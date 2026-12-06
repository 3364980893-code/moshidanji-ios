import SwiftUI

/// 用 SwiftUI Canvas 绘制背景、地形、石台、木牌、目标、弹弓、轨迹与墨迹粒子。
struct GameRenderView: View {
    let model: GameModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @MainActor var body: some View {
        let frame = RenderFrame(model: model)
        let reduced = reduceMotion
        Canvas(opaque: true) { context, size in
            let world = GameRules.size
            guard size.width > 0, size.height > 0 else { return }
            var scene = context
            scene.scaleBy(x: size.width / world.width, y: size.height / world.height)
            let bounds = CGRect(origin: .zero, size: world)
            scene.fill(Path(bounds), with: .color(color(0xF4EFDE)))
            drawBackground(scene, asset: frame.level.sceneAsset, bounds: bounds)
            if let tint = sceneTint(frame.level.number) {
                scene.fill(Path(bounds), with: .color(tint))
            }

            var layer = scene
            layer.clip(to: Path(bounds))
            // 命中后的轻震只影响绘制，保留输入和物理坐标。
            if !reduced, let burst = frame.bursts.last, burst.kind != nil || burst.isWood, burst.age < 0.14 {
                let decay = CGFloat(1 - burst.age / 0.14)
                layer.translateBy(x: CGFloat(sin(burst.age * 145)) * 3 * decay, y: -decay)
            }

            drawTerrain(layer, level: frame.level, blockers: frame.blockers)
            drawTrail(layer, frame: frame, reduced: reduced)
            drawTargets(layer, frame: frame, reduced: reduced)
            if let preview = frame.trajectory { drawPreview(layer, preview: preview) }
            drawSlingshot(layer, stone: frame.stone, phase: frame.phase)
            if frame.phase == .ready { drawReady(layer, frame: frame, reduced: reduced) }
            if frame.phase == .ready || frame.phase == .aim || frame.phase == .flight {
                drawStone(layer, frame: frame, reduced: reduced)
            }
            for burst in frame.bursts { drawBurst(layer, burst: burst, reduced: reduced) }
        }
    }
}

/// 一帧绘制所需的只读快照。在 body 内读取，模型变化时 Canvas 才会刷新。
private struct RenderFrame {
    let level: LevelConfig
    let targets: [TargetState]
    let blockers: [WoodBlocker]
    let stone: CGPoint
    let stoneKind: StoneKind
    let phase: GamePhase
    let trajectory: TrajectoryPreview?
    let trail: [CGPoint]
    let bursts: [InkBurst]
    let time: TimeInterval

    @MainActor init(model: GameModel) {
        level = model.level
        targets = model.targets
        blockers = model.blockers
        stone = model.stone
        stoneKind = model.stoneKind
        phase = model.phase
        trajectory = model.trajectory
        trail = model.trail
        bursts = model.bursts
        time = model.sceneTime
    }
}

private extension GameRenderView {
    /// 铺背景图：等比填满画布，再叠一层宣纸色蒙版压住对比度。
    func drawBackground(_ context: GraphicsContext, asset: String, bounds: CGRect) {
        let image = context.resolve(Image(asset))
        guard image.size.width > 0, image.size.height > 0 else { return }
        let factor = max(bounds.width / image.size.width, bounds.height / image.size.height)
        let width = image.size.width * factor
        let height = image.size.height * factor
        context.draw(image, in: CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2,
                                      width: width, height: height))
    }

    func sceneTint(_ number: Int) -> Color? {
        switch number {
        case 3: return color(0xDCC291, 0.12)
        case 4: return color(0xA8BEAB, 0.14)
        case 5: return color(0x9F6047, 0.12)
        default: return nil
        }
    }

    /// 画地面、远山、竹丛与河岸笔触，构成水墨舞台。
    func drawTerrain(_ context: GraphicsContext, level: LevelConfig, blockers: [WoodBlocker]) {
        let base = GameRules.ground
        let w = GameRules.size.width
        let h = GameRules.size.height
        let plants: [(CGFloat, CGFloat)] = [(33, 0.9), (95, 0.65), (307, 0.6), (521, 0.65), (887, 0.9), (1154, 1.1)]
        let palette = terrainColors(level.number)

        let ridge = trace { path in
            path.move(to: point(-8, base + 1))
            path.addQuadCurve(to: point(200, base + 1), control: point(70, base - 7))
            path.addQuadCurve(to: point(422, base), control: point(274, base + 6))
            path.addQuadCurve(to: point(700, base + 2), control: point(560, base - 5))
            path.addQuadCurve(to: point(952, base - 1), control: point(810, base + 5))
            path.addQuadCurve(to: point(w + 8, base - 4), control: point(1088, base + 5))
        }
        var ground = ridge
        ground.addLine(to: point(w + 8, h + 4))
        ground.addLine(to: point(-8, h + 4))
        ground.closeSubpath()
        wash(context, ground, [color(palette.0, 0.91), color(palette.1, 0.77), color(palette.2, 0.53)],
             from: point(0, base), to: point(0, h))
        stroke(context, ridge, color(palette.0, 0.84), width: 2)

        for index in 0..<42 {
            let x = CGFloat((index * 101 + 11) % 1200)
            let y = base + CGFloat((index * 37 + 8) % 74)
            let length = CGFloat((index * 17) % 38 + 5)
            let mark = trace {
                $0.move(to: point(x, y))
                $0.addQuadCurve(to: point(x + length, y - 0.5), control: point(x + length / 2, y - 2))
            }
            stroke(context, mark, index.isMultiple(of: 2) ? color(0xEEE3BD, 0.18) : color(0x2D382C, 0.13),
                   width: 0.55 + CGFloat(index % 3) / 3)
        }

        for (x, scale) in plants {
            var sprig = context
            sprig.translateBy(x: x, y: base + 2)
            sprig.scaleBy(x: scale, y: scale)
            let reeds = trace {
                $0.move(to: point(0, 0))
                $0.addQuadCurve(to: point(-17, -26), control: point(-3, -17))
                $0.move(to: point(0, 1))
                $0.addQuadCurve(to: point(7, -32), control: point(1, -17))
                $0.move(to: point(3, 1))
                $0.addQuadCurve(to: point(20, -20), control: point(10, -16))
                $0.move(to: point(-3, 2))
                $0.addQuadCurve(to: point(-22, -13), control: point(-11, -10))
            }
            stroke(sprig, reeds, color(palette.0, 0.71), width: 1.5)
        }

        for platform in level.platforms { drawPlatform(context, platform: platform, palette: palette) }
        for blocker in blockers { drawBlocker(context, rect: blocker.rect) }
    }

    func terrainColors(_ number: Int) -> (UInt32, UInt32, UInt32) {
        switch number {
        case 2: return (0x405A4C, 0x5B7160, 0x728168)
        case 3: return (0x6E5440, 0x8D7252, 0xB49B6B)
        case 4: return (0x52655A, 0x718074, 0x99A894)
        case 5: return (0x584D3D, 0x806149, 0xA38468)
        default: return (0x645D44, 0x746C51, 0x9E8B67)
        }
    }

    func drawPlatform(_ context: GraphicsContext, platform: StonePlatform, palette: (UInt32, UInt32, UInt32)) {
        var local = context
        local.translateBy(x: platform.x, y: platform.y)
        let w = platform.halfWidth
        let h = max(13, GameRules.ground - platform.y + 6)
        let stone = trace {
            $0.move(to: point(-w, 0))
            $0.addQuadCurve(to: point(-0.21 * w, -2), control: point(-0.56 * w, -5))
            $0.addQuadCurve(to: point(w, 0), control: point(0.70 * w, -5))
            $0.addLine(to: point(0.84 * w, 9))
            $0.addLine(to: point(0.9 * w, h - 3))
            $0.addQuadCurve(to: point(-0.95 * w, h - 2), control: point(0, h + 4))
            $0.addLine(to: point(-0.8 * w, 9))
            $0.closeSubpath()
        }
        wash(local, stone, [color(palette.2), color(palette.1), color(palette.0)],
             from: point(-w, 0), to: point(w, h))
        stroke(local, trace {
            $0.move(to: point(-w + 1, 0))
            $0.addQuadCurve(to: point(0, -0.8), control: point(-0.64 * w, -4))
            $0.addQuadCurve(to: point(w - 1, 0), control: point(0.54 * w, -3))
        }, color(0xE7D9AF, 0.58), width: 1.6)
        stroke(local, line([point(-0.77*w, 7), point(-0.42*w, 12), point(-0.29*w, h-1)]),
               color(0xE7D9AF, 0.33), width: 1.15)
        stroke(local, line([point(0.70*w, 8), point(0.44*w, 14), point(0.50*w, h)]),
               color(0xE7D9AF, 0.28), width: 1.0)
    }

    func drawBlocker(_ context: GraphicsContext, rect: CGRect) {
        let plank = Path(roundedRect: rect, cornerRadius: min(5, rect.width / 4))
        wash(context, plank, [color(0x564432), color(0xAC885B), color(0x6E5437)],
             from: point(rect.minX, rect.midY), to: point(rect.maxX, rect.midY))
        stroke(context, plank, color(0x443729, 0.85), width: 2)
        for index in 1...3 {
            let x = rect.minX + rect.width * CGFloat(index) / 4
            stroke(context, trace {
                $0.move(to: point(x, rect.minY + 6))
                $0.addQuadCurve(to: point(x - 2, rect.midY), control: point(x + 5, rect.minY + rect.height / 4))
                $0.addQuadCurve(to: point(x + 1, rect.maxY - 7), control: point(x - 5, rect.minY + rect.height * 0.74))
            }, color(0xE9C891, index == 2 ? 0.47 : 0.28), width: 1.3)
        }
        for fraction in [0.13, 0.84] as [CGFloat] {
            let y = rect.minY + rect.height * fraction
            let band = CGRect(x: rect.minX - 1.5, y: y, width: rect.width + 3, height: 5)
            context.fill(Path(roundedRect: band, cornerRadius: 1.5), with: .color(color(0x584633)))
            stroke(context, line([point(band.minX + 1, band.midY - 1), point(band.maxX - 1, band.midY - 1)]),
                   color(0xE4BF83, 0.68), width: 1)
        }
    }

    /// 逐个目标绘制：选中时加虚线圆环，命中的目标换成碎裂形态。
    func drawTargets(_ context: GraphicsContext, frame: RenderFrame, reduced: Bool) {
        let marked = Set(frame.trajectory?.impacts.compactMap { $0.collision.targetID } ?? [])
        for target in frame.targets {
            var local = context
            local.translateBy(x: target.position.x, y: target.position.y)
            if marked.contains(target.id) {
                stroke(local, oval(0, 0, target.radiusX + 10, target.radiusY + 10),
                       color(0x9F4735, 0.82), width: 1.6, dash: [3, 5])
            }
            switch target.kind {
            case .pot, .markedPot:
                local.fill(oval(3, target.radiusY - 1, target.radiusX + 5, 3.2), with: .color(color(0x222E26, 0.40)))
                local.scaleBy(x: target.radiusX / 25, y: target.radiusY / 30)
                drawJar(local, marked: target.kind == .markedPot, cracked: target.isCracked)
            case .kite:
                local.scaleBy(x: target.radiusX / 31, y: target.radiusY / 26)
                let sway = reduced ? 0 : CGFloat(sin(frame.time * 3.6 + Double(target.id))) * 8
                drawKite(local, sway: sway)
            }
        }
    }

    /// 青釉陶罐：罐身渐变、口沿与装饰线；双纹罐加双线纹样，受损后叠加裂纹。
    func drawJar(_ context: GraphicsContext, marked: Bool, cracked: Bool) {
        let body = trace {
            $0.move(to: point(-13, -21))
            $0.addCurve(to: point(-25, 8), control1: point(-13, -9), control2: point(-25, -10))
            $0.addCurve(to: point(-11, 29), control1: point(-27, 21), control2: point(-18, 30))
            $0.addLine(to: point(11, 29))
            $0.addCurve(to: point(25, 8), control1: point(18, 30), control2: point(27, 21))
            $0.addCurve(to: point(13, -21), control1: point(25, -10), control2: point(13, -9))
            $0.closeSubpath()
        }
        let glaze: [Color] = marked
            ? [color(0x605346), color(0xC6AB77), color(0x9C825A), color(0x6C533E)]
            : [color(0x395F54), color(0xA3BB98), color(0x6E9684), color(0x3C685C)]
        wash(context, body, glaze, from: point(-25, -6), to: point(25, 19))
        stroke(context, body, color(marked ? 0x584431 : 0x344C41), width: 1.55)
        for (y, radius) in [(5.0, 23.0), (11.0, 24.0), (22.0, 18.0)] as [(CGFloat, CGFloat)] {
            stroke(context, trace {
                $0.move(to: point(-radius, y))
                $0.addQuadCurve(to: point(radius, y), control: point(0, y + 11))
            }, color(marked ? 0xFADE9C : 0xE3E9AD, 0.63), width: 1.05)
        }
        context.fill(oval(0, -22.5, 15.5, 5.5), with: .color(color(marked ? 0xD4B27A : 0xBDCCAA)))
        context.fill(oval(0, -22.5, 11.2, 2.8), with: .color(color(marked ? 0x5E4632 : 0x34483A)))
        stroke(context, trace {
            $0.move(to: point(-16, -4))
            $0.addQuadCurve(to: point(-18, 12), control: point(-21, 4))
        }, color(0xF4EFC2, 0.79), width: 1.25)
        if marked {
            for x in [-4.4, 4.4] as [CGFloat] {
                let seal = line([point(x, -11), point(x + 3.2, -7), point(x, -3), point(x - 3.2, -7)], closed: true)
                context.fill(seal, with: .color(color(0xA34836)))
                stroke(context, seal, color(0xF4D99F, 0.72), width: 0.65)
            }
        }
        if cracked {
            let crack = line([point(15,-11), point(7,-4), point(9,4), point(-1,8), point(2,16), point(-5,25)])
            stroke(context, crack, color(0xF7E8B3, 0.75), width: 4.0)
            stroke(context, crack, color(0x5F3728), width: 2.15)
            stroke(context, line([point(8,4), point(16,6), point(19,13)]), color(0x5F3728), width: 1.5)
            stroke(context, line([point(1,16), point(-7,16), point(-10,12)]), color(0x5F3728), width: 1.25)
        }
    }

    /// 纸鸢：菱形纸面、十字骨架与两条飘带，sway 控制飘动相位。
    func drawKite(_ context: GraphicsContext, sway: CGFloat) {
        let ribbons = trace {
            $0.move(to: point(0, 20))
            $0.addCurve(to: point(-8 + sway, 46), control1: point(8, 35), control2: point(-17 + sway, 39))
            $0.addQuadCurve(to: point(5 + sway, 63), control: point(13 + sway, 58))
            $0.move(to: point(4, 20))
            $0.addCurve(to: point(14 + sway, 53), control1: point(19, 35), control2: point(-8 + sway, 39))
        }
        stroke(context, ribbons, color(0xAB5A41, 0.93), width: 2.05)
        let sail = trace {
            $0.move(to: point(0, -27))
            $0.addQuadCurve(to: point(31, -6), control: point(14, -16))
            $0.addQuadCurve(to: point(0, 23), control: point(22, 5))
            $0.addQuadCurve(to: point(-31, -6), control: point(-22, 5))
            $0.addQuadCurve(to: point(0, -27), control: point(-14, -16))
            $0.closeSubpath()
        }
        wash(context, sail, [color(0xA04634), color(0xD59A62), color(0x9D4E37)],
             from: point(-25, -21), to: point(25, 18))
        stroke(context, sail, color(0x723F32), width: 1.55)
        stroke(context, trace {
            $0.move(to: point(0, -25))
            $0.addLine(to: point(0, 20))
            $0.move(to: point(-29, -6))
            $0.addQuadCurve(to: point(29, -6), control: point(0, -17))
            $0.move(to: point(-20, -6))
            $0.addQuadCurve(to: point(-5, 4), control: point(-7, -8))
            $0.addQuadCurve(to: point(-20, -6), control: point(-16, 4))
            $0.move(to: point(20, -6))
            $0.addQuadCurve(to: point(5, 4), control: point(7, -8))
            $0.addQuadCurve(to: point(20, -6), control: point(16, 4))
            $0.move(to: point(0, 6))
            $0.addLines([point(3.7, 9.7), point(0, 13), point(-3.7, 9.7), point(0, 6)])
        }, color(0xF8DFAD, 0.76), width: 1.3)
        context.fill(oval(0, -10.3, 2.1, 2.1), with: .color(color(0xF8DFAD)))
    }
}

private extension GameRenderView {
    /// 弹弓与皮筋：石子被拉开时皮筋跟着拉伸，待发时画出判定圈。
    func drawSlingshot(_ context: GraphicsContext, stone: CGPoint, phase: GamePhase) {
        var local = context
        let pivot = GameRules.anchor
        local.translateBy(x: pivot.x, y: pivot.y)
        local.fill(oval(4, GameRules.ground - pivot.y, 41, 7), with: .color(color(0x293328, 0.37)))
        let fork = trace {
            $0.move(to: point(1, 91))
            $0.addQuadCurve(to: point(-1, 31), control: point(-3, 59))
            $0.addQuadCurve(to: point(-24, -14), control: point(-19, 16))
            $0.move(to: point(-1, 32))
            $0.addQuadCurve(to: point(25, -14), control: point(21, 20))
        }
        stroke(local, fork, color(0x48382B), width: 15)
        let grain = trace {
            $0.move(to: point(-2.8, 89))
            $0.addQuadCurve(to: point(-5, 32), control: point(-6, 59))
            $0.addQuadCurve(to: point(-27, -14), control: point(-23, 14))
            $0.move(to: point(1, 30))
            $0.addQuadCurve(to: point(23, -12), control: point(18, 19))
        }
        stroke(local, grain, color(0x987552), width: 4.2)
        stroke(local, line([point(-5, 84), point(-7, 67)]), color(0xD3AD76, 0.64), width: 1.6)
        for index in 0..<5 {
            let y = CGFloat(index * 3)
            stroke(local, line([point(-29, -13 + y), point(-18, -11 + y)]), color(0xD2AB74), width: 1.3)
            stroke(local, line([point(18, -11 + y), point(29, -13 + y)]), color(0xD2AB74), width: 1.3)
            stroke(local, line([point(-7, 50 + y), point(6, 48 + y)]), color(0xD2AB74), width: 1.35)
        }

        let catchPoint = phase == .ready || phase == .aim ? point(stone.x - pivot.x, stone.y - pivot.y) : point(0, 4)
        stroke(local, line([point(-25, -10), catchPoint, point(25, -10)]), color(0x54402F), width: 5)
        stroke(local, line([point(-25, -11.5), point(catchPoint.x, catchPoint.y - 1.3), point(25, -11.5)]),
               color(0xC5975F), width: 1.8)
    }

    func drawStone(_ context: GraphicsContext, frame: RenderFrame, reduced: Bool) {
        var pebble = context
        pebble.translateBy(x: frame.stone.x, y: frame.stone.y)
        if frame.phase == .flight, !reduced { pebble.rotate(by: .radians(frame.time * 9)) }
        let scale = frame.stoneKind.radius / 13
        pebble.scaleBy(x: scale, y: scale)
        let body = trace {
            $0.move(to: point(-12, -3))
            $0.addQuadCurve(to: point(1, -13), control: point(-9, -14))
            $0.addQuadCurve(to: point(13, -4), control: point(11, -15))
            $0.addQuadCurve(to: point(8, 11), control: point(16, 8))
            $0.addQuadCurve(to: point(-10, 8), control: point(-2, 16))
            $0.addQuadCurve(to: point(-12, -3), control: point(-15, 4))
            $0.closeSubpath()
        }
        let palette: [Color]
        switch frame.stoneKind {
        case .regular: palette = [color(0x7A7D6D), color(0x444D43), color(0x27302B)]
        case .heavy: palette = [color(0x797D80), color(0x474B51), color(0x21262C)]
        case .light: palette = [color(0xC5D2AF), color(0x819D8D), color(0x4F6B5F)]
        }
        pebble.fill(body, with: .radialGradient(Gradient(colors: palette), center: point(-4, -5), startRadius: 0, endRadius: 19))
        stroke(pebble, body, color(0x28332C, 0.75), width: 0.9)
        stroke(pebble, trace {
            $0.move(to: point(-9, -4))
            $0.addQuadCurve(to: point(-1, -9), control: point(-7, -9))
            $0.addQuadCurve(to: point(6, -7), control: point(3, -10))
            $0.move(to: point(-6, 5))
            $0.addQuadCurve(to: point(2, 4.5), control: point(-2, 6.5))
        }, color(0xF3E8BC, 0.58), width: 1)
    }

    func drawReady(_ context: GraphicsContext, frame: RenderFrame, reduced: Bool) {
        let pulse = reduced ? 0 : CGFloat(sin(frame.time * 3.0)) * 1.8
        let radius = frame.stoneKind.radius + 9 + pulse
        let start = GameRules.anchor
        stroke(context, oval(start.x, start.y, radius, radius), color(0x7B6040, 0.64), width: 1.4, dash: [2.5, 4.5])
    }

    func drawTrail(_ context: GraphicsContext, frame: RenderFrame, reduced: Bool) {
        guard !reduced, frame.phase == .flight, !frame.trail.isEmpty else { return }
        for (index, sample) in frame.trail.enumerated() {
            let progress = CGFloat(index + 1) / CGFloat(frame.trail.count)
            let tone = frame.stoneKind == .heavy ? 0x343942 : (frame.stoneKind == .light ? 0x57796B : 0x2B4034)
            context.fill(oval(sample.x, sample.y, 2 + progress * 3.7, 1.5 + progress * 2.8),
                         with: .color(color(UInt32(tone), Double(progress) * 0.25)))
        }
    }

    /// 落点预览：由近到远渐淡的墨点，并在首个接触点画一个小圈。
    func drawPreview(_ context: GraphicsContext, preview: TrajectoryPreview) {
        for (index, sample) in preview.dots.enumerated() {
            let radius = max(1.65, 3.4 - CGFloat(index) * 0.085)
            context.fill(oval(sample.x, sample.y, radius + 0.9, radius + 0.9), with: .color(color(0xF8F0DB)))
            context.fill(oval(sample.x, sample.y, radius, radius), with: .color(color(0x4E4839, 0.80)))
        }
        for impact in preview.impacts {
            let contact = impact.collision
            guard contact.kind != .bounds else { continue }
            let location = contact.position
            let tone: UInt32
            switch contact.kind {
            case .target: tone = 0x9E4330
            case .blocker: tone = 0x9A6B3C
            default: tone = 0x676641
            }
            context.fill(oval(location.x, location.y, 6, 6), with: .color(color(0xFAF0DD)))
            context.fill(oval(location.x, location.y, 4.1, 4.1), with: .color(color(tone)))
        }
    }

    /// 命中墨迹：扩散的墨晕、飞溅碎片与“+分值”飘字。
    func drawBurst(_ context: GraphicsContext, burst: InkBurst, reduced: Bool) {
        let center = burst.position
        let age = burst.age
        let tint: UInt32
        switch burst.kind {
        case .kite?: tint = 0x823D30
        case .markedPot?: tint = 0x684838
        case .pot?: tint = 0x324C3D
        case nil: tint = burst.isWood ? 0x805A3D : 0x556657
        }

        // 同一颗随机种子重建散墨位置，让粒子连续且保持轻量。
        var source = BrushRandom(seed: burst.seed)
        let fragments = burst.kind != nil || burst.isWood
        let strength: CGFloat = fragments ? 1 : 0.45
        let count = reduced ? 2 : 5
        if age < 0.62 {
            for index in 0..<count {
                let motion = reduced ? 0 : CGFloat(age)
                let size = strength * (15 + motion * (52 + CGFloat(index * 16)))
                let angle = Double(index) * 2.4
                let x = center.x + CGFloat(cos(angle)) * size * 0.38
                let y = center.y + CGFloat(sin(angle)) * size * 0.31
                let alpha = max(0, (0.62 - age) * (fragments ? 0.60 : 0.32))
                context.fill(oval(x, y, size, size * 0.83), with: .radialGradient(
                    Gradient(colors: [color(tint, alpha), color(tint, alpha * 0.27), color(tint, 0)]),
                    center: point(x, y), startRadius: 1, endRadius: size))
            }
        }

        if !reduced {
            let drops = fragments ? 34 : 12
            for index in 0..<drops {
                let angle = Double(index) / Double(drops) * 2 * .pi + source.next() * 0.64
                let speed = (40 + source.next() * 190) * Double(strength)
                let radius = CGFloat(1.3 + source.next() * 4.5)
                let lifetime = 0.23 + source.next() * 0.43
                if age >= lifetime { continue }
                let x = center.x + CGFloat(cos(angle) * speed * age * (1 - age * 0.42))
                let y = center.y + CGFloat((sin(angle) * speed - 26) * age + 87 * age * age)
                let fade = (1 - age / lifetime) * 0.88
                if fragments && index.isMultiple(of: burst.isWood ? 3 : 5) {
                    var shard = context
                    shard.translateBy(x: x, y: y)
                    shard.rotate(by: .radians(angle + age * 7))
                    shard.fill(line([point(-radius, -2), point(0, -radius), point(radius + 1, 2), point(0, radius)], closed: true),
                               with: .color(color(tint, fade)))
                } else {
                    context.fill(oval(x, y, radius, radius * 0.71), with: .color(color(tint, fade * 0.86)))
                }
            }
        }

        guard burst.award > 0, age < 0.84 else { return }
        let safeX = max(52, min(GameRules.size.width - 52, center.x))
        let drift = reduced ? 0 : CGFloat(age * 44)
        let y = max(23, center.y - 31 - drift)
        var labelContext = context
        labelContext.opacity = min(1, (0.84 - age) * 4)
        let label = Text("+\(burst.award)").font(.system(size: 29, weight: .black, design: .serif))
        let outline = label.foregroundColor(color(0xF9F0D5))
        for (dx, dy) in [(0.0, -2.0), (2.0, 0.0), (0.0, 2.0), (-2.0, 0.0)] as [(CGFloat, CGFloat)] {
            labelContext.draw(outline, at: point(safeX + dx, y + dy))
        }
        labelContext.draw(label.foregroundColor(color(0x8A382C)), at: point(safeX, y))
    }
}

private struct BrushRandom {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / 9_007_199_254_740_992
    }
}

private func color(_ rgb: UInt32, _ alpha: Double = 1) -> Color {
    Color(red: Double((rgb >> 16) & 255) / 255,
          green: Double((rgb >> 8) & 255) / 255,
          blue: Double(rgb & 255) / 255,
          opacity: alpha)
}

private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

private func trace(_ body: (inout Path) -> Void) -> Path {
    var path = Path()
    body(&path)
    return path
}

private func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
}

private func line(_ points: [CGPoint], closed: Bool = false) -> Path {
    trace {
        $0.addLines(points)
        if closed { $0.closeSubpath() }
    }
}

private func stroke(_ context: GraphicsContext, _ path: Path, _ shade: Color, width: CGFloat, dash: [CGFloat] = []) {
    context.stroke(path, with: .color(shade), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash))
}

private func wash(_ context: GraphicsContext, _ path: Path, _ colors: [Color], from: CGPoint, to: CGPoint) {
    context.fill(path, with: .linearGradient(Gradient(colors: colors), startPoint: from, endPoint: to))
}
