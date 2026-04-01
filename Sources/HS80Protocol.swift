import Foundation

enum HS80Protocol {
    // MARK: - Command Builders

    static func buildQuery(_ endpoint: UInt8, _ cmd: UInt8) -> [UInt8] {
        var buf = [UInt8](repeating: 0, count: 65)
        buf[1] = HS80.cmdPrefix
        buf[2] = endpoint
        buf[3] = HS80.cmdRead
        buf[4] = cmd
        return buf
    }

    static func buildWrite(_ endpoint: UInt8, _ cmd: UInt8, _ data: [UInt8] = []) -> [UInt8] {
        var buf = [UInt8](repeating: 0, count: 65)
        buf[1] = HS80.cmdPrefix
        buf[2] = endpoint
        buf[3] = HS80.cmdWrite
        buf[4] = cmd
        buf[5] = 0x00
        for (i, b) in data.enumerated() {
            buf[6 + i] = b
        }
        return buf
    }

    // MARK: - Specific Commands

    static func batteryQuery(_ ep: UInt8) -> [UInt8] { buildQuery(ep, HS80.queryBattery) }
    static func firmwareQuery(_ ep: UInt8) -> [UInt8] { buildQuery(ep, HS80.queryFirmware) }
    static func micStatusQuery(_ ep: UInt8) -> [UInt8] { buildQuery(ep, HS80.queryMicStatus) }
    static func sleepTimerQuery(_ ep: UInt8) -> [UInt8] { buildQuery(ep, HS80.querySleepTimer) }

    static func sleepTimerSet(_ ep: UInt8, ms: UInt32) -> [UInt8] {
        let b0 = UInt8(ms & 0xFF)
        let b1 = UInt8((ms >> 8) & 0xFF)
        let b2 = UInt8((ms >> 16) & 0xFF)
        let b3 = UInt8((ms >> 24) & 0xFF)
        return buildWrite(ep, HS80.writeSleepTimer, [b0, b1, b2, b3])
    }

    static func softwareMode(_ ep: UInt8) -> [UInt8] {
        buildWrite(ep, HS80.writeMode, [HS80.softwareMode])
    }

    static func hardwareMode(_ ep: UInt8) -> [UInt8] {
        buildWrite(ep, HS80.writeMode, [HS80.hardwareMode])
    }

    static func openLEDEndpoint(_ ep: UInt8) -> [UInt8] {
        var buf = [UInt8](repeating: 0, count: 65)
        buf[1] = HS80.cmdPrefix
        buf[2] = ep
        buf[3] = HS80.writeOpenLED
        buf[4] = 0x00
        buf[5] = 0x01
        return buf
    }

    /// Write color to all 3 LED zones.
    /// Color data is interleaved: [LogoR, IndicatorR, MicR, LogoG, IndicatorG, MicG, LogoB, IndicatorB, MicB]
    static func writeColor(_ ep: UInt8, logo: (UInt8, UInt8, UInt8), indicator: (UInt8, UInt8, UInt8), mic: (UInt8, UInt8, UInt8)) -> [UInt8] {
        var buf = [UInt8](repeating: 0, count: 65)
        buf[1] = HS80.cmdPrefix
        buf[2] = ep
        buf[3] = HS80.writeRGB
        buf[4] = 0x00
        // Length header (uint16 LE) + 2 bytes padding
        buf[5] = 0x09  // length = 9 (3 zones * 3 colors)
        buf[6] = 0x00
        buf[7] = 0x00  // padding
        buf[8] = 0x00  // padding
        // Interleaved color data
        buf[9]  = logo.0      // Logo R
        buf[10] = indicator.0 // Indicator R
        buf[11] = mic.0       // Mic R
        buf[12] = logo.1      // Logo G
        buf[13] = indicator.1 // Indicator G
        buf[14] = mic.1       // Mic G
        buf[15] = logo.2      // Logo B
        buf[16] = indicator.2 // Indicator B
        buf[17] = mic.2       // Mic B
        return buf
    }

    /// Convenience: same color on all zones
    static func writeColor(_ ep: UInt8, r: UInt8, g: UInt8, b: UInt8) -> [UInt8] {
        writeColor(ep, logo: (r, g, b), indicator: (r, g, b), mic: (r, g, b))
    }

    // MARK: - Response Parsers

    static func parseBattery(_ data: [UInt8]) -> Int? {
        guard data.count > 5, data[3] == 0x00 else { return nil }
        let raw = UInt16(data[4]) | (UInt16(data[5]) << 8)
        let pct = Int(raw) / 10
        guard pct >= 0, pct <= 100 else { return nil }
        return pct
    }

    static func parseFirmware(_ data: [UInt8]) -> String? {
        guard data.count > 6, data[3] == 0x00 else { return nil }
        return "\(data[4]).\(data[5]).\(data[6])"
    }

    static func parseMicStatus(_ data: [UInt8]) -> Bool? {
        guard data.count > 4, data[3] == 0x00 else { return nil }
        return data[4] == 0x01
    }

    static func parseSleepTimer(_ data: [UInt8]) -> UInt32? {
        guard data.count > 7, data[3] == 0x00 else { return nil }
        return UInt32(data[4])
            | (UInt32(data[5]) << 8)
            | (UInt32(data[6]) << 16)
            | (UInt32(data[7]) << 24)
    }
}
