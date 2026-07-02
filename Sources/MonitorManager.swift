// Detects monitor arrangement and manages per-monitor head position centers.

import AppKit
import CoreGraphics

struct MonitorBounds {
    var minPitch: Double  // radians, negative = down
    var maxPitch: Double  // radians, positive = up
    var minYaw: Double    // radians, negative = right
    var maxYaw: Double    // radians, positive = left
}

struct MonitorCenter {
    var pitch: Double = 0.0
    var yaw: Double = 0.0
    var roll: Double = 0.0
    var isCalibrated: Bool = false
}

final class MonitorManager: ObservableObject {
    static let shared = MonitorManager()

    @Published var monitorCount: Int = 1
    @Published var currentMonitorIndex: Int = 0
    @Published var bounds: MonitorBounds = MonitorBounds(
        minPitch: -20.0 * .pi / 180.0,
        maxPitch: 20.0 * .pi / 180.0,
        minYaw: -20.0 * .pi / 180.0,
        maxYaw: 20.0 * .pi / 180.0
    )

    // Per-monitor centers (indexed by screen position in NSScreen.screens)
    private var monitorCenters: [Int: MonitorCenter] = [:]

    // Assumed distance from user to monitor (mm)
    private let assumedViewingDistance: CGFloat = 600.0

    private init() {
        updateMonitorBounds()

        // Listen for display configuration changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(displaysChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        // Start cursor tracking
        startCursorTracking()
    }

    @objc private func displaysChanged() {
        updateMonitorBounds()
        // Clear calibration when monitors change
        monitorCenters.removeAll()
    }

    private func startCursorTracking() {
        // Poll cursor position to detect current monitor
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.updateCurrentMonitor()
        }
    }

    /// Callback when switching to uncalibrated monitor
    var onUncalibratedMonitorEntered: (() -> Void)?

    private func updateCurrentMonitor() {
        let mouseLocation = NSEvent.mouseLocation
        let screens = NSScreen.screens

        for (index, screen) in screens.enumerated() {
            if screen.frame.contains(mouseLocation) {
                if currentMonitorIndex != index {
                    let wasCalibrated = monitorCenters[index]?.isCalibrated ?? false
                    currentMonitorIndex = index

                    // Trigger auto-recenter for uncalibrated monitor
                    if !wasCalibrated {
                        onUncalibratedMonitorEntered?()
                    }
                }
                return
            }
        }
    }

    /// Get the center for the current monitor
    func getCurrentCenter() -> MonitorCenter {
        return monitorCenters[currentMonitorIndex] ?? MonitorCenter()
    }

    /// Set the center for the current monitor
    func setCurrentCenter(pitch: Double, yaw: Double, roll: Double) {
        monitorCenters[currentMonitorIndex] = MonitorCenter(
            pitch: pitch,
            yaw: yaw,
            roll: roll,
            isCalibrated: true
        )
    }

    /// Check if current monitor has been calibrated
    func isCurrentMonitorCalibrated() -> Bool {
        return monitorCenters[currentMonitorIndex]?.isCalibrated ?? false
    }

    func updateMonitorBounds() {
        let screens = NSScreen.screens
        monitorCount = screens.count

        guard let primary = NSScreen.main ?? screens.first else {
            return
        }

        // User assumed at center of primary monitor
        let primaryFrame = primary.frame
        let userX = primaryFrame.midX
        let userY = primaryFrame.midY

        // Find the bounding box of all monitors
        var minX = primaryFrame.minX
        var maxX = primaryFrame.maxX
        var minY = primaryFrame.minY
        var maxY = primaryFrame.maxY

        for screen in screens {
            let frame = screen.frame
            minX = min(minX, frame.minX)
            maxX = max(maxX, frame.maxX)
            minY = min(minY, frame.minY)
            maxY = max(maxY, frame.maxY)
        }

        // Points per mm (rough estimate: 4 points per mm for retina)
        let pointsPerMm: CGFloat = 4.0

        // Calculate angles to edges of monitor space
        let leftDistance = (userX - minX) / pointsPerMm
        let rightDistance = (maxX - userX) / pointsPerMm
        let upDistance = (maxY - userY) / pointsPerMm
        let downDistance = (userY - minY) / pointsPerMm

        // Convert to angles using atan
        let maxYawAngle = atan(leftDistance / assumedViewingDistance)
        let minYawAngle = -atan(rightDistance / assumedViewingDistance)
        let maxPitchAngle = atan(upDistance / assumedViewingDistance)
        let minPitchAngle = -atan(downDistance / assumedViewingDistance)

        // Add margin and clamp
        let margin = 5.0 * .pi / 180.0
        let maxAngle = 60.0 * .pi / 180.0
        let minSingleMonitor = 20.0 * .pi / 180.0

        bounds = MonitorBounds(
            minPitch: max(-maxAngle, min(-minSingleMonitor, minPitchAngle - margin)),
            maxPitch: min(maxAngle, max(minSingleMonitor, maxPitchAngle + margin)),
            minYaw: max(-maxAngle, min(-minSingleMonitor, minYawAngle - margin)),
            maxYaw: min(maxAngle, max(minSingleMonitor, maxYawAngle + margin))
        )
    }
}
