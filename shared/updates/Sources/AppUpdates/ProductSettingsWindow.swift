import AppKit
import SwiftUI

/// Presents the shared, Usage Overlay–style settings window from either SwiftUI or AppKit.
@MainActor
public final class ProductSettingsWindow {
    public static let identifier = NSUserInterfaceItemIdentifier("product-settings")
    static let defaultSize = CGSize(width: 760, height: 680)
    static let minimumSize = CGSize(width: 700, height: 480)
    static let drawsLiquidGlass: Bool = {
        #if compiler(>=6.2)
        if #available(macOS 26, *) { return true }
        #endif
        return false
    }()
    private var window: NSWindow?

    public init() {}

    public func show<Content: View>(_ name: String, @ViewBuilder content: () -> Content) {
        if window == nil {
            window = makeWindow(title: "\(name) 설정", content: content())
        }
        if let window, window.isMiniaturized { window.deminiaturize(nil) }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func makeWindow<Content: View>(title: String, content: Content) -> NSWindow {
        let host = NSHostingController(rootView: content)
        host.sizingOptions = [.minSize]
        if #available(macOS 14.0, *) {
            host.sceneBridgingOptions = [.title, .toolbars]
        }
        let window = NSWindow(contentViewController: host)
        window.identifier = Self.identifier
        window.title = title
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbarStyle = .unified
        if !Self.drawsLiquidGlass {
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
        }
        window.isReleasedWhenClosed = false
        window.setContentSize(Self.defaultSize)
        window.center()
        window.setFrameAutosaveName("Settings")
        return window
    }
}
