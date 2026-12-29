import SwiftUI
import UIKit

/// Views beside each other, or one under the other at the accessibility text sizes.
struct AdaptiveRow<Content: View>: View {
    var alignment: VerticalAlignment = .center
    var spacing: CGFloat = Space.sm
    /// Space between the views in a column, when it differs from the row's.
    var columnSpacing: CGFloat?
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: columnSpacing ?? spacing) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: alignment, spacing: spacing) { content }
        }
    }
}

/// Pushes the next view to the end of an `AdaptiveRow`; nothing in a column.
struct RowSpacer: View {
    var minLength: CGFloat?
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if !textSize.isAccessibilitySize { Spacer(minLength: minLength) }
    }
}

extension View {
    /// A fixed column for a symbol, so the texts line up. A symbol in large text takes the room it needs.
    func symbolColumn(_ width: CGFloat = 24) -> some View { modifier(SymbolColumn(width: width)) }

    /// A symbol that repeats what the text says makes room for it at the accessibility sizes.
    func hiddenInLargeText() -> some View { modifier(HiddenInLargeText()) }

    /// A line limit for the usual text sizes. Accessibility sizes show the whole text.
    func usualLineLimit(_ limit: Int) -> some View { modifier(UsualLineLimit(limit: limit)) }

    /// A segmented control, or a menu at the accessibility text sizes: segments do not grow with the text.
    /// A toolbar does not know the page's text size: pass it there.
    func segmentedOrMenu(_ textSize: DynamicTypeSize? = nil) -> some View { modifier(SegmentedOrMenu(given: textSize)) }

    /// A form's picker that opens its choices as a page at the accessibility text sizes: the menu cuts long names there.
    func menuOrPage() -> some View { modifier(MenuOrPage()) }

    /// Makes a small symbol button easier to hit without moving anything around it. Put it on the label.
    func touchArea(horizontal: CGFloat = Space.md, vertical: CGFloat = Space.md) -> some View {
        padding(.horizontal, horizontal).padding(.vertical, vertical)
            .contentShape(Rectangle())
            .padding(.horizontal, -horizontal).padding(.vertical, -vertical)
    }

    /// VoiceOver says when the bypass turned on, turned off, or failed.
    func announcesBypass(_ model: AppModel) -> some View {
        onChange(of: model.state) { old, new in
            // Find a Strategy turns it on and off for every try.
            guard !BypassControl.isScanning else { return }
            switch new {
            case .running where old != .stopped: Announce.now(String(localized: "Bypass is on"))
            case .stopped: Announce.now(String(localized: "Bypass is off"))
            case .failed(let message): Announce.now(String(localized: "The bypass stopped") + ". " + message)
            default: break
            }
        }
    }
}

private struct SymbolColumn: ViewModifier {
    let width: CGFloat
    @Environment(\.dynamicTypeSize) private var textSize

    func body(content: Content) -> some View {
        content.frame(minWidth: width, maxWidth: textSize.isAccessibilitySize ? nil : width)
    }
}

private struct HiddenInLargeText: ViewModifier {
    @Environment(\.dynamicTypeSize) private var textSize

    func body(content: Content) -> some View {
        if !textSize.isAccessibilitySize { content }
    }
}

private struct UsualLineLimit: ViewModifier {
    let limit: Int
    @Environment(\.dynamicTypeSize) private var textSize

    func body(content: Content) -> some View {
        content.lineLimit(textSize.isAccessibilitySize ? nil : limit)
    }
}

private struct SegmentedOrMenu: ViewModifier {
    let given: DynamicTypeSize?
    @Environment(\.dynamicTypeSize) private var textSize

    func body(content: Content) -> some View {
        if (given ?? textSize).isAccessibilitySize {
            content.pickerStyle(.menu)
        } else {
            content.pickerStyle(.segmented)
        }
    }
}

private struct MenuOrPage: ViewModifier {
    @Environment(\.dynamicTypeSize) private var textSize

    func body(content: Content) -> some View {
        if textSize.isAccessibilitySize {
            content.pickerStyle(.navigationLink)
        } else {
            content
        }
    }
}

/// Things VoiceOver says by itself.
enum Announce {
    /// Not cut off by what VoiceOver reads after a tap.
    static func now(_ text: String) {
        guard UIAccessibility.isVoiceOverRunning else { return }
        var words = AttributedString(text)
        words.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(words).post()
    }

    /// How long an Undo bar stays: longer with VoiceOver, which needs time to get to it.
    static var undoTime: Duration { .seconds(UIAccessibility.isVoiceOverRunning ? 30 : 8) }
}
