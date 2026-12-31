import SwiftUI

/// 健康页：鼾声趋势、自查提示与就医建议（明确非医疗诊断）
struct HealthView: View {
    @Binding var selection: AppTab
    @EnvironmentObject private var store: SleepStore

    @State private var checkedRisk: Set<Int> = []

    private let riskItems = [
        "鼾声响亮，隔着房门也能听见",
        "白天容易困倦、晨起头痛",
        "家人曾观察到睡眠中呼吸停顿",
        "有高血压或体重明显超标"
    ]

    private var recent: [SleepSession] {
        Array(store.sessions.suffix(7))
    }

    var body: some View {
        ZStack(alignment: .top) {
            NightSkyBackground(showMoon: false)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Grid.lg) {
                    Text("健康")
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.top, Grid.lg)
                        .padding(.horizontal, Grid.md)

                    // 鼾声趋势
                    GlassCard {
                        VStack(alignment: .leading, spacing: Grid.md) {
                            Label("近 7 次鼾声频率", systemImage: "chart.bar.fill")
                                .font(.headline)
                                .foregroundStyle(.white)
                            if recent.isEmpty {
                                Text("还没有监测记录。完成一次睡眠监测后，这里会显示每小时打鼾次数的变化趋势。")
                                    .font(.subheadline)
                                    .foregroundStyle(Palette.textSecondary)
                                Button("去开始睡眠") { selection = .sleep }
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Palette.violetBright)
                                    .frame(minHeight: Grid.hitTarget)
                            } else {
                                TrendBars(densities: recent.map(\.snorePerHour))
                                    .frame(height: 120)
                                    .accessibilityLabel("最近 \(recent.count) 次监测的每小时打鼾次数柱状图")
                                Text("单位：次 / 小时")
                                    .font(.caption)
                                    .foregroundStyle(Palette.textTertiary)
                            }
                        }
                    }
                    .padding(.horizontal, Grid.md)

                    // 最新建议
                    GlassCard {
                        VStack(alignment: .leading, spacing: Grid.sm) {
                            Label("睡眠建议", systemImage: "heart.text.square")
                                .font(.headline)
                                .foregroundStyle(.white)
                            Text(store.latestSession?.severity.advice
                                 ?? "建议保持固定作息、侧卧睡姿，睡前 3 小时避免饮酒与剧烈运动。开启夜间监测可了解自己的鼾声规律。")
                                .font(.subheadline)
                                .foregroundStyle(Palette.textSecondary)
                        }
                    }
                    .padding(.horizontal, Grid.md)

                    // 自查清单
                    GlassCard {
                        VStack(alignment: .leading, spacing: Grid.md) {
                            Label("鼾声风险自查", systemImage: "checklist")
                                .font(.headline)
                                .foregroundStyle(.white)
                            Text("勾选符合的情况，仅用于提醒是否值得就医评估，不构成诊断。")
                                .font(.caption)
                                .foregroundStyle(Palette.textTertiary)

                            ForEach(Array(riskItems.enumerated()), id: \.offset) { index, text in
                                Button {
                                    if checkedRisk.contains(index) {
                                        checkedRisk.remove(index)
                                    } else {
                                        checkedRisk.insert(index)
                                    }
                                } label: {
                                    HStack(spacing: Grid.sm) {
                                        Image(systemName: checkedRisk.contains(index) ? "checkmark.square.fill" : "square")
                                            .foregroundStyle(checkedRisk.contains(index) ? Palette.violetBright : Palette.textTertiary)
                                        Text(text)
                                            .font(.footnote)
                                            .foregroundStyle(Palette.textPrimary)
                                            .multilineTextAlignment(.leading)
                                        Spacer()
                                    }
                                    .frame(minHeight: Grid.hitTarget)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(text)
                                .accessibilityAddTraits(checkedRisk.contains(index) ? [.isSelected] : [])
                            }

                            Text(checkedRisk.count >= 2
                                 ? "已符合 \(checkedRisk.count) 项，建议到呼吸科或睡眠门诊咨询医生。"
                                 : "已符合 \(checkedRisk.count) 项，暂未见明显高风险提示。")
                                .font(.footnote)
                                .foregroundStyle(checkedRisk.count >= 2 ? Palette.snoreWarm : Palette.calmMint)
                        }
                    }
                    .padding(.horizontal, Grid.md)

                    Text("免责声明：本 App 通过麦克风进行本地声音分析，分贝为估算值，不能替代多导睡眠监测（PSG）或医生诊断。")
                        .font(.caption2)
                        .foregroundStyle(Palette.textTertiary)
                        .padding(.horizontal, Grid.md)
                }
                .padding(.bottom, Grid.xxl)
            }
        }
    }
}

private struct TrendBars: View {
    let densities: [Double]

    var body: some View {
        Canvas { context, size in
            let maxV = max(5, densities.max() ?? 5)
            let count = max(1, densities.count)
            let gap: CGFloat = 10
            let barW = max(8, (size.width - gap * CGFloat(count - 1)) / CGFloat(count))
            for (i, v) in densities.enumerated() {
                let h = max(4, CGFloat(v / maxV) * (size.height - 16))
                let rect = CGRect(x: CGFloat(i) * (barW + gap),
                                  y: size.height - h, width: barW, height: h)
                context.fill(Path(roundedRect: rect, cornerRadius: 5),
                             with: .color(v >= 10 ? Palette.snoreWarm : Palette.violetBright))
            }
        }
        .accessibilityHidden(true)
    }
}
