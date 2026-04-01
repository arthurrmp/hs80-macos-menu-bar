import CoreAudio
import Foundation

struct SidetoneManager {
    private static func findHS80Devices(requirePlayThrough: Bool = false) -> [AudioDeviceID] {
        var propAddr = AudioObjectPropertyAddress(
            mSelector: HS80.Audio.devicesProp,
            mScope: HS80.Audio.scopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &propAddr, 0, nil, &size
        ) == noErr else { return [] }

        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var devices = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &propAddr, 0, nil, &size, &devices
        ) == noErr else { return [] }

        return devices.filter { device in
            guard let name = deviceName(device), name.contains("HS80") else { return false }
            if requirePlayThrough {
                var muteAddr = mutePropertyAddress(scope: HS80.Audio.scopePlayThrough)
                return AudioObjectHasProperty(device, &muteAddr)
            }
            return true
        }
    }

    private static func mutePropertyAddress(scope: UInt32) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: HS80.Audio.selectorMute,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
    }

    static func getSidetone() -> Bool {
        for device in findHS80Devices(requirePlayThrough: true) {
            var muteAddr = mutePropertyAddress(scope: HS80.Audio.scopePlayThrough)
            var mute: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(device, &muteAddr, 0, nil, &size, &mute) == noErr {
                // Inverted: mute=1 means sidetone ON
                return mute == 1
            }
        }
        return false
    }

    static func setSidetone(enabled: Bool) {
        // Inverted: mute=1 means sidetone ON
        var value: UInt32 = enabled ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        for device in findHS80Devices(requirePlayThrough: true) {
            var muteAddr = mutePropertyAddress(scope: HS80.Audio.scopePlayThrough)
            AudioObjectSetPropertyData(device, &muteAddr, 0, nil, size, &value)
        }
    }

    // MARK: - Mic Mute

    static func setMicMute(muted: Bool) {
        for device in findHS80Devices() {
            var muteAddr = mutePropertyAddress(scope: HS80.Audio.scopeInput)
            guard AudioObjectHasProperty(device, &muteAddr) else { continue }
            var value: UInt32 = muted ? 1 : 0
            let size = UInt32(MemoryLayout<UInt32>.size)
            AudioObjectSetPropertyData(device, &muteAddr, 0, nil, size, &value)
        }
    }

    static func setAsDefaultInput() {
        for device in findHS80Devices() {
            var inputAddr = mutePropertyAddress(scope: HS80.Audio.scopeInput)
            guard AudioObjectHasProperty(device, &inputAddr) else { continue }
            var devID = device
            var addr = AudioObjectPropertyAddress(
                mSelector: HS80.Audio.selectorDefaultInput,
                mScope: HS80.Audio.scopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectSetPropertyData(
                AudioObjectID(kAudioObjectSystemObject),
                &addr, 0, nil,
                UInt32(MemoryLayout<AudioDeviceID>.size), &devID
            )
            return
        }
    }

    private static func deviceName(_ device: AudioDeviceID) -> String? {
        var nameAddr = AudioObjectPropertyAddress(
            mSelector: HS80.Audio.selectorName,
            mScope: HS80.Audio.scopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &nameAddr, 0, nil, &size, &name) == noErr,
              let cfStr = name?.takeUnretainedValue() else {
            return nil
        }
        return cfStr as String
    }
}
