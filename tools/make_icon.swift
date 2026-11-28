// Generates AppIcon.iconset (run: swift tools/make_icon.swift <outdir>)
// Design: two arrows pointing opposite ways (the flip) on a teal-to-indigo tile.
import AppKit

/// A vertical arrow with a rounded shaft and head, centred on `x`, from `tailY` to `tipY`.
func arrow(x: CGFloat, tailY: CGFloat, tipY: CGFloat, s: CGFloat) -> NSBezierPath {
    let up: CGFloat = tipY > tailY ? 1 : -1
    let headLength = s * 0.15, headHalf = s * 0.115, shaftHalf = s * 0.045
    let baseY = tipY - up * headLength
    let path = NSBezierPath()
    path.move(to: NSPoint(x: x - shaftHalf, y: tailY))
    path.line(to: NSPoint(x: x - shaftHalf, y: baseY))
    path.line(to: NSPoint(x: x - headHalf, y: baseY))
    path.line(to: NSPoint(x: x, y: tipY))
    path.line(to: NSPoint(x: x + headHalf, y: baseY))
    path.line(to: NSPoint(x: x + shaftHalf, y: baseY))
    path.line(to: NSPoint(x: x + shaftHalf, y: tailY))
    path.close()
    path.lineJoinStyle = .round
    path.lineWidth = s * 0.025
    return path
}

func draw(size: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)!
    let s = CGFloat(size)

    // Tile with a soft drop shadow, like other macOS icons.
    let rect = NSRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8)
    let tile = NSBezierPath(roundedRect: rect, xRadius: s * 0.18, yRadius: s * 0.18)
    NSGraphicsContext.current?.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(white: 0, alpha: 0.35)
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.012)
    shadow.shadowBlurRadius = s * 0.03
    shadow.set()
    NSGradient(colors: [NSColor(red: 0.10, green: 0.62, blue: 0.66, alpha: 1),
                        NSColor(red: 0.20, green: 0.22, blue: 0.58, alpha: 1)])!.draw(in: tile, angle: -70)
    NSGraphicsContext.current?.restoreGraphicsState()

    // Subtle highlight on the upper half of the tile.
    NSGraphicsContext.current?.saveGraphicsState()
    tile.addClip()
    NSGradient(colors: [NSColor(white: 1, alpha: 0.16), NSColor(white: 1, alpha: 0)])!
        .draw(in: NSRect(x: rect.minX, y: rect.midY, width: rect.width, height: rect.height / 2), angle: -90)
    NSGraphicsContext.current?.restoreGraphicsState()

    // Faint scroll track lines behind the arrows.
    NSColor(white: 1, alpha: 0.07).setStroke()
    for i in 1..<7 {
        let y = rect.minY + rect.height * CGFloat(i) / 7
        let line = NSBezierPath()
        line.move(to: NSPoint(x: rect.minX + s * 0.08, y: y))
        line.line(to: NSPoint(x: rect.maxX - s * 0.08, y: y))
        line.lineWidth = s * 0.005
        line.stroke()
    }

    // Arrows: up in white (natural), down in mint (traditional), each with a glow.
    let top = rect.maxY - s * 0.14, bottom = rect.minY + s * 0.14
    let pairs: [(NSBezierPath, NSColor)] = [
        (arrow(x: s * 0.385, tailY: bottom, tipY: top, s: s), .white),
        (arrow(x: s * 0.615, tailY: top, tipY: bottom, s: s), NSColor(red: 0.55, green: 1.0, blue: 0.85, alpha: 1)),
    ]
    for (path, color) in pairs {
        NSGraphicsContext.current?.saveGraphicsState()
        let glow = NSShadow()
        glow.shadowColor = color.withAlphaComponent(0.55)
        glow.shadowBlurRadius = s * 0.04
        glow.set()
        color.setFill(); path.fill()
        color.setStroke(); path.stroke()   // rounds the corners
        NSGraphicsContext.current?.restoreGraphicsState()
    }

    NSGraphicsContext.current = nil
    return rep
}

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = base * scale
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try! draw(size: px).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name)"))
    }
}
print("iconset written to \(out)")
