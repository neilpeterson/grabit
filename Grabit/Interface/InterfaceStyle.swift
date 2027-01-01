import AppKit
import SwiftUI

/// Shared look for Grabit's windows. Prefer system controls and colors, and
/// add a value here only when more than one place needs to agree on it.
enum InterfaceStyle {
    /// Space between an image and the edges of its canvas.
    static let canvasInset: CGFloat = 24
    static let spacing: CGFloat = 12
    static let hudRadius: CGFloat = 12
    /// Small elements such as labels, thumbnails and timeline tracks.
    static let smallRadius: CGFloat = 6

    /// Neutral backdrop that keeps both light and dark captures distinct.
    static let canvasColor = NSColor(name: "GrabitCanvas") { appearance in
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return NSColor(white: dark ? 0.11 : 0.91, alpha: 1)
    }

    @MainActor
    static func apply(_ toolbar: NSToolbar, to window: NSWindow) {
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window.toolbarStyle = .unified
        window.titlebarSeparatorStyle = .line
        window.toolbar = toolbar
    }
}

@MainActor
extension NSToolbarItem {
    static func icon(_ id: Identifier, symbol: String, label: String, toolTip: String,
                     target: AnyObject, action: Selector) -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: id)
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        item.configure(label: label, toolTip: toolTip, target: target, action: action)
        return item
    }

    /// A text button. Use `prominent` for at most one action per window.
    static func text(_ id: Identifier, label: String, toolTip: String, prominent: Bool = false,
                     target: AnyObject, action: Selector) -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: id)
        item.title = label
        item.configure(label: label, toolTip: toolTip, target: target, action: action)
        guard prominent else { return item }
        if #available(macOS 26, *) {
            item.style = .prominent
        } else {
            let button = NSButton(title: label, target: target, action: action)
            button.bezelStyle = .toolbar
            button.bezelColor = .controlAccentColor
            item.view = button
        }
        return item
    }

    private func configure(label: String, toolTip: String, target: AnyObject, action: Selector) {
        self.label = label
        self.toolTip = toolTip
        self.target = target
        self.action = action
        isBordered = true
        autovalidates = false
    }
}

extension View {
    /// SwiftUI counterpart of a prominent toolbar item. Use at most once per window.
    @ViewBuilder
    func prominentAction() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.borderedProminent)
        }
    }
}
