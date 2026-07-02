// Menu bar app entry point.

import SwiftUI
import Combine

@main
struct AirNodApp: App {
    @ObservedObject private var motionManager = HeadphoneMotionManager.shared
    @ObservedObject private var permissionsManager = PermissionsManager.shared
    @ObservedObject private var iconRenderer = MenuBarIconRenderer.shared

    @Environment(\.openWindow) var openWindow

    init() {
        // Restore state on app launch if it was previously active
        HeadphoneMotionManager.shared.restoreIfNeeded()

        // Icon follows the controller's published state
        MenuBarIconRenderer.shared.bind(to: HeadphoneMotionManager.shared)
    }

    var body: some Scene {
        MenuBarExtra {
            Button("Recenter") {
                motionManager.recenter()
            }
            .keyboardShortcut("c", modifiers: [.command, .option])

            Divider()

            Toggle("Enable Head Tracking", isOn: Binding(
                get: { motionManager.isActive },
                set: { $0 ? motionManager.startUpdates() : motionManager.stopUpdates() }
            ))
            .keyboardShortcut("a", modifiers: [.command, .option])

            Divider()

            // Dynamic status display
            if !motionManager.isConnected {
                Label("AirPods Not Connected", systemImage: "airpodspro")
                    .foregroundColor(.secondary)
            } else if !motionManager.isActive {
                Label("Head Tracking Paused", systemImage: "pause.circle")
            } else if !motionManager.isReceivingData {
                Label("Waiting for Motion...", systemImage: "hourglass")
            } else if motionManager.isLookingAway {
                Label("Looking Away (Paused)", systemImage: "eye.slash")
                    .foregroundColor(.secondary)
            } else {
                Label("Tracking Active", systemImage: "checkmark.circle.fill")
            }

            if !permissionsManager.isAccessibilityTrusted {
                Label("Accessibility Required", systemImage: "exclamationmark.triangle")
                    .foregroundColor(.orange)
            }

            Divider()

            SettingsLink {
                Text("Settings...")
            }
            .keyboardShortcut(",", modifiers: .command)

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        } label: {
            Image(nsImage: iconRenderer.currentImage)
        }
        .menuBarExtraStyle(.menu)

        Settings {
            PreferencesView()
        }
    }
}
