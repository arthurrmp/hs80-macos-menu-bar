import Foundation
import IOKit.hid

final class HIDTransport: @unchecked Sendable {
    private let device: IOHIDDevice
    private var pendingContinuation: CheckedContinuation<[UInt8], any Error>?
    private var expectedResponseType: UInt8 = 0
    private let lock = NSLock()
    private let reportBuffer: UnsafeMutablePointer<UInt8>
    var onEvent: (([UInt8]) -> Void)?

    init(device: IOHIDDevice) {
        self.device = device
        let bufferPtr = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
        reportBuffer = bufferPtr
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(
            device, bufferPtr, 64,
            { context, _, _, _, _, data, length in
                guard let context else { return }
                let transport = Unmanaged<HIDTransport>.fromOpaque(context).takeUnretainedValue()
                let report = Array(UnsafeBufferPointer(start: data, count: length))
                transport.handleReport(report)
            },
            ctx
        )
    }

    deinit {
        reportBuffer.deallocate()
    }

    func write(_ data: [UInt8]) throws {
        let reportID = CFIndex(data[0])
        let payload = Array(data.dropFirst())
        let result = payload.withUnsafeBufferPointer { buf in
            IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, reportID, buf.baseAddress!, buf.count)
        }
        guard result == kIOReturnSuccess else {
            throw HIDError.writeFailed(result)
        }
    }

    func query(_ data: [UInt8], timeout: TimeInterval = 1.0, retries: Int = 2) async throws -> [UInt8] {
        let cmdType = data.count > 3 ? data[3] : 0x02
        for attempt in 0...retries {
            do {
                return try await singleQuery(data, cmdType: cmdType, timeout: timeout)
            } catch HIDError.timeout where attempt < retries {
                continue
            }
        }
        throw HIDError.timeout
    }

    private func singleQuery(_ data: [UInt8], cmdType: UInt8, timeout: TimeInterval) async throws -> [UInt8] {
        try await withCheckedThrowingContinuation { continuation in
            lock.lock()
            let old = pendingContinuation
            pendingContinuation = continuation
            expectedResponseType = cmdType
            lock.unlock()
            // Cancel any leaked continuation
            old?.resume(throwing: HIDError.timeout)

            do {
                try write(data)
            } catch {
                lock.lock()
                pendingContinuation = nil
                lock.unlock()
                continuation.resume(throwing: error)
                return
            }

            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [weak self] in
                guard let self else { return }
                self.lock.lock()
                let cont = self.pendingContinuation
                self.pendingContinuation = nil
                self.lock.unlock()
                cont?.resume(throwing: HIDError.timeout)
            }
        }
    }

    var debugLogging = false

    private func handleReport(_ report: [UInt8]) {
        if debugLogging {
            let hex = report.prefix(16).map { String(format: "%02x", $0) }.joined(separator: " ")
            print("[RAW HID] \(hex)")
        }
        lock.lock()
        let cont = pendingContinuation
        let isResponse = cont != nil && report.count > 2 && report[2] == expectedResponseType
        if isResponse {
            pendingContinuation = nil
        }
        lock.unlock()

        if isResponse {
            cont?.resume(returning: report)
        } else {
            onEvent?(report)
        }
    }
}

enum HIDError: Error, LocalizedError {
    case writeFailed(IOReturn)
    case timeout
    case deviceNotFound

    var errorDescription: String? {
        switch self {
        case .writeFailed(let code): return "HID write failed: \(code)"
        case .timeout: return "HID response timeout"
        case .deviceNotFound: return "HS80 not found"
        }
    }
}
