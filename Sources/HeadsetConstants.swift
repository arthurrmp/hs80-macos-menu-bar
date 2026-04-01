import Foundation

enum HS80 {
    static let vendorID: Int = 0x1B1C

    enum Device {
        case wireless
        case wired

        var productID: Int {
            switch self {
            case .wireless: return 0x0A6B
            case .wired: return 0x0A69
            }
        }

        var endpoint: UInt8 {
            switch self {
            case .wireless: return 0x09
            case .wired: return 0x08
            }
        }

        var name: String {
            switch self {
            case .wireless: return "Wireless"
            case .wired: return "Wired"
            }
        }
    }

    // HID interface matching
    static let controlUsagePage: Int = 0xFF42
    static let controlUsage: Int = 0x0001

    // Command types
    static let cmdPrefix: UInt8 = 0x02
    static let cmdRead: UInt8 = 0x02
    static let cmdWrite: UInt8 = 0x01

    // Query command bytes
    static let queryBattery: UInt8 = 0x0F
    static let queryFirmware: UInt8 = 0x13
    static let queryMicStatus: UInt8 = 0xA6
    static let querySleepTimer: UInt8 = 0x0E
    static let queryMode: UInt8 = 0x03

    // Write command bytes
    static let writeSleepTimer: UInt8 = 0x0E
    static let writeMode: UInt8 = 0x03
    static let writeOpenLED: UInt8 = 0x0D
    static let writeRGB: UInt8 = 0x06

    // Mode values
    static let softwareMode: UInt8 = 0x02
    static let hardwareMode: UInt8 = 0x01

    // Sleep timer presets (milliseconds)
    enum SleepPreset: Int, CaseIterable {
        case fiveMin = 300_000
        case tenMin = 600_000
        case fifteenMin = 900_000
        case thirtyMin = 1_800_000
        case oneHour = 3_600_000
        case never = 0

        var label: String {
            switch self {
            case .fiveMin: return "5 minutes"
            case .tenMin: return "10 minutes"
            case .fifteenMin: return "15 minutes"
            case .thirtyMin: return "30 minutes"
            case .oneHour: return "1 hour"
            case .never: return "Never"
            }
        }
    }

    // CoreAudio constants
    enum Audio {
        static let scopePlayThrough: UInt32 = 0x70747275 // 'ptru'
        static let scopeInput: UInt32 = 0x696E7074       // 'inpt'
        static let selectorMute: UInt32 = 0x6D757465     // 'mute'
        static let selectorName: UInt32 = 0x6C6E616D     // 'lnam'
        static let selectorDefaultInput: UInt32 = 0x64496E20 // 'dIn '
        static let scopeGlobal: UInt32 = 0x676C6F62      // 'glob'
        static let devicesProp: UInt32 = 0x64657623       // 'dev#'
    }
}
