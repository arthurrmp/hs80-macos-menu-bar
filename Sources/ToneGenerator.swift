import AudioToolbox
import Foundation

enum SoundPreset: String, CaseIterable {
    case chime = "Chime"
    case pop = "Pop"
    case pulse = "Pulse"
    case bell = "Bell"
}

enum ToneGenerator {
    private static let sampleRate: Double = 44100

    static func createSystemSound(preset: SoundPreset, ascending: Bool) -> SystemSoundID {
        let samples: [Float]
        switch preset {
        case .chime:  samples = generateChime(ascending: ascending)
        case .pop:    samples = generatePop(ascending: ascending)
        case .pulse:  samples = generatePulse(ascending: ascending)
        case .bell:   samples = generateBell(ascending: ascending)
        }

        let wavData = createWAV(samples: samples, sampleRate: Int(sampleRate))
        let name = ascending ? "hs80_unmute_\(preset.rawValue).wav" : "hs80_mute_\(preset.rawValue).wav"
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(name)
        try? wavData.write(to: url)

        var soundID: SystemSoundID = 0
        AudioServicesCreateSystemSoundID(url as CFURL, &soundID)
        return soundID
    }

    // MARK: - Presets

    /// Two-tone ascending/descending chime (original)
    private static func generateChime(ascending: Bool) -> [Float] {
        let volume: Float = 0.3
        let freq1: Double = ascending ? 880 : 1320
        let freq2: Double = ascending ? 1320 : 880
        let noteDuration = 0.08
        let gap = 0.03
        let totalDuration = noteDuration * 2 + gap
        let totalSamples = Int(sampleRate * totalDuration)
        let note1Samples = Int(sampleRate * noteDuration)
        let gapSamples = Int(sampleRate * gap)

        var samples = [Float](repeating: 0, count: totalSamples)
        for i in 0..<totalSamples {
            let t = Double(i) / sampleRate
            if i < note1Samples {
                let env = envelope(i, note1Samples)
                samples[i] = Float(sin(2.0 * .pi * freq1 * t)) * env * volume
            } else if i < note1Samples + gapSamples {
                samples[i] = 0
            } else {
                let noteI = i - note1Samples - gapSamples
                let noteSamples = totalSamples - note1Samples - gapSamples
                let env = envelope(noteI, noteSamples)
                samples[i] = Float(sin(2.0 * .pi * freq2 * t)) * env * volume
            }
        }
        return samples
    }

    /// Short rounded pop — higher pitch for unmute
    private static func generatePop(ascending: Bool) -> [Float] {
        let volume: Float = 0.6
        let freq: Double = ascending ? 1000 : 700
        let duration = 0.09
        let totalSamples = Int(sampleRate * duration)

        var samples = [Float](repeating: 0, count: totalSamples)
        for i in 0..<totalSamples {
            let t = Double(i) / sampleRate
            let progress = Float(i) / Float(totalSamples)
            // Fast exponential decay
            let env = (1.0 - progress) * (1.0 - progress)
            samples[i] = Float(sin(2.0 * .pi * freq * t)) * env * volume
        }
        return samples
    }

    /// Soft low-frequency throb — like a heartbeat tick
    private static func generatePulse(ascending: Bool) -> [Float] {
        let volume: Float = 0.6
        let freq: Double = ascending ? 400 : 300
        let duration = 0.15
        let totalSamples = Int(sampleRate * duration)

        var samples = [Float](repeating: 0, count: totalSamples)
        for i in 0..<totalSamples {
            let t = Double(i) / sampleRate
            let progress = Double(i) / Double(totalSamples)
            // Smooth hump envelope: quick rise, gentle fall
            let env = Float(sin(progress * .pi)) * (1.0 - Float(progress) * 0.5)
            // Fundamental + soft sub-harmonic for warmth
            let sig = Float(sin(2.0 * .pi * freq * t)) + 0.3 * Float(sin(2.0 * .pi * freq * 0.5 * t))
            samples[i] = sig * env * volume
        }
        return samples
    }

    /// Clear bell ring with harmonics — like tapping a desk bell
    private static func generateBell(ascending: Bool) -> [Float] {
        let volume: Float = 0.25
        let fundamental: Double = ascending ? 1400 : 1000
        let duration = 0.2
        let totalSamples = Int(sampleRate * duration)

        var samples = [Float](repeating: 0, count: totalSamples)
        for i in 0..<totalSamples {
            let t = Double(i) / sampleRate
            let progress = Double(i) / Double(totalSamples)
            // Exponential decay — sharp attack, long ring
            let env = Float(exp(-progress * 8.0))
            // Bell timbre: fundamental + inharmonic partials
            let f1 = Float(sin(2.0 * .pi * fundamental * t))
            let f2 = Float(sin(2.0 * .pi * fundamental * 2.76 * t)) * 0.4  // inharmonic
            let f3 = Float(sin(2.0 * .pi * fundamental * 5.4 * t)) * 0.15  // shimmer
            samples[i] = (f1 + f2 + f3) * env * volume
        }
        return samples
    }

    // MARK: - Helpers

    private static func envelope(_ sample: Int, _ total: Int) -> Float {
        let attackSamples = min(Int(sampleRate * 0.005), total / 4)
        let releaseSamples = min(Int(sampleRate * 0.015), total / 3)
        if sample < attackSamples {
            return Float(sample) / Float(attackSamples)
        } else if sample > total - releaseSamples {
            return Float(total - sample) / Float(releaseSamples)
        }
        return 1.0
    }

    private static func createWAV(samples: [Float], sampleRate: Int) -> Data {
        let bitsPerSample: Int = 16
        let numChannels: Int = 1
        let bytesPerSample = bitsPerSample / 8
        let dataSize = samples.count * bytesPerSample

        var data = Data()
        data.append(contentsOf: "RIFF".utf8)
        data.append(uint32LE: UInt32(36 + dataSize))
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        data.append(uint32LE: 16)
        data.append(uint16LE: 1)
        data.append(uint16LE: UInt16(numChannels))
        data.append(uint32LE: UInt32(sampleRate))
        data.append(uint32LE: UInt32(sampleRate * numChannels * bytesPerSample))
        data.append(uint16LE: UInt16(numChannels * bytesPerSample))
        data.append(uint16LE: UInt16(bitsPerSample))
        data.append(contentsOf: "data".utf8)
        data.append(uint32LE: UInt32(dataSize))
        for sample in samples {
            let clamped = max(-1.0, min(1.0, sample))
            let int16 = Int16(clamped * Float(Int16.max))
            data.append(uint16LE: UInt16(bitPattern: int16))
        }
        return data
    }
}

private extension Data {
    mutating func append(uint16LE value: UInt16) {
        var v = value.littleEndian
        append(UnsafeBufferPointer(start: &v, count: 1))
    }
    mutating func append(uint32LE value: UInt32) {
        var v = value.littleEndian
        append(UnsafeBufferPointer(start: &v, count: 1))
    }
}
