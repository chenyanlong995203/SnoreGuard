import Foundation
import SwiftUI

/// 单次打鼾事件（含真实绝对时间，跨午夜可正确排序）
struct SnoreEvent: Identifiable, Codable, Hashable {
    let id: UUID
    let startDate: Date          // 打鼾开始时刻（本地时区绝对时间）
    let endDate: Date            // 打鼾结束时刻
    let duration: TimeInterval   // 秒
    let peakDB: Double           // 估算峰值分贝 (dB SPL 近似值)
    let avgDB: Double            // 估算平均分贝
    let lowFreqRatio: Double     // 低频能量占比，用于区分环境噪声
    let audioFileName: String?   // 本地录音片段文件名（WAV）

    var timeString: String {
        Self.timeFormatter.string(from: startDate)
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        f.locale = Locale(identifier: "zh_CN_POSIX")
        return f
    }()
}

/// 每分钟一条的环境音量采样，用于整夜分贝曲线
struct LevelSample: Codable, Hashable {
    let date: Date
    let db: Double
    let isSnore: Bool
}

/// 一次完整睡眠监测记录
struct SleepSession: Identifiable, Codable, Hashable {
    let id: UUID
    let startDate: Date
    let endDate: Date
    var events: [SnoreEvent]
    var samples: [LevelSample]

    var duration: TimeInterval {
        max(0, endDate.timeIntervalSince(startDate))
    }

    var snoreCount: Int { events.count }

    var totalSnoreDuration: TimeInterval {
        events.reduce(0) { $0 + $1.duration }
    }

    var snorePerHour: Double {
        guard duration > 0 else { return 0 }
        return Double(snoreCount) / (duration / 3600)
    }

    var maxDB: Double {
        events.map(\.peakDB).max() ?? 0
    }

    var averageSnoreDB: Double {
        guard !events.isEmpty else { return 0 }
        return events.reduce(0) { $0 + $1.peakDB } / Double(events.count)
    }

    /// 睡眠质量评分（0-100，仅供参考，非医疗诊断）
    var score: Int {
        let hours = max(duration / 3600, 0.5)
        let density = snorePerHour
        let snoreRatio = duration > 0 ? totalSnoreDuration / duration : 0

        var value = 100.0
        value -= min(density * 3.2, 34)              // 鼾声频次
        value -= min(snoreRatio * 110, 18)           // 鼾声总占比
        value -= min(max(0, maxDB - 55) * 0.45, 14)  // 峰值响度
        if hours < 4 { value -= (4 - hours) * 3.5 }  // 睡眠时长不足
        return Int(max(35, min(100, value.rounded())))
    }

    var severity: SnoreSeverity {
        let d = snorePerHour
        if events.isEmpty || d < 3 { return .quiet }
        if d < 10 { return .mild }
        if d < 25 { return .moderate }
        return .significant
    }

    var summaryText: String {
        let dur = String(format: "%d 小时 %d 分", Int(duration / 3600), Int(duration.truncatingRemainder(dividingBy: 3600) / 60))
        return """
        夜听 · 睡眠与鼾声报告
        监测时间：\(Self.dateFormatter.string(from: startDate)) — \(Self.shortTimeFormatter.string(from: endDate))
        睡眠时长：\(dur)
        睡眠质量评分：\(score) 分（\(severity.title)）
        打鼾次数：\(snoreCount) 次（约 \(String(format: "%.1f", snorePerHour)) 次/小时）
        打鼾总时长：\(Int(totalSnoreDuration)) 秒
        最高鼾声：\(String(format: "%.0f", maxDB)) dB（估算值）
        说明：结果由手机麦克风本地分析得出，仅供自我观察，不构成医疗诊断。
        """
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        f.locale = Locale(identifier: "zh_CN_POSIX")
        return f
    }()

    private static let shortTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        f.locale = Locale(identifier: "zh_CN_POSIX")
        return f
    }()
}

enum SnoreSeverity: String {
    case quiet = "整夜安静"
    case mild = "轻度打鼾"
    case moderate = "中度打鼾"
    case significant = "明显打鼾"

    var title: String { rawValue }

    var advice: String {
        switch self {
        case .quiet:
            return "未检测到明显鼾声，继续保持规律作息与侧卧睡姿。"
        case .mild:
            return "偶有鼾声。建议侧卧、睡前避免饮酒与过度疲劳，持续观察。"
        case .moderate:
            return "鼾声较频繁。若伴张口呼吸或晨起口干，可考虑调整睡姿并留意体重管理。"
        case .significant:
            return "鼾声明显。若家人观察到呼吸暂停、憋醒，或白天嗜睡，建议到呼吸科/睡眠门诊评估。"
        }
    }

    var color: Color {
        switch self {
        case .quiet: return Palette.calmMint
        case .mild: return Palette.violetBright
        case .moderate: return Palette.snoreWarm
        case .significant: return Color.red
        }
    }
}

/// 演示用示例报告（未监测前展示）
extension SleepSession {
    static func sample(calendar: Calendar = .current) -> SleepSession {
        let cal = calendar
        let now = Date()
        let start = cal.date(bySettingHour: 23, minute: 0, second: 0, of: now)!
            .addingTimeInterval(-86400)
        let end = start.addingTimeInterval(7 * 3600 + 5 * 60)
        let baseSamples: [(Double, Double, Bool)] = [
            (0, 6, false), (30, 8, false), (60, 7, false), (90, 9, false),
            (120, 12, false), (150, 25, true), (180, 55, true), (210, 42, true),
            (240, 72, true), (270, 54, true), (300, 70, true), (330, 32, true),
            (360, 18, false), (390, 11, false), (420, 9, false)
        ]
        let samples = baseSamples.map { minute, db, isSnore in
            LevelSample(date: start.addingTimeInterval(minute * 60), db: db, isSnore: isSnore)
        }
        let events: [SnoreEvent] = [(150, 25, 56), (180, 55, 71), (240, 72, 74), (270, 54, 62), (300, 70, 72)].map { minute, db, peak in
            let s = start.addingTimeInterval(minute * 60)
            return SnoreEvent(id: UUID(), startDate: s, endDate: s.addingTimeInterval(18),
                              duration: 18, peakDB: Double(peak), avgDB: Double(db),
                              lowFreqRatio: 0.78, audioFileName: nil)
        }
        return SleepSession(id: UUID(), startDate: start, endDate: end,
                            events: events, samples: samples)
    }
}
