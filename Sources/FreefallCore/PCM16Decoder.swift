import Foundation

/// Turns a stream of 16-bit little-endian PCM bytes into float samples. Network chunks
/// can end halfway through a sample, so the odd byte is carried to the next one.
public struct PCM16Decoder: Sendable {
    private var carry: UInt8?

    public init() {}

    public mutating func samples(from data: Data) -> [Float] {
        var samples: [Float] = []
        samples.reserveCapacity(data.count / 2 + 1)
        for byte in data {
            if let low = carry {
                let value = Int16(bitPattern: UInt16(low) | UInt16(byte) << 8)
                samples.append(Float(value) / 32768)
                carry = nil
            } else {
                carry = byte
            }
        }
        return samples
    }
}
