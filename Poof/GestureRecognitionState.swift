import Foundation

struct TrackpadContact {
    let path: Int32
    let position: SIMD2<Float> // millimeters
    let pressure: Float
}

struct TrackpadFrame {
    let contacts: [TrackpadContact]
    let timestamp: TimeInterval

    var pressure: Float {
        contacts.reduce(0) { max($0, $1.pressure) }
    }
}

/// One recognizer per trackpad. A deeper press replaces the pending normal click.
struct GestureRecognitionState {
    enum ClickSource: Equatable {
        case native
        case pressure
        case mechanical(Bool)
    }

    private struct Thresholds {
        let fingers: Int
        let click: Float
        let force: Float

        static let release: Float = 70
        static let supported = [
            Self(fingers: 4, click: 175, force: 650),
            Self(fingers: 5, click: 200, force: 600)
        ]

        static func forCount(_ count: Int) -> Self? {
            supported.first { $0.fingers == count }
        }
    }

    static let supportedFingerCounts = Thresholds.supported.map(\.fingers)

    private enum Phase {
        case tracking
        case pending(Int)
        case forceSent
        case cancelled(String)

        var isPressed: Bool {
            switch self {
            case .pending, .forceSent: true
            case .tracking, .cancelled: false
            }
        }

        mutating func cancel(_ reason: String) {
            switch self {
            case .pending, .tracking:
                self = .cancelled(reason)

            case .forceSent, .cancelled:
                break
            }
        }
    }

    private var phase = Phase.tracking
    private var origins: [Int32: SIMD2<Float>] = [:]
    private var latestFrame: TrackpadFrame?
    private var peak: Float = 0

    // Use receipt time for both streams. The private frame clock and CGEvent
    // timestamps don't necessarily have the same epoch or scale.
    func clickCandidate(at time: TimeInterval) -> TrackpadFrame? {
        guard let latestFrame, (0...0.08).contains(time - latestFrame.timestamp),
              Thresholds.forCount(latestFrame.contacts.count) != nil else { return nil }
        return latestFrame
    }

    mutating func mouseDown(on frame: TrackpadFrame) {
        self = Self()
        latestFrame = frame
        phase = .pending(frame.contacts.count)
        peak = frame.pressure
        for contact in frame.contacts {
            origins[contact.path] = contact.position
        }
    }

    mutating func mouseUp() -> GestureObservation? {
        let result = finish()
        // Another click can arrive with the same fingers still resting.
        let frame = latestFrame
        self = Self()
        latestFrame = frame
        return result
    }

    mutating func forceClick() -> GestureObservation? {
        guard case .pending(let count) = phase else { return nil }
        phase = .forceSent
        return .recognized(.quitApp(fingerCount: count), pressure: peak)
    }

    mutating func interrupt() {
        latestFrame = nil
        guard peak > 0 || phase.isPressed else { return }
        phase.cancel("Interrupted press")
    }

    mutating func update(_ frame: TrackpadFrame, source: ClickSource) -> GestureObservation? {
        if let latestFrame, frame.timestamp - latestFrame.timestamp > 0.35 {
            interrupt()
        }

        let previousPressure = latestFrame?.pressure ?? 0
        latestFrame = frame
        if source == .native, case .tracking = phase { return nil }

        let count = frame.contacts.count
        let thresholds = Thresholds.forCount(count)
        let pressure = frame.pressure

        let trackingMovement = thresholds != nil || !origins.isEmpty
        if count > 5 || (trackingMovement && movedTooFar(frame.contacts)) {
            phase.cancel("Ignored moving or extra contacts")
        }

        if thresholds != nil {
            peak = max(peak, pressure)
        }

        let pressed: Bool
        let released: Bool
        switch source {
        case .native:
            // Stage changes and mouse-up arrive in order at the tap. The
            // independent contact stream can report lift before stage 2.
            return nil

        case .pressure:
            pressed = thresholds.map { pressure > previousPressure && pressure > $0.click } ?? false
            released = pressure < Thresholds.release

        case .mechanical(let down):
            pressed = down
            released = !down
        }
        if count == 0 || (phase.isPressed && released) {
            defer { self = Self() }
            return finish()
        }

        guard let thresholds else { return nil }
        if case .tracking = phase, pressed {
            phase = .pending(count)
        }
        if source == .pressure, pressure > thresholds.force {
            return forceClick()
        }
        return nil
    }

    private func finish() -> GestureObservation? {
        switch phase {
        case .cancelled(let reason):
            return .inputEvent(reason)

        case .tracking:
            return peak > 0 ? .inputEvent("Below click threshold, peak \(Int(peak))") : nil

        case .pending(let count):
            return .recognized(.closeWindow(fingerCount: count), pressure: peak)

        case .forceSent:
            return nil
        }
    }

    private mutating func movedTooFar(_ contacts: [TrackpadContact]) -> Bool {
        // Compare the same paths across frames. Adding or lifting the fifth
        // finger moves the centroid even when the others haven't moved.
        for contact in contacts {
            guard let origin = origins[contact.path] else {
                origins[contact.path] = contact.position
                continue
            }
            let delta = contact.position - origin
            if delta.x * delta.x + delta.y * delta.y > 6 * 6 {
                return true
            }
        }
        return false
    }
}

enum GestureObservation {
    case inputEvent(String)
    case touchCount(Int)
    case recognized(GestureAction, pressure: Float)
}

enum GestureAction: Hashable, Sendable {
    case closeWindow(fingerCount: Int)
    case quitApp(fingerCount: Int)

    enum Press: String, CaseIterable {
        case click = "Click"
        case forceClick = "Force click"

        var shortcut: KeyboardShortcut {
            switch self {
            case .click: .commandW
            case .forceClick: .commandQ
            }
        }
    }

    var press: Press {
        switch self {
        case .closeWindow: .click
        case .quitApp: .forceClick
        }
    }

    var shortcut: KeyboardShortcut { press.shortcut }

    var gestureDescription: String {
        switch self {
        case .closeWindow(let count), .quitApp(let count):
            "\(count)-finger \(press.rawValue.lowercased())"
        }
    }
}
