// Dynamic menu bar icon showing head position.

import SwiftUI
import AppKit
import Combine

struct MenuBarIconView: View {
    let pitch: Double  // -1 to 1 (normalized)
    let yaw: Double    // -1 to 1 (normalized)
    let roll: Double   // degrees
    let isActive: Bool
    let isConnected: Bool
    let countdown: Int  // 3, 2, 1, or 0 (no countdown)

    static let maxOffset: CGFloat = 7

    private let size: CGFloat = 18
    private let maxOffset: CGFloat = Self.maxOffset
    private let dotSize: CGFloat = 5
    private let lineLength: CGFloat = 7

    // Opacity based on state
    private var lineOpacity: Double {
        if !isConnected { return 0.3 }
        else if isActive { return 0.5 }
        else { return 0.4 }
    }

    private var dotOpacity: Double {
        if !isConnected { return 0.4 }
        else if isActive { return 1.0 }
        else { return 0.6 }
    }

    var body: some View {
        if countdown > 0 {
            // Show countdown number
            Text("\(countdown)")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundColor(.primary)
                .frame(width: size, height: size)
        } else {
            // Show crosshair
            Canvas { context, canvasSize in
                let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)

                // Apply roll rotation
                context.translateBy(x: center.x, y: center.y)
                context.rotate(by: .degrees(isActive ? roll : 0))
                context.translateBy(x: -center.x, y: -center.y)

                // Draw crosshair lines
                let lineStyle = StrokeStyle(lineWidth: 1, lineCap: .round)

                // Vertical line
                var vLine = Path()
                vLine.move(to: CGPoint(x: center.x, y: center.y - lineLength))
                vLine.addLine(to: CGPoint(x: center.x, y: center.y + lineLength))
                context.stroke(vLine, with: .color(.primary.opacity(lineOpacity)), style: lineStyle)

                // Horizontal line
                var hLine = Path()
                hLine.move(to: CGPoint(x: center.x - lineLength, y: center.y))
                hLine.addLine(to: CGPoint(x: center.x + lineLength, y: center.y))
                context.stroke(hLine, with: .color(.primary.opacity(lineOpacity)), style: lineStyle)

                // Calculate dot position
                let dotX = center.x + (isActive ? CGFloat(-yaw) * maxOffset : 0)
                let dotY = center.y + (isActive ? CGFloat(-pitch) * maxOffset : 0)

                // Draw dot
                let dotRect = CGRect(
                    x: dotX - dotSize / 2,
                    y: dotY - dotSize / 2,
                    width: dotSize,
                    height: dotSize
                )
                context.fill(Circle().path(in: dotRect), with: .color(.primary.opacity(dotOpacity)))
            }
            .frame(width: size, height: size)
        }
    }
}

@MainActor
final class MenuBarIconRenderer: ObservableObject {
    static let shared = MenuBarIconRenderer()

    @Published var currentImage: NSImage

    // Rendered inputs quantized to what the icon can actually show, so
    // sub-pixel head movement doesn't trigger a re-rasterization
    private struct IconState: Equatable {
        var dotX: Int
        var dotY: Int
        var rollDegrees: Int
        var isActive: Bool
        var isConnected: Bool
        var countdown: Int
    }

    private var lastState: IconState?
    private var cancellables = Set<AnyCancellable>()

    init() {
        currentImage = Self.renderIcon(pitch: 0, yaw: 0, roll: 0, isActive: false, isConnected: false, countdown: 0)
    }

    /// Drives icon updates from the controller's published state;
    /// nothing is re-rendered while the state is quiescent
    func bind(to controller: HeadphoneMotionManager) {
        controller.objectWillChange
            .throttle(for: .milliseconds(100), scheduler: DispatchQueue.main, latest: true)
            .sink { [weak self, weak controller] _ in
                guard let self = self, let controller = controller else { return }
                self.refresh(from: controller)
            }
            .store(in: &cancellables)
        refresh(from: controller)
    }

    private func refresh(from controller: HeadphoneMotionManager) {
        update(
            pitch: controller.pose.pitch,
            yaw: controller.pose.yaw,
            roll: controller.pose.roll,
            isActive: controller.isActive && controller.isReceivingData && !controller.isLookingAway,
            isConnected: controller.isConnected,
            countdown: controller.countdownValue
        )
    }

    func update(pitch: Double, yaw: Double, roll: Double, isActive: Bool, isConnected: Bool, countdown: Int) {
        // Normalize values to -1...1 range (±15 degrees = full movement)
        let normalizedPitch = max(-1, min(1, pitch / 15.0))
        let normalizedYaw = max(-1, min(1, yaw / 15.0))

        // The view ignores position and roll when inactive, so the state does too
        let maxOffset = Double(MenuBarIconView.maxOffset)
        let state = IconState(
            dotX: isActive ? Int((normalizedYaw * maxOffset).rounded()) : 0,
            dotY: isActive ? Int((normalizedPitch * maxOffset).rounded()) : 0,
            rollDegrees: isActive ? Int(roll.rounded()) : 0,
            isActive: isActive,
            isConnected: isConnected,
            countdown: countdown
        )
        guard state != lastState else { return }
        lastState = state

        currentImage = Self.renderIcon(
            pitch: normalizedPitch,
            yaw: normalizedYaw,
            roll: roll,
            isActive: isActive,
            isConnected: isConnected,
            countdown: countdown
        )
    }

    private static func renderIcon(pitch: Double, yaw: Double, roll: Double, isActive: Bool, isConnected: Bool, countdown: Int) -> NSImage {
        let view = MenuBarIconView(
            pitch: pitch,
            yaw: yaw,
            roll: roll,
            isActive: isActive,
            isConnected: isConnected,
            countdown: countdown
        )

        let renderer = ImageRenderer(content: view)
        renderer.scale = 2.0  // Retina

        if let cgImage = renderer.cgImage {
            let image = NSImage(cgImage: cgImage, size: NSSize(width: 18, height: 18))
            image.isTemplate = true
            return image
        }

        // Fallback
        let fallback = NSImage(systemSymbolName: "headphones", accessibilityDescription: "AirNod")!
        fallback.isTemplate = true
        return fallback
    }
}
