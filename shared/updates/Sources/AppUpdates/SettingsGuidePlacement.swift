import AppKit
import CoreGraphics

/// Positions an app's guide beside the visible System Settings window.
public enum SettingsGuidePlacement {
    @MainActor public static func settingsWindowFrame() -> NSRect? {
        let pids = Set(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences")
            .map(\.processIdentifier))
        guard !pids.isEmpty, let primaryTop = NSScreen.screens.first?.frame.maxY,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return nil }

        for window in windows {
            guard let pid = window[kCGWindowOwnerPID as String] as? Int32, pids.contains(pid),
                  window[kCGWindowLayer as String] as? Int == 0,
                  (window[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  rect.width >= 400, rect.height >= 300 else { continue }
            return appKitFrame(rect, primaryDisplayTop: primaryTop)
        }
        return nil
    }

    public static func appKitFrame(_ frame: CGRect, primaryDisplayTop: CGFloat) -> NSRect {
        NSRect(x: frame.minX, y: primaryDisplayTop - frame.maxY, width: frame.width, height: frame.height)
    }

    public static func frame(size: NSSize, beside settings: NSRect, screens: [NSRect],
                             preferBelow: Bool, gap: CGFloat) -> NSRect {
        func overlap(_ rect: NSRect) -> CGFloat {
            let intersection = rect.intersection(settings)
            return intersection.isEmpty ? 0 : intersection.width * intersection.height
        }

        let screen = screens.max { overlap($0) < overlap($1) } ?? settings
        let available = screen.insetBy(dx: 12, dy: 12)
        let right = NSPoint(x: settings.maxX + gap, y: settings.maxY - size.height)
        let left = NSPoint(x: settings.minX - gap - size.width, y: right.y)
        let below = NSPoint(x: settings.maxX - size.width, y: settings.minY - gap - size.height)
        let above = NSPoint(x: below.x, y: settings.maxY + gap)
        let origins = preferBelow ? [below, right, left, above] : [right, left, below, above]
        let candidates = origins.map { origin in
            NSRect(x: max(available.minX, min(origin.x, available.maxX - size.width)),
                   y: max(available.minY, min(origin.y, available.maxY - size.height)),
                   width: size.width, height: size.height)
        }
        // Start with the preferred edge. When no side fits, cover as little of Settings as possible.
        return candidates.dropFirst().reduce(candidates[0]) { best, next in
            overlap(next) < overlap(best) ? next : best
        }
    }
}
