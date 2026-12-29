import SwiftUI

/// Half of the icon's shield. Both halves in one square look exactly like the
/// launch screen's image (Icon/Accent.xcassets/LaunchMark).
nonisolated struct ShieldHalf: Shape {
    let isLeft: Bool

    func path(in rect: CGRect) -> Path {
        // The icon's coordinates: a 680 pt square that starts at (172, 161).
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + (x - 172) / 680 * rect.width, y: rect.minY + (y - 161) / 680 * rect.height)
        }
        var path = Path()
        if isLeft {
            path.move(to: point(490, 214))
            path.addLine(to: point(236, 300))
            path.addLine(to: point(236, 516))
            path.addCurve(to: point(490, 832), control1: point(236, 680), control2: point(352, 784))
        } else {
            path.move(to: point(534, 170))
            path.addLine(to: point(788, 256))
            path.addLine(to: point(788, 472))
            path.addCurve(to: point(534, 788), control1: point(788, 636), control2: point(672, 740))
        }
        path.closeSubpath()
        return path
    }
}

/// The icon's shield, cut in two like the packets Zapret sends.
struct ShieldMark: View {
    /// How far each half moves away from the cut, as a part of the width.
    var gap: CGFloat = 0
    var size: CGFloat = 132

    var body: some View {
        ZStack {
            ShieldHalf(isLeft: true).fill(.white).offset(x: -gap * size, y: gap * size * 0.3)
            ShieldHalf(isLeft: false).fill(.white.opacity(0.75)).offset(x: gap * size, y: -gap * size * 0.3)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Where the launch animation lands: the round button of the first page.
@Observable
final class LaunchTarget {
    static let shared = LaunchTarget()
    fileprivate(set) var frame: CGRect?
    /// The animation has ended: nobody needs the frame any more.
    fileprivate(set) var isOver = false
}

extension View {
    /// The launch animation shrinks into this round view.
    func launchTarget() -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            if !LaunchTarget.shared.isOver { LaunchTarget.shared.frame = frame }
        }
    }

    /// Continues the launch screen: the shield parts and the color shrinks into
    /// the first page's button. About a second, and it never takes a touch.
    func launchCurtain() -> some View { modifier(LaunchCurtain()) }
}

private struct LaunchCurtain: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = Step.still
    private let target = LaunchTarget.shared

    private enum Step: Comparable { case still, parted, landed, gone }

    func body(content: Content) -> some View {
        content
            .overlay {
                if step != .gone {
                    curtain
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .task { await play() }
    }

    private var curtain: some View {
        GeometryReader { screen in
            let full = screen.frame(in: .global)
            let landing = step == .landed ? target.frame : nil
            let diameter = landing?.width ?? hypot(full.width, full.height) * 1.05
            ZStack {
                Circle().fill(Color("LaunchBackground"))
                // The button's own color takes over on the way.
                Circle().fill(Palette.heroFill).opacity(step == .landed ? 1 : 0)
                ShieldMark(gap: step == .still ? 0 : 0.07)
                    .scaleEffect(step == .landed ? 0.4 : 1)
                    .opacity(step == .landed ? 0 : 1)
            }
            .frame(width: diameter, height: diameter)
            .position(x: (landing?.midX ?? full.midX) - full.minX, y: (landing?.midY ?? full.midY) - full.minY)
        }
        .transition(.opacity)
    }

    private func play() async {
        guard step == .still else { return }
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.3)) { step = .gone }
        } else {
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(.spring(duration: 0.3, bounce: 0.35)) { step = .parted }
            try? await Task.sleep(for: .milliseconds(280))
            // A page without the button only fades.
            if target.frame != nil {
                withAnimation(.spring(duration: 0.5, bounce: 0.12)) { step = .landed }
                try? await Task.sleep(for: .milliseconds(430))
            }
            withAnimation(.easeOut(duration: 0.25)) { step = .gone }
        }
        target.isOver = true
    }
}
