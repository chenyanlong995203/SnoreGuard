import SwiftUI

enum AppTab: Int, CaseIterable {
    case sleep = 0
    case report = 1
    case sleepAid = 2
    case health = 3
    case profile = 4

    var title: String {
        switch self {
        case .sleep: return "睡眠"
        case .report: return "报告"
        case .sleepAid: return "助眠"
        case .health: return "健康"
        case .profile: return "我的"
        }
    }

    var icon: String {
        switch self {
        case .sleep: return "moon.stars.fill"
        case .report: return "chart.bar.fill"
        case .sleepAid: return "headphones"
        case .health: return "heart.text.square"
        case .profile: return "person.fill"
        }
    }
}

struct RootTabView: View {
    @StateObject private var monitor = SleepAudioMonitor()
    @StateObject private var store = SleepStore()
    @StateObject private var viewModel = MonitorViewModel()
    @State private var selection: AppTab = .sleep

    var body: some View {
        TabView(selection: $selection) {
            SleepHomeView(selection: $selection)
                .tabItem { Label(AppTab.sleep.title, systemImage: AppTab.sleep.icon) }
                .tag(AppTab.sleep)

            ReportView(selection: $selection)
                .tabItem { Label(AppTab.report.title, systemImage: AppTab.report.icon) }
                .tag(AppTab.report)

            SleepAidView()
                .tabItem { Label(AppTab.sleepAid.title, systemImage: AppTab.sleepAid.icon) }
                .tag(AppTab.sleepAid)

            HealthView(selection: $selection)
                .tabItem { Label(AppTab.health.title, systemImage: AppTab.health.icon) }
                .tag(AppTab.health)

            ProfileView()
                .tabItem { Label(AppTab.profile.title, systemImage: AppTab.profile.icon) }
                .tag(AppTab.profile)
        }
        .tint(Palette.violetBright)
        .preferredColorScheme(.dark)
        .environmentObject(monitor)
        .environmentObject(store)
        .environmentObject(viewModel)
        .onAppear {
            viewModel.bind(monitor: monitor, store: store)
            let appearance = UITabBarAppearance()
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = UIColor(red: 0.035, green: 0.031, blue: 0.071, alpha: 1)
            UITabBar.appearance().standardAppearance = appearance
            if #available(iOS 15.0, *) {
                UITabBar.appearance().scrollEdgeAppearance = appearance
            }
        }
        .alert("需要麦克风权限", isPresented: $viewModel.showPermissionAlert) {
            Button("去设置", role: .none) {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("请在系统设置中允许「夜听」使用麦克风，以便在您点击开始睡眠后本地识别鼾声。音频不会上传。")
        }
        .confirmationDialog("结束今晚监测？", isPresented: $viewModel.showStopConfirm, titleVisibility: .visible) {
            Button("结束并保存记录") {
                Task { await viewModel.confirmStop() }
            }
            Button("继续监测", role: .cancel) {}
        } message: {
            Text("结束时会保存已记录的 \(monitor.snoreCount) 次打鼾声音片段，之后可在「报告」页选择生成完整报告。")
        }
        .sheet(isPresented: $viewModel.showReportAfterStop) {
            ReportReadySheet(session: viewModel.lastSavedSession, selection: $selection)
                .presentationDetents([.medium])
        }
    }
}

/// 监测结束后的"选择生成报告"弹层（可下滑关闭 / 点击取消）
struct ReportReadySheet: View {
    let session: SleepSession?
    @Binding var selection: AppTab
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: Grid.lg) {
            Spacer(minLength: Grid.sm)
            Image(systemName: "sparkles.moon.stars")
                .font(.system(size: 44))
                .foregroundStyle(Palette.violetBright)
                .accessibilityHidden(true)

            Text("昨晚睡眠已记录")
                .font(.title2.weight(.bold))
                .foregroundStyle(Palette.textPrimary)

            if let s = session {
                Text("共记录 \(s.snoreCount) 次打鼾 · 最长 \(Int(s.duration / 60)) 分钟监测")
                    .font(.subheadline)
                    .foregroundStyle(Palette.textSecondary)
            }

            PrimaryVioletButton(title: "生成睡眠报告", systemImage: "doc.text.magnifyingglass") {
                selection = .report
                dismiss()
            }

            Button("稍后再看") { dismiss() }
                .font(.footnote)
                .foregroundStyle(Palette.textTertiary)
                .frame(minHeight: Grid.hitTarget)
                .accessibilityLabel("稍后再看，关闭弹窗")
        }
        .padding(Grid.lg)
        .background(NightSkyBackground(showMoon: false))
        .presentationDragIndicator(.visible)
    }
}
