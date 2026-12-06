import SwiftUI
import UIKit

/// 弹射游戏场景：画布手势、顶部 HUD、石子切换、风向提示与结算弹窗。
@MainActor
struct GameView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    let model: GameModel
    var recordResult: (GameResult) -> Void
    var showResult: () -> Void
    var restart: () -> Void
    var returnToMenu: () -> Void

    @State private var isVisible = false
    @State private var resultPresented = false
    /// 命中时的轻微横向位移，模拟“震屏”。
    @State private var shakeOffset: CGFloat = 0

    private var isRunning: Bool { isVisible && scenePhase == .active }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            Group {
                if size.width >= 620 && size.height < 525 && !typeSize.isAccessibilitySize {
                    horizontalLayout
                } else {
                    verticalLayout(width: size.width, height: size.height)
                }
            }
            .offset(x: shakeOffset)
        }
        .background { InkPaper() }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { isVisible = true }
        .onDisappear {
            isVisible = false
            model.cancelAim()
        }
        .onChange(of: model.result != nil) { _, completed in
            if completed, let result = model.result, isVisible {
                recordResult(result)
                resultPresented = true
            } else {
                resultPresented = false
            }
        }
        .onChange(of: model.score) { previous, score in
            guard isRunning, score > previous else { return }
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            // 先让画面偏移一帧，再用弹簧回正，形成一次轻微回摆。
            shakeOffset = 6
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(60))
                withAnimation(.spring(response: 0.2, dampingFraction: 0.45)) {
                    shakeOffset = 0
                }
            }
        }
        .alert(model.result?.title ?? "本关结算", isPresented: $resultPresented, presenting: model.result) { _ in
            Button("查看结算", action: showResult)
        } message: { result in
            Text(result.message)
        }
    }

    private var horizontalLayout: some View {
        VStack(spacing: 8) {
            header
            HStack(alignment: .top, spacing: 12) {
                GeometryReader { canvas in
                    board(width: canvas.size.width, height: canvas.size.height)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 11) {
                        compactMetrics
                        windIndicator
                        stoneControl
                        hint
                    }
                    .padding(11)
                    .modifier(InkSurface())
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(width: 185)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private func verticalLayout(width: CGFloat, height: CGFloat) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                header
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) {
                        metrics
                        Spacer(minLength: 2)
                        windIndicator
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        compactMetrics
                        windIndicator
                    }
                }
                .padding(12)
                .modifier(InkSurface())
                board(width: min(990, width - 24), height: max(150, height * 0.68))
                    .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 9) {
                    stoneControl
                    hint
                    if width < 550 {
                        Text("横屏可获得更大的操作区域。")
                            .font(.caption)
                            .foregroundStyle(InkTheme.grayInk)
                    }
                }
                .padding(12)
                .modifier(InkSurface())
            }
            .frame(maxWidth: 990)
            .frame(maxWidth: .infinity)
            .padding(12)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(InkTheme.stageLabel(model.level.number))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(InkTheme.cinnabar)
                Text(model.level.name)
                    .font(InkTheme.display(.title3))
                    .foregroundStyle(InkTheme.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer()
            Button("重玩本关", action: restart)
                .buttonStyle(InkButtonStyle())
                .accessibilityIdentifier("replay-stage")
            Button(action: returnToMenu) {
                Label("主菜单", systemImage: "house")
            }
            .buttonStyle(InkButtonStyle())
        }
    }

    private var metrics: some View {
        Group {
            InkMetric(label: "总分", value: "\(model.score)")
            InkMetric(label: "石子", value: "\(model.remainingShots)")
            InkMetric(label: "目标", value: "\(model.remainingTargets)")
            if model.combo > 1 {
                InkMetric(label: "连击", value: "×\(model.combo)")
            }
        }
    }

    private var compactMetrics: some View {
        LazyVGrid(columns: [
            GridItem(.flexible(minimum: 54), alignment: .leading),
            GridItem(.flexible(minimum: 54), alignment: .leading)
        ], alignment: .leading, spacing: 7) {
            metrics
        }
    }

    private var windIndicator: some View {
        let wind = Int(model.level.wind.rounded())
        let direction = wind == 0 ? "无风" : (wind > 0 ? "向右" : "向左")
        let icon = wind == 0 ? "wind" : (wind > 0 ? "arrow.right" : "arrow.left")
        return Label {
            Text(wind == 0 ? "无风" : "\(direction) \(abs(wind))")
        } icon: {
            Image(systemName: icon)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(InkTheme.porcelain)
        .accessibilityLabel(Text(wind == 0 ? "无风" : "风力\(direction)\(abs(wind))"))
    }

    private var stoneControl: some View {
        VStack(alignment: .leading, spacing: 5) {
            Picker("石子", selection: Binding(
                get: { model.stoneKind },
                set: { model.selectStone($0) }
            )) {
                ForEach(model.availableStoneKinds, id: \.self) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .pickerStyle(.menu)
            .tint(InkTheme.cinnabar)
            .disabled(model.phase != .ready || model.availableStoneKinds.count < 2)
            .accessibilityValue(Text(model.stoneKind.title))
            Text(model.stoneKind.details)
                .font(.caption)
                .foregroundStyle(InkTheme.grayInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var hint: some View {
        Text(model.hint)
            .font(.caption)
            .foregroundStyle(InkTheme.grayInk)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func board(width: CGFloat, height: CGFloat) -> some View {
        let ratio = GameRules.size.width / GameRules.size.height
        let actualWidth = max(1, min(width, height * ratio))
        return InkGameBoard(
            model: model,
            size: CGSize(width: actualWidth, height: actualWidth / ratio),
            isRunning: isRunning
        )
        .id(model.level.number)
    }
}

/// 游戏画布容器：负责等比缩放、拖拽瞄准手势、帧推进与开场卷轴动画。
@MainActor
private struct InkGameBoard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: GameModel
    let size: CGSize
    let isRunning: Bool

    @State private var revealed = false
    @State private var gestureSeen = false
    @State private var validDrag = false
    @GestureState private var dragIsActive = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !isRunning || !needsAnimation)) { timeline in
            GameRenderView(model: model)
                .frame(width: size.width, height: size.height)
                .onChange(of: timeline.date) { earlier, now in
                    guard isRunning else { return }
                    let elapsed = now.timeIntervalSince(earlier)
                    if elapsed > 0 { model.advance(by: min(elapsed, 0.05)) }
                }
        }
        .frame(width: size.width, height: size.height)
        .mask(alignment: .leading) {
            RoundedRectangle(cornerRadius: 11)
                .scaleEffect(x: revealed ? 1 : 0.035, y: 1, anchor: .leading)
        }
        .overlay {
            if revealed {
                RoundedRectangle(cornerRadius: 11)
                    .strokeBorder(InkTheme.line)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .highPriorityGesture(drag)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("弹射画布")
        .accessibilityHint("按住左侧石子并向发射反方向拖动，松手弹射。")
        .accessibilityIdentifier("stage-canvas")
        .onAppear {
            if reduceMotion {
                revealed = true
            } else {
                withAnimation(.easeInOut(duration: 0.48)) { revealed = true }
            }
        }
        .onChange(of: size) { _, _ in resetDrag() }
        .onChange(of: dragIsActive) { _, active in
            // 系统中断手势时也回到待发状态。
            if !active && gestureSeen { resetDrag() }
        }
        .onChange(of: isRunning) { _, running in
            if !running { resetDrag() }
        }
        .onDisappear { resetDrag() }
    }

    private var needsAnimation: Bool {
        model.phase != .result && (model.phase != .ready || !model.level.isClassic || !model.bursts.isEmpty)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($dragIsActive) { _, active, _ in active = true }
            .onChanged { value in
                guard revealed && isRunning else { return }
                if !gestureSeen {
                    gestureSeen = true
                    validDrag = beginDrag(at: value.startLocation)
                }
                if validDrag { model.updateAim(to: logicalAim(for: value.translation)) }
            }
            .onEnded { value in
                if validDrag && isRunning { model.releaseAim(at: logicalAim(for: value.translation)) }
                gestureSeen = false
                validDrag = false
            }
    }

    private var scale: CGFloat { size.width / GameRules.size.width }

    /// 判断触点是否落在弹弓判定圈内，命中才开始瞄准。
    private func beginDrag(at location: CGPoint) -> Bool {
        let anchor = GameRules.anchor
        let distance = hypot(location.x - anchor.x * scale, location.y - anchor.y * scale)
        guard distance <= max(22, GameRules.grabRadius * scale) else { return false }
        return model.beginAim(at: anchor)
    }

    // 使用触点的相对位移，小屏触到石子边缘时也能平稳起手。
    private func logicalAim(for translation: CGSize) -> CGPoint {
        CGPoint(
            x: GameRules.anchor.x + translation.width / scale,
            y: GameRules.anchor.y + translation.height / scale
        )
    }

    private func resetDrag() {
        if validDrag { model.cancelAim() }
        gestureSeen = false
        validDrag = false
    }
}
