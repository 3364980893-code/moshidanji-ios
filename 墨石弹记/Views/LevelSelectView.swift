import SwiftUI

/// 关卡卷轴：列出五关的缩略图、星级、最高分与锁定状态，并显示总进度。
@MainActor
struct LevelSelectView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let progress: ProgressStore
    var choose: (Int) -> Void

    @State private var scrollOpen = false

    private var clearedCount: Int {
        GameConfig.levels.filter { progress.record(for: $0.number).isCleared }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                progressHeader
                ForEach(GameConfig.levels, id: \.number) { level in
                    levelRow(level)
                }
            }
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
            .padding(17)
            .opacity(scrollOpen ? 1 : 0)
            .offset(y: scrollOpen ? 0 : 15)
        }
        .background { InkPaper() }
        .navigationTitle("关卡画卷")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(InkTheme.paper, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .onAppear {
            guard !scrollOpen else { return }
            if reduceMotion {
                scrollOpen = true
            } else {
                withAnimation(.easeOut(duration: 0.45)) { scrollOpen = true }
            }
        }
    }

    private var progressHeader: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("已通过 \(clearedCount) / \(GameConfig.levels.count) 关")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(InkTheme.ink)
            ProgressView(value: Double(clearedCount), total: Double(GameConfig.levels.count))
                .tint(InkTheme.porcelain)
                .accessibilityLabel("关卡进度")
            Text("完成当前关卡即可解锁下一关。")
                .font(.caption)
                .foregroundStyle(InkTheme.grayInk)
        }
        .padding(14)
        .modifier(InkSurface())
    }

    /// 单关卡片：已解锁显示星空与最高分，未解锁置灰并禁用点击。
    private func levelRow(_ level: LevelConfig) -> some View {
        let unlocked = progress.isUnlocked(level.number)
        let record = progress.record(for: level.number)

        return Button {
            choose(level.number)
        } label: {
            HStack(spacing: 13) {
                GeometryReader { geometry in
                    Image(level.sceneAsset)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                }
                .frame(width: 81, height: 72)
                .clipShape(.rect(cornerRadius: 8))
                .saturation(unlocked ? 1 : 0)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 6) {
                    Text(InkTheme.stageLabel(level.number))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(unlocked ? InkTheme.cinnabar : InkTheme.grayInk)
                    Text(level.name)
                        .font(InkTheme.display(.title3))
                        .foregroundStyle(InkTheme.ink)
                    if unlocked {
                        HStack(spacing: 7) {
                            InkStars(count: record.bestStars, size: .caption)
                            Text(record.isCleared ? "最高 \(record.bestScore)" : "尚未通关")
                                .font(.caption)
                                .foregroundStyle(InkTheme.grayInk)
                        }
                    } else {
                        Label("未解锁", systemImage: "lock.fill")
                            .font(.caption)
                            .foregroundStyle(InkTheme.grayInk)
                    }
                }
                Spacer(minLength: 0)
                if unlocked {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(InkTheme.grayInk)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .modifier(InkSurface(cornerRadius: 12))
            .opacity(unlocked ? 1 : 0.58)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!unlocked)
        .accessibilityElement(children: .combine)
    }
}
