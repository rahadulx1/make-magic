// Generates Resources/AppIcon.icns. Run: swift scripts/make_icon.swift
import AppKit

func render(size: CGFloat) -> NSBitmapImageRep {
    let px = Int(size)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = size / 1024

    // Background squircle (macOS icon grid: 824pt body centered in 1024)
    let body = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let bodyPath = NSBezierPath(roundedRect: body, xRadius: 185 * s, yRadius: 185 * s)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowBlurRadius = 20 * s
    shadow.shadowOffset = NSSize(width: 0, height: -10 * s)
    shadow.set()
    NSColor.black.setFill(); bodyPath.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors: [NSColor(srgbRed: 0.98, green: 0.36, blue: 0.62, alpha: 1),
                        NSColor(srgbRed: 0.49, green: 0.30, blue: 0.95, alpha: 1),
                        NSColor(srgbRed: 0.18, green: 0.45, blue: 0.98, alpha: 1)])!
        .draw(in: bodyPath, angle: -60)

    // Keycap
    let cap = NSRect(x: 262 * s, y: 250 * s, width: 500 * s, height: 500 * s)
    NSGraphicsContext.saveGraphicsState()
    let capShadow = NSShadow()
    capShadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    capShadow.shadowBlurRadius = 40 * s
    capShadow.shadowOffset = NSSize(width: 0, height: -24 * s)
    capShadow.set()
    NSColor.white.setFill()
    NSBezierPath(roundedRect: cap, xRadius: 96 * s, yRadius: 96 * s).fill()
    NSGraphicsContext.restoreGraphicsState()
    // subtle top face
    let face = cap.insetBy(dx: 34 * s, dy: 34 * s).offsetBy(dx: 0, dy: 14 * s)
    NSGradient(starting: NSColor(white: 1, alpha: 1), ending: NSColor(white: 0.92, alpha: 1))!
        .draw(in: NSBezierPath(roundedRect: face, xRadius: 70 * s, yRadius: 70 * s), angle: -90)

    // ⌘ glyph
    func symbol(_ name: String, pointSize: CGFloat, color: NSColor, in rect: NSRect) {
        let cfg = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
            .applying(.init(paletteColors: [color]))
        guard let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg) else { return }
        let r = NSRect(x: rect.midX - img.size.width / 2, y: rect.midY - img.size.height / 2,
                       width: img.size.width, height: img.size.height)
        img.draw(in: r)
    }
    symbol("command", pointSize: 230 * s,
           color: NSColor(srgbRed: 0.36, green: 0.30, blue: 0.85, alpha: 1), in: face)

    // Sparkles (top-right)
    symbol("sparkle", pointSize: 170 * s, color: .white,
           in: NSRect(x: 690 * s, y: 690 * s, width: 160 * s, height: 160 * s))
    symbol("sparkle", pointSize: 80 * s, color: NSColor.white.withAlphaComponent(0.85),
           in: NSRect(x: 180 * s, y: 760 * s, width: 80 * s, height: 80 * s))

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let iconset = root.appendingPathComponent("build/AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        let data = render(size: CGFloat(base * scale)).representation(using: .png, properties: [:])!
        try! data.write(to: iconset.appendingPathComponent(name))
    }
}
try! render(size: 1024).representation(using: .png, properties: [:])!
    .write(to: root.appendingPathComponent("build/icon-preview.png"))
print("iconset written")
