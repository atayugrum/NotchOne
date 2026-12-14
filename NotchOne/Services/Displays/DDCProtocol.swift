import Foundation

/// MCCS VCP codes NotchOne reads and writes over DDC/CI.
enum VCPCode: UInt8, Sendable {
    case brightness = 0x10
    case input = 0x60
    case volume = 0x62
}

/// A VCP feature's current and maximum value, as the monitor reports them.
struct VCPValue: Equatable, Sendable {
    let current: UInt16
    let maximum: UInt16

    /// 0...1, or nil when the monitor reports no range.
    var level: Float? {
        maximum > 0 ? min(1, Float(current) / Float(maximum)) : nil
    }
}

/// DDC/CI packets (VESA DDC/CI 1.1). The I2C slave address (0x37) and the host's
/// source address (0x51) are sent by IOAVService itself; these are the bytes after them.
enum DDCPacket {
    /// 0x37 shifted for the write direction; part of every request's checksum.
    static let displayWriteAddress: UInt8 = 0x6E
    static let hostAddress: UInt8 = 0x51
    /// Virtual host address used in reply checksums.
    static let replyChecksumSeed: UInt8 = 0x50
    static let replyLength = 11

    static func setVCP(_ code: UInt8, value: UInt16) -> [UInt8] {
        withChecksum([0x84, 0x03, code, UInt8(value >> 8), UInt8(value & 0xFF)])
    }

    static func getVCP(_ code: UInt8) -> [UInt8] {
        withChecksum([0x82, 0x01, code])
    }

    /// Parses a Get VCP Feature reply: `6E 88 02 rc code type maxH maxL curH curL chk`.
    static func parseReply(_ reply: [UInt8], code: UInt8) -> VCPValue? {
        guard reply.count >= replyLength else { return nil }
        let checksum = reply[0..<(replyLength - 1)].reduce(replyChecksumSeed, ^)
        guard checksum == reply[replyLength - 1],
              reply[2] == 0x02,          // Get VCP Feature reply opcode
              reply[3] == 0x00,          // result: no error (0x01 = unsupported code)
              reply[4] == code
        else { return nil }
        return VCPValue(
            current: UInt16(reply[8]) << 8 | UInt16(reply[9]),
            maximum: UInt16(reply[6]) << 8 | UInt16(reply[7])
        )
    }

    /// Capabilities Request: `83 F3 offH offL` asks for the capabilities string from `offset`.
    static func capabilitiesRequest(offset: UInt16) -> [UInt8] {
        withChecksum([0x83, 0xF3, UInt8(offset >> 8), UInt8(offset & 0xFF)])
    }

    /// Up to 32 bytes of string per reply, after `6E len E3 offH offL`, then the checksum.
    static let capabilitiesReplyLength = 38

    /// Parses a Capabilities Reply: `6E (80|n) E3 offH offL data… chk`, n = 3 + data. The
    /// fragment's bytes, empty at the end of the string; nil when the reply is broken or
    /// for another offset.
    static func parseCapabilitiesReply(_ reply: [UInt8], offset: UInt16) -> [UInt8]? {
        guard reply.count >= 6, reply[1] & 0x80 != 0 else { return nil }
        let length = Int(reply[1] & 0x7F)
        guard length >= 3, length <= 35, reply.count >= length + 3 else { return nil }
        let checksum = reply[0..<(length + 2)].reduce(replyChecksumSeed, ^)
        guard checksum == reply[length + 2],
              reply[2] == 0xE3,
              UInt16(reply[3]) << 8 | UInt16(reply[4]) == offset
        else { return nil }
        return Array(reply[5..<(length + 2)])
    }

    private static func withChecksum(_ body: [UInt8]) -> [UInt8] {
        body + [body.reduce(displayWriteAddress ^ hostAddress, ^)]
    }
}
