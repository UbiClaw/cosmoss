import AppKit

guard CommandLine.arguments.count == 3 else {
    fatalError("Usage: swift render-app-icon.swift INPUT.svg OUTPUT.iconset")
}

let source = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
guard let icon = NSImage(contentsOf: source), icon.size.width == icon.size.height, icon.size.width > 0 else {
    fatalError("Could not load a square icon from \(source.path)")
}
icon.cacheMode = .never
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
            fatalError("Could not allocate a \(pixels)×\(pixels) icon bitmap")
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        icon.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()

        let suffix = scale == 2 ? "@2x" : ""
        let filename = "icon_\(size)x\(size)\(suffix).png"
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            fatalError("Could not encode \(filename)")
        }
        try png.write(to: output.appendingPathComponent(filename))
    }
}
