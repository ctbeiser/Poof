//
//  PoofApp.swift
//  Poof
//
//  Created by Chris Beiser on 5/10/26.
//

import SwiftUI

@main
struct PoofApp: App {
    @StateObject private var daemon = GestureDaemon()

    var body: some Scene {
        MenuBarExtra("Poof", image: .menuBarIcon) {
            GestureMenuView(daemon: daemon)
        }
        .menuBarExtraStyle(.window)

        Window("Poof Diagnostics", id: GestureDiagnosticsView.windowID) {
            GestureDiagnosticsView(daemon: daemon)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}
