import SwiftUI

/// What Zapret does, as a small loop: a packet with a site's name comes to the
/// provider's filter, goes past it in two pieces, and is whole again at the site.
struct PacketScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let loop: TimeInterval = 4.2

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            // Standing still, it shows the two pieces at the filter.
            scene(at: reduceMotion ? 0.5 : context.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: Self.loop) / Self.loop)
        }
        .frame(maxWidth: 340)
        .frame(height: 148)
        .accessibilityHidden(true)
    }

    private func scene(at time: Double) -> some View {
        GeometryReader { area in
            let width = area.size.width, middle = area.size.height / 2
            let split = ramp(time, 0.24, 0.34) - ramp(time, 0.56, 0.66)
            let arrived = ramp(time, 0.82, 0.88) - ramp(time, 0.96, 1)
            let x = 28 + (width - 56) * ramp(time, 0.08, 0.86)
            let visible = ramp(time, 0.04, 0.12) - ramp(time, 0.8, 0.86)

            Capsule().fill(.quaternary)
                .frame(width: width - 56, height: 2)
                .position(x: width / 2, y: middle)
            filter(isBlind: split > 0.5)
                .position(x: width / 2, y: middle)
            piece("discord", isLeft: true, split: split)
                .position(x: x - 28 - 9 * split, y: middle - 24 * split)
                .opacity(visible)
            piece(".com", isLeft: false, split: split)
                .position(x: x + 26 + 9 * split, y: middle + 24 * split)
                .opacity(visible)
            end(UIDevice.current.symbol, isLit: false).position(x: 24, y: middle)
            end(arrived > 0.5 ? "checkmark" : "globe", isLit: arrived > 0.5)
                .scaleEffect(1 + 0.12 * arrived)
                .position(x: width - 24, y: middle)
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    /// The provider's filter: an eye that finds no name in the pieces.
    private func filter(isBlind: Bool) -> some View {
        Capsule()
            .fill(Color(uiColor: .secondarySystemGroupedBackground))
            .overlay(Capsule().strokeBorder(.separator, lineWidth: 1))
            .overlay(alignment: .top) {
                Image(systemName: isBlind ? "eye.slash.fill" : "eye.fill")
                    .font(.footnote.weight(.semibold))
                    .dynamicTypeSize(.large)
                    .foregroundStyle(isBlind ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
                    .padding(.top, Space.md)
            }
            .frame(width: 40, height: 144)
    }

    private func piece(_ text: String, isLeft: Bool, split: Double) -> some View {
        let outer: CGFloat = 12, cut = 12 * split
        return Text(verbatim: text)
            .font(.footnote.weight(.semibold).monospaced())
            .dynamicTypeSize(.large)
            .foregroundStyle(Palette.onAccent)
            .frame(width: isLeft ? 64 : 44, height: 28)
            .background(Palette.accent, in: UnevenRoundedRectangle(
                topLeadingRadius: isLeft ? outer : cut, bottomLeadingRadius: isLeft ? outer : cut,
                bottomTrailingRadius: isLeft ? cut : outer, topTrailingRadius: isLeft ? cut : outer))
    }

    private func end(_ symbol: String, isLit: Bool) -> some View {
        Image(systemName: symbol)
            .font(.title3.weight(.medium))
            .dynamicTypeSize(.large)
            .foregroundStyle(isLit ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(Palette.accentText))
            .frame(width: 48, height: 48)
            .background(isLit ? AnyShapeStyle(Palette.heroFill)
                              : AnyShapeStyle(Color(uiColor: .secondarySystemGroupedBackground)), in: Circle())
            .overlay(Circle().strokeBorder(.separator.opacity(isLit ? 0 : 1), lineWidth: 1))
    }

    /// 0 before `start`, 1 after `end`, and a soft curve between.
    private func ramp(_ time: Double, _ start: Double, _ end: Double) -> Double {
        let t = min(max((time - start) / (end - start), 0), 1)
        return t * t * (3 - 2 * t)
    }
}
