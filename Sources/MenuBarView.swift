import ServiceManagement
import SwiftUI

struct MenuBarView: View {
    let state: DeviceState
    let hidManager: HIDManager
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text("HS80 Menu Bar")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                Spacer()
                if state.isConnected && !state.preferHardwareMode {
                    HStack(spacing: 4) {
                        Image(systemName: state.isMicMuted ? "mic.slash.fill" : "mic.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(state.isMicMuted ? .red : .green)
                        Text(state.isMicMuted ? "Muted" : "Active")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 4)

            if state.isConnected {
                connectedView
            } else {
                disconnectedView
            }

            // Footer
            Divider().padding(.horizontal, 12)

            HStack {
                #if DEBUG
                Toggle("Debug Log", isOn: Binding(
                    get: { state.debugLogging },
                    set: { newValue in
                        state.debugLogging = newValue
                        hidManager.setDebugLogging(newValue)
                    }
                ))
                .toggleStyle(.checkbox)
                .controlSize(.small)
                .font(.caption)
                #endif

                Toggle("Launch at Login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { newValue in
                        do {
                            if newValue {
                                try SMAppService.mainApp.register()
                            } else {
                                try SMAppService.mainApp.unregister()
                            }
                            launchAtLogin = newValue
                        } catch {
                            print("Launch at login error: \(error)")
                        }
                    }
                ))
                .toggleStyle(.checkbox)
                .controlSize(.small)
                .font(.caption)

                Spacer()

                if let fw = state.firmwareVersion {
                    Text("FW \(fw)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                Button("Quit") {
                    hidManager.stop()
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .frame(width: 280)
    }

    // MARK: - Disconnected

    private var disconnectedView: some View {
        HStack(spacing: 10) {
            Image(systemName: "headphones")
                .font(.system(size: 24))
                .foregroundStyle(.tertiary)
            Text("No Headset Connected")
                .font(.headline)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 20)
    }

    // MARK: - Connected

    @ViewBuilder
    private var connectedView: some View {
        // Battery + device header
        batterySection
            .padding(16)

        Divider().padding(.horizontal, 12)

        // Mode toggle
        sectionRow {
            wideToggle("Hardware Mode", systemImage: "gearshape", isOn: Binding(
                get: { state.preferHardwareMode },
                set: { newValue in
                    state.preferHardwareMode = newValue
                    hidManager.switchMode(hardware: newValue)
                }
            ))
        }

        // Sidetone (works in both modes — it's a macOS audio setting)
        sectionRow {
            wideToggle("Sidetone", systemImage: "ear", isOn: Binding(
                get: { state.sidetoneEnabled },
                set: { newValue in
                    SidetoneManager.setSidetone(enabled: newValue)
                    state.sidetoneEnabled = newValue
                }
            ))
        }

        if !state.preferHardwareMode {
            Divider().padding(.horizontal, 12)

            sectionRow {
                VStack(alignment: .leading, spacing: 8) {
                    wideToggle("Mute Feedback", systemImage: "speaker.wave.2", isOn: Binding(
                        get: { state.micSoundEnabled },
                        set: { state.micSoundEnabled = $0 }
                    ))

                    Picker("", selection: Binding(
                        get: { state.soundPreset },
                        set: { newValue in
                            state.soundPreset = newValue
                            hidManager.reloadSounds(preset: newValue)
                            hidManager.playPreviewSound()
                        }
                    )) {
                        ForEach(SoundPreset.allCases, id: \.self) { preset in
                            Text(preset.rawValue).tag(preset)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(maxWidth: .infinity)
                    .disabled(!state.micSoundEnabled)
                }
            }

            Divider().padding(.horizontal, 12)

            // Sleep timer
            sectionRow {
                HStack {
                    Label("Sleep Timer", systemImage: "moon")
                    Spacer()
                    Picker("", selection: Binding(
                        get: { Int(state.sleepTimerMs) },
                        set: { newValue in Task { await hidManager.setSleepTimer(UInt32(newValue)) } }
                    )) {
                        ForEach(HS80.SleepPreset.allCases, id: \.rawValue) { preset in
                            Text(preset.label).tag(preset.rawValue)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }

            Divider().padding(.horizontal, 12)

            // LED controls
            sectionRow {
                VStack(spacing: 10) {
                    ledColorRow("Logo", current: state.logoColor) { color in
                        state.logoColor = color
                        hidManager.updateAllLEDs()
                    }
                    ledColorRow("Mic Muted", current: state.micMutedColor) { color in
                        state.micMutedColor = color
                        if state.isMicMuted { hidManager.refreshMicLED() }
                    }
                    ledColorRow("Mic Active", current: state.micUnmutedColor) { color in
                        state.micUnmutedColor = color
                        if !state.isMicMuted { hidManager.refreshMicLED() }
                    }
                }
            }
        }
    }

    // MARK: - Battery

    private var batterySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(.quaternary)
                        .frame(width: 36, height: 36)
                    Image(systemName: "headphones")
                        .font(.system(size: 16))
                        .foregroundStyle(.primary)
                }

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if let pct = state.batteryPercent {
                        Text("\(pct)%")
                            .font(.system(size: 22, weight: .semibold, design: .rounded))
                    } else {
                        Text("--")
                            .font(.system(size: 22, weight: .semibold, design: .rounded))
                    }
                    if state.isCharging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.yellow)
                    }
                    Text(state.deviceType.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            // Battery bar
            if let pct = state.batteryPercent {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(.quaternary)
                        Capsule()
                            .fill(batteryColor(pct))
                            .frame(width: geo.size.width * CGFloat(pct) / 100)
                    }
                }
                .frame(height: 6)
            }
        }
    }

    private func batteryColor(_ pct: Int) -> Color {
        switch pct {
        case 0..<15: return .red
        case 15..<30: return .orange
        default: return .green
        }
    }

    // MARK: - LED Color Picker Row

    private func ledColorRow(_ label: String, current: DeviceState.MicLEDColor, action: @escaping (DeviceState.MicLEDColor) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(DeviceState.MicLEDColor.allCases, id: \.self) { color in
                    ledDot(color: color, isSelected: current == color, action: { action(color) })
                }
            }
        }
    }

    private func ledDot(color: DeviceState.MicLEDColor, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle()
                .fill(color.color)
                .frame(width: 16, height: 16)
                .overlay(
                    Circle().strokeBorder(Color.secondary.opacity(color == .off ? 1 : 0), lineWidth: 1)
                )
                .overlay(
                    Circle().strokeBorder(.primary, lineWidth: isSelected ? 2 : 0)
                        .frame(width: 20, height: 20)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Helpers

    private func wideToggle(_ title: String, systemImage: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Label(title, systemImage: systemImage)
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }

    private func sectionRow<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
    }
}
