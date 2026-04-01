import AppKit
import SwiftUI

@main
struct HS80App: App {
    @State private var state: DeviceState
    @State private var hidManager: HIDManager

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(state: state, hidManager: hidManager)
        } label: {
            if state.isConnected {
                Image(nsImage: menuBarImage)
                    .id("bar-\(state.isMicMuted)-\(state.batteryPercent ?? -1)-\(state.isCharging)")
            } else {
                Image(systemName: "headphones")
                    .opacity(0.4)
                    .id("bar-disconnected")
            }
        }
        .menuBarExtraStyle(.window)
    }

    private var menuBarImage: NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        let symbol = NSImage(systemSymbolName: "headphones", accessibilityDescription: nil)!
            .withSymbolConfiguration(config)!
        let symbolSize = symbol.size

        let font = NSFont.menuBarFont(ofSize: 0)
        let textStr = state.batteryPercent.map { "\($0)%" } ?? ""
        let textAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.labelColor,
        ]
        let textSize = (textStr as NSString).size(withAttributes: textAttrs)

        let boltConfig = NSImage.SymbolConfiguration(pointSize: 9, weight: .bold)
        let boltSymbol = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil)!
            .withSymbolConfiguration(boltConfig)!
        let boltSize = boltSymbol.size

        let dotDiameter: CGFloat = 7
        let gap: CGFloat = 4
        let dotGap: CGFloat = 3
        let boltGap: CGFloat = 1

        var canvasWidth = symbolSize.width
        if !textStr.isEmpty {
            canvasWidth += gap + textSize.width
        }
        if state.isCharging {
            canvasWidth += boltGap + boltSize.width
        }
        canvasWidth += dotGap + dotDiameter
        let canvasHeight = max(symbolSize.height, textSize.height, dotDiameter)

        let img = NSImage(size: NSSize(width: canvasWidth, height: canvasHeight), flipped: false) { rect in
            // Headphones icon tinted to label color
            let symbolRect = NSRect(
                x: 0,
                y: (canvasHeight - symbolSize.height) / 2,
                width: symbolSize.width,
                height: symbolSize.height
            )
            symbol.draw(in: symbolRect)
            NSColor.labelColor.set()
            symbolRect.fill(using: .sourceAtop)

            // Percentage text
            var x = symbolSize.width
            if !textStr.isEmpty {
                x += gap
                let textOrigin = NSPoint(x: x, y: (canvasHeight - textSize.height) / 2)
                (textStr as NSString).draw(at: textOrigin, withAttributes: textAttrs)
                x += textSize.width
            }

            // Bolt icon when charging
            if self.state.isCharging {
                x += boltGap
                let boltRect = NSRect(
                    x: x,
                    y: (canvasHeight - boltSize.height) / 2,
                    width: boltSize.width,
                    height: boltSize.height
                )
                boltSymbol.draw(in: boltRect)
                NSColor.labelColor.set()
                boltRect.fill(using: .sourceAtop)
                x += boltSize.width
            }

            // Colored dot
            x += dotGap
            let dotColor: NSColor = self.state.isMicMuted ? .systemRed : .systemGreen
            let dotRect = NSRect(
                x: x,
                y: (canvasHeight - dotDiameter) / 2,
                width: dotDiameter,
                height: dotDiameter
            )
            dotColor.setFill()
            NSBezierPath(ovalIn: dotRect).fill()

            return true
        }

        img.isTemplate = false
        return img
    }

    init() {
        let s = DeviceState()
        s.sidetoneEnabled = SidetoneManager.getSidetone()
        let mgr = HIDManager(state: s)
        _state = State(initialValue: s)
        _hidManager = State(initialValue: mgr)
        mgr.start()
    }
}
