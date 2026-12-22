import Foundation

/// Reads little-endian integers from bytes whose bounds the caller has checked.
enum LittleEndian {
    static func u16(_ bytes: [UInt8], _ offset: Int) -> Int {
        let low = Int(bytes[offset])
        let high = Int(bytes[offset + 1])
        return low | (high << 8)
    }

    static func u32(_ bytes: [UInt8], _ offset: Int) -> Int {
        let b0 = Int(bytes[offset])
        let b1 = Int(bytes[offset + 1]) << 8
        let b2 = Int(bytes[offset + 2]) << 16
        let b3 = Int(bytes[offset + 3]) << 24
        return b0 | b1 | b2 | b3
    }

    static func bytes(ofUInt32 value: Int) -> [UInt8] {
        let v = UInt32(truncatingIfNeeded: value)
        return [
            UInt8(truncatingIfNeeded: v),
            UInt8(truncatingIfNeeded: v >> 8),
            UInt8(truncatingIfNeeded: v >> 16),
            UInt8(truncatingIfNeeded: v >> 24),
        ]
    }
}
