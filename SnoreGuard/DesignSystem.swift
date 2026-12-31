import SwiftUI

// MARK: - 语义化设计令牌（对齐夜空紫视觉体系）
enum Palette {
    // 背景层
    static let nightTop = Color("NightTop")           // #3B2F86 夜空紫
    static let nightMid = Color("NightMid")           // #1B153B 深空靛
    static let nightBottom = Color("NightBottom")     // #090812 深夜黑
    // 表面层
    static let glassFill = Color("GlassFill")         // 半透明白，玻璃卡片
    static let glassStroke = Color("GlassStroke")     // 卡片描边
    static let sunkenFill = Color("SunkenFill")       // 内嵌块
    // 品牌 / 强调
    static let violetDeep = Color("VioletDeep")       // #6C4BD8
    static let violetBright = Color("VioletBright")   // #9B7BFA
    static let snoreWarm = Color("SnoreWarm")         // #FF9A4D 鼾声峰值橙
    static let calmMint = Color("CalmMint")           // #7CE3C3 安静段青
    // 文本（与背景对比度 >= 4.5:1）
    static let textPrimary = Color("TextPrimary")     // #FFFFFF
    static let textSecondary = Color("TextSecondary") // #C6C0E0
    static let textTertiary = Color("TextTertiary")   // #9992BA
}

// MARK: - 8pt 网格
enum Grid {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
    static let xxl: CGFloat = 40
    static let hitTarget: CGFloat = 44
    static let cardRadius: CGFloat = 24
    static let pillRadius: CGFloat = 20
}

// MARK: - 可复用视觉组件
struct NightSkyBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var showMoon: Bool = true

    private let stars: [(x: CGFloat, y: CGFloat, r: CGFloat, o: Double)] = [
        (0.06, 0.24, 1.4, 0.55), (0.18, 0.13, 1.0, 0.40), (0.30, 0.31, 1.6, 0.50),
        (0.77, 0.16, 1.2, 0.60), (0.88, 0.28, 1.8, 0.45), (0.93, 0.10, 1.0, 0.35),
        (0.12, 0.41, 1.1, 0.30), (0.62, 0.08, 1.3, 0.45), (0.48, 0.19, 1.0, 0.35)
    ]

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Palette.nightTop, Palette.nightMid, Palette.nightBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            // 顶部柔光晕
            RadialGradient(
                colors: [Palette.violetDeep.opacity(0.55), .clear],
                center: .topLeading,
                startRadius: 0,
                endRadius: 340
            )
            .ignoresSafeArea()

            if showMoon {
                MoonIllustration()
                    .frame(width: 168, height: 168)
                    .position(x: UIScreen.main.bounds.width * 0.68, y: 210)
                    .opacity(0.92)
                    .accessibilityHidden(true)
            }

            ForEach(Array(stars.enumerated()), id: \.offset) { _, star in
                Circle()
                    .fill(Color.white.opacity(star.o))
                    .frame(width: star.r * 2, height: star.r * 2)
                    .position(
                        x: UIScreen.main.bounds.width * star.x,
                        y: UIScreen.main.bounds.height * star.y
                    )
                    .accessibilityHidden(true)
            }
        }
        .allowsHitTesting(false)
    }
}

/// 纯矢量月亮，无需外部图片资源
struct MoonIllustration: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(white: 0.97), Color(red: 0.82, green: 0.77, blue: 0.96),
                                 Color(red: 0.60, green: 0.52, blue: 0.83)],
                        center: .init(x: 0.36, y: 0.32),
                        startRadius: 8,
                        endRadius: 90
                    )
                )
                .shadow(color: Palette.violetBright.opacity(0.45), radius: 32)

            // 月海纹理
            Group {
                Ellipse().fill(Color.purple.opacity(0.16)).frame(width: 46, height: 32)
                    .offset(x: -22, y: -24)
                Circle().fill(Color.purple.opacity(0.13)).frame(width: 26, height: 26)
                    .offset(x: 24, y: -8)
                Ellipse().fill(Color.purple.opacity(0.14)).frame(width: 38, height: 24)
                    .offset(x: -6, y: 30)
                Circle().fill(Color.purple.opacity(0.10)).frame(width: 16, height: 16)
                    .offset(x: 30, y: 32)
            }
            .blur(radius: 2)

            Circle()
                .stroke(Color.white.opacity(0.28), lineWidth: 1)
        }
    }
}

struct GlassCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(Grid.md)
            .background(
                RoundedRectangle(cornerRadius: Grid.cardRadius, style: .continuous)
                    .fill(Palette.glassFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: Grid.cardRadius, style: .continuous)
                            .stroke(Palette.glassStroke, lineWidth: 1)
                    )
            )
    }
}

struct PrimaryVioletButton: View {
    let title: String
    let systemImage: String
    var isActive: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Grid.sm) {
                Image(systemName: systemImage)
                    .font(.title3.weight(.semibold))
                Text(title)
                    .font(.headline)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: Grid.hitTarget + 8)
            .background(
                LinearGradient(
                    colors: isActive
                        ? [Color.red.opacity(0.85), Color.orange.opacity(0.85)]
                        : [Palette.violetDeep, Palette.violetBright],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .clipShape(Capsule())
            .shadow(color: Palette.violetDeep.opacity(0.45), radius: 18, y: 8)
        }
        .buttonStyle(.plain)
        .frame(minHeight: Grid.hitTarget + 8)
        .accessibilityLabel(title)
    }
}

struct QuickCircleButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: Grid.sm) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(Palette.glassFill))
                    .overlay(Circle().stroke(Palette.glassStroke, lineWidth: 1))
                Text(title)
                    .font(.footnote)
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
            }
            .frame(minWidth: 72, minHeight: Grid.hitTarget + 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

// MARK: - 资产目录颜色（在 Assets.xcassets 中以 Named Color 配置）
// 若暂未建立 Assets.xcassets，可在 Assets.xcassets 中新建 Color Set：
// NightTop #3B2F86 / NightMid #1B153B / NightBottom #090812
// GlassFill #FFFFFF alpha 0.10 / GlassStroke #FFFFFF alpha 0.16 / SunkenFill #FFFFFF alpha 0.06
// VioletDeep #6C4BD8 / VioletBright #9B7BFA / SnoreWarm #FF9A4D / CalmMint #7CE3C3
// TextPrimary #FFFFFF / TextSecondary #C6C0E0 / TextTertiary #9992BA
