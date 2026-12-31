import AVFoundation
import SwiftUI

/// 助眠页：本地生成粉红噪声 + 系统语音入睡引导，不依赖外部素材与网络
struct SleepAidView: View {
    @EnvironmentObject private var monitor: SleepAudioMonitor
    @AppStorage("preferredAid") private var preferredAid = "whiteNoise"

    @State private var isPlaying = false
    @State private var volume: Double = 0.45
    @State private var player: AVAudioPlayer?
    @State private var speech = AVSpeechSynthesizer()
    @State private var poll = Timer.publish(every: 0.3, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack(alignment: .top) {
            NightSkyBackground(showMoon: true)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Grid.lg) {
                    Text("助眠")
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.top, Grid.lg)
                        .padding(.horizontal, Grid.md)

                    Spacer(minLength: 140)

                    GlassCard {
                        VStack(spacing: Grid.md) {
                            Image(systemName: preferredAid == "whiteNoise" ? "waveform" : "book.closed.fill")
                                .font(.system(size: 48))
                                .foregroundStyle(Palette.violetBright)
                                .accessibilityHidden(true)

                            Text(preferredAid == "whiteNoise" ? "舒缓白噪音" : "助眠故事 · 入睡引导")
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(.white)

                            Text(preferredAid == "whiteNoise"
                                 ? "柔和粉红噪声，掩蔽环境突发声响"
                                 : "缓慢呼吸与放松引导，由系统语音本地朗读")
                                .font(.subheadline)
                                .foregroundStyle(Palette.textSecondary)
                                .multilineTextAlignment(.center)

                            HStack(spacing: Grid.md) {
                                ForEach([("whiteNoise", "白噪音"), ("story", "助眠故事")], id: \.0) { key, label in
                                    Button {
                                        stopAll()
                                        preferredAid = key
                                    } label: {
                                        Text(label)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(preferredAid == key ? .white : Palette.textSecondary)
                                            .padding(.horizontal, Grid.md)
                                            .frame(minHeight: Grid.hitTarget)
                                            .background(preferredAid == key ? Palette.violetDeep : Palette.sunkenFill)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("切换到\(label)")
                                }
                            }

                            PrimaryVioletButton(
                                title: isPlaying ? "停止播放" : "开始播放",
                                systemImage: isPlaying ? "stop.fill" : "play.fill"
                            ) {
                                isPlaying ? stopAll() : startPlayback()
                            }

                            HStack(spacing: Grid.sm) {
                                Image(systemName: "speaker.fill").foregroundStyle(Palette.textTertiary)
                                Slider(value: $volume, in: 0...1)
                                    .tint(Palette.violetBright)
                                    .accessibilityLabel("助眠音量")
                                Image(systemName: "speaker.wave.3.fill").foregroundStyle(Palette.textTertiary)
                            }
                        }
                    }
                    .padding(.horizontal, Grid.md)

                    if monitor.isMonitoring {
                        Label("正在监测鼾声，建议关闭助眠音频以免干扰识别", systemImage: "info.circle")
                            .font(.footnote)
                            .foregroundStyle(Palette.snoreWarm)
                            .padding(.horizontal, Grid.md)
                    }
                }
                .padding(.bottom, Grid.xxl)
            }
        }
        .onReceive(poll) { _ in
            if isPlaying && preferredAid == "whiteNoise" && player?.isPlaying != true {
                isPlaying = false
            }
            if isPlaying && preferredAid == "story" && !speech.isSpeaking {
                isPlaying = false
            }
        }
        .onDisappear { stopAll() }
    }

    private func startPlayback() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            if preferredAid == "whiteNoise" {
                let url = try generatePinkNoiseLoop()
                let p = try AVAudioPlayer(contentsOf: url)
                p.numberOfLoops = -1
                p.volume = Float(volume)
                p.prepareToPlay()
                if p.play() {
                    player = p
                    isPlaying = true
                }
            } else {
                let utterance = AVSpeechUtterance(string: """
                    找一个舒服的姿势躺好，慢慢闭上眼睛。
                    吸气，数一、二、三、四；缓缓呼气，数一、二、三、四、五、六。
                    让肩膀放松，让下巴放松，把注意力放在平稳的呼吸上。
                    今晚不需要完成任何事，只需要安静地休息。
                    """)
                utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
                utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.72
                utterance.pitchMultiplier = 0.9
                utterance.volume = Float(volume)
                speech.speak(utterance)
                isPlaying = true
            }
        } catch {
            isPlaying = false
        }
    }

    private func stopAll() {
        player?.stop()
        player = nil
        if speech.isSpeaking { speech.stopSpeaking(at: .immediate) }
        isPlaying = false
    }

    /// 程序化生成 4 秒可无缝循环的粉红噪声 WAV（Voss-McCartney 简化滤波）
    private func generatePinkNoiseLoop() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pink_noise_loop.wav")
        if FileManager.default.fileExists(atPath: url.path) { return url }

        let rate = 22050
        let count = rate * 4
        var b0 = 0.0, b1 = 0.0, b2 = 0.0, b3 = 0.0, b4 = 0.0, b5 = 0.0, b6 = 0.0
        var data = Data()
        data.append(contentsOf: Array("RIFF".utf8))
        appendLE(UInt32(36 + count * 2), to: &data)
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        appendLE(UInt32(16), to: &data)
        appendLE(UInt16(1), to: &data)
        appendLE(UInt16(1), to: &data)
        appendLE(UInt32(rate), to: &data)
        appendLE(UInt32(rate * 2), to: &data)
        appendLE(UInt16(2), to: &data)
        appendLE(UInt16(16), to: &data)
        data.append(contentsOf: Array("data".utf8))
        appendLE(UInt32(count * 2), to: &data)

        for i in 0..<count {
            let white = Double.random(in: -1...1)
            b0 = 0.99886 * b0 + white * 0.0555179
            b1 = 0.99332 * b1 + white * 0.0750759
            b2 = 0.96900 * b2 + white * 0.1538520
            b3 = 0.86650 * b3 + white * 0.3104856
            b4 = 0.55000 * b4 + white * 0.5329522
            b5 = -0.7616 * b5 - white * 0.0168980
            let pink = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362) * 0.06
            b6 = white * 0.115926
            // 首尾淡入淡出，避免循环爆音
            let fade = min(1.0, Double(i) / 800, Double(count - i) / 800)
            let sample = Int16(max(-1, min(1, pink * fade)) * 32767)
            appendLE(sample, to: &data)
        }
        try data.write(to: url, options: .atomic)
        return url
    }

    private func appendLE<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var v = value
        withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
    }
}
