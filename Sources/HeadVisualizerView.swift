// Head position visualizer.

import SwiftUI

struct HeadVisualizerView: View {
    @Environment(\.colorScheme) var colorScheme
    @ObservedObject var motionManager: HeadphoneMotionManager
    @ObservedObject private var settings = MotionSettings.shared

    private let visualizerSize: CGFloat = 140
    private let cornerRadius: CGFloat = 12
    private let crosshairLength: CGFloat = 20

    private var visualizerBackground: Color {
        colorScheme == .dark
            ? Color(white: 0.2)
            : Color.secondary.opacity(0.1)
    }

    private var crosshairColor: Color {
        colorScheme == .dark
            ? Color(white: 0.4)
            : Color.secondary.opacity(0.2)
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                TiltActionPicker(title: "Tilt Left", selection: $settings.tiltLeftAction)
                visualizerBox
                TiltActionPicker(title: "Tilt Right", selection: $settings.tiltRightAction)
            }

            angleReadouts

            statusRow
        }
        .padding()
    }

    private var visualizerBox: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius)
                .fill(visualizerBackground)
                .frame(width: visualizerSize, height: visualizerSize)

            if motionManager.countdownValue > 0 {
                // Countdown display
                Text("\(motionManager.countdownValue)")
                    .font(.system(size: 72, weight: .bold, design: .rounded))
                    .foregroundColor(.accentColor)
            } else {
                // Center crosshair (neutral position indicator)
                Group {
                    Rectangle()
                        .fill(crosshairColor)
                        .frame(width: 1, height: crosshairLength)
                    Rectangle()
                        .fill(crosshairColor)
                        .frame(width: crosshairLength, height: 1)
                }

                // The face - moves with pitch/yaw, rotates with roll
                FaceView(
                    eyeOffsetX: isTracking ? eyeOffsetX : 0,
                    eyeOffsetY: isTracking ? eyeOffsetY : 0,
                    distanceFromCenter: isTracking ? distanceFromCenter : 0,
                    eyesClosed: !isTracking || motionManager.isLookingAway,
                    leftEyeWink: isTracking && leftEyeWinking,
                    rightEyeWink: isTracking && rightEyeWinking,
                    featureOffsetX: isTracking ? CGFloat(-clampedYaw) * 0.15 : 0,
                    featureOffsetY: isTracking ? CGFloat(-clampedPitch) * 0.15 : 0
                )
                .rotationEffect(.degrees(isTracking ? motionManager.pose.roll : 0))
                .offset(
                    x: isTracking ? CGFloat(-clampedYaw) * 1.5 : 0,
                    y: isTracking ? CGFloat(-clampedPitch) * 1.5 : 0
                )
                .animation(.linear(duration: 0.05), value: motionManager.pose)
            }
        }
        .frame(width: visualizerSize, height: visualizerSize)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }

    private var angleReadouts: some View {
        HStack(spacing: 20) {
            AngleLabel(label: "Pitch", value: motionManager.pose.pitch)
            AngleLabel(label: "Yaw", value: motionManager.pose.yaw)
            AngleLabel(label: "Roll", value: motionManager.pose.roll)
        }
        .font(.caption.monospacedDigit())
    }

    private var statusRow: some View {
        HStack(spacing: 12) {
            Text(motionManager.status.shortLabel)
                .font(.caption)
                .foregroundColor(motionManager.status.color)

            Button("Recenter") {
                motionManager.recenter()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(!motionManager.isActive || !motionManager.isReceivingData)
        }
    }

    // Eye pupils shift based on yaw (looking left/right)
    private var eyeOffsetX: CGFloat {
        CGFloat(min(max(-motionManager.pose.yaw, -20), 20)) * 0.4
    }

    // Eye pupils shift based on pitch (looking up/down)
    private var eyeOffsetY: CGFloat {
        CGFloat(min(max(-motionManager.pose.pitch, -20), 20)) * 0.3
    }

    // Distance from center (0 to 1) for mouth expression
    private var distanceFromCenter: CGFloat {
        let pitchNorm = abs(motionManager.pose.pitch) / 40.0
        let yawNorm = abs(motionManager.pose.yaw) / 40.0
        return min(sqrt(pitchNorm * pitchNorm + yawNorm * yawNorm), 1.0)
    }

    // Whether we're actively tracking
    private var isTracking: Bool {
        motionManager.isConnected && motionManager.isActive && motionManager.isReceivingData
    }

    private var clampedPitch: Double {
        min(max(motionManager.pose.pitch, -40), 40)
    }

    private var clampedYaw: Double {
        min(max(motionManager.pose.yaw, -40), 40)
    }

    // Wink when tilt exceeds click threshold
    private var leftEyeWinking: Bool {
        let thresholdDegrees = settings.clickThreshold * 180.0 / .pi
        return motionManager.pose.roll < -thresholdDegrees
    }

    private var rightEyeWinking: Bool {
        let thresholdDegrees = settings.clickThreshold * 180.0 / .pi
        return motionManager.pose.roll > thresholdDegrees
    }
}

struct TiltActionPicker: View {
    let title: String
    @Binding var selection: HeadGestureAction

    var body: some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
            Picker("", selection: $selection) {
                ForEach(HeadGestureAction.allCases) { action in
                    Text(action.rawValue).tag(action)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 100)
        }
    }
}

struct AngleLabel: View {
    let label: String
    let value: Double

    var body: some View {
        VStack(spacing: 2) {
            Text(label)
                .foregroundColor(.secondary)
            Text(String(format: "%+.1f", value))
                .foregroundColor(.primary)
        }
    }
}
