// Draws the app icon into Resources/AppIcon.icns.
// Usage: swift scripts/make-icon.swift   (from the repo root)
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// Draws on a 1024-unit canvas, with Apple's 824-unit icon shape. Shadows ignore the context's scale, so they need it.
func draw(scale: CGFloat) {
    let shape = NSBezierPath(roundedRect: NSRect(x: 100, y: 112, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = color(0, 0.3)
    shadow.shadowOffset = NSSize(width: 0, height: -12 * scale)
    shadow.shadowBlurRadius = 28 * scale
    shadow.set()
    color(0xEC4A12).setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: color(0xFF9254), ending: color(0xEC4A12))!.draw(in: shape, angle: -90)

    color(0xFFFFFF).setStroke()
    color(0xFFFFFF).setFill()
    let curve = NSBezierPath()
    curve.lineWidth = 66
    curve.lineCapStyle = .round
    curve.move(to: NSPoint(x: 272, y: 342))
    curve.curve(to: NSPoint(x: 752, y: 706), controlPoint1: NSPoint(x: 560, y: 342), controlPoint2: NSPoint(x: 560, y: 660))
    curve.stroke()
    NSBezierPath(ovalIn: NSRect(x: 672, y: 626, width: 160, height: 160)).fill()
}

let iconset = FileManager.default.temporaryDirectory.appending(path: "FanCurve-\(UUID().uuidString)/AppIcon.iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.current = context
        let scale = CGFloat(pixels) / 1024
        context.cgContext.scaleBy(x: scale, y: scale)
        draw(scale: scale)
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try rep.representation(using: .png, properties: [:])!.write(to: iconset.appending(path: name))
    }
}
let iconutil = try Process.run(
    URL(filePath: "/usr/bin/iconutil"), arguments: ["-c", "icns", iconset.path(), "-o", "Resources/AppIcon.icns"])
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
