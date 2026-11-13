import Accelerate
import Foundation

/// Turns blocks of audio into a few smoothed levels (0...1), low notes on the left.
/// Pure and single-threaded: the meter calls it from its own audio queue.
struct AudioBands {
    static let bandCount = 5
    static let fftSize = 1024
    /// Band edges in Hz: bass, low mids, mids, presence, air.
    static let edges: [Double] = [40, 200, 600, 1800, 5000, 14000]

    private let fft = vDSP.FFT(log2n: vDSP_Length(log2(Double(fftSize))), radix: .radix2, ofType: DSPSplitComplex.self)
    private let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: fftSize, isHalfWindow: false)
    private var samples: [Float] = []
    private(set) var levels = [Float](repeating: 0, count: bandCount)
    var sampleRate: Double = 48_000

    /// Adds mono samples; returns new levels each time a full block has been analysed.
    mutating func add(_ mono: UnsafeBufferPointer<Float>) -> [Float]? {
        samples.append(contentsOf: mono)
        guard samples.count >= Self.fftSize else { return nil }
        let block = Array(samples.suffix(Self.fftSize))
        samples.removeAll(keepingCapacity: true)
        levels = Self.smooth(levels, toward: analyse(block))
        return levels
    }

    private func analyse(_ block: [Float]) -> [Float] {
        guard let fft else { return levels }
        let windowed = vDSP.multiply(block, window)
        let half = Self.fftSize / 2
        var real = [Float](repeating: 0, count: half)
        var imaginary = [Float](repeating: 0, count: half)
        var magnitudes = [Float](repeating: 0, count: half)
        real.withUnsafeMutableBufferPointer { realPointer in
            imaginary.withUnsafeMutableBufferPointer { imaginaryPointer in
                var split = DSPSplitComplex(realp: realPointer.baseAddress!, imagp: imaginaryPointer.baseAddress!)
                windowed.withUnsafeBytes { bytes in
                    vDSP_ctoz(bytes.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(half))
                }
                fft.forward(input: split, output: &split)
                vDSP.absolute(split, result: &magnitudes)
            }
        }
        let binWidth = sampleRate / Double(Self.fftSize)
        return (0..<Self.bandCount).map { band in
            let low = max(1, Int(Self.edges[band] / binWidth))
            let high = min(half - 1, max(low + 1, Int(Self.edges[band + 1] / binWidth)))
            let mean = vDSP.mean(magnitudes[low..<high])
            return Self.level(magnitude: mean)
        }
    }

    /// Magnitude to 0...1 on a decibel scale, so quiet and loud passages both move.
    static func level(magnitude: Float) -> Float {
        guard magnitude > 0 else { return 0 }
        let decibels = 20 * log10(magnitude / Float(fftSize))
        return min(1, max(0, (decibels + 70) / 55))
    }

    /// Rises fast, falls slowly, like a level meter's needle.
    static func smooth(_ old: [Float], toward new: [Float]) -> [Float] {
        zip(old, new).map { old, new in new > old ? old + (new - old) * 0.7 : old + (new - old) * 0.25 }
    }
}
