import SwiftUI

/// 半圆睡眠质量评分仪表（对齐参考图 2）
struct ScoreGaugeView: View {
    let score: Int
    let duration: TimeInterval

    private var durationText: String {
        let h = Int(duration / 3600)
        let m = Int(duration.truncatingRemainder(dividingBy: 3600) / 60)
        return "睡眠 \(h) 小时 \(m) 分"
    }

    var body: some View {
        ZStack {
            ArcShape(progress: 1)
                .stroke(Palette.violetDeep.opacity(0.28), style: StrokeStyle(lineWidth: 18, lineCap: .round))
            ArcShape(progress: CGFloat(score) / 100)
                .stroke(
                    LinearGradient(colors: [Palette.violetBright, Palette.violetDeep],
                                   startPoint: .leading, endPoint: .trailing),
                    style: StrokeStyle(lineWidth: 18, lineCap: .round)
                )
                .animation(.easeOut(duration: 0.8), value: score)

            VStack(spacing: Grid.sm) {
                Text("睡眠质量评分")
                    .font(.subheadline)
                    .foregroundStyle(Palette.textSecondary)
                Text("\(score)")
                    .font(.system(size: 76, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.textPrimary)
                    .accessibilityLabel("睡眠质量评分 \(score) 分")
                HStack(spacing: 6) {
                    Image(systemName: "bed.double.fill")
                        .font(.caption)
                    Text(durationText)
                        .font(.caption.weight(.medium))
                }
                .foregroundStyle(Palette.textPrimary)
                .padding(.horizontal, Grid.md)
                .padding(.vertical, Grid.sm)
                .background(Palette.sunkenFill)
                .clipShape(Capsule())
            }
            .offset(y: 24)
        }
        .frame(height: 230)
        .padding(.horizontal, Grid.md)
    }
}

/// 从左侧 180° 到右侧 0° 的上半圆弧
private struct ArcShape: Shape {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width / 2, rect.height) - 12
        let clamped = max(0.001, min(1, progress))
        path.addArc(center: center, radius: radius,
                    startAngle: .degrees(180),
                    endAngle: .degrees(180 + 180 * Double(clamped)),
                    clockwise: true)
        return path
    }
}

/// 整夜分贝曲线 + 打鼾峰值点（Canvas 自绘，无需第三方图表库）
struct NightDecibelChart: View {
    let samples: [LevelSample]
    let events: [SnoreEvent]
    let startDate: Date
    let endDate: Date

    private var totalDuration: TimeInterval {
        max(60, endDate.timeIntervalSince(startDate))
    }

    private var hourTicks: [Date] {
        let cal = Calendar.current
        var ticks: [Date] = []
        var cursor = cal.date(bySetting: .minute, value: 0, of: startDate) ?? startDate
        if cursor < startDate { cursor = cal.date(byAdding: .hour, value: 1, to: cursor) ?? startDate }
        while cursor <= endDate {
            ticks.append(cursor)
            guard let next = cal.date(byAdding: .hour, value: 2, to: cursor) else { break }
            cursor = next
        }
        return ticks
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Grid.sm) {
            HStack {
                Text("分贝变化")
                    .font(.caption)
                    .foregroundStyle(Palette.textTertiary)
                Spacer()
                HStack(spacing: 4) {
                    Circle().fill(Palette.snoreWarm).frame(width: 6, height: 6)
                    Text("打鼾峰值 · 分贝 dB")
                        .font(.caption)
                        .foregroundStyle(Palette.textTertiary)
                }
            }

            Canvas { context, size in
                let inset: CGFloat = 4
                let plot = CGRect(x: inset, y: 0, width: size.width - inset * 2, height: size.height - 24)
                let xFor: (Date) -> CGFloat = { date in
                    let t = date.timeIntervalSince(startDate) / totalDuration
                    return plot.minX + CGFloat(max(0, min(1, t))) * plot.width
                }
                let yFor: (Double) -> CGFloat = { db in
                    plot.maxY - CGFloat(max(0, min(100, db)) / 100) * plot.height
                }

                // 网格与刻度
                for db in [0.0, 25.0, 50.0, 75.0, 100.0] {
                    let y = yFor(db)
                    var line = Path()
                    line.move(to: CGPoint(x: plot.minX, y: y))
                    line.addLine(to: CGPoint(x: plot.maxX, y: y))
                    context.stroke(line, with: .color(Palette.textTertiary.opacity(0.25)),
                                   style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }

                // 折线与渐变面积
                let sorted = samples.sorted { $0.date < $1.date }
                if sorted.count >= 2 {
                    var line = Path()
                    line.move(to: CGPoint(x: xFor(sorted[0].date), y: yFor(sorted[0].db)))
                    for s in sorted.dropFirst() {
                        line.addLine(to: CGPoint(x: xFor(s.date), y: yFor(s.db)))
                    }
                    var area = line
                    area.addLine(to: CGPoint(x: xFor(sorted.last!.date), y: plot.maxY))
                    area.addLine(to: CGPoint(x: xFor(sorted[0].date), y: plot.maxY))
                    area.closeSubpath()
                    context.fill(area, with: .linearGradient(
                        Gradient(colors: [Palette.snoreWarm.opacity(0.32), Palette.snoreWarm.opacity(0.02)]),
                        startPoint: CGPoint(x: 0, y: plot.minY),
                        endPoint: CGPoint(x: 0, y: plot.maxY)))
                    context.stroke(line, with: .linearGradient(
                        Gradient(colors: [Palette.calmMint, Palette.snoreWarm]),
                        startPoint: CGPoint(x: plot.minX, y: 0),
                        endPoint: CGPoint(x: plot.maxX, y: 0)),
                        style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                }

                // 打鼾峰值点
                for event in events {
                    let p = CGPoint(x: xFor(event.startDate), y: yFor(event.peakDB))
                    context.fill(Circle().path(in: CGRect(x: p.x - 4.5, y: p.y - 4.5, width: 9, height: 9)),
                                 with: .color(Palette.snoreWarm))
                    context.stroke(Circle().path(in: CGRect(x: p.x - 4.5, y: p.y - 4.5, width: 9, height: 9)),
                                   with: .color(.white.opacity(0.85)), lineWidth: 1)
                }
            }
            .frame(height: 170)
            .accessibilityLabel("整夜分贝变化曲线，共 \(events.count) 个打鼾峰值")

            // 时间刻度
            HStack {
                ForEach(hourTicks.prefix(5), id: \.self) { date in
                    Text(Self.hourFormatter.string(from: date))
                        .font(.caption2)
                        .foregroundStyle(Palette.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private static let hourFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        f.locale = Locale(identifier: "zh_CN_POSIX")
        return f
    }()
}
