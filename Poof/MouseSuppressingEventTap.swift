@preconcurrency @unsafe import AppKit
@preconcurrency @unsafe import CoreGraphics
import Foundation

/// Pair the native click with recent contacts and consume only that sequence.
@MainActor
final class MouseSuppressingEventTap {
    private let monitor: MultitouchContactMonitor
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var suppressedNumber: Int64?

    init(monitor: MultitouchContactMonitor) {
        self.monitor = monitor
    }

    isolated deinit {
        stop()
    }

    func start() -> EventTapStatus {
        if let tap, CGEvent.tapIsEnabled(tap: tap) {
            return .running
        }
        stop()

        let mouseMask = [CGEventType.leftMouseDown, .leftMouseDragged, .leftMouseUp]
            .reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }

        // Quartz transports pressure in a gesture (29). Only after conversion
        // to NSEvent does it become .pressure (34), which the tap mask drops.
        guard let port = unsafe CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mouseMask | NSEvent.EventTypeMask.gesture.rawValue,
            callback: Self.callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return .failed }
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            CFMachPortInvalidate(port)
            return .failed
        }

        tap = port
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        monitor.usesNativeClicks = true
        return .running
    }

    func stop() {
        monitor.usesNativeClicks = false
        if let tap {
            CFMachPortInvalidate(tap)
        }
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        tap = nil
        source = nil
        suppressedNumber = nil
    }

    private func suppress(_ type: CGEventType, event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            monitor.cancelMousePress()
            suppressedNumber = nil
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return false

        case .leftMouseDown:
            let matches = monitor.mouseDown(
                pressureCapable: NSEvent(cgEvent: event)?.associatedEventsMask.contains(.pressure) == true
            )
            suppressedNumber = matches ? event.getIntegerValueField(.mouseEventNumber) : nil
            return matches

        case .leftMouseDragged:
            return suppressedNumber == event.getIntegerValueField(.mouseEventNumber)

        case .leftMouseUp:
            guard suppressedNumber == event.getIntegerValueField(.mouseEventNumber) else { return false }
            suppressedNumber = nil
            monitor.mouseUp()
            return true

        default:
            guard suppressedNumber != nil, type.rawValue == NSEvent.EventType.gesture.rawValue,
                  let pressure = NSEvent(cgEvent: event), pressure.type == .pressure else { return false }
            if pressure.stage >= 2 {
                monitor.forceClick()
            }
            return true
        }
    }

    private static let callback: CGEventTapCallBack = { _, type, event, context in
        guard let context = unsafe context else { return unsafe Unmanaged.passUnretained(event) }
        let owner = unsafe Unmanaged<MouseSuppressingEventTap>.fromOpaque(context).takeUnretainedValue()
        if owner.suppress(type, event: event) {
            return nil
        }
        return unsafe Unmanaged.passUnretained(event)
    }
}

enum EventTapStatus: Equatable {
    case stopped
    case running
    case failed

    var displayText: String {
        switch self {
        case .stopped: "Stopped"
        case .running: "Tracking and suppressing matching clicks"
        case .failed: "Click suppression unavailable"
        }
    }
}
