// User-adjustable settings with UserDefaults persistence and range clamping.

import Foundation
import Combine

enum HeadGestureAction: String, CaseIterable, Identifiable, Codable {
    case none = "None"
    case click = "Click"
    case rightClick = "Right Click"

    var id: String { self.rawValue }
}

@MainActor
final class MotionSettings: ObservableObject {
    static let shared = MotionSettings()

    // Single source of truth for defaults, shared by loading and resetToDefaults()
    enum Defaults {
        static let scrollSpeed = 1.0
        static let scrollThreshold = 3.0 * Double.pi / 180.0  // 3 degrees deadzone
        static let clickThreshold = 15.0 * Double.pi / 180.0  // 15 degrees for click gesture
        static let smoothingAlpha = 0.15
        static let invertScroll = false
        static let tiltLeftAction = HeadGestureAction.click
        static let tiltRightAction = HeadGestureAction.rightClick
        static let lookAwayPauseEnabled = true
        static let multiMonitorMode = false
    }

    // Validation ranges, also used by the Settings sliders
    static let scrollSpeedRange: ClosedRange<Double> = 0.1...5.0
    static let scrollThresholdRange: ClosedRange<Double> = 0.5 * .pi / 180.0...15.0 * .pi / 180.0
    static let clickThresholdRange: ClosedRange<Double> = 10.0 * .pi / 180.0...30.0 * .pi / 180.0
    static let smoothingRange: ClosedRange<Double> = 0.05...0.5

    @Published var scrollSpeed: Double
    @Published var scrollThreshold: Double
    @Published var clickThreshold: Double
    @Published var smoothingAlpha: Double
    @Published var invertScroll: Bool
    @Published var tiltLeftAction: HeadGestureAction
    @Published var tiltRightAction: HeadGestureAction
    @Published var lookAwayPauseEnabled: Bool
    @Published var multiMonitorMode: Bool

    /// True only on the very first launch; captured before the flag is written
    let isFirstLaunch: Bool

    private var cancellables = Set<AnyCancellable>()

    private init() {
        let defaults = UserDefaults.standard

        scrollSpeed = Self.load(defaults, key: UserDefaultsKeys.scrollSpeed,
                                default: Defaults.scrollSpeed, clampedTo: Self.scrollSpeedRange)
        scrollThreshold = Self.load(defaults, key: UserDefaultsKeys.scrollThreshold,
                                    default: Defaults.scrollThreshold, clampedTo: Self.scrollThresholdRange)
        clickThreshold = Self.load(defaults, key: UserDefaultsKeys.clickThreshold,
                                   default: Defaults.clickThreshold, clampedTo: Self.clickThresholdRange)
        smoothingAlpha = Self.load(defaults, key: UserDefaultsKeys.smoothingAlpha,
                                   default: Defaults.smoothingAlpha, clampedTo: Self.smoothingRange)
        invertScroll = defaults.object(forKey: UserDefaultsKeys.invertScroll) as? Bool ?? Defaults.invertScroll
        tiltLeftAction = defaults.string(forKey: UserDefaultsKeys.tiltLeftAction)
            .flatMap(HeadGestureAction.init(rawValue:)) ?? Defaults.tiltLeftAction
        tiltRightAction = defaults.string(forKey: UserDefaultsKeys.tiltRightAction)
            .flatMap(HeadGestureAction.init(rawValue:)) ?? Defaults.tiltRightAction
        lookAwayPauseEnabled = defaults.object(forKey: UserDefaultsKeys.lookAwayPauseEnabled) as? Bool ?? Defaults.lookAwayPauseEnabled
        multiMonitorMode = defaults.object(forKey: UserDefaultsKeys.multiMonitorMode) as? Bool ?? Defaults.multiMonitorMode

        isFirstLaunch = !defaults.bool(forKey: UserDefaultsKeys.hasLaunched)
        defaults.set(true, forKey: UserDefaultsKeys.hasLaunched)

        persist($scrollSpeed, key: UserDefaultsKeys.scrollSpeed)
        persist($scrollThreshold, key: UserDefaultsKeys.scrollThreshold)
        persist($clickThreshold, key: UserDefaultsKeys.clickThreshold)
        persist($smoothingAlpha, key: UserDefaultsKeys.smoothingAlpha)
        persist($invertScroll, key: UserDefaultsKeys.invertScroll)
        persist($tiltLeftAction, key: UserDefaultsKeys.tiltLeftAction)
        persist($tiltRightAction, key: UserDefaultsKeys.tiltRightAction)
        persist($lookAwayPauseEnabled, key: UserDefaultsKeys.lookAwayPauseEnabled)
        persist($multiMonitorMode, key: UserDefaultsKeys.multiMonitorMode)
    }

    func resetToDefaults() {
        scrollSpeed = Defaults.scrollSpeed
        scrollThreshold = Defaults.scrollThreshold
        clickThreshold = Defaults.clickThreshold
        smoothingAlpha = Defaults.smoothingAlpha
        invertScroll = Defaults.invertScroll
        tiltLeftAction = Defaults.tiltLeftAction
        tiltRightAction = Defaults.tiltRightAction
        lookAwayPauseEnabled = Defaults.lookAwayPauseEnabled
        multiMonitorMode = Defaults.multiMonitorMode
    }

    private static func load(_ defaults: UserDefaults, key: String,
                             default defaultValue: Double, clampedTo range: ClosedRange<Double>) -> Double {
        let raw = defaults.object(forKey: key) as? Double ?? defaultValue
        return min(max(raw, range.lowerBound), range.upperBound)
    }

    private func persist<T>(_ publisher: Published<T>.Publisher, key: String) {
        publisher
            .dropFirst()
            .sink { UserDefaults.standard.set($0, forKey: key) }
            .store(in: &cancellables)
    }

    private func persist<T: RawRepresentable>(_ publisher: Published<T>.Publisher, key: String) where T.RawValue == String {
        publisher
            .dropFirst()
            .sink { UserDefaults.standard.set($0.rawValue, forKey: key) }
            .store(in: &cancellables)
    }
}
