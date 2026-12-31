import Foundation

/// 一帧分析结果
struct DetectionFrame: Sendable {
    let db: Double
    let lowFreqRatio: Double
    let isSnoring: Bool
}

/// 检测到的打鼾段（音频由监测器从环形缓冲裁切落盘）
struct SnoreCandidate: Sendable {
    let startDate: Date
    let endDate: Date
    let peakDB: Double
    let avgDB: Double
    let lowFreqRatio: Double

    /// 合并相邻两段打鼾串
    func merged(with next: SnoreCandidate) -> SnoreCandidate {
        let total = max(0.001, endDate.timeIntervalSince(startDate)) +
                    max(0.001, next.endDate.timeIntervalSince(next.startDate))
        let w1 = endDate.timeIntervalSince(startDate) / total
        let w2 = 1 - w1
        return SnoreCandidate(
            startDate: startDate,
            endDate: next.endDate,
            peakDB: max(peakDB, next.peakDB),
            avgDB: avgDB * w1 + next.avgDB * w2,
            lowFreqRatio: lowFreqRatio * w1 + next.lowFreqRatio * w2
        )
    }
}

struct DetectionOutput: Sendable {
    let frame: DetectionFrame
    let completedCandidates: [SnoreCandidate]
}

/// 端侧实时鼾声检测器（Actor 隔离，保证音频线程与 UI 线程数据安全）
///
/// 原理（完全本地、无需联网或模型文件）：
/// 1. 短时 RMS → 近似 dB SPL（+75 dB 校准偏移，受机型与摆放影响，仅作相对参考）
/// 2. 一阶低通（~600 Hz）计算低频能量占比，区分低频鼾声与高频环境噪声
/// 3. 自适应噪底（仅向下慢速跟随），避免空调/风扇底噪被误判
/// 4. 状态机：超阈值持续 >= 0.35s 记为候选，间隔 <= 0.7s 的连续鼾声串自动合并
actor SnoreDetector {

    private let calibrationOffset: Double = 75.0
    private let minDbAbsolute: Double = 38.0
    private let minDbAboveFloor: Double = 12.0
    private let minLowFreqRatio: Double = 0.55
    private let minCandidateDuration: Double = 0.35
    private let maxCandidateDuration: Double = 8.0
    private let mergeGap: Double = 0.70
    private let lowPassAlpha: Float

    private var noiseFloor: Double = 26.0
    private var lowPassState: Float = 0

    private var activeStart: Date?
    private var activeLast: Date?
    private var activePeakDB: Double = 0
    private var activeDBSum: Double = 0
    private var activeFrameCount: Int = 0
    private var activeLowFreqSum: Double = 0

    private var pending: SnoreCandidate?

    init(sampleRate: Double = 44100) {
        let rc = 1.0 / (2 * .pi * 600.0)
        let dt = 1.0 / sampleRate
        self.lowPassAlpha = Float(dt / (rc + dt))
    }

    func consume(_ samples: [Float], sampleRate: Double, at frameDate: Date) -> DetectionOutput {
        guard !samples.isEmpty else {
            return DetectionOutput(frame: DetectionFrame(db: 0, lowFreqRatio: 0, isSnoring: false),
                                   completedCandidates: [])
        }

        var sumSq: Double = 0
        var lowSumSq: Double = 0
        var lp = lowPassState
        for s in samples {
            let x = s.isFinite ? s : 0
            sumSq += Double(x) * Double(x)
            lp = lp + lowPassAlpha * (x - lp)
            lowSumSq += Double(lp) * Double(lp)
        }
        lowPassState = lp

        let n = Double(samples.count)
        let rms = sqrt(sumSq / n)
        let lowRMS = sqrt(lowSumSq / n)
        let db = max(0, 20 * log10(max(rms, 1e-6)) + calibrationOffset)
        let ratio = rms > 1e-6 ? min(1.0, lowRMS / rms) : 0

        // 噪底只在更安静时缓慢跟随
        if db < noiseFloor + 3 {
            noiseFloor = noiseFloor * 0.995 + db * 0.005
        }

        let threshold = max(minDbAbsolute, noiseFloor + minDbAboveFloor)
        let isSnoreLike = db >= threshold && ratio >= minLowFreqRatio
        let frameEnd = frameDate.addingTimeInterval(n / sampleRate)

        var finished: [SnoreCandidate] = []

        if isSnoreLike {
            if activeStart == nil {
                activeStart = frameDate
                activePeakDB = db
                activeDBSum = db
                activeFrameCount = 1
                activeLowFreqSum = ratio
            } else {
                activePeakDB = max(activePeakDB, db)
                activeDBSum += db
                activeFrameCount += 1
                activeLowFreqSum += ratio
            }
            activeLast = frameEnd
        } else if let start = activeStart, let last = activeLast {
            let candidate = SnoreCandidate(
                startDate: start,
                endDate: last,
                peakDB: activePeakDB,
                avgDB: activeDBSum / Double(max(1, activeFrameCount)),
                lowFreqRatio: activeLowFreqSum / Double(max(1, activeFrameCount))
            )
            if last.timeIntervalSince(start) >= minCandidateDuration {
                finished.append(contentsOf: resolve(candidate))
            }
            resetActive()
        }

        // 超长持续声强制截断，防止持续噪声无限累积
        if let start = activeStart, let last = activeLast,
           last.timeIntervalSince(start) > maxCandidateDuration {
            let candidate = SnoreCandidate(
                startDate: start, endDate: last, peakDB: activePeakDB,
                avgDB: activeDBSum / Double(max(1, activeFrameCount)),
                lowFreqRatio: activeLowFreqSum / Double(max(1, activeFrameCount))
            )
            finished.append(contentsOf: resolve(candidate))
            resetActive()
        }

        return DetectionOutput(
            frame: DetectionFrame(db: db, lowFreqRatio: ratio, isSnoring: isSnoreLike),
            completedCandidates: finished
        )
    }

    /// 结束监测时冲刷尚未输出的最后一段
    func flush() -> [SnoreCandidate] {
        var result: [SnoreCandidate] = []
        if let start = activeStart, let last = activeLast,
           last.timeIntervalSince(start) >= minCandidateDuration {
            let candidate = SnoreCandidate(
                startDate: start, endDate: last, peakDB: activePeakDB,
                avgDB: activeDBSum / Double(max(1, activeFrameCount)),
                lowFreqRatio: activeLowFreqSum / Double(max(1, activeFrameCount))
            )
            result.append(contentsOf: resolve(candidate))
        }
        resetActive()
        if let p = pending {
            result.append(p)
            pending = nil
        }
        return result
    }

    private func resolve(_ candidate: SnoreCandidate) -> [SnoreCandidate] {
        if let p = pending,
           candidate.startDate.timeIntervalSince(p.endDate) <= mergeGap,
           candidate.endDate.timeIntervalSince(p.startDate) <= maxCandidateDuration {
            pending = p.merged(with: candidate)
            return []
        }
        var output: [SnoreCandidate] = []
        if let p = pending { output.append(p) }
        pending = candidate
        return output
    }

    private func resetActive() {
        activeStart = nil
        activeLast = nil
        activePeakDB = 0
        activeDBSum = 0
        activeFrameCount = 0
        activeLowFreqSum = 0
    }
}
