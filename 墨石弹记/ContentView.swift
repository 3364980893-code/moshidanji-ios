import SwiftUI

/// 场景切换入口：用 NavigationStack 管理主菜单、选关、游戏、结算与文化介绍。
@MainActor
struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var path: [Route] = ContentView.initialPath
    @State private var progress = ProgressStore()
    @State private var game = GameModel()

    #if DEBUG
    /// 仅供 CI 截图使用：通过启动参数 -demoRoute=levels/about 直接进入对应页面，Release 包不包含。
    private static var initialPath: [Route] {
        guard let arg = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("-demoRoute=") }) else { return [] }
        switch arg.replacingOccurrences(of: "-demoRoute=", with: "") {
        case "levels": return [.levels]
        case "about": return [.about]
        default: return []
        }
    }
    #else
    private static var initialPath: [Route] { [] }
    #endif

    /// 导航路径上的四个页面。
    private enum Route: Hashable {
        case levels, game, result, about
    }

    var body: some View {
        NavigationStack(path: $path) {
            MenuView(
                progress: progress,
                start: { startLevel(1) },
                chooseLevel: { open(.levels) },
                showAbout: { open(.about) }
            )
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .levels:
                    LevelSelectView(progress: progress, choose: { startLevel($0) })
                case .game:
                    GameView(
                        model: game,
                        recordResult: recordResult,
                        showResult: { path.append(.result) },
                        restart: retryLevel,
                        returnToMenu: showMenu
                    )
                        .navigationBarBackButtonHidden()
                case .result:
                    if let result = game.result {
                        ResultView(
                            result: result,
                            levelName: game.level.name,
                            record: progress.record(for: result.levelNumber),
                            continueGame: { startLevel(result.levelNumber + 1, carryingScore: result.score) },
                            retry: retryLevel,
                            chooseLevel: showLevelSelect,
                            returnToMenu: showMenu
                        )
                        .navigationBarBackButtonHidden()
                    }
                case .about:
                    AboutView()
                }
            }
        }
        .tint(InkTheme.ink)
        .onAppear {
            game.onAudio = { cue in AudioManager.shared.play(cue) }
            AudioManager.shared.setSoundEnabled(progress.soundEnabled)
            AudioManager.shared.setMusicEnabled(progress.musicEnabled)
            AudioManager.shared.setActive(scenePhase == .active)
        }
        .onChange(of: progress.soundEnabled) { _, enabled in
            AudioManager.shared.setSoundEnabled(enabled)
        }
        .onChange(of: progress.musicEnabled) { _, enabled in
            AudioManager.shared.setMusicEnabled(enabled)
        }
        .onChange(of: scenePhase) { _, nextPhase in
            if nextPhase != .active { game.cancelAim() }
            AudioManager.shared.setActive(nextPhase == .active)
        }
    }

    private func open(_ route: Route) {
        AudioManager.shared.play(.tap)
        path.append(route)
    }

    /// 开始某一关：先检查解锁状态，再装填模型并把导航切到游戏页。
    private func startLevel(_ number: Int, carryingScore: Int = 0) {
        guard progress.isUnlocked(number) else { return }
        AudioManager.shared.play(.tap)
        game.startLevel(number, carryingScore: carryingScore)
        path = [.game]
    }

    private func retryLevel() {
        AudioManager.shared.play(.tap)
        game.retryLevel()
        path = [.game]
    }

    /// 通关时写入本机纪录（星级与最高分），失败不写入。
    private func recordResult(_ result: GameResult) {
        if result.didClear {
            progress.recordCompletion(
                level: result.levelNumber, score: result.levelScore, stars: result.stars
            )
        }
    }

    private func showMenu() {
        AudioManager.shared.play(.tap)
        game.cancelAim()
        path.removeAll()
    }

    private func showLevelSelect() {
        AudioManager.shared.play(.tap)
        path = [.levels]
    }
}
