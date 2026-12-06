import SwiftUI

/// 全局配色、字体与关卡标题，集中维护国风视觉。
enum InkTheme {
    static let paper = Color(red: 0.97, green: 0.946, blue: 0.887)
    static let lightPaper = Color(red: 0.997, green: 0.984, blue: 0.952)
    static let ink = Color(red: 0.155, green: 0.216, blue: 0.181)
    static let grayInk = Color(red: 0.33, green: 0.38, blue: 0.33)
    static let porcelain = Color(red: 0.331, green: 0.477, blue: 0.403)
    static let cinnabar = Color(red: 0.52, green: 0.228, blue: 0.165)
    static let line = Color(red: 0.52, green: 0.482, blue: 0.382).opacity(0.27)
    static let gold = Color(red: 0.69, green: 0.447, blue: 0.204)

    static func stageLabel(_ number: Int) -> String {
        let labels = ["第一关", "第二关", "第三关", "第四关", "第五关"]
        return labels.indices.contains(number - 1) ? labels[number - 1] : "第\(number)关"
    }

    static func display(_ style: Font.TextStyle) -> Font {
        .system(style, design: .serif).weight(.semibold)
    }
}

/// 宣纸底色背景，铺满安全区。
struct InkPaper: View {
    var body: some View {
        LinearGradient(
            colors: [InkTheme.lightPaper, InkTheme.paper],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}

/// 宣纸卡片：浅色底 + 细墨线边框。
struct InkSurface: ViewModifier {
    var cornerRadius: CGFloat = 15

    func body(content: Content) -> some View {
        content
            .background(
                InkTheme.lightPaper,
                in: RoundedRectangle(cornerRadius: cornerRadius)
            )
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(InkTheme.line)
                    .allowsHitTesting(false)
            }
    }
}

/// 朱砂主按钮 / 宣纸次按钮的统一样式，按下时轻微变淡。
struct InkButtonStyle: ButtonStyle {
    var primary = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(primary ? .white : InkTheme.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .background(
                primary ? InkTheme.cinnabar : InkTheme.lightPaper,
                in: RoundedRectangle(cornerRadius: 10)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(primary ? Color.clear : InkTheme.line)
                    .allowsHitTesting(false)
            }
            .opacity(configuration.isPressed ? 0.74 : 1)
    }
}

/// 一至三星的星标，用于选关与结算。
struct InkStars: View {
    let count: Int
    var size: Font = .body

    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...3, id: \.self) { index in
                Image(systemName: index <= count ? "star.fill" : "star")
                    .foregroundStyle(index <= count ? InkTheme.gold : InkTheme.grayInk.opacity(0.46))
            }
        }
        .font(size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("三星中获得\(count)星")
    }
}

/// 小标题 + 数值的指标块，用于分数、石子与目标数。
struct InkMetric: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(InkTheme.grayInk)
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(InkTheme.ink)
        }
        .accessibilityElement(children: .combine)
    }
}
