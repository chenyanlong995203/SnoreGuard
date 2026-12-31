import Foundation
import SwiftUI

/// 监测流程协调：权限请求（上下文驱动）→ 开始/停止 → 保存会话
@MainActor
final class MonitorViewModel: ObservableObject {
    private var monitor: SleepAudioMonitor?
    private var store: SleepStore?

    @Published var showPermissionAlert = false
    @Published var showStopConfirm = false
    @Published var showReportAfterStop = false
    @Published var lastSavedSession: SleepSession?

    func bind(monitor: SleepAudioMonitor, store: SleepStore) {
        self.monitor = monitor
        self.store = store
    }

    var isMonitoring: Bool { monitor?.isMonitoring ?? false }

    func toggleMonitoring() {
        guard let monitor else { return }
        if monitor.isMonitoring {
            showStopConfirm = true
        } else {
            Task { await beginMonitoring() }
        }
    }

    private func beginMonitoring() async {
        guard let monitor else { return }
        // 权限只在用户点击「开始睡眠」时请求，不在 App 启动时请求
        let granted = await monitor.requestMicrophonePermission()
        guard granted else {
            showPermissionAlert = true
            return
        }
        do {
            try await monitor.start()
        } catch {
            monitor.errorMessage = "无法启动麦克风：\(error.localizedDescription)"
        }
    }

    func confirmStop() async {
        showStopConfirm = false
        guard let monitor, let store else { return }
        guard let session = await monitor.stop() else { return }
        store.save(session)
        lastSavedSession = session
        showReportAfterStop = true
    }
}
