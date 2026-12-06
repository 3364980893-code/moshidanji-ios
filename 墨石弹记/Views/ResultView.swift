import SwiftUI

/// 结算场景：本关得分、星级、本轮累计、本关最高分、连击与下一步操作。
@MainActor
struct ResultView: View {
    let result: GameResult
    let levelName: String
    let record: LevelRecord
    var continueGame: () -> Void
    var retry: () -> Void
    var chooseLevel: () -> Void
    var returnToMenu: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 15) {
                summary
                statistics
                actions
            }
            .frame(maxWidth: 570)
            .frame(maxWidth: .infinity)
            .padding(20)
        }
        .background { InkPaper() }
        .foregroundStyle(InkTheme.ink)
        .navigationTitle("关卡结算")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(InkTheme.paper, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private var summary: some View {
        VStack(spacing: 9) {
            Text("\(InkTheme.stageLabel(result.levelNumber))  \(levelName)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(InkTheme.cinnabar)
            Text(result.title)
                .font(InkTheme.display(.largeTitle))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            InkStars(count: result.stars, size: .title3)
            if !result.didClear {
                Text("还有 \(result.remainingTargets) 个目标")
                    .font(.subheadline)
                    .foregroundStyle(InkTheme.grayInk)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .modifier(InkSurface())
    }

    private var statistics: some View {
        LazyVGrid(columns: [
            GridItem(.adaptive(minimum: 111, maximum: 235), alignment: .leading)
        ], alignment: .leading, spacing: 10) {
            scoreCell("本关得分", "\(result.levelScore)")
            scoreCell("本轮累计", "\(result.score)")
            scoreCell("历史最高分", record.isCleared ? "\(record.bestScore)" : "—")
            scoreCell("本关最高连击", result.bestCombo > 0 ? "×\(result.bestCombo)" : "—")
            scoreCell("已用石子", "\(result.shotsUsed)")
            scoreCell("命中率", result.hitRate.formatted(.percent.precision(.fractionLength(0))))
        }
    }

    private func scoreCell(_ label: String, _ value: String) -> some View {
        InkMetric(label: label, value: value)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
            .padding(.horizontal, 13)
            .modifier(InkSurface(cornerRadius: 12))
    }

    private var actions: some View {
        VStack(spacing: 9) {
            if result.didClear && !result.isFinal {
                Button(action: continueGame) {
                    Label("下一关", systemImage: "arrow.right")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle(primary: true))
            }
            if result.isFinal {
                Button(action: chooseLevel) {
                    Label("返回选关", systemImage: "map")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle(primary: true))
            }
            Button(action: retry) {
                Label("重玩本关", systemImage: "arrow.counterclockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(InkButtonStyle(primary: !result.didClear))

            Button(action: returnToMenu) {
                Label("返回主菜单", systemImage: "house")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(InkButtonStyle())
        }
    }
}
