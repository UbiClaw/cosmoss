import AppKit
#if canImport(AppUpdates)
import AppUpdates
#endif
import SwiftUI

/// A file drag assistant, not a permission grant. System Settings owns consent.
@MainActor
final class FullDiskAccessAssistant: NSWindowController, NSWindowDelegate {
    static let shared = FullDiskAccessAssistant()
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!
    private let guideSize = NSSize(width: 356, height: 410)
    private var onComplete: (() -> Void)?
    private weak var parentWindow: NSWindow?
    private var placementTask: Task<Void, Never>?

    init(appURL: URL = Bundle.main.bundleURL) {
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: guideSize),
                            styleMask: [.titled, .closable, .utilityWindow], backing: .buffered, defer: false)
        panel.title = "cosMOSS"
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .windowBackgroundColor
        super.init(window: panel)
        panel.delegate = self
        let guide = FullDiskAccessGuide(appURL: appURL,
            openSettings: { [weak self] in _ = self?.openSettingsAndPositionGuide() },
            done: { [weak self] in self?.close() })
#if canImport(AppUpdates)
        let hosting = NSHostingView(rootView: guide.productInterfaceScale())
#else
        let hosting = NSHostingView(rootView: guide)
#endif
        hosting.sizingOptions = []
        panel.contentView = hosting
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @discardableResult
    func present(relativeTo parent: NSWindow?, onComplete: @escaping () -> Void) -> Bool {
        self.onComplete = onComplete
        parentWindow = parent
        return openSettingsAndPositionGuide()
    }

    private func openSettingsAndPositionGuide() -> Bool {
        guard let window else { return false }
        placementTask?.cancel()
        window.orderOut(nil)
#if canImport(AppUpdates)
        let scale = ProductInterfaceSize.current.factor
        window.setContentSize(NSSize(width: guideSize.width * scale, height: guideSize.height * scale))
#endif
        // Open Settings first: it may restore on a different display from cosMOSS.
        let opened = NSWorkspace.shared.open(Self.settingsURL)
        placementTask = Task { @MainActor [weak self] in
            var lastOrigin: NSPoint?
            for attempt in 0..<24 {
                do { try await Task.sleep(nanoseconds: 150_000_000) }
                catch { return }
                guard let self, !Task.isCancelled, let window = self.window else { return }
                // Respect a user moving the guide during the Settings opening animation.
                if let lastOrigin, hypot(window.frame.minX - lastOrigin.x, window.frame.minY - lastOrigin.y) > 1 { return }
                let reference: NSRect
                if let settings = SettingsGuidePlacement.settingsWindowFrame() {
                    reference = settings
                } else if attempt == 15 {
                    // Metadata can be unavailable; still offer the guide without asking for
                    // Accessibility or Screen Recording permission just to place a window.
                    reference = self.parentWindow?.frame ?? NSScreen.main?.visibleFrame ?? window.frame
                } else {
                    continue
                }
                let frame = SettingsGuidePlacement.frame(size: window.frame.size, beside: reference,
                                                         screens: NSScreen.screens.map(\.visibleFrame),
                                                         preferBelow: true, gap: 12)
                window.setFrameOrigin(frame.origin)
                lastOrigin = window.frame.origin
                window.orderFrontRegardless()
            }
        }
        return opened
    }

    func windowWillClose(_ notification: Notification) {
        placementTask?.cancel()
        placementTask = nil
        let complete = onComplete
        onComplete = nil
        parentWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        complete?()
    }
}

private struct FullDiskAccessGuide: View {
    let appURL: URL
    let openSettings: () -> Void
    let done: () -> Void
    @Environment(\.colorScheme) private var scheme
    private var ink: Color { scheme == .dark ? .primary : Color(red: 0.15, green: 0.24, blue: 0.19) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("전체 디스크 접근 허용").font(.system(size: 21, weight: .bold)).foregroundColor(ink)
            Text("앱을 찾지 않고, 여기서 바로 추가하세요.")
                .font(.system(size: 12)).foregroundColor(.secondary)
            AppBundleDragTile(appURL: appURL).frame(height: 140)
            VStack(alignment: .leading, spacing: 9) {
                instruction("1", "위 아이콘을 설정의 앱 목록으로 드래그")
                instruction("2", "cosMOSS 옆 스위치 켜기")
            }
            Text("이미 목록에 있으면 스위치만 켜세요.")
                .font(.system(size: 11)).foregroundColor(.secondary)
            HStack {
                Button("설정 다시 열기", action: openSettings).buttonStyle(GuideButtonStyle(prominent: false))
                Spacer()
                Button("완료", action: done).buttonStyle(GuideButtonStyle(prominent: true))
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(scheme == .dark ? Color(nsColor: .windowBackgroundColor) : Color(red: 0.97, green: 0.98, blue: 0.96))
    }

    private func instruction(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Text(number).font(.system(size: 10, weight: .semibold))
                .frame(width: 19, height: 19).background(Color.primary.opacity(0.07)).clipShape(Circle())
            Text(text).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
        }.foregroundColor(ink)
    }
}

struct GuideButtonStyle: ButtonStyle {
    let prominent: Bool
    @Environment(\.colorScheme) private var scheme
    private var actionColor: Color { scheme == .dark ? Color(red: 40/255, green: 108/255, blue: 73/255) : Color(red: 0.10, green: 0.50, blue: 0.33) }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 12, weight: .semibold))
            .foregroundColor(prominent ? .white : Color.primary)
            .padding(.horizontal, 16).frame(height: 35)
            .background(prominent ? actionColor : Color(nsColor: .controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(prominent ? Color.clear : Color.primary.opacity(0.16)))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

private struct AppBundleDragTile: NSViewRepresentable {
    let appURL: URL
    func makeNSView(context: Context) -> AppBundleDragView { AppBundleDragView(appURL: appURL) }
    func updateNSView(_ nsView: AppBundleDragView, context: Context) {}
}

/// Drag the actual running .app URL, including when it is outside /Applications.
@MainActor
final class AppBundleDragView: NSView, NSDraggingSource {
    let appURL: URL
    private let icon: NSImage
    private var mouseDownPoint: NSPoint?

    init(appURL: URL) {
        self.appURL = appURL
        icon = NSWorkspace.shared.icon(forFile: appURL.path)
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("cosMOSS 앱 아이콘. 전체 디스크 접근 권한의 앱 목록으로 드래그하세요.")
        toolTip = "이 아이콘을 시스템 설정의 앱 목록으로 드래그하세요."
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        let card = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 14, yRadius: 14)
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        (dark ? NSColor.controlBackgroundColor : NSColor(calibratedRed: 0.92, green: 0.96, blue: 0.91, alpha: 1)).setFill()
        card.fill()
        (dark ? NSColor.secondaryLabelColor : NSColor(calibratedRed: 0.72, green: 0.82, blue: 0.73, alpha: 1)).setStroke()
        card.lineWidth = 1
        card.setLineDash([5, 4], count: 2, phase: 0)
        card.stroke()
        icon.draw(in: NSRect(x: bounds.midX - 30, y: 65, width: 60, height: 60))
        drawCentered("cosMOSS", y: 38, font: .systemFont(ofSize: 14, weight: .semibold), color: .labelColor)
        drawCentered("설정 목록으로 드래그 ↗", y: 16, font: .systemFont(ofSize: 11), color: .secondaryLabelColor)
    }

    private func drawCentered(_ text: String, y: CGFloat, font: NSFont, color: NSColor) {
        let label = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        label.draw(at: NSPoint(x: bounds.midX - label.size().width / 2, y: y))
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func mouseDown(with event: NSEvent) { mouseDownPoint = convert(event.locationInWindow, from: nil) }
    override func mouseUp(with event: NSEvent) { mouseDownPoint = nil }

    func draggingItem(at point: NSPoint) -> NSDraggingItem {
        let item = NSDraggingItem(pasteboardWriter: appURL as NSURL)
        item.setDraggingFrame(NSRect(x: point.x - 30, y: point.y - 30, width: 60, height: 60), contents: icon)
        return item
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let start = mouseDownPoint, hypot(point.x - start.x, point.y - start.y) >= 4 else { return }
        mouseDownPoint = nil
        let session = beginDraggingSession(with: [draggingItem(at: point)], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }
}
