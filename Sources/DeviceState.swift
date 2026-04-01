import SwiftUI

@Observable
@MainActor
final class DeviceState {
    var isConnected = false
    var deviceType: HS80.Device = .wireless
    var batteryPercent: Int?
    var isMicMuted = false
    var isCharging = false
    var sidetoneEnabled = false
    var sleepTimerMs: UInt32 = 0
    var firmwareVersion: String?
    var micSoundEnabled: Bool = {
        let ud = UserDefaults.standard
        return ud.object(forKey: "micSoundEnabled") != nil ? ud.bool(forKey: "micSoundEnabled") : true
    }() {
        didSet { UserDefaults.standard.set(micSoundEnabled, forKey: "micSoundEnabled") }
    }
    var soundPreset: SoundPreset = SoundPreset(rawValue: UserDefaults.standard.string(forKey: "soundPreset") ?? "") ?? .chime {
        didSet { UserDefaults.standard.set(soundPreset.rawValue, forKey: "soundPreset") }
    }
    var micMutedColor: MicLEDColor = MicLEDColor(rawValue: UserDefaults.standard.string(forKey: "micMutedColor") ?? "") ?? .red {
        didSet { UserDefaults.standard.set(micMutedColor.rawValue, forKey: "micMutedColor") }
    }
    var micUnmutedColor: MicLEDColor = MicLEDColor(rawValue: UserDefaults.standard.string(forKey: "micUnmutedColor") ?? "") ?? .white {
        didSet { UserDefaults.standard.set(micUnmutedColor.rawValue, forKey: "micUnmutedColor") }
    }
    var logoColor: MicLEDColor = MicLEDColor(rawValue: UserDefaults.standard.string(forKey: "logoColor") ?? "") ?? .off {
        didSet { UserDefaults.standard.set(logoColor.rawValue, forKey: "logoColor") }
    }
    var debugLogging = false
    var preferHardwareMode: Bool = UserDefaults.standard.bool(forKey: "preferHardwareMode") {
        didSet { UserDefaults.standard.set(preferHardwareMode, forKey: "preferHardwareMode") }
    }

    enum MicLEDColor: String, CaseIterable {
        case off = "Off"
        case white = "White"
        case red = "Red"
        case green = "Green"
        case blue = "Blue"
        case cyan = "Cyan"
        case purple = "Purple"
        case orange = "Orange"

        var rgb: (UInt8, UInt8, UInt8) {
            switch self {
            case .off:     return (0, 0, 0)
            case .white:   return (255, 255, 255)
            case .red:     return (255, 0, 0)
            case .green:   return (0, 255, 0)
            case .blue:    return (0, 0, 255)
            case .cyan:    return (0, 255, 255)
            case .purple:  return (128, 0, 255)
            case .orange:  return (255, 128, 0)
            }
        }

        var color: Color {
            switch self {
            case .off:     return .gray.opacity(0.3)
            case .white:   return .white
            case .red:     return .red
            case .green:   return .green
            case .blue:    return .blue
            case .cyan:    return .cyan
            case .purple:  return .purple
            case .orange:  return .orange
            }
        }
    }

}
