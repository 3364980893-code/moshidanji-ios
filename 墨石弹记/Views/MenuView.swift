import SwiftUI

/// 主菜单：水墨封面标题、开始游戏、关卡选择、音效开关和玩法说明入口。
@MainActor
struct MenuView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let progress: ProgressStore
    var start: () -> Void
    var chooseLevel: () -> Void
    var showAbout: () -> Void

    @State private var titleRevealed = false

    /// 把存档中的音效开关包装成 Toggle 可用的绑定。
    private var soundBinding: Binding<Bool> {
        Binding(get: { progress.soundEnabled }, set: { progress.setSoundEnabled($0) })
    }

    /// 把存档中的音乐开关包装成 Toggle 可用的绑定。
    private var musicBinding: Binding<Bool> {
        Binding(get: { progress.musicEnabled }, set: { progress.setMusicEnabled($0) })
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                Group {
                    if geometry.size.width >= 660 {
                        HStack(spacing: 24) {
                            cover(height: 295)
                            controls
                                .frame(width: min(340, geometry.size.width * 0.38))
                        }
                    } else {
                        VStack(spacing: 19) {
                            cover(height: 254)
                            controls
                        }
                    }
                }
                .frame(maxWidth: 980)
                .frame(maxWidth: .infinity)
                .padding(18)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background { InkPaper() }
        .onAppear {
            guard !titleRevealed else { return }
            if reduceMotion {
                titleRevealed = true
            } else {
                withAnimation(.easeOut(duration: 0.8)) { titleRevealed = true }
            }
        }
    }

    /// 封面：山水背景 + 印章式“墨”字 + 标题淡入与墨色扩散动画。
    private func cover(height: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            GeometryReader { geometry in
                Image(GameConfig.levels.first?.sceneAsset ?? "landscape")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                    .accessibilityHidden(true)
            }
            LinearGradient(
                colors: [InkTheme.lightPaper.opacity(0.97), InkTheme.paper.opacity(0.48), .clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [InkTheme.ink.opacity(0.23), .clear],
                center: .topLeading,
                startRadius: 0,
                endRadius: 190
            )
            .opacity(titleRevealed ? 0 : 0.8)
            .accessibilityHidden(true)
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 10) {
                Text("墨")
                    .font(.system(size: 20, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(InkTheme.cinnabar, in: RoundedRectangle(cornerRadius: 6))
                    .accessibilityHidden(true)
                Text(ProjectInfo.title)
                    .font(.system(size: 49, weight: .semibold, design: .serif))
                    .foregroundStyle(InkTheme.ink)
                    .minimumScaleFactor(0.72)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Text("拖拽墨石，击中青瓷与纸鸢")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(InkTheme.ink)
            }
            .padding(22)
            .opacity(titleRevealed ? 1 : 0)
            .offset(y: titleRevealed ? 0 : 12)
            .blur(radius: titleRevealed ? 0 : 4)
        }
        .frame(height: height)
        .clipShape(.rect(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(InkTheme.line)
                .allowsHitTesting(false)
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 11) {
            Button(action: start) {
                Label("开始游戏", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(InkButtonStyle(primary: true))
            .accessibilityIdentifier("start-game")

            Button(action: chooseLevel) {
                Label("选择关卡", systemImage: "map")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(InkButtonStyle())
            .accessibilityIdentifier("level-select")

            VStack(spacing: 0) {
                Toggle(isOn: soundBinding) {
                    Label("游戏音效", systemImage: "speaker.wave.2")
                }
                .frame(minHeight: 45)
                Divider()
                Toggle(isOn: musicBinding) {
                    Label("背景音乐", systemImage: "music.note")
                }
                .frame(minHeight: 45)
            }
            .font(.subheadline)
            .tint(InkTheme.porcelain)
            .padding(.horizontal, 13)
            .modifier(InkSurface())

            Button(action: showAbout) {
                Label("玩法说明与关于", systemImage: "info.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(InkButtonStyle())
        }
        .foregroundStyle(InkTheme.ink)
    }
}
