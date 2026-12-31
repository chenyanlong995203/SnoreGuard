import AVFoundation
import Foundation
import SwiftUI

/// 最近 12 秒 PCM 环形缓冲，用于在打鼾事件结束时裁切"事件前后"音频
private final class PCMRingBuffer {
    private let capacity: Int
    private var storage: [Float]
    private var writeIndex = 0
    private var totalWritten = 0
    private let lock = NSLock()

    init(capacity: Int) {
        self.capacity = capacity
        self.storage = [Float](repeating: 0, count: capacity)
    }

    func append(_ chunk: [Float]) {
        lock.lock(); defer { lock.unlock() }
        for sample in chunk {
            storage[writeIndex] = sample
            writeIndex = (writeIndex + 1) % capacity
            totalWritten += 1
        }
    }

    /// 取「距今 fromSecondsAgo ~ toSecondsAgo」之间的样本（from < to）
    func extract(fromSecondsAgo: Double, toSecondsAgo: Double, sampleRate: Double) -> [Float] {
        lock.lock(); defer { lock.unlock() }
        let usable = min(totalWritten, capacity)
        let startOffset = max(0, usable - Int(toSecondsAgo * sampleRate))
        let endOffset = min(usable, usable - Int(fromSecondsAgo * sampleRate))
        guard endOffset > startOffset else { return [] }
        var result: [Float] = []
        result.reserveCapacity(endOffset - startOffset)
        for i in startOffset..<endOffset {
            let absolute = totalWritten - usable + i
            result.append(storage[absolute % capacity])
        }
        return result
    }

    func clear() {
        lock.lock(); defer { lock.unlock() }
        storage = [Float](repeating: 0, count: capacity)
        writeIndex = 0
        totalWritten = 0
    }
}

/// 实时睡眠音频监测器：采集 → 打鼾识别 → 时间戳记录 → 片段落盘 → 生成会话
@MainActor
final class SleepAudioMonitor: ObservableObject {
    @Published private(set) var isMonitoring = false
    @Published private(set) var currentDB: Double = 0
    @Published private(set) var isSnoringNow = false
    @Published private(set) var snoreCount = 0
    @Published private(set) var peakDB: Double = 0
    @Published private(set) var recentEvents: [SnoreEvent] = []
    @Published private(set) var elapsed: TimeInterval = 0
    @Published var errorMessage: String?

    private let engine = AVAudioEngine()
    private var detector: SnoreDetector?
    private let ring = PCMRingBuffer(capacity: 44100 * 12) // 最近 12 秒
    private var keepAlivePlayer: AVAudioPlayer?

    private var startDate: Date?
    private var events: [SnoreEvent] = []
    private var samples: [LevelSample] = []
    private var minuteStamp: Int?
    private var minuteMaxDB: Double = 0
    private var minuteHasSnore = false
    private var tickTimer: Timer?
    private var clipDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("SnoreClips", isDirectory: true)
    }

    // MARK: - 权限（仅在用户点击「开始睡眠」后调用）
    func requestMicrophonePermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    // MARK: - 开始监测
    func start() async throws {
        guard !isMonitoring else { return }
        errorMessage = nil

        try FileManager.default.createDirectory(at: clipDirectory, withIntermediateDirectories: true)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default,
                                options: [.allowBluetooth, .defaultToSpeaker, .mixWithOthers])
        try session.setActive(true)

        // 0.3 秒全静音循环音频：配合 UIBackgroundModes=audio 维持锁屏后台采集
        try startSilentKeepAlive()

        let input = engine.inputNode
        let format = input.inputFormat(forBus: 0)
        detector = SnoreDetector(sampleRate: format.sampleRate)
        ring.clear()

        events = []
        samples = []
        minuteStamp = nil
        minuteMaxDB = 0
        minuteHasSnore = false
        snoreCount = 0
        peakDB = 0
        recentEvents = []
        currentDB = 0
        isSnoringNow = false
        startDate = Date()

        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard let self, let detector = self.detector else { return }
            guard let channelData = buffer.floatChannelData else { return }
            let frames = Int(buffer.frameLength)
            let pcm = Array(UnsafeBufferPointer(start: channelData[0], count: frames))
            let frameDate = Date()
            let rate = format.sampleRate

            self.ring.append(pcm)
            Task {
                let output = await detector.consume(pcm, sampleRate: rate, at: frameDate)
                await self.handle(output: output, frameEnd: frameDate.addingTimeInterval(Double(frames) / rate))
            }
        }

        engine.prepare()
        try engine.start()
        isMonitoring = true

        tickTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let start = self.startDate else { return }
                self.elapsed = Date().timeIntervalSince(start)
            }
        }
    }

    // MARK: - 停止监测并返回完整会话
    func stop() async -> SleepSession? {
        guard isMonitoring, let start = startDate else { return nil }
        isMonitoring = false
        tickTimer?.invalidate()
        tickTimer = nil

        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        keepAlivePlayer?.stop()
        keepAlivePlayer = nil
        try? AVAudioSession.sharedInstance().setActive(false)

        let end = Date()
        var finalCandidates = await detector?.flush() ?? []
        // flush 中的候选时间早于 end，需补录音频片段
        for candidate in finalCandidates {
            let event = await makeEvent(from: candidate, captureEnd: end)
            events.append(event)
            peakDB = max(peakDB, event.peakDB)
        }
        recentEvents = Array(events.suffix(3).reversed())
        finalCandidates.removeAll()
        detector = nil

        flushMinuteBucket(at: end)
        events.sort { $0.startDate < $1.startDate }
        samples.sort { $0.date < $1.date }

        return SleepSession(id: UUID(), startDate: start, endDate: end,
                            events: events, samples: samples)
    }

    // MARK: - 处理每帧检测结果
    private func handle(output: DetectionOutput, frameEnd: Date) async {
        currentDB = output.frame.db
        isSnoringNow = output.frame.isSnoring

        for candidate in output.completedCandidates {
            let event = await makeEvent(from: candidate, captureEnd: frameEnd)
            events.append(event)
            snoreCount = events.count
            peakDB = max(peakDB, event.peakDB)
            recentEvents = Array(events.suffix(3).reversed())
        }

        accumulateMinute(db: output.frame.db, isSnore: output.frame.isSnoring, at: frameEnd)
    }

    private func accumulateMinute(db: Double, isSnore: Bool, at date: Date) {
        let stamp = Int(date.timeIntervalSinceReferenceDate / 60)
        if minuteStamp == nil {
            minuteStamp = stamp
            minuteMaxDB = db
            minuteHasSnore = isSnore
            return
        }
        if stamp != minuteStamp {
            flushMinuteBucket(at: date)
            minuteStamp = stamp
            minuteMaxDB = db
            minuteHasSnore = isSnore
        } else {
            minuteMaxDB = max(minuteMaxDB, db)
            minuteHasSnore = minuteHasSnore || isSnore
        }
    }

    private func flushMinuteBucket(at date: Date) {
        guard let stamp = minuteStamp else { return }
        let bucketDate = Date(timeIntervalSinceReferenceDate: Double(stamp) * 60 + 30)
        samples.append(LevelSample(date: bucketDate, db: minuteMaxDB, isSnore: minuteHasSnore))
        minuteStamp = nil
        minuteMaxDB = 0
        minuteHasSnore = false
    }

    /// 从环形缓冲裁出「开始前1.5s ~ 结束后1.0s」并写 WAV
    private func makeEvent(from candidate: SnoreCandidate, captureEnd: Date) async -> SnoreEvent {
        let fromAgo = max(0, captureEnd.timeIntervalSince(candidate.endDate) - 1.0)
        let toAgo = max(fromAgo + 0.2, captureEnd.timeIntervalSince(candidate.startDate) + 1.5)
        let rate = engine.inputNode.inputFormat(forBus: 0).sampleRate
        let clip = ring.extract(fromSecondsAgo: fromAgo, toSecondsAgo: toAgo, sampleRate: rate)

        var fileName: String?
        if !clip.isEmpty {
            let name = String(format: "snore_%.0f.wav", candidate.startDate.timeIntervalSince1970 * 1000)
            let url = clipDirectory.appendingPathComponent(name)
            if writeWAV(clip, sampleRate: rate, to: url) {
                fileName = name
            }
        }
        return SnoreEvent(id: UUID(), startDate: candidate.startDate, endDate: candidate.endDate,
                          duration: candidate.endDate.timeIntervalSince(candidate.startDate),
                          peakDB: candidate.peakDB, avgDB: candidate.avgDB,
                          lowFreqRatio: candidate.lowFreqRatio, audioFileName: fileName)
    }

    private func writeWAV(_ samples: [Float], sampleRate: Double, to url: URL) -> Bool {
        let byteCount = samples.count * 2
        let rate = UInt32(sampleRate)
        var data = Data()
        data.append(contentsOf: Array("RIFF".utf8))
        appendLittleEndian(UInt32(36 + byteCount), to: &data)
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        appendLittleEndian(UInt32(16), to: &data)      // PCM fmt chunk size
        appendLittleEndian(UInt16(1), to: &data)       // PCM format
        appendLittleEndian(UInt16(1), to: &data)       // mono
        appendLittleEndian(rate, to: &data)
        appendLittleEndian(rate * 2, to: &data)        // byte rate
        appendLittleEndian(UInt16(2), to: &data)       // block align
        appendLittleEndian(UInt16(16), to: &data)      // bits per sample
        data.append(contentsOf: Array("data".utf8))
        appendLittleEndian(UInt32(byteCount), to: &data)

        for s in samples {
            let clamped = max(-1, min(1, s))
            let int16 = Int16(clamped * 32767)
            appendLittleEndian(int16, to: &data)
        }
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            errorMessage = "录音片段保存失败：\(error.localizedDescription)"
            return false
        }
    }

    private func appendLittleEndian<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var v = value
        withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
    }

    /// 静音循环音轨，用于维持 iOS 后台录音会话
    private func startSilentKeepAlive() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("silence_keepalive.wav")
        if !FileManager.default.fileExists(atPath: url.path) {
            let silence = [Float](repeating: 0, count: 4410)
            _ = writeWAV(silence, sampleRate: 44100, to: url)
        }
        let player = try AVAudioPlayer(contentsOf: url)
        player.numberOfLoops = -1
        player.volume = 0
        player.prepareToPlay()
        player.play()
        keepAlivePlayer = player
    }
}
