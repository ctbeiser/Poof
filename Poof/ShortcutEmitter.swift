@preconcurrency @unsafe import Carbon.HIToolbox
@preconcurrency @unsafe import CoreGraphics

struct ShortcutEmitter {
    private let source = CGEventSource(stateID: .combinedSessionState)

    func post(_ shortcut: KeyboardShortcut) -> Bool {
        guard
            let keyDown = CGEvent(
                keyboardEventSource: source,
                virtualKey: shortcut.keyCode,
                keyDown: true
            ),
            let keyUp = CGEvent(
                keyboardEventSource: source,
                virtualKey: shortcut.keyCode,
                keyDown: false
            )
        else {
            return false
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }
}

enum KeyboardShortcut: Equatable, Sendable {
    case commandW
    case commandQ

    var keyCode: CGKeyCode {
        switch self {
        case .commandW:
            return CGKeyCode(kVK_ANSI_W)

        case .commandQ:
            return CGKeyCode(kVK_ANSI_Q)
        }
    }

    var key: String {
        switch self {
        case .commandW: "W"
        case .commandQ: "Q"
        }
    }

    var displayName: String { "Command-\(key)" }
}
