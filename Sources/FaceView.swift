// The cartoon face shown in the head-position visualizer.

import SwiftUI

struct FaceView: View {
    @Environment(\.colorScheme) var colorScheme

    let eyeOffsetX: CGFloat
    let eyeOffsetY: CGFloat
    let distanceFromCenter: CGFloat  // 0 = center, 1 = far away
    let eyesClosed: Bool
    let leftEyeWink: Bool
    let rightEyeWink: Bool
    let featureOffsetX: CGFloat  // Move features on face when looking sideways
    let featureOffsetY: CGFloat  // Move features on face when looking up/down

    private enum Layout {
        static let earSize = CGSize(width: 12, height: 20)
        static let earOffsetX: CGFloat = 32
        static let earOffsetY: CGFloat = -5
        static let headSize = CGSize(width: 60, height: 70)
        static let eyeSpacing: CGFloat = 12
        static let eyeRowOffsetY: CGFloat = -10
        static let mouthOffsetY: CGFloat = 18
    }

    var body: some View {
        let palette = FacePalette(colorScheme)
        let pupilOffset = CGSize(width: eyeOffsetX, height: eyeOffsetY)

        ZStack {
            // Ears
            Ellipse()
                .fill(palette.skinDark)
                .frame(width: Layout.earSize.width, height: Layout.earSize.height)
                .offset(x: -Layout.earOffsetX, y: Layout.earOffsetY)
            Ellipse()
                .fill(palette.skinDark)
                .frame(width: Layout.earSize.width, height: Layout.earSize.height)
                .offset(x: Layout.earOffsetX, y: Layout.earOffsetY)

            // Head
            PearHead()
                .fill(palette.skinLight)
                .frame(width: Layout.headSize.width, height: Layout.headSize.height)

            // Eyes
            EyeView(palette: palette, closed: eyesClosed || leftEyeWink, pupilOffset: pupilOffset)
                .offset(x: -Layout.eyeSpacing + featureOffsetX, y: Layout.eyeRowOffsetY + featureOffsetY)
            EyeView(palette: palette, closed: eyesClosed || rightEyeWink, pupilOffset: pupilOffset)
                .offset(x: Layout.eyeSpacing + featureOffsetX, y: Layout.eyeRowOffsetY + featureOffsetY)

            // Mouth grows with distance from center
            Ellipse()
                .fill(palette.skinDark)
                .frame(
                    width: 12 + distanceFromCenter * 12,
                    height: 2 + distanceFromCenter * 18
                )
                .offset(x: featureOffsetX, y: Layout.mouthOffsetY + featureOffsetY)
        }
    }
}

// Adaptive colors: pinkish in light mode, navy in dark mode
struct FacePalette {
    let skinDark: Color
    let skinLight: Color
    let eyeWhite: Color
    let iris: Color
    let pupil: Color

    init(_ scheme: ColorScheme) {
        if scheme == .dark {
            skinDark = Color(red: 0, green: 0, blue: 0.2)        // #003 midnight
            skinLight = Color(red: 0, green: 0.2, blue: 0.4)     // #036 navy
            eyeWhite = Color(red: 1.0, green: 1.0, blue: 0.867)  // off-white
            iris = Color(red: 0.6, green: 0, blue: 0.2)          // #903
            pupil = Color(red: 0.6, green: 0, blue: 0.2)         // #903
        } else {
            skinDark = Color(red: 1.0, green: 0.4, blue: 0.4)
            skinLight = Color(red: 1.0, green: 0.667, blue: 0.667)
            eyeWhite = .white
            iris = Color(red: 0.4, green: 0.6, blue: 0.8)
            pupil = Color(red: 0.2, green: 0.12, blue: 0.08)
        }
    }
}

private struct EyeView: View {
    let palette: FacePalette
    let closed: Bool
    let pupilOffset: CGSize

    var body: some View {
        if closed {
            ClosedEyeShape()
                .stroke(palette.skinDark, lineWidth: 2)
                .frame(width: 16, height: 6)
        } else {
            ZStack {
                Ellipse()
                    .fill(palette.eyeWhite)
                    .frame(width: 18, height: 14)
                Circle()
                    .fill(palette.iris)
                    .frame(width: 10, height: 10)
                    .offset(pupilOffset)
                Circle()
                    .fill(palette.pupil)
                    .frame(width: 5, height: 5)
                    .offset(pupilOffset)
            }
        }
    }
}

struct PearHead: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height

        path.move(to: CGPoint(x: w * 0.5, y: 0))
        path.addCurve(
            to: CGPoint(x: w, y: h * 0.45),
            control1: CGPoint(x: w * 0.75, y: 0),
            control2: CGPoint(x: w * 0.9, y: h * 0.2)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.5, y: h),
            control1: CGPoint(x: w * 1.05, y: h * 0.7),
            control2: CGPoint(x: w * 0.75, y: h)
        )
        path.addCurve(
            to: CGPoint(x: 0, y: h * 0.45),
            control1: CGPoint(x: w * 0.25, y: h),
            control2: CGPoint(x: w * -0.05, y: h * 0.7)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.5, y: 0),
            control1: CGPoint(x: w * 0.1, y: h * 0.2),
            control2: CGPoint(x: w * 0.25, y: 0)
        )

        return path
    }
}

struct ClosedEyeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.midY))
        path.addQuadCurve(
            to: CGPoint(x: rect.width, y: rect.midY),
            control: CGPoint(x: rect.midX, y: rect.height)
        )
        return path
    }
}
