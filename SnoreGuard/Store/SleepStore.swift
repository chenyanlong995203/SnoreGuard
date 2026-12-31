import Foundation
import SwiftUI

/// 本地数据存储：所有睡眠记录与鼾声音频仅保存在 iPhone 本机，不联网上传
@MainActor
final class SleepStore: ObservableObject {
    @Published private(set) var sessions: [SleepSession] = []

    private let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private var indexURL: URL { docs.appendingPathComponent("sessions.json") }
    private var clipDirectory: URL { docs.appendingPathComponent("SnoreClips", isDirectory: true) }

    init() {
        load()
        purgeOldClips()
    }

    var latestSession: SleepSession? { sessions.last }

    /// 按"起床日"归属报告（例如 23:00 入睡、次日 07:00 起床，算次日的报告）
    func session(for date: Date) -> SleepSession? {
        let cal = Calendar.current
        return sessions.first { cal.isDate($0.endDate, inSameDayAs: date) }
            ?? sessions.first { cal.isDate($0.startDate, inSameDayAs: date) }
    }

    func save(_ session: SleepSession) {
        sessions.removeAll { $0.id == session.id }
        sessions.append(session)
        sessions.sort { $0.startDate < $1.startDate }
        persist()
    }

    func delete(_ session: SleepSession) {
        for event in session.events {
            if let name = event.audioFileName {
                try? FileManager.default.removeItem(at: clipURL(for: name))
            }
        }
        sessions.removeAll { $0.id == session.id }
        persist()
    }

    func deleteAll() {
        for session in sessions {
            for event in session.events {
                if let name = event.audioFileName {
                    try? FileManager.default.removeItem(at: clipURL(for: name))
                }
            }
        }
        sessions.removeAll()
        persist()
    }

    func clipURL(for fileName: String) -> URL {
        clipDirectory.appendingPathComponent(fileName)
    }

    var clipsSizeMB: Double {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: clipDirectory, includingPropertiesForKeys: [.fileSizeKey]
        ) else { return 0 }
        let bytes = files.reduce(0) { sum, url in
            sum + ((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return Double(bytes) / 1024 / 1024
    }

    /// 自动清理超过 14 天的录音片段，避免占满手机存储
    func purgeOldClips(days: Int = 14) {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: clipDirectory, includingPropertiesForKeys: [.creationDateKey]
        ) else { return }
        let deadline = Date().addingTimeInterval(-Double(days) * 86400)
        for url in files {
            let created = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            if created < deadline {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([SleepSession].self, from: data) else { return }
        sessions = decoded.sorted { $0.startDate < $1.startDate }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(sessions) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }
}
