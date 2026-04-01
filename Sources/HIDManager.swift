import AppKit
import AudioToolbox
import Foundation
import IOKit.hid

final class HIDManager: @unchecked Sendable {
    private var manager: IOHIDManager?
    private var transport: HIDTransport?
    private var hidThread: Thread?
    private var hidRunLoop: CFRunLoop?
    private var pollTimer: CFRunLoopTimer?
    private let state: DeviceState
    private var connectedDevice: HS80.Device?
    private var lastMuteEventTime: CFAbsoluteTime = 0

    init(state: DeviceState) {
        self.state = state
    }

    func start() {
        hidThread = Thread { [weak self] in
            self?.hidThreadMain()
        }
        hidThread?.name = "HS80-HID"
        hidThread?.start()
    }

    func stop() {
        if let t = transport, let dev = connectedDevice {
            try? t.write(HS80Protocol.hardwareMode(dev.endpoint))
        }
        if let rl = hidRunLoop { CFRunLoopStop(rl) }
        if let mgr = manager { IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone)) }
        if muteSoundID != 0 { AudioServicesDisposeSystemSoundID(muteSoundID) }
        if unmuteSoundID != 0 { AudioServicesDisposeSystemSoundID(unmuteSoundID) }
    }

    // MARK: - HID Thread

    private func hidThreadMain() {
        hidRunLoop = CFRunLoopGetCurrent()
        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        manager = mgr

        let matchDicts: [[String: Any]] = [
            [kIOHIDVendorIDKey as String: HS80.vendorID, kIOHIDProductIDKey as String: HS80.Device.wireless.productID],
            [kIOHIDVendorIDKey as String: HS80.vendorID, kIOHIDProductIDKey as String: HS80.Device.wired.productID],
        ]
        IOHIDManagerSetDeviceMatchingMultiple(mgr, matchDicts as CFArray)

        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(mgr, { context, _, _, device in
            guard let context else { return }
            Unmanaged<HIDManager>.fromOpaque(context).takeUnretainedValue().deviceConnected(device)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(mgr, { context, _, _, _ in
            guard let context else { return }
            Unmanaged<HIDManager>.fromOpaque(context).takeUnretainedValue().deviceDisconnected()
        }, ctx)

        IOHIDManagerScheduleWithRunLoop(mgr, hidRunLoop!, CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        CFRunLoopRun()
    }

    // MARK: - Device Callbacks

    private func deviceConnected(_ device: IOHIDDevice) {
        guard transport == nil else { return }
        guard isControlInterface(device) else { return }

        let pid = IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int ?? 0
        let deviceType: HS80.Device = pid == HS80.Device.wired.productID ? .wired : .wireless
        connectedDevice = deviceType

        let t = HIDTransport(device: device)
        t.onEvent = { [weak self] report in self?.handleEvent(report) }
        transport = t

        IOHIDDeviceScheduleWithRunLoop(device, hidRunLoop!, CFRunLoopMode.defaultMode.rawValue)
        startPolling()
        Task { await initialSetup(t, deviceType) }
    }

    private func deviceDisconnected() {
        stopPolling()
        transport = nil
        connectedDevice = nil

        Task { @MainActor in
            state.isConnected = false
            state.batteryPercent = nil
            state.firmwareVersion = nil
            state.isCharging = false
        }
    }

    private func isControlInterface(_ device: IOHIDDevice) -> Bool {
        guard let pairs = IOHIDDeviceGetProperty(device, kIOHIDDeviceUsagePairsKey as CFString) as? [[String: Int]] else {
            let primaryPage = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsagePageKey as CFString) as? Int ?? 0
            return primaryPage == HS80.controlUsagePage
        }
        return pairs.contains { pair in
            pair[kIOHIDDeviceUsagePageKey as String] == HS80.controlUsagePage &&
            pair[kIOHIDDeviceUsageKey as String] == HS80.controlUsage
        }
    }

    // MARK: - Polling (battery only, mic handled by events)

    private func startPolling() {
        guard let rl = hidRunLoop else { return }
        let ctx = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        var timerCtx = CFRunLoopTimerContext(version: 0, info: ctx, retain: nil, release: nil, copyDescription: nil)
        pollTimer = CFRunLoopTimerCreate(kCFAllocatorDefault, CFAbsoluteTimeGetCurrent() + 5, 5, 0, 0, { _, info in
            guard let info else { return }
            let mgr = Unmanaged<HIDManager>.fromOpaque(info).takeUnretainedValue()
            Task { await mgr.pollBattery() }
        }, &timerCtx)
        CFRunLoopAddTimer(rl, pollTimer!, CFRunLoopMode.defaultMode)
    }

    private func stopPolling() {
        if let timer = pollTimer, let rl = hidRunLoop {
            CFRunLoopRemoveTimer(rl, timer, CFRunLoopMode.defaultMode)
        }
        pollTimer = nil
    }

    // MARK: - Initial Setup

    private func initialSetup(_ transport: HIDTransport, _ device: HS80.Device) async {
        let ep = device.endpoint

        let useHardware = await MainActor.run { state.preferHardwareMode }
        if !useHardware {
            _ = try? await transport.query(HS80Protocol.softwareMode(ep))
        }

        // Set HS80 as default input so mic mute works
        SidetoneManager.setAsDefaultInput()

        // Query device info
        if let resp = try? await transport.query(HS80Protocol.firmwareQuery(ep)),
           let fw = HS80Protocol.parseFirmware(resp) {
            await MainActor.run { state.firmwareVersion = fw }
        }
        if let resp = try? await transport.query(HS80Protocol.batteryQuery(ep)),
           let pct = HS80Protocol.parseBattery(resp) {
            await MainActor.run { state.batteryPercent = pct }
        }
        if let resp = try? await transport.query(HS80Protocol.micStatusQuery(ep)),
           let muted = HS80Protocol.parseMicStatus(resp) {
            SidetoneManager.setMicMute(muted: muted)
            updateMicLED(muted: muted)
            await MainActor.run { state.isMicMuted = muted }
        }
        if let resp = try? await transport.query(HS80Protocol.sleepTimerQuery(ep)),
           let ms = HS80Protocol.parseSleepTimer(resp) {
            await MainActor.run { state.sleepTimerMs = ms }
        }


        await MainActor.run {
            if muteSoundID == 0 { reloadSounds(preset: state.soundPreset) }
            state.isConnected = true
            state.deviceType = device
            state.sidetoneEnabled = SidetoneManager.getSidetone()
        }
    }

    private func pollBattery() async {
        guard let t = transport, let dev = connectedDevice else { return }
        if let resp = try? await t.query(HS80Protocol.batteryQuery(dev.endpoint)),
           let pct = HS80Protocol.parseBattery(resp) {
            await MainActor.run {
                if state.batteryPercent != pct { state.batteryPercent = pct }
                if !state.isConnected { state.isConnected = true }
            }
        } else {
            await MainActor.run {
                if state.isConnected {
                    state.isConnected = false
                    state.batteryPercent = nil
                }
            }
        }
    }

    // MARK: - Event Handling

    func setDebugLogging(_ enabled: Bool) {
        transport?.debugLogging = enabled
    }

    private func handleEvent(_ report: [UInt8]) {
        guard report.count >= 6 else { return }

        // Headset reconnected to dongle — full re-init (softwareMode, battery, mic, etc.)
        if report[0] == 0x03 && report[3] == 0x0f {
            guard let t = transport, let dev = connectedDevice else { return }
            Task { await initialSetup(t, dev) }
            return
        }

        // Charging status event: byte[5] = 0x01 charging, 0x02 on battery
        if report[0] == 0x03 && report[3] == 0x10 {
            let charging = report[5] == 0x01
            Task { @MainActor in
                state.isCharging = charging
            }
            return
        }

        // Mic mute event: [0x03, 0x01, 0x01, 0xa6, 0x00, 0x01/0x00]
        if report[0] == 0x03 && report[3] == 0xa6 {
            let now = CFAbsoluteTimeGetCurrent()
            guard now - lastMuteEventTime > 0.15 else { return }
            lastMuteEventTime = now

            let muted = report[5] == 0x01
            SidetoneManager.setMicMute(muted: muted)
            updateMicLED(muted: muted)
            Task { @MainActor in
                state.isMicMuted = muted

                if state.micSoundEnabled && !state.preferHardwareMode {
                    playMicSound(muted: muted)
                }
            }
        }
    }

    private func updateMicLED(muted: Bool) {
        guard let t = transport, let dev = connectedDevice else { return }
        let ep = dev.endpoint
        Task { @MainActor in
            guard !state.preferHardwareMode else { return }
            let micColor = muted ? state.micMutedColor : state.micUnmutedColor
            let (mr, mg, mb) = micColor.rgb
            let (lr, lg, lb) = state.logoColor.rgb
            _ = try? await t.query(HS80Protocol.openLEDEndpoint(ep), timeout: 0.3, retries: 0)
            _ = try? await t.query(
                HS80Protocol.writeColor(ep, logo: (lr, lg, lb), indicator: (0, 0, 0), mic: (mr, mg, mb)),
                timeout: 0.3, retries: 0
            )
        }
    }

    func updateAllLEDs() {
        Task { @MainActor in
            updateMicLED(muted: state.isMicMuted)
        }
    }

    private var muteSoundID: SystemSoundID = 0
    private var unmuteSoundID: SystemSoundID = 0

    func reloadSounds(preset: SoundPreset) {
        if muteSoundID != 0 { AudioServicesDisposeSystemSoundID(muteSoundID) }
        if unmuteSoundID != 0 { AudioServicesDisposeSystemSoundID(unmuteSoundID) }
        muteSoundID = ToneGenerator.createSystemSound(preset: preset, ascending: false)
        unmuteSoundID = ToneGenerator.createSystemSound(preset: preset, ascending: true)
    }

    func playPreviewSound() {
        if unmuteSoundID != 0 { AudioServicesPlaySystemSound(unmuteSoundID) }
    }

    @MainActor private func playMicSound(muted: Bool) {
        let id = muted ? muteSoundID : unmuteSoundID
        if id != 0 { AudioServicesPlaySystemSound(id) }
    }

    // MARK: - Write Actions

    func setSleepTimer(_ ms: UInt32) async {
        guard let t = transport, let dev = connectedDevice else { return }
        _ = try? await t.query(HS80Protocol.sleepTimerSet(dev.endpoint, ms: ms))
        await MainActor.run { state.sleepTimerMs = ms }
    }

    func switchMode(hardware: Bool) {
        guard let t = transport, let dev = connectedDevice else { return }
        let ep = dev.endpoint
        let cmd = hardware ? HS80Protocol.hardwareMode(ep) : HS80Protocol.softwareMode(ep)
        Task {
            _ = try? await t.query(cmd)
            if !hardware {
                // Re-entering software mode: refresh LEDs
                await MainActor.run { updateMicLED(muted: state.isMicMuted) }
            }
        }
    }

    func refreshMicLED() {
        Task { @MainActor in
            updateMicLED(muted: state.isMicMuted)
        }
    }
}
