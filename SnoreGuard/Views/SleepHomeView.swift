import SwiftUI

struct SleepHomeView: View {
    @Binding var selection: AppTab
    @EnvironmentObject private var monitor: SleepAudioMonitor
    @EnvironmentObject private var viewModel: MonitorViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("preferredAid") private var preferredAid = "whiteNoise"

    @State private var now = Date()
    private let clockTimer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    private var timeTitle: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        f.locale = Locale(identifier: "zh_CN_POSIX")
        let hour = Calendar.current.component(.hour, from: now)
        return f.string(from: now) + (hour < 12 ? " 上午" : (hour < 18 ? " 下午" : " 晚上"))
    }

    var body: some View {
        ZStack(alignment: .top) {
            NightSkyBackground(showMoon: !monitor.isMonitoring)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Grid.lg) {
                    // 顶部时间与夜间提示
                    VStack(alignment: .leading, spacing: Grid.sm) {
                        Text(timeTitle)
                            .font(.system(size: 40, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.textPrimary)
                            .accessibilityLabel("当前时间 \(timeTitle)")
                        Text("夜里醒来别急着看手机，亮光容易让人更清醒")
                            .font(.subheadline)
                            .foregroundStyle(Palette.textSecondary)
                    }
                    .padding(.top, Grid.xl)
                    .padding(.horizontal, Grid.md)

                    Spacer(minLength: monitor.isMonitoring ? 40 : 180)

                    if monitor.isMonitoring {
                        monitoringPanel
                    } else {
                        idlePanel
                    }
                }
                .padding(.bottom, Grid.xxl)
            }
        }
        .onReceive(clockTimer) { now = $0 }
        .alert("麦克风启动失败", isPresented: .constant(monitor.errorMessage != nil)) {
            Button("知道了", role: .cancel) { monitor.errorMessage = nil }
        } message: {
            Text(monitor.errorMessage ?? "")
        }
    }

    // MARK: - 未开始监测（对齐参考图 1）
    private var idlePanel: some View {
        VStack(spacing: Grid.lg) {
            GlassCard {
                HStack(alignment: .top, spacing: 0) {
                    QuickCircleButton(title: "睡眠体检", systemImage: "heart.text.square") {
                        selection = .health
                    }
                    Spacer()
                    QuickCircleButton(title: "查看报告", systemImage: "chart.bar.fill") {
                        selection = .report
                    }
                    Spacer()
                    QuickCircleButton(title: "开始助眠", systemImage: "headphones") {
                        preferredAid = "whiteNoise"
                        selection = .sleepAid
                    }
                }
                .padding(.vertical, Grid.sm)

                PrimaryVioletButton(title: "开始睡眠", systemImage: "moon.fill") {
                    viewModel.toggleMonitoring()
                }
                .padding(.top, Grid.sm)
            }
            .padding(.horizontal, Grid.md)

            // 今日专属音频
            VStack(alignment: .leading, spacing: Grid.md) {
                Label("今日专属音频", systemImage: "moon.stars.fill")
                    .font(.headline)
                    .foregroundStyle(Palette.textPrimary)
                    .padding(.horizontal, Grid.md)

                HStack(spacing: Grid.md) {
                    audioCard(title: "白噪音", subtitle: "粉红噪声 · 30 分钟", color: Palette.violetDeep,
                              aidKey: "whiteNoise")
                    audioCard(title: "助眠故事", subtitle: "舒缓入睡引导", color: Color(red: 0.29, green: 0.42, blue: 0.68),
                              aidKey: "story")
                }
                .padding(.horizontal, Grid.md)
            }
        }
    }

    private func audioCard(title: String, subtitle: String, color: Color, aidKey: String) -> some View {
        Button {
            preferredAid = aidKey
            selection = .sleepAid
        } label: {
            VStack(alignment: .leading, spacing: Grid.sm) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(color.opacity(0.75))
                    Image(systemName: aidKey == "whiteNoise" ? "waveform" : "book.closed.fill")
                        .font(.title)
                        .foregroundStyle(.white)
                }
                .frame(height: 76)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        Text(subtitle).font(.caption2).foregroundStyle(Palette.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "play.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.white)
                }
            }
            .padding(Grid.sm)
            .background(Palette.glassFill)
            .clipShape(RoundedRectangle(cornerRadius: Grid.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Grid.cardRadius, style: .continuous)
                    .stroke(Palette.glassStroke, lineWidth: 1)
            )
            .frame(minHeight: Grid.hitTarget + 80)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title)，\(subtitle)，点击播放")
    }

    // MARK: - 监测中实时状态
    private var monitoringPanel: some View {
        VStack(spacing: Grid.lg) {
            GlassCard {
                VStack(spacing: Grid.md) {
                    HStack {
                        Label("正在聆听夜间声音", systemImage: "mic.fill")
                            .font(.headline)
                            .foregroundStyle(Palette.textPrimary)
                        Spacer()
                        HStack(spacing: 6) {
                            Circle()
                                .fill(monitor.isSnoringNow ? Palette.snoreWarm : Palette.calmMint)
                                .frame(width: 8, height: 8)
                            Text(monitor.isSnoringNow ? "检测到鼾声" : "安静")
                                .font(.caption)
                                .foregroundStyle(Palette.textSecondary)
                        }
                        .accessibilityLabel(monitor.isSnoringNow ? "当前正在打鼾" : "当前安静")
                    }

                    // 实时分贝与波形
                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(String(format: "%.0f", monitor.currentDB))
                                .font(.system(size: 52, weight: .bold, design: .rounded))
                                .foregroundStyle(monitor.isSnoringNow ? Palette.snoreWarm : .white)
                            Text("估算分贝 dB")
                                .font(.caption)
                                .foregroundStyle(Palette.textTertiary)
                        }
                        Spacer()
                        LiveWaveform(db: monitor.currentDB, isSnoring: monitor.isSnoringNow)
                            .frame(width: 140, height: 56)
                    }
                    .accessibilityLabel("当前音量约 \(Int(monitor.currentDB)) 分贝")

                    Divider().background(Palette.glassStroke)

                    HStack {
                        statColumn(title: "已监测", value: formattedElapsed)
                        Spacer()
                        statColumn(title: "打鼾次数", value: "\(monitor.snoreCount) 次")
                        Spacer()
                        statColumn(title: "最高分贝", value: "\(Int(monitor.peakDB)) dB")
                    }
                    .padding(.vertical, 4)

                    PrimaryVioletButton(title: "结束睡眠", systemImage: "stop.fill", isActive: true) {
                        viewModel.toggleMonitoring()
                    }
                }
            }
            .padding(.horizontal, Grid.md)

            if monitor.snoreCount > 0 {
                VStack(alignment: .leading, spacing: Grid.sm) {
                    Text("最近记录的鼾声（实时时间戳）")
                        .font(.footnote)
                        .foregroundStyle(Palette.textSecondary)
                        .padding(.horizontal, Grid.md)
                    ForEach(monitor.recentEvents) { event in
                        HStack {
                            Image(systemName: "waveform.path.ecg")
                                .foregroundStyle(Palette.snoreWarm)
                            Text(event.timeString)
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(Palette.textPrimary)
                            Spacer()
                            Text(String(format: "%.0f dB · %.0f 秒", event.peakDB, event.duration))
                                .font(.caption)
                                .foregroundStyle(Palette.textSecondary)
                        }
                        .padding(.horizontal, Grid.md)
                        .padding(.vertical, Grid.sm)
                        .background(Palette.glassFill)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .padding(.horizontal, Grid.md)
                    }
                }
            }
        }
    }

    private func statColumn(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.headline).foregroundStyle(Palette.textPrimary)
            Text(title).font(.caption).foregroundStyle(Palette.textTertiary)
        }
    }

    private var formattedElapsed: String {
        let h = Int(monitor.elapsed / 3600)
        let m = Int(monitor.elapsed.truncatingRemainder(dividingBy: 3600) / 60)
        return h > 0 ? "\(h)小时\(m)分" : "\(m)分钟"
    }
}

// MARK: - 实时波形（不依赖第三方库）
struct LiveWaveform: View {
    let db: Double
    let isSnoring: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Canvas { context, size in
            let bars = 16
            let barW: CGFloat = 4
            let gap = (size.width - CGFloat(bars) * barW) / CGFloat(bars - 1)
            let level = min(1.0, max(0.08, (db - 20) / 60))
            for i in 0..<bars {
                let wave = 0.45 + 0.55 * abs(sin(Double(i) * 0.65 + level * 6))
                let h = max(4, size.height * level * CGFloat(wave))
                let rect = CGRect(x: CGFloat(i) * (barW + gap),
                                  y: (size.height - h) / 2, width: barW, height: h)
                context.fill(Path(roundedRect: rect, cornerRadius: 2),
                             with: .color(isSnoring ? Palette.snoreWarm : Palette.violetBright))
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: db)
        .accessibilityHidden(true)
    }
}
