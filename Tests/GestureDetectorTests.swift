// Tests for the pure gesture-detection state machines.

import XCTest
@testable import AirNod

final class AngleSmootherTests: XCTestCase {
    func testNormalizeAngleWrapsAroundPi() {
        XCTAssertEqual(AngleSmoother.normalizeAngle(3 * .pi / 2), -.pi / 2, accuracy: 1e-12)
        XCTAssertEqual(AngleSmoother.normalizeAngle(-3 * .pi / 2), .pi / 2, accuracy: 1e-12)
        XCTAssertEqual(AngleSmoother.normalizeAngle(0.5), 0.5, accuracy: 1e-12)
        XCTAssertEqual(AngleSmoother.normalizeAngle(2 * .pi), 0, accuracy: 1e-12)
    }

    func testSmoothingConvergesTowardInput() {
        var smoother = AngleSmoother()
        for _ in 0..<50 {
            smoother.smooth(pitch: 1.0, yaw: -1.0, roll: 0.5, alpha: 0.15)
        }
        XCTAssertEqual(smoother.pitch, 1.0, accuracy: 0.001)
        XCTAssertEqual(smoother.yaw, -1.0, accuracy: 0.001)
        XCTAssertEqual(smoother.roll, 0.5, accuracy: 0.001)
    }

    func testFirstSmoothingStepUsesAlpha() {
        var smoother = AngleSmoother()
        smoother.smooth(pitch: 1.0, yaw: 0, roll: 0, alpha: 0.15)
        XCTAssertEqual(smoother.pitch, 0.15, accuracy: 1e-12)
    }

    func testResetClearsState() {
        var smoother = AngleSmoother()
        smoother.smooth(pitch: 1.0, yaw: 1.0, roll: 1.0, alpha: 0.5)
        smoother.reset()
        XCTAssertEqual(smoother.pitch, 0)
        XCTAssertEqual(smoother.yaw, 0)
        XCTAssertEqual(smoother.roll, 0)
    }
}

final class ScrollAccumulatorTests: XCTestCase {
    func testKeepsFractionalRemainder() {
        var accumulator = ScrollAccumulator()

        // (0.085 - 0) * 20 * 1 = 1.7 -> emit 1, keep 0.7
        let first = accumulator.update(pitch: 0.085, yaw: 0, threshold: 0, speed: 1, inverted: false)
        XCTAssertEqual(first.dy, 1)

        // + (0.02 * 20) = 0.4 -> 1.1 -> emit 1, keep 0.1
        let second = accumulator.update(pitch: 0.02, yaw: 0, threshold: 0, speed: 1, inverted: false)
        XCTAssertEqual(second.dy, 1)

        // + 0.4 -> 0.5 -> emit 0
        let third = accumulator.update(pitch: 0.02, yaw: 0, threshold: 0, speed: 1, inverted: false)
        XCTAssertEqual(third.dy, 0)
    }

    func testDeadzoneResetsAccumulation() {
        var accumulator = ScrollAccumulator()

        // Build up a 0.7 remainder, then dip into the deadzone
        _ = accumulator.update(pitch: 0.085, yaw: 0, threshold: 0.01, speed: 1, inverted: false)
        _ = accumulator.update(pitch: 0, yaw: 0, threshold: 0.01, speed: 1, inverted: false)

        // 0.6 alone must not emit; a surviving 0.7 remainder would make it 1.3
        let after = accumulator.update(pitch: 0.04, yaw: 0, threshold: 0.01, speed: 1, inverted: false)
        XCTAssertEqual(after.dy, 0)
    }

    func testInvertFlipsDirection() {
        var accumulator = ScrollAccumulator()
        let result = accumulator.update(pitch: 0.1, yaw: 0, threshold: 0, speed: 1, inverted: true)
        XCTAssertEqual(result.dy, -2)
    }

    func testYawSignIsFlippedRelativeToPitch() {
        var accumulator = ScrollAccumulator()
        let result = accumulator.update(pitch: 0.1, yaw: 0.1, threshold: 0, speed: 1, inverted: false)
        XCTAssertGreaterThan(result.dy, 0)
        XCTAssertLessThan(result.dx, 0)
    }
}

final class RollClickDetectorTests: XCTestCase {
    func testFiresOncePerCrossing() {
        var detector = RollClickDetector()
        XCTAssertEqual(detector.update(roll: 0.4, threshold: 0.3, leftEnabled: true, rightEnabled: true), .right)
        XCTAssertNil(detector.update(roll: 0.4, threshold: 0.3, leftEnabled: true, rightEnabled: true))
    }

    func testRearmsOnlyBelowHalfThreshold() {
        var detector = RollClickDetector()
        _ = detector.update(roll: 0.4, threshold: 0.3, leftEnabled: true, rightEnabled: true)

        // 0.2 is above threshold * 0.5 = 0.15, so still disarmed
        XCTAssertNil(detector.update(roll: 0.2, threshold: 0.3, leftEnabled: true, rightEnabled: true))
        XCTAssertNil(detector.update(roll: 0.4, threshold: 0.3, leftEnabled: true, rightEnabled: true))

        // Dropping below 0.15 re-arms
        XCTAssertNil(detector.update(roll: 0.1, threshold: 0.3, leftEnabled: true, rightEnabled: true))
        XCTAssertEqual(detector.update(roll: 0.4, threshold: 0.3, leftEnabled: true, rightEnabled: true), .right)
    }

    func testLeftAndRightAreIndependent() {
        var detector = RollClickDetector()
        XCTAssertEqual(detector.update(roll: 0.4, threshold: 0.3, leftEnabled: true, rightEnabled: true), .right)
        XCTAssertEqual(detector.update(roll: -0.4, threshold: 0.3, leftEnabled: true, rightEnabled: true), .left)
    }

    func testDisabledSideDoesNotFire() {
        var detector = RollClickDetector()
        XCTAssertNil(detector.update(roll: 0.4, threshold: 0.3, leftEnabled: true, rightEnabled: false))
        XCTAssertNil(detector.update(roll: -0.4, threshold: 0.3, leftEnabled: false, rightEnabled: true))
    }
}

final class HeadshakeDetectorTests: XCTestCase {
    private func date(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    func testShakeTriggersOnTwoDirectionChanges() {
        var detector = HeadshakeDetector()
        XCTAssertFalse(detector.update(rawYaw: 0.0, at: date(0.0)))
        XCTAssertFalse(detector.update(rawYaw: 0.2, at: date(0.1)))
        XCTAssertFalse(detector.update(rawYaw: 0.0, at: date(0.2)))
        XCTAssertTrue(detector.update(rawYaw: 0.2, at: date(0.3)))
    }

    func testSlowDriftDoesNotTrigger() {
        var detector = HeadshakeDetector()
        // Deltas of 0.01 rad are below threshold * 0.3, so no direction changes count
        for i in 0..<6 {
            XCTAssertFalse(detector.update(rawYaw: Double(i) * 0.01, at: date(Double(i) * 0.1)))
        }
    }

    func testCooldownSuppressesImmediateRetrigger() {
        var detector = HeadshakeDetector()
        _ = detector.update(rawYaw: 0.0, at: date(0.0))
        _ = detector.update(rawYaw: 0.2, at: date(0.1))
        _ = detector.update(rawYaw: 0.0, at: date(0.2))
        XCTAssertTrue(detector.update(rawYaw: 0.2, at: date(0.3)))

        // Second shake within the 1s cooldown
        XCTAssertFalse(detector.update(rawYaw: 0.0, at: date(0.4)))
        XCTAssertFalse(detector.update(rawYaw: 0.2, at: date(0.5)))
        XCTAssertFalse(detector.update(rawYaw: 0.0, at: date(0.6)))
        XCTAssertFalse(detector.update(rawYaw: 0.2, at: date(0.7)))

        // Same pattern after the cooldown expires
        XCTAssertFalse(detector.update(rawYaw: 0.0, at: date(2.0)))
        XCTAssertFalse(detector.update(rawYaw: 0.2, at: date(2.1)))
        XCTAssertFalse(detector.update(rawYaw: 0.0, at: date(2.2)))
        XCTAssertTrue(detector.update(rawYaw: 0.2, at: date(2.3)))
    }

    func testStaleSamplesFallOutOfWindow() {
        var detector = HeadshakeDetector()
        // Same yaw swings, but spaced past the 0.6s window
        XCTAssertFalse(detector.update(rawYaw: 0.0, at: date(0.0)))
        XCTAssertFalse(detector.update(rawYaw: 0.2, at: date(1.0)))
        XCTAssertFalse(detector.update(rawYaw: 0.0, at: date(2.0)))
        XCTAssertFalse(detector.update(rawYaw: 0.2, at: date(3.0)))
    }
}

final class SneezeGuardTests: XCTestCase {
    private func date(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    func testBlocksDuringInitialGuardWindow() {
        var guardState = SneezeGuard(now: date(0))
        XCTAssertTrue(guardState.shouldBlock(totalAcceleration: 0.1, at: date(0.5)))
        XCTAssertFalse(guardState.shouldBlock(totalAcceleration: 0.1, at: date(1.5)))
    }

    func testSpikeBlocksForGuardDuration() {
        var guardState = SneezeGuard(now: date(0))
        XCTAssertTrue(guardState.shouldBlock(totalAcceleration: 3.0, at: date(5.0)))
        XCTAssertTrue(guardState.shouldBlock(totalAcceleration: 0.1, at: date(5.9)))
        XCTAssertFalse(guardState.shouldBlock(totalAcceleration: 0.1, at: date(6.1)))
    }
}
