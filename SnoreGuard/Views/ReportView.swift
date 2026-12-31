import SwiftUI
import UIKit

struct ReportView: View {
    @Binding var selection: AppTab
    @EnvironmentObject private var store: SleepStore
    @EnvironmentObject private var monitor: SleepAudioMonitor

    @State private var selectedDate: Date = Calendar.current.startOfDay(for: Date())
    @AppStorage("generatedReportDates") private var generatedDatesCSV: String = ""

    private var generatedDateSet: Set<String> {
        Set(generatedDatesCSV.split(separator: ",").map(String.init))
    }
    @State private var selectedClip: SnoreEvent?
    @State private var showShareSheet = false
    @State private var shareItems: [Any] = []
    @State private var showMonitoringHint = false

    private var dateKey: String {
        Self.keyFormatter.string(from: selectedDate)
    }

    private var recordedSession: SleepSession? {
        store.session(for: selectedDate)
    }

    private var isGenerated: Bool {
        recordedSession != nil && generatedDateSet.contains(dateKey)
    }

    private var isSample: Bool { !isGenerated }

    private var displaySession: SleepSession {
        recordedSession ?? .sample()
    }

    private var dateTitle: String {
        let f = DateFormatter()
        f.dateFormat = "M月d日"
        f.locale = Locale(identifier: "zh_CN_POSIX")
        return f.string(from: selectedDate)
    }

    private var weekdayTitle: String {
        let f = DateFormatter()
        f.dateFormat = "EEEE"
        f.locale = Locale(identifier: "zh_CN")
        return f.string(from: selectedDate)
    }

    var body: some View {
        ZStack(alignment: .top) {
            NightSkyBackground(showMoon: false)

            ScrollView(showsIndicators: false) {
                VStack(spacing: Grid.lg) {
                    dateNavigationBar

                    // 评分仪表 + 示例章
                    ZStack(alignment: .topTrailing) {
                        ScoreGaugeView(score: displaySession.score, duration: displaySession.duration)
                        if isSample {
                            Text("示例报告")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.red)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(.red, lineWidth: 2)
                                )
                                .rotationEffect(.degrees(12))
                                .padding(.trailing, Grid.md)
                                .padding(.top, Grid.xl)
                                .accessibilityLabel("当前显示的是示例报告")
                        }
                    }

                    // 睡眠回顾：分贝曲线
                    GlassCard {
                        VStack(alignment: .leading, spacing: Grid.md) {
                            Label("睡眠回顾", systemImage: "moon.stars.fill")
                                .font(.headline)
                                .foregroundStyle(Palette.textPrimary)
                            Text("看清整夜打鼾与声音变化")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.vertical, Grid.sm)
                                .frame(maxWidth: .infinity)
                                .background(Palette.sunkenFill)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                            NightDecibelChart(samples: displaySession.samples,
                                              events: displaySession.events,
                                              startDate: displaySession.startDate,
                                              endDate: displaySession.endDate)
                        }
                    }
                    .padding(.horizontal, Grid.md)

                    // 关键指标
                    HStack(spacing: Grid.sm) {
                        metricTile(title: "打鼾次数", value: "\(displaySession.snoreCount)", unit: "次")
                        metricTile(title: "最高鼾声", value: "\(Int(displaySession.maxDB))", unit: "dB")
                        metricTile(title: "每小时", value: String(format: "%.1f", displaySession.snorePerHour), unit: "次")
                    }
                    .padding(.horizontal, Grid.md)

                    // 生成 / 解锁报告动作区
                    generationCard

                    // 声音片段列表
                    if isGenerated, let real = recordedSession {
                        clipListSection(real)
                    }
                }
                .padding(.bottom, Grid.xxl)
            }
        }
        .sheet(item: $selectedClip) { event in
            let url = event.audioFileName.flatMap { store.clipURL(for: $0) }
            SnoreClipSheet(event: event, audioURL: isGenerated ? url : nil)
        }
        .sheet(isPresented: $showShareSheet) {
            ShareSheet(items: shareItems)
        }
        .alert("正在监测中", isPresented: $showMonitoringHint) {
            Button("去睡眠页结束监测", role: .none) { selection = .sleep }
            Button("知道了", role: .cancel) {}
        } message: {
            Text("请先回到「睡眠」页结束今晚监测，再生成完整报告。")
        }
    }

    // MARK: - 日期导航
    private var dateNavigationBar: some View {
        HStack(spacing: Grid.md) {
            Button {
                selectedDate = Calendar.current.date(byAdding: .day, value: -1, to: selectedDate) ?? selectedDate
            } label: {
                Image(systemName: "chevron.left")
                    .font(.headline)
                    .foregroundStyle(Palette.textPrimary)
                    .frame(width: Grid.hitTarget, height: Grid.hitTarget)
                    .background(Circle().fill(Palette.glassFill))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("前一天")

            Button {
                selectedDate = Calendar.current.startOfDay(for: Date())
            } label: {
                VStack(spacing: 2) {
                    HStack(spacing: 4) {
                        Text(dateTitle).font(.headline).foregroundStyle(.white)
                        Image(systemName: "chevron.down").font(.caption).foregroundStyle(.white)
                    }
                    Text(weekdayTitle).font(.caption).foregroundStyle(Palette.textSecondary)
                }
                .frame(minHeight: Grid.hitTarget)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(dateTitle) \(weekdayTitle)，点击回到今天")

            Button {
                selectedDate = Calendar.current.date(byAdding: .day, value: 1, to: selectedDate) ?? selectedDate
            } label: {
                Image(systemName: "chevron.right")
                    .font(.headline)
                    .foregroundStyle(Palette.textPrimary)
                    .frame(width: Grid.hitTarget, height: Grid.hitTarget)
                    .background(Circle().fill(Palette.glassFill))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("后一天")

            Spacer()

            Button {
                exportReport()
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: Grid.hitTarget, height: Grid.hitTarget)
                    .background(Circle().fill(Palette.glassFill))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("分享或导出报告")
        }
        .padding(.horizontal, Grid.md)
        .padding(.top, Grid.md)
    }

    // MARK: - 指标块
    private func metricTile(title: String, value: String, unit: String) -> some View {
        GlassCard {
            VStack(spacing: 4) {
                Text(title).font(.caption).foregroundStyle(Palette.textTertiary)
                HStack(alignment: .lastTextBaseline, spacing: 2) {
                    Text(value).font(.title2.weight(.bold)).foregroundStyle(.white)
                    Text(unit).font(.caption2).foregroundStyle(Palette.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 76)
        }
    }

    // MARK: - 生成 / 解锁报告卡片（对齐参考图底部解锁条）
    private var generationCard: some View {
        GlassCard {
            VStack(spacing: Grid.md) {
                HStack(spacing: Grid.sm) {
                    Image(systemName: isGenerated ? "checkmark.seal.fill" : "lock.fill")
                        .foregroundStyle(isGenerated ? Palette.calmMint : Palette.violetBright)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isGenerated ? "已生成你的专属报告" : "以上是示例报告")
                            .font(.caption)
                            .foregroundStyle(Palette.textSecondary)
                        Text(isGenerated ? "可回放每鼾声并导出分享" : "昨晚睡得怎么样？")
                            .font(.headline)
                            .foregroundStyle(.white)
                    }
                    Spacer()
                }

                if isGenerated {
                    HStack(spacing: Grid.sm) {
                        PrimaryVioletButton(title: "导出 / 分享报告", systemImage: "square.and.arrow.up") {
                            exportReport()
                        }
                    }
                } else if recordedSession != nil {
                    PrimaryVioletButton(title: "生成我的报告", systemImage: "sparkles") {
                        var set = generatedDateSet
                        set.insert(dateKey)
                        generatedDatesCSV = set.sorted().joined(separator: ",")
                    }
                } else {
                    PrimaryVioletButton(title: "开始睡眠监测", systemImage: "moon.fill") {
                        if monitor.isMonitoring {
                            showMonitoringHint = true
                        } else {
                            selection = .sleep
                        }
                    }
                }
            }
        }
        .padding(.horizontal, Grid.md)
    }

    // MARK: - 打鼾声音片段列表
    private func clipListSection(_ session: SleepSession) -> some View {
        VStack(alignment: .leading, spacing: Grid.sm) {
            Label("打鼾声音记录（\(session.events.count)）", systemImage: "waveform")
                .font(.headline)
                .foregroundStyle(Palette.textPrimary)
                .padding(.horizontal, Grid.md)

            if session.events.isEmpty {
                Text("本次监测未发现明显打鼾，整夜安静。")
                    .font(.subheadline)
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.horizontal, Grid.md)
            } else {
                ForEach(session.events) { event in
                    Button {
                        selectedClip = event
                    } label: {
                        HStack(spacing: Grid.md) {
                            Image(systemName: "play.circle.fill")
                                .font(.title2)
                                .foregroundStyle(Palette.violetBright)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.timeString)
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(.white)
                                Text("持续 \(Int(event.duration)) 秒 · \(event.audioFileName == nil ? "无音频" : "可回放")")
                                    .font(.caption)
                                    .foregroundStyle(Palette.textTertiary)
                            }
                            Spacer()
                            Text("\(Int(event.peakDB)) dB")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Palette.snoreWarm)
                        }
                        .padding(Grid.md)
                        .background(Palette.glassFill)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .frame(minHeight: Grid.hitTarget + 24)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, Grid.md)
                    .accessibilityLabel("\(event.timeString) 打鼾，\(Int(event.peakDB)) 分贝，点击回放")
                }
            }
        }
    }

    // MARK: - 导出报告（文本摘要 + 音频片段）
    private func exportReport() {
        guard let real = recordedSession else {
            shareItems = ["这是「夜听」的示例报告。完成一次真实睡眠监测后，可生成并导出含个人鼾声记录的完整报告。"]
            showShareSheet = true
            return
        }
        var items: [Any] = [real.summaryText]
        for event in real.events.prefix(10) {
            if let name = event.audioFileName {
                let url = store.clipURL(for: name)
                if FileManager.default.fileExists(atPath: url.path) {
                    items.append(url)
                }
            }
        }
        shareItems = items
        showShareSheet = true
    }

    private static let keyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "zh_CN_POSIX")
        return f
    }()
}

// MARK: - 系统分享面板
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
