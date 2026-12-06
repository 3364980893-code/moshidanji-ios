import SwiftUI

/// 文化介绍与玩法说明：操作、目标与连击、石种与风力、星级、水墨器物出处。
struct AboutView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(ProjectInfo.title)
                        .font(InkTheme.display(.largeTitle))
                        .accessibilityAddTraits(.isHeader)
                    Text("国风弹射小游戏")
                        .font(.subheadline)
                        .foregroundStyle(InkTheme.grayInk)
                    Text("\(ProjectInfo.author)  \(ProjectInfo.studentID)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(InkTheme.grayInk)
                        .padding(.top, 3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                infoCard("操作", icon: "hand.draw",
                         "按住弹弓里的石子，朝目标反方向拉动。沿轨迹点调整角度与力度，松手发射。清除所有目标即可通过本关。")

                infoCard("目标与连击", icon: "scope",
                         "陶罐值 100 分，纸鸢值 150 分。双纹陶罐第一下只出现裂纹，再补一颗石子才能击碎，共值 200 分。木板挡住飞行路线，普通石与轻石会反弹，重墨石可以直接击碎。同一颗石子连续清除多个目标时，第二个起按 2 倍、3 倍计分。")

                infoCard("石子与风力", icon: "wind",
                         "可用石子随关卡解锁。重墨石更重、半径更大，下坠快且能砸碎木板；轻墨石更小，下坠慢，适合追击高处纸鸢。瞄准线会随所选石子与关卡风力变化，风向标显示当前风向。横屏可获得更大的操作区域。")

                infoCard("星级", icon: "star",
                         "通过关卡至少得一星。命中率达到 75% 或还有石子可得两星。命中率达到 75% 并至少剩两颗石子可得三星。")

                infoCard("水墨与器物", icon: "paintbrush.pointed",
                         "山水留白参考夏圭《山市晴岚》，陶罐釉色参考龙泉青釉，纸鸢轮廓参考潍坊风筝。两幅背景使用生成式图像，游戏实体由程序绘制，短音效由本机合成。")
            }
            .frame(maxWidth: 630)
            .frame(maxWidth: .infinity)
            .padding(19)
        }
        .foregroundStyle(InkTheme.ink)
        .background { InkPaper() }
        .navigationTitle("玩法说明与关于")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(InkTheme.paper, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private func infoCard(_ title: String, icon: String, _ explanation: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon)
                .font(InkTheme.display(.headline))
                .accessibilityAddTraits(.isHeader)
            Text(explanation)
                .font(.subheadline)
                .foregroundStyle(InkTheme.grayInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .modifier(InkSurface())
    }
}
