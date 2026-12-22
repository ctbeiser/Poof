@preconcurrency @unsafe import AppKit
import Combine
@preconcurrency @unsafe import CoreGraphics
import Foundation

private struct GestureResult {
    enum Outcome {
        case simulated
        case sent
        case blocked
        case failed
    }

    let action: GestureAction
    let pressure: Float
    let outcome: Outcome

    var gestureDescription: String {
        let detail = pressure > 0 ? " (pressure \(Int(pressure)))" : ""
        return action.gestureDescription + detail
    }

    var shortcutDescription: String {
        switch outcome {
        case .simulated: "Would send \(action.shortcut.displayName)"
        case .sent: "Sent \(action.shortcut.displayName)"
        case .blocked: "Blocked by posting permission"
        case .failed: "Could not create shortcut events"
        }
    }
}

@MainActor
final class GestureDaemon: ObservableObject {
    enum Panel {
        case menu
        case diagnostics
    }

    private var openPanels: Set<Panel> = []
    private var isPreviewing: Bool { !openPanels.isEmpty }

    @Published private(set) var previewCount = 0
    @Published private(set) var permissionState: SystemPermissionState
    @Published private var multitouchStatus: MultitouchStatus = .stopped
    @Published private var eventTapStatus: EventTapStatus = .stopped
    @Published private(set) var touchCount = 0
    @Published private var lastInputDescription = "No gesture input yet"
    @Published private var lastResult: GestureResult?
    private var recentInputDescriptions: [String] = []

    var preview: GestureAction? { previewCount > 0 ? lastResult?.action : nil }

    var monitoringIssue: String? {
        if !multitouchStatus.isRunning { return "Trackpad unavailable" }
        if !permissionState.canPostEvents { return "Permission needed to send shortcuts" }
        if eventTapStatus != .running { return "Clicks also reach the active app" }
        return nil
    }

    var statusSymbolName: String {
        monitoringIssue == nil ? "hand.tap" : "exclamationmark.triangle"
    }

    var statusText: String {
        monitoringIssue ?? "Running"
    }

    var touchDescription: String {
        switch touchCount {
        case 0: "No fingers detected"
        case 1: "1 finger detected"
        default: "\(touchCount) fingers detected"
        }
    }

    var connectionDetails: [(label: String, value: String)] {
        [
            ("Permissions", permissionState.displayText),
            ("Multitouch", multitouchStatus.displayText),
            ("Event tap", eventTapStatus.displayText)
        ]
    }

    var activityDetails: [(label: String, value: String)] {
        [
            ("Touch", touchDescription),
            ("Last input", lastInputDescription),
            ("Last gesture", lastResult?.gestureDescription ?? "No gesture matched yet"),
            ("Last shortcut", lastResult?.shortcutDescription ?? "No shortcut sent")
        ]
    }

    private let inputHistoryLimit = 40
    private let shortcutEmitter = ShortcutEmitter()
    private lazy var multitouchMonitor = MultitouchContactMonitor { [weak self] observation in
        self?.record(observation)
    }
    private lazy var mouseEventTap = MouseSuppressingEventTap(monitor: multitouchMonitor)
    private var permissionRefreshTimer: Timer?
    private var workspaceObservers: Set<AnyCancellable> = []

    init() {
        permissionState = SystemPermissionState.current()
        observeWorkspace()
        permissionRefreshTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshPermissions()
            }
        }
        startMonitoring()
    }

    isolated deinit {
        permissionRefreshTimer?.invalidate()
    }

    func setPanel(_ panel: Panel, open: Bool) {
        let wasPreviewing = isPreviewing
        if open {
            openPanels.insert(panel)
        } else {
            openPanels.remove(panel)
        }
        if open { refreshPermissions() }
        guard wasPreviewing != isPreviewing else { return }
        // A press that started in a preview must never post on release.
        multitouchMonitor.interrupt()
        previewCount = 0
    }

    func requestPermission(_ permission: SystemPermissionState.Permission) {
        // Register Poof with macOS before showing the corresponding privacy pane.
        SystemPermissionState.current().request(permission)
        NSWorkspace.shared.open(permission.settingsURL)
        refreshPermissions()
    }

    func refreshPermissions() {
        let current = SystemPermissionState.current()
        if current != permissionState {
            permissionState = current
        }
        startMonitoring()
    }

    func copyDiagnostics() -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(diagnosticsText, forType: .string)
    }

    private func observeWorkspace() {
        let notifications = NSWorkspace.shared.notificationCenter
        notifications.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .merge(with: notifications.publisher(for: NSWorkspace.activeSpaceDidChangeNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                // Don't deliver a pending close to a newly focused application.
                self?.multitouchMonitor.interrupt()
            }
            .store(in: &workspaceObservers)

        notifications.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                stopMonitoring()
                refreshPermissions()
            }
            .store(in: &workspaceObservers)
    }

    private func stopMonitoring() {
        mouseEventTap.stop()
        multitouchMonitor.stop()
        multitouchStatus = .stopped
        eventTapStatus = .stopped
        touchCount = 0
    }

    private func startMonitoring() {
        if !multitouchStatus.isRunning {
            multitouchStatus = multitouchMonitor.start()
        }

        let status: EventTapStatus
        if !multitouchStatus.isRunning || !permissionState.canPostEvents {
            mouseEventTap.stop()
            status = .stopped
        } else {
            status = mouseEventTap.start()
        }
        if eventTapStatus != status {
            eventTapStatus = status
        }
    }

    private func perform(_ action: GestureAction, pressure: Float) {
        let outcome: GestureResult.Outcome
        if isPreviewing {
            previewCount += 1
            outcome = .simulated
        } else if !CGPreflightPostEventAccess() {
            outcome = .blocked
        } else {
            outcome = shortcutEmitter.post(action.shortcut) ? .sent : .failed
        }
        let result = GestureResult(action: action, pressure: pressure, outcome: outcome)
        lastResult = result
        appendInputDescription("\(result.gestureDescription) – \(result.shortcutDescription)")
    }

    private func record(_ observation: GestureObservation) {
        switch observation {
        case .inputEvent(let source):
            lastInputDescription = source
            appendInputDescription(source)

        case .touchCount(let count):
            touchCount = count
            appendInputDescription(touchDescription)

        case .recognized(let action, let pressure):
            lastInputDescription = action.gestureDescription
            perform(action, pressure: pressure)
        }
    }

    private func appendInputDescription(_ description: String) {
        if recentInputDescriptions.last != description {
            recentInputDescriptions.append(description)
        }

        if recentInputDescriptions.count > inputHistoryLimit {
            recentInputDescriptions.removeFirst(recentInputDescriptions.count - inputHistoryLimit)
        }
    }

    private var diagnosticsText: String {
        let details = (connectionDetails + activityDetails).map { "\($0.label): \($0.value)" }.joined(separator: "\n")
        let history = recentInputDescriptions.isEmpty ? ["No gesture input yet"] : recentInputDescriptions
        return """
        Previewing: \(isPreviewing)
        Status: \(statusText)
        \(details)
        Recent input:
        \(history.map { "- \($0)" }.joined(separator: "\n"))
        """
    }
}

struct SystemPermissionState: Equatable {
    let canListenToEvents: Bool
    let canPostEvents: Bool

    enum Permission: CaseIterable {
        // Keep Input Monitoring last because macOS may ask to restart Poof.
        case postEvents
        case inputMonitoring

        var title: String {
            switch self {
            case .inputMonitoring:
                return "Input Monitoring"

            case .postEvents:
                if #available(macOS 27.3, *) { return "System & App Protection Override" }
                if #available(macOS 27, *) { return "Device Control and Data Access" }
                return "Accessibility"
            }
        }

        var settingsURL: URL {
            let pane = self == .inputMonitoring ? "Privacy_ListenEvent" : "Privacy_Accessibility"
            guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") else {
                preconditionFailure("Invalid privacy settings URL")
            }
            return url
        }
    }

    func allows(_ permission: Permission) -> Bool {
        switch permission {
        case .inputMonitoring: canListenToEvents
        case .postEvents: canPostEvents
        }
    }

    var isReady: Bool {
        Permission.allCases.allSatisfy(allows)
    }

    var setupInstruction: String {
        Permission.allCases.contains(where: allows) ? "1 permission left" : "Allow both to continue"
    }

    var displayText: String {
        if isReady {
            return "Permissions granted"
        }

        let missingPermissions = Permission.allCases.filter { !allows($0) }.map(\.title)

        return "\(missingPermissions.formatted(.list(type: .and))) needed"
    }

    func request(_ permission: Permission) {
        guard !allows(permission) else { return }
        switch permission {
        case .inputMonitoring:
            _ = CGRequestListenEventAccess()

        case .postEvents:
            _ = CGRequestPostEventAccess()
        }
    }

    static func current() -> SystemPermissionState {
        SystemPermissionState(
            canListenToEvents: CGPreflightListenEventAccess(),
            canPostEvents: CGPreflightPostEventAccess()
        )
    }
}
