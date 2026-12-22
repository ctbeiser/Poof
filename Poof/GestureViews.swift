import AppKit
import ServiceManagement
import SwiftUI

struct GestureMenuView: View {
    @ObservedObject var daemon: GestureDaemon
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @State private var optionHeld = false

    private static let counts = GestureRecognitionState.supportedFingerCounts.map(String.init).formatted(.list(type: .or))

    var body: some View {
        let ready = daemon.permissionState.isReady
        VStack(spacing: 16) {
            HStack {
                Text(ready ? "Poof" : "Set up Poof")
                    .font(.title2.weight(.semibold))
                Spacer()
                if !ready {
                    Text(daemon.permissionState.setupInstruction)
                        .font(.callout)
                        .foregroundStyle(.primary.opacity(0.7))
                }
            }

            VStack(spacing: 0) {
                if ready {
                    let canTest = GestureRecognitionState.supportedFingerCounts.contains(daemon.touchCount)
                    HStack(spacing: 16) {
                        TrackpadDiagram(touchCount: daemon.touchCount, highlighted: canTest)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(daemon.touchDescription)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(canTest ? "Click to test" : "\(Self.counts) fingers")
                                .font(.title2.weight(.semibold))
                            GestureFeedback(daemon: daemon)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxHeight: .infinity)
                    ShortcutGuide(daemon: daemon)
                } else {
                    PermissionSetup(daemon: daemon)
                }
            }
            .frame(height: 168)
            .padding(.horizontal, 14)
            .background(.background.opacity(0.62), in: RoundedRectangle(cornerRadius: 15))
            .overlay {
                RoundedRectangle(cornerRadius: 15)
                    .strokeBorder(.primary.opacity(0.08))
            }

            HStack {
                if optionHeld {
                    Button {
                        dismiss()
                        openWindow(id: GestureDiagnosticsView.windowID)
                        NSApp.activate()
                    } label: {
                        Label("Diagnostics…", systemImage: "waveform.path.ecg")
                    }
                } else {
                    StartAtLoginToggle()
                }
                Spacer()
                Button("Quit Poof") {
                    NSApp.terminate(nil)
                }
            }
            .buttonStyle(.borderless)
            .font(.callout)
        }
        .padding(18)
        .frame(width: 362)
        .fixedSize(horizontal: false, vertical: true)
        .onModifierKeysChanged(mask: .option) { _, modifiers in
            optionHeld = modifiers.contains(.option)
        }
        .onAppear { daemon.setPanel(.menu, open: true) }
        .onDisappear { daemon.setPanel(.menu, open: false) }
    }
}

private struct StartAtLoginToggle: View {
    @State private var enabled = false
    @State private var updateFailed = false

    var body: some View {
        Toggle("Start at Login", isOn: Binding(get: { enabled }, set: setEnabled))
            .toggleStyle(.checkbox)
            .controlSize(.small)
            .onAppear(perform: refresh)
            .alert("Couldn’t change Start at Login", isPresented: $updateFailed) {
                Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
                Button("Cancel", role: .cancel) { updateFailed = false }
            }
    }

    private func refresh() {
        enabled = SMAppService.mainApp.status == .enabled
    }

    private func setEnabled(_ newValue: Bool) {
        let service = SMAppService.mainApp
        let status = service.status
        do {
            if newValue && status != .enabled && status != .requiresApproval {
                try service.register()
            } else if !newValue && status == .enabled {
                try service.unregister()
            }
        } catch {
            updateFailed = service.status != .requiresApproval
        }
        refresh()
        if newValue && service.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
    }
}

private struct PermissionSetup: View {
    @ObservedObject var daemon: GestureDaemon

    var body: some View {
        ForEach(SystemPermissionState.Permission.allCases, id: \.self) { permission in
            let title = permission == .postEvents ? "Send Shortcuts" : "Monitor Trackpad"
            if permission != SystemPermissionState.Permission.allCases.first {
                Divider()
            }
            HStack(spacing: 10) {
                Image(systemName: permission == .inputMonitoring ? "hand.tap" : "keyboard")
                    .font(.title2)
                    .frame(width: 22)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                    Text("Requires \(permission.title)")
                        .font(.callout)
                        .foregroundStyle(.primary.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if daemon.permissionState.allows(permission) {
                    Label("Allowed", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.callout)
                } else {
                    Button("Allow…") {
                        daemon.requestPermission(permission)
                    }
                    .accessibilityLabel("Allow \(title)")
                }
            }
            .frame(maxHeight: .infinity)
        }
    }
}

private struct GestureFeedback: View {
    @ObservedObject var daemon: GestureDaemon

    var body: some View {
        if let preview = daemon.preview {
            Text("\(preview.gestureDescription) → ⌘\(preview.shortcut.key)")
                .accessibilityLabel("\(preview.gestureDescription), \(preview.shortcut.displayName)")
        } else if let issue = daemon.monitoringIssue {
            Label(issue, systemImage: "exclamationmark.triangle.fill")
                .font(.callout)
        }
    }
}

private struct ShortcutGuide: View {
    @ObservedObject var daemon: GestureDaemon

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 0) {
            ForEach(GestureAction.Press.allCases, id: \.self) { press in
                Divider()
                GridRow {
                    Text(press == .click ? "Click & release" : "Force click")
                        .font(.headline)
                    Text(press == .click ? "Close tab or window" : "Quit app")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ShortcutKeys(shortcut: press.shortcut, highlighted: daemon.preview?.press == press, count: daemon.previewCount)
                }
                .frame(height: 41)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct ShortcutKeys: View {
    let shortcut: KeyboardShortcut
    let highlighted: Bool
    let count: Int

    var body: some View {
        HStack(spacing: 3) {
            keycap("⌘")
            keycap(shortcut.key)
        }
        .phaseAnimator([false, true], trigger: count) { keys, pressed in
            keys.opacity(pressed && highlighted ? 0.55 : 1)
        } animation: { _ in .easeOut(duration: 0.12) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shortcut.displayName)
        .accessibilityAddTraits(.isStaticText)
    }

    private func keycap(_ key: String) -> some View {
        Text(key)
            .font(.headline)
            .frame(width: 22, height: 21)
            .foregroundStyle(highlighted ? Color.white : Color.primary)
            .background(highlighted ? Color.accentColor : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 5))
            .overlay {
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(.primary.opacity(0.12))
            }
    }
}

struct GestureDiagnosticsView: View {
    static let windowID = "diagnostics"
    @ObservedObject var daemon: GestureDaemon
    @State private var copyMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label(daemon.statusText, systemImage: daemon.statusSymbolName)
                .font(.title2.weight(.semibold))
            details(daemon.connectionDetails)
            Divider()
            details(daemon.activityDetails)
            Divider()
            HStack {
                Button("Refresh Status", action: daemon.refreshPermissions)
                Spacer()
                Button(copyMessage ?? "Copy Diagnostics") {
                    copyMessage = daemon.copyDiagnostics() ? "Copied" : "Copy failed"
                }
                .frame(minWidth: 124, alignment: .trailing)
            }
        }
        .padding(22)
        .frame(width: 486)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { daemon.setPanel(.diagnostics, open: true) }
        .onDisappear { daemon.setPanel(.diagnostics, open: false) }
        .task(id: copyMessage) {
            guard copyMessage != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copyMessage = nil }
        }
    }

    private func details(_ items: [(label: String, value: String)]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(items, id: \.label) { item in
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    Text(item.label)
                        .foregroundStyle(.secondary)
                        .frame(width: 96, alignment: .leading)
                    Text(item.value)
                        .textSelection(.enabled)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
