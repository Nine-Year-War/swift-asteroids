import Foundation

/// TCP is a byte stream, so each message is sent as a frame: a 4-byte big-endian length followed by
/// the payload.
nonisolated enum FrameCodec {
    static let headerSize = 4
    static let maxPayloadSize = 4 * 1024 * 1024

    static func encode(_ payload: Data) -> Data {
        var frame = withUnsafeBytes(of: UInt32(payload.count).bigEndian) { Data($0) }
        frame.append(payload)
        return frame
    }
}

nonisolated enum FrameError: Error, Sendable {
    case oversized(Int)
}

/// Collects incoming bytes and returns whole frames as they complete. A value type, so the receive loop
/// passes it from one callback to the next without shared mutable state.
nonisolated struct FrameDecoder: Sendable {
    private var buffer = Data()

    mutating func append(_ bytes: Data) throws -> [Data] {
        buffer.append(bytes)
        var frames: [Data] = []
        while buffer.count >= FrameCodec.headerSize {
            let start = buffer.startIndex
            let length = buffer[start..<(start + FrameCodec.headerSize)].reduce(0) { ($0 << 8) | Int($1) }
            guard length <= FrameCodec.maxPayloadSize else { throw FrameError.oversized(length) }
            let total = FrameCodec.headerSize + length
            guard buffer.count >= total else { break }
            frames.append(Data(buffer[(start + FrameCodec.headerSize)..<(start + total)]))
            buffer = Data(buffer.dropFirst(total))
        }
        return frames
    }
}
