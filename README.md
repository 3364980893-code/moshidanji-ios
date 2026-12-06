# 墨石弹记（SwiftUI iOS）

**刘泞玮　学号 1004246220**　部署目标 iOS 17.0，纯 SwiftUI，无第三方库、无 WebView。

## 仓库说明

本仓库用于在 GitHub Actions 的云端 macOS 模拟器上完成编译验证，并自动截取主菜单、选关、文化介绍三张界面图，录制一段启动演示视频。

- 工作流文件：`.github/workflows/ci.yml`
- 运行环境：`macos-14`（macOS Sonoma，预装 Xcode 16.2 / 15.4）
- 构建命令：

```sh
xcodebuild -project "墨石弹记.xcodeproj" -scheme "墨石弹记" \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
```

## CI 产物（Actions → 最新运行 → 构建产物）

| 文件 | 内容 |
| --- | --- |
| `menu.png` | 主菜单 |
| `level-select.png` | 选关卷轴（DEBUG 演示路由进入） |
| `about.png` | 文化介绍与玩法说明页 |
| `launch-demo.mp4` | 模拟器启动演示录屏 |
| `build.log` | 完整编译日志 |

## 边界说明

CI 环境前没有真人操作，无法完成拖拽瞄准、命中目标、通关结算等实操流程；关卡内实操画面与通关演示视频需要在可交互的 Mac（真机或云 Mac）上录制。

## 工程结构

```text
墨石弹记.xcodeproj/             Xcode 工程与共享运行方案
墨石弹记/
├── 墨石弹记App.swift            @main 入口
├── ContentView.swift            场景切换入口（NavigationStack + Route）
├── ProjectInfo.swift            作品名、姓名、学号
├── Game/                        规则配置、物理引擎、单局模型、Canvas 渲染
├── Services/                    音效合成、UserDefaults 存档
├── Views/                       主菜单、选关、游戏、结算、关于、主题
└── Assets.xcassets/             背景、图标、强调色
```

详细玩法、五关配置与录屏分镜见 `运行说明.md`。
