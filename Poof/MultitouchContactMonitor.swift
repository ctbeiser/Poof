@preconcurrency @unsafe import AppKit
import Darwin
import Foundation

@MainActor
final class MultitouchContactMonitor {
    private let observe: (GestureObservation) -> Void
    private var framework: MultitouchSupport?
    private var deviceList: CFArray?
    private var trackpads: [Trackpad] = []
    private weak var pressedTrackpad: Trackpad?

    var usesNativeClicks = false {
        didSet {
            guard oldValue != usesNativeClicks else { return }
            pressedTrackpad = nil
            for trackpad in trackpads {
                trackpad.usesNativeClicks = usesNativeClicks
                trackpad.state = GestureRecognitionState()
            }
        }
    }

    init(observe: @escaping (GestureObservation) -> Void) {
        self.observe = observe
    }

    isolated deinit {
        stop()
    }

    func start() -> MultitouchStatus {
        if !trackpads.isEmpty {
            return .running(deviceCount: trackpads.count)
        }

        do {
            let support = try MultitouchSupport()
            guard let list = unsafe support.createDeviceList()?.takeRetainedValue() else {
                return .unavailable(reason: "no devices")
            }

            for index in 0..<CFArrayGetCount(list) {
                guard let device = unsafe OpaquePointer(CFArrayGetValueAtIndex(list, index)) else {
                    continue
                }

                let trackpad = unsafe Trackpad(device: device, observe: observe)
                trackpad.usesNativeClicks = usesNativeClicks
                if trackpad.start(using: support) {
                    trackpads.append(trackpad)
                }
            }

            guard !trackpads.isEmpty else {
                return .unavailable(reason: "no device started")
            }
            framework = support
            deviceList = list // Own the borrowed MTDevice pointers until after stop.
            return .running(deviceCount: trackpads.count)
        } catch {
            return .unavailable(reason: "MultitouchSupport unavailable")
        }
    }

    func stop() {
        pressedTrackpad = nil
        if let framework {
            for trackpad in trackpads {
                trackpad.stop(using: framework)
            }
        }
        trackpads.removeAll()
        deviceList = nil
        framework = nil
    }

    func mouseDown(pressureCapable: @autoclosure () -> Bool) -> Bool {
        cancelMousePress()
        let now = ProcessInfo.processInfo.systemUptime
        let candidates = trackpads.compactMap { trackpad -> (Trackpad, TrackpadFrame)? in
            guard let frame = trackpad.state.clickCandidate(at: now),
                  frame.pressure > 0 || trackpad.mechanicalButton == true || pressureCapable() else { return nil }
            return (trackpad, frame)
        }
        guard let (pad, frame) = candidates.max(by: { $0.1.pressure < $1.1.pressure }) else { return false }
        pressedTrackpad = pad
        pad.state.mouseDown(on: frame)
        observe(.inputEvent("\(frame.contacts.count)-finger mouse down (pressure \(Int(frame.pressure)))"))
        return true
    }

    func forceClick() {
        // An AppKit stage transition already has system feedback.
        if let observation = pressedTrackpad?.state.forceClick() {
            observe(.inputEvent("Native force stage 2"))
            observe(observation)
        }
    }

    func mouseUp() {
        let result = pressedTrackpad?.state.mouseUp()
        pressedTrackpad = nil
        if let result { observe(result) }
    }

    func cancelMousePress() {
        pressedTrackpad?.state.interrupt()
        pressedTrackpad = nil
    }

    func interrupt() {
        for trackpad in trackpads {
            trackpad.state.interrupt()
        }
    }
}

@MainActor
@safe
private final class Trackpad {
    private let device: OpaquePointer
    private let observe: (GestureObservation) -> Void
    var state = GestureRecognitionState()
    var usesNativeClicks = false
    private(set) var mechanicalButton: Bool?
    private var lastCount = 0

    init(device: OpaquePointer, observe: @escaping (GestureObservation) -> Void) {
        unsafe self.device = device
        self.observe = observe
    }

    func start(using support: MultitouchSupport) -> Bool {
        let context = unsafe Unmanaged.passUnretained(self).toOpaque()
        guard unsafe support.registerFrame(device, Self.frameCallback, context) else {
            observe(.inputEvent("Contact registration failed"))
            return false
        }

        if unsafe !support.supportsForce(device) {
            guard unsafe support.registerButton(device, Self.buttonCallback, context) else {
                _ = unsafe support.unregisterFrame(device, Self.frameCallback)
                observe(.inputEvent("Button registration failed"))
                return false
            }
            mechanicalButton = false
        }

        // Request caller-managed scheduling. Both callbacks and teardown run on
        // the main run loop, just like the mouse tap, including while menus track.
        let noRunLoop: Int32 = 0x2000_0000
        let result = unsafe support.startDevice(device, noRunLoop)
        guard result == 0 else {
            unregister(using: support)
            observe(.inputEvent("Device start failed (\(result))"))
            return false
        }

        let schedule = unsafe support.schedule(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        guard schedule == 0 else {
            stop(using: support)
            observe(.inputEvent("Device scheduling failed (\(schedule))"))
            return false
        }

        observe(.inputEvent(mechanicalButton == nil ? "Listening for pressure" : "Listening for button clicks"))
        return true
    }

    func stop(using support: MultitouchSupport) {
        unregister(using: support)
        _ = unsafe support.stopDevice(device)
    }

    private func unregister(using support: MultitouchSupport) {
        _ = unsafe support.unregisterFrame(device, Self.frameCallback)
        if mechanicalButton != nil {
            _ = unsafe support.unregisterButton(device, Self.buttonCallback)
        }
    }

    private func handle(_ frame: TrackpadFrame) {
        if lastCount != frame.contacts.count {
            lastCount = frame.contacts.count
            observe(.touchCount(lastCount))
        }

        let fallback = mechanicalButton.map(GestureRecognitionState.ClickSource.mechanical) ?? .pressure
        guard let observation = state.update(frame, source: usesNativeClicks ? .native : fallback) else { return }
        if case .recognized(.quitApp, _) = observation {
            ForceFeedback.perform()
        }
        observe(observation)
    }

    private static let frameCallback: FrameCallback = { _, bytes, count, _, _, context in
        guard let context = unsafe context else { return }
        let trackpad = unsafe Unmanaged<Trackpad>.fromOpaque(context).takeUnretainedValue()
        guard let frame = unsafe TrackpadFrame.decode(bytes, count: count) else {
            trackpad.state.interrupt()
            return
        }
        trackpad.handle(frame)
    }

    private static let buttonCallback: ButtonCallback = { _, current, _, context in
        guard let context = unsafe context else { return }
        let trackpad = unsafe Unmanaged<Trackpad>.fromOpaque(context).takeUnretainedValue()
        // MultitouchSupport delivers current and previous levels before the frame.
        trackpad.mechanicalButton = current & 1 != 0
    }
}

/// Request one pulse without changing the system force response or actuator settings.
private enum ForceFeedback {
    private typealias MainConnection = @convention(c) () -> UInt32
    private typealias Actuate = @convention(c) (UInt32, UInt64, UInt64, UInt64) -> Int32

    private static let requestClick: (() -> Bool)? = {
        // CoreGraphics is already linked into the app for its lifetime.
        guard let process = unsafe dlopen(nil, RTLD_LAZY) else { return nil }
        defer { unsafe dlclose(process) }
        guard let connection = unsafe dlsym(process, "CGSMainConnectionID"),
              let feedback = unsafe dlsym(process, "CGSActuateDeviceWithPattern") else { return nil }
        let mainConnection = unsafe unsafeBitCast(connection, to: MainConnection.self)
        let actuate = unsafe unsafeBitCast(feedback, to: Actuate.self)
        return { actuate(mainConnection(), 0, 1, 0) == 0 }
    }()

    static func perform() {
        if requestClick?() != true {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }
}

extension TrackpadFrame {
    // MTGetPathFrame copies up to 32 records of 0x60 bytes. Decode only the
    // fields we use, without binding foreign memory to a Swift struct or enum.
    static func decode(_ bytes: UnsafeRawPointer?, count: Int) -> Self? {
        guard (0...32).contains(count), unsafe count == 0 || bytes != nil else {
            return nil
        }

        var contacts: [TrackpadContact] = []
        if let bytes = unsafe bytes {
            for index in 0..<count {
                let record = unsafe bytes.advanced(by: index * 0x60)
                let stage = unsafe record.load(fromByteOffset: 0x14, as: Int32.self)
                guard stage == 3 || stage == 4 else { continue }

                let path = unsafe record.load(fromByteOffset: 0x10, as: Int32.self)
                let pressure = unsafe record.load(fromByteOffset: 0x34, as: Float.self)
                let x = unsafe record.load(fromByteOffset: 0x44, as: Float.self)
                let y = unsafe record.load(fromByteOffset: 0x48, as: Float.self)
                guard x.isFinite, y.isFinite, (0...65_535).contains(pressure) else {
                    return nil
                }
                contacts.append(TrackpadContact(path: path, position: SIMD2(x, y), pressure: pressure))
            }
        }
        return Self(contacts: contacts, timestamp: ProcessInfo.processInfo.systemUptime)
    }
}

private typealias FrameCallback = @convention(c) @MainActor (
    OpaquePointer?, UnsafeRawPointer?, Int, Double, Int, UnsafeMutableRawPointer?
) -> Void

private typealias ButtonCallback = @convention(c) @MainActor (
    OpaquePointer?, UInt32, UInt32, UnsafeMutableRawPointer?
) -> Void

@safe
private final class MultitouchSupport {
    let createDeviceList: @convention(c) () -> Unmanaged<CFArray>?
    let supportsForce: @convention(c) (OpaquePointer) -> Bool
    let registerFrame: @convention(c) (OpaquePointer, FrameCallback, UnsafeMutableRawPointer) -> Bool
    let unregisterFrame: @convention(c) (OpaquePointer, FrameCallback) -> Bool
    let registerButton: @convention(c) (OpaquePointer, ButtonCallback, UnsafeMutableRawPointer) -> Bool
    let unregisterButton: @convention(c) (OpaquePointer, ButtonCallback) -> Bool
    let startDevice: @convention(c) (OpaquePointer, Int32) -> Int32
    let schedule: @convention(c) (OpaquePointer, CFRunLoop, CFString) -> Int32
    let stopDevice: @convention(c) (OpaquePointer) -> Int32

    private let handle: UnsafeMutableRawPointer

    init() throws {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let library = unsafe dlopen(path, RTLD_NOW | RTLD_LOCAL) else {
            throw LoadError.unavailable
        }

        func load<T>(_ name: String) throws -> T {
            guard let symbol = unsafe dlsym(library, name) else {
                throw LoadError.unavailable
            }
            return unsafe unsafeBitCast(symbol, to: T.self)
        }

        do {
            unsafe handle = library
            unsafe createDeviceList = try load("MTDeviceCreateList")
            unsafe supportsForce = try load("MTDeviceSupportsForce")
            unsafe registerFrame = try load("MTRegisterContactFrameCallbackWithRefcon")
            unsafe unregisterFrame = try load("MTUnregisterContactFrameCallback")
            unsafe registerButton = try load("MTRegisterButtonStateCallback")
            unsafe unregisterButton = try load("MTUnregisterButtonStateCallback")
            unsafe startDevice = try load("MTDeviceStart")
            unsafe schedule = try load("MTDeviceScheduleOnRunLoop")
            unsafe stopDevice = try load("MTDeviceStop")
        } catch {
            unsafe dlclose(library)
            throw error
        }
    }

    isolated deinit {
        unsafe dlclose(handle)
    }

    private enum LoadError: Error {
        case unavailable
    }
}

enum MultitouchStatus: Equatable {
    case stopped
    case running(deviceCount: Int)
    case unavailable(reason: String)

    var isRunning: Bool {
        if case .running = self {
            return true
        }

        return false
    }

    var displayText: String {
        switch self {
        case .stopped:
            return "Multitouch monitor stopped"

        case .running(let deviceCount):
            let noun = deviceCount == 1 ? "device" : "devices"
            return "Multitouch monitor running on \(deviceCount) \(noun)"

        case .unavailable(let reason):
            return "Multitouch monitor unavailable: \(reason)"
        }
    }
}
