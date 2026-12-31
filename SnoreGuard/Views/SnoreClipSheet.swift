import AVFoundation
import SwiftUI

/// 单次鼾声音频回放弹层（可下滑关闭，带明确"关闭"按钮）
struct SnoreClipSheet: View {
    let event: SnoreEvent
    let audioURL: URL?
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVAudioPlayer?
    @State private var isPlaying = false
    private let playbackPoll = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: Grid.lg) {
            Spacer(minLength: Grid.sm)
            Capsule().fill(Palette.glassStroke).frame(width: 40, height: 5)

            VStack(spacing: Grid.sm) {
                Text("打鼾声音片段")
                    .font(.headline)
                    .foregroundStyle(Palette.textPrimary)
                Text(event.timeString)
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text(String(format: "峰值 %.0f dB · 持续 %.0f 秒", event.peakDB, event.duration))
                    .font(.subheadline)
                    .foregroundStyle(Palette.textSecondary)
            }

            ClipWaveform(peakDB: event.peakDB)
                .frame(height: 80)
                .padding(.horizontal, Grid.lg)

            if let url = audioURL {
                Button {
                    togglePlay(url: url)
                } label: {
                    HStack(spacing: Grid.sm) {
                        Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.title)
                        Text(isPlaying ? "暂停回放" : "播放这段鼾声")
                            .font(.headline)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: Grid.hitTarget + 8)
                    .background(Palette.violetDeep)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isPlaying ? "暂停回放" : "播放这段鼾声")
            } else {
                Text("这是示例报告，无对应音频。开始睡眠监测后，每段鼾声都会自动保存声音片段。")
                    .font(.footnote)
                    .foregroundStyle(Palette.textTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Grid.md)
            }

            Button("关闭", role: .cancel) {
                stopPlayback()
                dismiss()
            }
            .frame(minHeight: Grid.hitTarget)
            .foregroundStyle(Palette.textSecondary)
        }
        .padding(Grid.lg)
        .background(NightSkyBackground(showMoon: false))
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .onReceive(playbackPoll) { _ in
            if isPlaying && player?.isPlaying != true { isPlaying = false }
        }
        .onDisappear { stopPlayback() }
    }

    private func togglePlay(url: URL) {
        if isPlaying {
            stopPlayback()
            return
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            let p = try AVAudioPlayer(contentsOf: url)
            p.volume = 1.0
            p.prepareToPlay()
            if p.play() {
                player = p
                isPlaying = true
            }
        } catch {
            isPlaying = false
        }
    }

    private func stopPlayback() {
        player?.stop()
        player = nil
        isPlaying = false
    }
}

private struct ClipWaveform: View {
    let peakDB: Double

    var body: some View {
        Canvas { context, size in
            let bars = 32
            let w: CGFloat = 4
            let gap = (size.width - CGFloat(bars) * w) / CGFloat(bars - 1)
            let intensity = min(1, max(0.2, (peakDB - 30) / 50))
            for i in 0..<bars {
                let envelope = sin(Double(i) / Double(bars) * .pi)
                let jitter = 0.5 + 0.5 * abs(sin(Double(i) * 1.7))
                let h = max(6, size.height * CGFloat(envelope) * intensity * CGFloat(jitter))
                let rect = CGRect(x: CGFloat(i) * (w + gap), y: (size.height - h) / 2, width: w, height: h)
                context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(Palette.snoreWarm))
            }
        }
        .accessibilityHidden(true)
    }
}
