import AppKit

let guideURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("first-open.png")
guard let guide = NSImage(contentsOf: guideURL) else { fatalError("Missing first-open guide") }

let size = NSSize(width: 560, height: 330)
let image = NSImage(size: size)

func tone(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> NSColor {
    NSColor(srgbRed: red / 255, green: green / 255, blue: blue / 255, alpha: 1)
}

let accents: [String: (NSColor, NSColor)] = [
    "cosmoss": (tone(221, 241, 227), tone(23, 103, 81)),
    "pickly": (tone(233, 233, 253), tone(72, 66, 145)),
    "paper-library": (tone(223, 239, 251), tone(38, 91, 134)),
    "talk-zero": (tone(255, 239, 165), tone(106, 79, 8)),
    "talk-report": (tone(255, 243, 191), tone(106, 79, 8)),
]
guard CommandLine.arguments.count == 3, let accent = accents[CommandLine.arguments[2]] else {
    fatalError("Usage: background.swift OUTPUT APP_SLUG")
}

func centered(_ text: String, y: CGFloat, font: NSFont, color: NSColor) {
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
    let title = text as NSString
    let x = (size.width - title.size(withAttributes: attributes).width) / 2
    title.draw(at: NSPoint(x: x, y: y), withAttributes: attributes)
}

for scale in [1, 2] {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    tone(248, 248, 246).setFill()
    NSRect(origin: .zero, size: size).fill()
    guide.draw(in: NSRect(x: 24, y: 173, width: 512, height: 136))

    let panel = NSBezierPath(roundedRect: NSRect(x: 24, y: 18, width: 512, height: 141), xRadius: 16, yRadius: 16)
    NSColor.white.setFill()
    panel.fill()
    panel.lineWidth = 1
    tone(230, 228, 222).setStroke()
    panel.stroke()

    let arrowCenterY: CGFloat = 107
    let arrowFrame = NSBezierPath(ovalIn: NSRect(x: 257, y: arrowCenterY - 23, width: 46, height: 46))
    accent.0.setFill()
    arrowFrame.fill()

    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 270, y: arrowCenterY))
    arrow.line(to: NSPoint(x: 290, y: arrowCenterY))
    arrow.move(to: NSPoint(x: 283, y: arrowCenterY + 7))
    arrow.line(to: NSPoint(x: 290, y: arrowCenterY))
    arrow.line(to: NSPoint(x: 283, y: arrowCenterY - 7))
    arrow.lineWidth = 2
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    accent.1.setStroke()
    arrow.stroke()

    centered("앱을 응용 프로그램 폴더로 드래그하세요", y: 28,
             font: .systemFont(ofSize: 14, weight: .medium), color: tone(101, 99, 90))

    NSGraphicsContext.restoreGraphicsState()
    image.addRepresentation(rep)
}

try image.tiffRepresentation!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
