// Checks accessibility permission.

import ApplicationServices
import AppKit

@MainActor
final class PermissionsManager: ObservableObject {
    static let shared = PermissionsManager()

    @Published var isAccessibilityTrusted: Bool = false
    private var timer: Timer?

    init() {
        checkStatus()

        // Catch permission changes made in System Settings while the app runs
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidBecomeActive),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    deinit {
        timer?.invalidate()
    }

    @objc private func applicationDidBecomeActive() {
        checkStatus()
    }

    /// Re-checks trust and polls only while it remains denied
    func checkStatus() {
        isAccessibilityTrusted = AXIsProcessTrusted()
        if isAccessibilityTrusted {
            stopPolling()
        } else {
            startPolling()
        }
    }

    func checkAndRequestAccessibility() {
        if !AXIsProcessTrusted() {
            let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
            AXIsProcessTrustedWithOptions(options)
        }
    }

    private func startPolling() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.checkStatus()
            }
        }
    }

    private func stopPolling() {
        timer?.invalidate()
        timer = nil
    }
}
