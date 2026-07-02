// Pure gesture-detection state machines, free of framework dependencies
// and injected clocks so they can be unit tested with synthetic input.

import Foundation

struct HeadPose: Equatable {
    var pitch: Double = 0.0  // degrees
    var yaw: Double = 0.0    // degrees
    var roll: Double = 0.0   // degrees
}

/// Exponential-moving-average smoothing over calibrated head angles (radians)
struct AngleSmoother {
    private(set) var pitch: Double = 0.0
    private(set) var yaw: Double = 0.0
    private(set) var roll: Double = 0.0

    /// Normalizes an angle difference to the range [-π, π] to handle wrap-around
    static func normalizeAngle(_ angle: Double) -> Double {
        var normalized = angle
        while normalized > .pi { normalized -= 2 * .pi }
        while normalized < -.pi { normalized += 2 * .pi }
        return normalized
    }

    mutating func smooth(pitch newPitch: Double, yaw newYaw: Double, roll newRoll: Double, alpha: Double) {
        pitch = (newPitch * alpha) + (pitch * (1.0 - alpha))
        yaw = (newYaw * alpha) + (yaw * (1.0 - alpha))
        roll = (newRoll * alpha) + (roll * (1.0 - alpha))
    }

    mutating func reset() {
        pitch = 0.0
        yaw = 0.0
        roll = 0.0
    }
}

/// Converts tilt past the deadzone into scroll deltas, accumulating
/// fractional amounts so slow tilts still produce output
struct ScrollAccumulator {
    private var accumulatedY: Double = 0.0
    private var accumulatedX: Double = 0.0

    // Tilt-to-scroll gain; retuned from 10 to 20 when fractional
    // accumulation replaced time-gated whole-pixel deltas
    private let gain: Double = 20.0

    mutating func update(pitch: Double, yaw: Double, threshold: Double,
                         speed: Double, inverted: Bool) -> (dx: Int32, dy: Int32) {
        let invertFactor: Double = inverted ? -1 : 1

        // Vertical scroll (pitch)
        if abs(pitch) > threshold {
            let tiltAmount = abs(pitch) - threshold
            let direction: Double = pitch > 0 ? 1 : -1
            accumulatedY += tiltAmount * gain * speed * direction * invertFactor
        } else {
            accumulatedY = 0  // Reset when back in deadzone
        }

        // Horizontal scroll (yaw); yaw sign is flipped relative to pitch
        if abs(yaw) > threshold {
            let tiltAmount = abs(yaw) - threshold
            let direction: Double = yaw > 0 ? -1 : 1
            accumulatedX += tiltAmount * gain * speed * direction * invertFactor
        } else {
            accumulatedX = 0  // Reset when back in deadzone
        }

        // Emit whole pixels, keep the fractional remainder
        let dy = Int32(accumulatedY)
        let dx = Int32(accumulatedX)
        accumulatedY -= Double(dy)
        accumulatedX -= Double(dx)
        return (dx, dy)
    }
}

enum TiltEvent {
    case left
    case right
}

/// Roll-tilt click detection with hysteresis: fires once past the
/// threshold, re-arms when roll returns below half of it
struct RollClickDetector {
    private var canTriggerLeft = true
    private var canTriggerRight = true

    mutating func update(roll: Double, threshold: Double,
                         leftEnabled: Bool, rightEnabled: Bool) -> TiltEvent? {
        var event: TiltEvent?

        // Roll > 0 is tilt right, roll < 0 is tilt left; the two ranges
        // are disjoint so at most one event fires per update
        if rightEnabled {
            if roll > threshold {
                if canTriggerRight {
                    event = .right
                    canTriggerRight = false
                }
            } else if roll < (threshold * 0.5) {
                canTriggerRight = true
            }
        }

        if leftEnabled {
            if roll < -threshold {
                if canTriggerLeft {
                    event = .left
                    canTriggerLeft = false
                }
            } else if roll > -(threshold * 0.5) {
                canTriggerLeft = true
            }
        }

        return event
    }
}

/// Detects quick left-right-left or right-left-right head shakes from
/// raw (uncalibrated) yaw samples
struct HeadshakeDetector {
    private var yawHistory: [(time: Date, value: Double)] = []
    private var lastShakeTime: Date = .distantPast

    private let window: TimeInterval = 0.6
    private let threshold: Double = 15.0 * .pi / 180.0  // Min yaw change
    private let cooldown: TimeInterval = 1.0

    mutating func update(rawYaw: Double, at now: Date) -> Bool {
        let window = self.window
        yawHistory.append((time: now, value: rawYaw))
        yawHistory.removeAll { now.timeIntervalSince($0.time) > window }

        // Need at least 3 points for a shake pattern
        guard yawHistory.count >= 3 else { return false }

        // Prevent rapid re-triggering
        guard now.timeIntervalSince(lastShakeTime) > cooldown else { return false }

        // Count direction changes (peaks and valleys)
        var directionChanges = 0
        var lastDirection = 0  // -1 = left, 1 = right, 0 = unknown

        for i in 1..<yawHistory.count {
            let delta = yawHistory[i].value - yawHistory[i-1].value
            if abs(delta) > threshold * 0.3 {
                let direction = delta > 0 ? 1 : -1
                if lastDirection != 0 && direction != lastDirection {
                    directionChanges += 1
                }
                lastDirection = direction
            }
        }

        // 2+ direction changes = shake detected
        guard directionChanges >= 2 else { return false }
        lastShakeTime = now
        yawHistory.removeAll()
        return true
    }
}

/// Blocks input briefly after sudden head acceleration (sneezes, bumps)
struct SneezeGuard {
    private var lastSpikeTime: Date
    private let accelerationThreshold: Double = 2.0  // g
    private let guardDuration: TimeInterval = 1.0

    init(now: Date) {
        lastSpikeTime = now
    }

    mutating func shouldBlock(totalAcceleration: Double, at now: Date) -> Bool {
        if totalAcceleration > accelerationThreshold {
            lastSpikeTime = now
            return true
        }
        return now.timeIntervalSince(lastSpikeTime) < guardDuration
    }
}
