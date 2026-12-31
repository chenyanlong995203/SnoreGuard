import SwiftUI
import UIKit

/// 我的页：隐私、本地存储、权限与关于
struct ProfileView: View {
    @EnvironmentObject private var store: SleepStore
    @State private var showDeleteConfirm = false

    var body: some View {
        ZStack(alignment: .top) {
            NightSkyBackground(showMoon: false)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Grid.lg) {
                    Text("我的")
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.top, Grid.lg)
                        .padding(.horizontal, Grid.md)

                    GlassCard {
                        VStack(alignment: .leading, spacing: Grid.sm) {
                            Label("隐私与数据", systemImage: "hand.raised.fill")
                                .font(.headline)
                                .foregroundStyle(.white)
                            Text("所有鼾声音频与分析结果只保存在本机 Documents 目录，App 不含联网上传代码，也不接入第三方统计SDK。")
                                .font(.subheadline)
                                .foregroundStyle(Palette.textSecondary)
                            Text("录音片段超过 14 天会自动清理。")
                                .font(.caption)
                                .foregroundStyle(Palette.textTertiary)
                        }
                    }
                    .padding(.horizontal, Grid.md)

                    GlassCard {
                        VStack(alignment: .leading, spacing: Grid.md) {
                            Label("本地存储", systemImage: "internaldrive")
                                .font(.headline)
                                .foregroundStyle(.white)
                            HStack {
                                Text("睡眠记录")
                                Spacer()
                                Text("\(store.sessions.count) 条")
                                    .foregroundStyle(Palette.textSecondary)
                            }
                            .font(.subheadline)

                            HStack {
                                Text("录音片段占用")
                                Spacer()
                                Text(String(format: "%.1f MB", store.clipsSizeMB))
                                    .foregroundStyle(Palette.textSecondary)
                            }
                            .font(.subheadline)

                            Button(role: .destructive) {
                                showDeleteConfirm = true
                            } label: {
                                Text("清空全部记录与录音")
                                    .font(.subheadline.weight(.medium))
                                    .frame(maxWidth: .infinity, minHeight: Grid.hitTarget)
                                    .background(Color.red.opacity(0.14))
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .accessibilityLabel("清空全部记录与录音")
                        }
                    }
                    .padding(.horizontal, Grid.md)

                    GlassCard {
                        VStack(alignment: .leading, spacing: Grid.md) {
                            Label("权限与后台运行", systemImage: "mic.badge.gearshape")
                                .font(.headline)
                                .foregroundStyle(.white)
                            Text("麦克风权限仅在点击「开始睡眠」时申请。夜间锁屏持续监听依赖系统后台音频能力，期间状态栏会显示麦克风指示，属 iOS 正常行为。")
                                .font(.subheadline)
                                .foregroundStyle(Palette.textSecondary)
                            Button("打开系统设置") {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Palette.violetBright)
                            .frame(minHeight: Grid.hitTarget)
                            .accessibilityLabel("打开系统设置管理麦克风权限")
                        }
                    }
                    .padding(.horizontal, Grid.md)

                    GlassCard {
                        VStack(alignment: .leading, spacing: Grid.sm) {
                            Label("关于夜听", systemImage: "info.circle")
                                .font(.headline)
                                .foregroundStyle(.white)
                            Text("版本 1.0 · 端侧鼾声识别与睡眠报告")
                                .font(.subheadline)
                                .foregroundStyle(Palette.textSecondary)
                            Text("分贝值为麦克风估算，受手机型号、摆放距离与环境影响，请把它当作相对变化参考，而非专业声级计读数。本工具不构成医疗诊断。")
                                .font(.caption)
                                .foregroundStyle(Palette.textTertiary)
                        }
                    }
                    .padding(.horizontal, Grid.md)
                }
                .padding(.bottom, Grid.xxl)
            }
        }
        .confirmationDialog("确认清空全部数据？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("清空全部", role: .destructive) { store.deleteAll() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将删除全部睡眠记录和本地鼾声音频，且无法恢复。")
        }
    }
}
