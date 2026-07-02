// Processes AirPods motion data for gesture detection.

import CoreMotion
import Combine

@MainActor
final class HeadphoneMotionManager: NSObject, ObservableObject {
    static let shared = HeadphoneMotionManager()

    let settings = MotionSettings.shared
    private let motionManager = CMHeadphoneMotionManager()
    private let inputSynthesizer = InputSynthesizer()
    private let audioLooper = AudioLooper()

    private let singleMonitorLimit: Double = 20.0 * .pi / 180.0 // ±20 degrees

    // State
    @Published var isConnected: Bool = false
    @Published var isActive: Bool = false {
        didSet {
            // Prevent feedback loop - only save if value actually changed
            if isActive != oldValue {
                UserDefaults.standard.set(isActive, forKey: UserDefaultsKeys.headTrackingEnabled)
            }
        }
    }
    @Published var isReceivingData: Bool = false
    @Published var isLookingAway: Bool = false
    @Published var countdownValue: Int = 0  // 3, 2, 1, 0 (0 = no countdown)

    /// Clamped head position in degrees, for the visualizer and menu bar icon
    @Published var pose = HeadPose()

    /// Combined tracking state for the menu and visualizer
    var status: TrackingStatus {
        TrackingStatus(
            isConnected: isConnected,
            isActive: isActive,
            isReceivingData: isReceivingData,
            isLookingAway: isLookingAway
        )
    }

    private var needsRecenter: Bool = false
    private var countdownTimer: Timer?

    // Gesture-detection state machines
    private var smoother = AngleSmoother()
    private var scrollAccumulator = ScrollAccumulator()
    private var rollClick = RollClickDetector()
    private var headshake = HeadshakeDetector()
    private var sneezeGuard = SneezeGuard(now: Date())

    // Single-monitor calibration reference
    private var referencePitch: Double = 0.0
    private var referenceYaw: Double = 0.0
    private var referenceRoll: Double = 0.0

    // UI update throttling
    private var lastUIUpdateTime: Date = Date()
    private let uiUpdateInterval: TimeInterval = 0.033 // ~30fps for visualizer

    private var cancellables = Set<AnyCancellable>()

    // Track if state should be restored on first activation
    private(set) var shouldRestoreActiveState: Bool = false

    override init() {
        super.init()
        motionManager.delegate = self
        shouldRestoreActiveState = UserDefaults.standard.bool(forKey: UserDefaultsKeys.headTrackingEnabled)
        checkInitialConnectionState()
        setupMultiMonitorCallbacks()

        // Cursor polling is only needed while tracking in multi-monitor mode
        settings.$multiMonitorMode
            .sink { [weak self] enabled in
                guard let self = self else { return }
                MonitorManager.shared.setCursorTracking(self.isActive && enabled)
            }
            .store(in: &cancellables)
    }

    /// Restores tracking on launch if it was active when the app last quit
    func restoreIfNeeded() {
        guard shouldRestoreActiveState else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            MainActor.assumeIsolated {
                self.startUpdates()
            }
        }
    }

    private func updateCursorTracking() {
        MonitorManager.shared.setCursorTracking(isActive && settings.multiMonitorMode)
    }

    private func setupMultiMonitorCallbacks() {
        // Auto-recenter when entering uncalibrated monitor
        MonitorManager.shared.onUncalibratedMonitorEntered = { [weak self] in
            guard let self = self, self.settings.multiMonitorMode, self.isActive else { return }
            self.startCenteringCountdown()
        }
    }

    /// Checks if AirPods are already connected at app launch
    /// Delegate callbacks only fire on state changes, not for already-connected devices
    private func checkInitialConnectionState() {
        guard motionManager.isDeviceMotionAvailable else {
            isConnected = false
            return
        }
        // Briefly start updates to detect if headphones are connected
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            MainActor.assumeIsolated {
                guard let self = self else { return }
                if motion != nil {
                    self.isConnected = true
                }
                // Stop immediately - we just needed to check connection
                if !self.isActive {
                    self.motionManager.stopDeviceMotionUpdates()
                }
            }
        }
        // Give it a moment, then stop if nothing received
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            MainActor.assumeIsolated {
                guard let self = self, !self.isActive else { return }
                self.motionManager.stopDeviceMotionUpdates()
            }
        }
    }

    func startUpdates() {
        guard !isActive else { return }
        guard motionManager.isDeviceMotionAvailable else {
            return
        }

        // Reset visualizer immediately
        pose = HeadPose()
        smoother.reset()

        // Start countdown for centering
        startCenteringCountdown()

        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            MainActor.assumeIsolated {
                guard let self = self, let motion = motion, error == nil else { return }
                self.processMotion(motion)
            }
        }
        isActive = true
        audioLooper.start()
        updateCursorTracking()
    }

    private func startCenteringCountdown() {
        countdownTimer?.invalidate()
        countdownValue = 3

        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self = self else {
                    timer.invalidate()
                    return
                }

                self.countdownValue -= 1

                if self.countdownValue <= 0 {
                    timer.invalidate()
                    self.countdownTimer = nil
                    self.needsRecenter = true
                }
            }
        }
    }

    func stopUpdates() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        countdownValue = 0
        motionManager.stopDeviceMotionUpdates()
        isActive = false
        isReceivingData = false
        audioLooper.stop()
        updateCursorTracking()
    }

    func recenter(using motion: CMDeviceMotion? = nil) {
        guard let motion = motion ?? motionManager.deviceMotion else { return }

        if settings.multiMonitorMode {
            // Store center for current monitor
            MonitorManager.shared.setCurrentCenter(
                pitch: motion.attitude.pitch,
                yaw: motion.attitude.yaw,
                roll: motion.attitude.roll
            )
        } else {
            // Single monitor mode - use single reference
            referencePitch = motion.attitude.pitch
            referenceYaw = motion.attitude.yaw
            referenceRoll = motion.attitude.roll
        }

        // Reset smoothed values to prevent sluggish response after recenter
        smoother.reset()

        // Reset visualizer
        pose = HeadPose()
    }

    /// Checks if user is looking away from screen and updates pause state
    private func checkLookAway() {
        guard settings.lookAwayPauseEnabled else {
            if isLookingAway { isLookingAway = false }
            return
        }

        let isAway: Bool
        if settings.multiMonitorMode {
            // Use monitor-aware bounds
            let bounds = MonitorManager.shared.bounds
            isAway = smoother.pitch < bounds.minPitch || smoother.pitch > bounds.maxPitch ||
                     smoother.yaw < bounds.minYaw || smoother.yaw > bounds.maxYaw
        } else {
            // Single monitor: ±20 degrees
            isAway = abs(smoother.pitch) > singleMonitorLimit ||
                     abs(smoother.yaw) > singleMonitorLimit
        }

        if isAway != isLookingAway {
            isLookingAway = isAway
        }
    }

    private func processMotion(_ motion: CMDeviceMotion) {
        // Check for deferred recenter FIRST before any processing
        if needsRecenter {
            recenter(using: motion)
            needsRecenter = false
        }

        if !isReceivingData { isReceivingData = true }

        let now = Date()

        // Sneeze Guard / Safety Check
        let acceleration = motion.userAcceleration
        let totalAcceleration = sqrt(pow(acceleration.x, 2) + pow(acceleration.y, 2) + pow(acceleration.z, 2))
        if sneezeGuard.shouldBlock(totalAcceleration: totalAcceleration, at: now) {
            return
        }

        // Skip all processing during countdown - user is getting ready to center
        if countdownValue > 0 {
            return
        }

        // 1. Calibration & Smoothing with angle normalization to handle wrap-around
        let refPitch: Double
        let refYaw: Double
        let refRoll: Double

        if settings.multiMonitorMode {
            let center = MonitorManager.shared.getCurrentCenter()
            refPitch = center.pitch
            refYaw = center.yaw
            refRoll = center.roll
        } else {
            refPitch = referencePitch
            refYaw = referenceYaw
            refRoll = referenceRoll
        }

        smoother.smooth(
            pitch: AngleSmoother.normalizeAngle(motion.attitude.pitch - refPitch),
            yaw: AngleSmoother.normalizeAngle(motion.attitude.yaw - refYaw),
            roll: AngleSmoother.normalizeAngle(motion.attitude.roll - refRoll),
            alpha: settings.smoothingAlpha
        )

        // Detect headshake for recenter gesture (uses raw yaw to work when uncalibrated)
        if headshake.update(rawYaw: motion.attitude.yaw, at: now) {
            startCenteringCountdown()
        }

        // Check look-away pause BEFORE clamping
        checkLookAway()

        // Clamp pitch and yaw for visualizer display (not for look-away detection)
        let clampedPitch: Double
        let clampedYaw: Double
        if settings.multiMonitorMode {
            let bounds = MonitorManager.shared.bounds
            clampedPitch = max(bounds.minPitch, min(bounds.maxPitch, smoother.pitch))
            clampedYaw = max(bounds.minYaw, min(bounds.maxYaw, smoother.yaw))
        } else {
            clampedPitch = max(-singleMonitorLimit, min(singleMonitorLimit, smoother.pitch))
            clampedYaw = max(-singleMonitorLimit, min(singleMonitorLimit, smoother.yaw))
        }

        // Update published pose for visualizer (throttled to reduce CPU)
        if now.timeIntervalSince(lastUIUpdateTime) >= uiUpdateInterval {
            pose = HeadPose(
                pitch: clampedPitch * 180.0 / .pi,
                yaw: clampedYaw * 180.0 / .pi,
                roll: smoother.roll * 180.0 / .pi
            )
            lastUIUpdateTime = now
        }

        // Skip gesture detection when looking away
        if isLookingAway {
            return
        }

        // 2. Gesture Detection

        let (scrollDeltaX, scrollDeltaY) = scrollAccumulator.update(
            pitch: clampedPitch,
            yaw: clampedYaw,
            threshold: settings.scrollThreshold,
            speed: settings.scrollSpeed,
            inverted: settings.invertScroll
        )
        if scrollDeltaY != 0 || scrollDeltaX != 0 {
            inputSynthesizer.scroll(deltaY: scrollDeltaY, deltaX: scrollDeltaX)
        }

        // Tilt Gestures (Roll) - Tilting ear to shoulder
        if let tilt = rollClick.update(
            roll: smoother.roll,
            threshold: settings.clickThreshold,
            leftEnabled: settings.tiltLeftAction != .none,
            rightEnabled: settings.tiltRightAction != .none
        ) {
            perform(action: tilt == .left ? settings.tiltLeftAction : settings.tiltRightAction)
        }
    }

    private func perform(action: HeadGestureAction) {
        switch action {
        case .click:
            inputSynthesizer.leftClick()
        case .rightClick:
            inputSynthesizer.rightClick()
        case .none:
            break
        }
    }
}

extension HeadphoneMotionManager: CMHeadphoneMotionManagerDelegate {
    // Delegate callbacks have no thread guarantee, so hop to the main actor
    nonisolated func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) {
        Task { @MainActor in
            self.isConnected = true
            self.needsRecenter = true
        }
    }

    nonisolated func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        Task { @MainActor in
            self.isConnected = false
        }
    }
}
