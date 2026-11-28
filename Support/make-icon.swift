// Renders the app icon.
//   swift make-icon.swift <out.iconset>      macOS iconset (rounded tile with transparent margin)
//   swift make-icon.swift --web <out-dir>    full-bleed PNGs for the iPhone web app
//                                            (iOS / browsers apply their own rounded mask)
//   swift make-icon.swift --windows <dir>    icon-<size>.png frames for the Windows .ico
import AppKit

let args = Array(CommandLine.arguments.dropFirst())
let webMode = args.first == "--web"
let windowsMode = args.first == "--windows"
let out = ((webMode || windowsMode) ? args.dropFirst().first : args.first) ?? "AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func render(_ px: Int, fullBleed: Bool = false, insetFraction: CGFloat = 0.1) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px)

    // Rounded square with a green gradient (macOS icon grid: ~10% inset).
    let inset = fullBleed ? 0 : s * insetFraction
    let rect = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let radius = fullBleed ? 0 : rect.width * 0.225
    let bg = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    // Synco accent green #54C88A, with a very slight top-to-bottom shade
    NSGradient(starting: NSColor(red: 0x5C/255, green: 0xD0/255, blue: 0x92/255, alpha: 1),
               ending: NSColor(red: 0x4A/255, green: 0xB9/255, blue: 0x7E/255, alpha: 1))!.draw(in: bg, angle: -90)

    // Phone-as-trackpad: a dark rounded slab with a cursor arrow.
    let phone = NSRect(x: s * 0.33, y: s * 0.2, width: s * 0.34, height: s * 0.6)
    NSColor(red: 0x16/255, green: 0x17/255, blue: 0x19/255, alpha: 1).setFill() // Base
    NSBezierPath(roundedRect: phone, xRadius: s * 0.06, yRadius: s * 0.06).fill()

    let arrow = NSBezierPath()
    let ox = s * 0.43, oy = s * 0.66, u = s * 0.0115
    arrow.move(to: NSPoint(x: ox, y: oy))
    arrow.line(to: NSPoint(x: ox, y: oy - 18 * u))
    arrow.line(to: NSPoint(x: ox + 4.5 * u, y: oy - 13.5 * u))
    arrow.line(to: NSPoint(x: ox + 8 * u, y: oy - 21 * u))
    arrow.line(to: NSPoint(x: ox + 11 * u, y: oy - 19.5 * u))
    arrow.line(to: NSPoint(x: ox + 7.5 * u, y: oy - 12.5 * u))
    arrow.line(to: NSPoint(x: ox + 13 * u, y: oy - 12.5 * u))
    arrow.close()
    NSColor(red: 0xED/255, green: 0xEE/255, blue: 0xF0/255, alpha: 1).setFill()
    arrow.fill()

    // Signal waves
    NSColor(red: 0x16/255, green: 0x17/255, blue: 0x19/255, alpha: 0.9).setStroke()
    for i in 0..<2 {
        let r = s * (0.06 + CGFloat(i) * 0.055)
        let wave = NSBezierPath()
        wave.appendArc(withCenter: NSPoint(x: s * 0.68, y: s * 0.74), radius: r, startAngle: -10, endAngle: 100)
        wave.lineWidth = s * 0.025
        wave.lineCapStyle = .round
        wave.stroke()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

if windowsMode {
    // Windows icons fill more of the square than macOS ones.
    for size in [16, 24, 32, 48, 64, 128, 256] {
        try! render(size, insetFraction: 0.04).write(to: URL(fileURLWithPath: "\(out)/icon-\(size).png"))
    }
} else if webMode {
    for (name, size) in [("apple-touch-icon.png", 180), ("icon-192.png", 192), ("icon-512.png", 512)] {
        try! render(size, fullBleed: true).write(to: URL(fileURLWithPath: "\(out)/\(name)"))
    }
} else {
    for (size, scales) in [(16, [1, 2]), (32, [1, 2]), (128, [1, 2]), (256, [1, 2]), (512, [1, 2])] {
        for scale in scales {
            let name = scale == 1 ? "icon_\(size)x\(size).png" : "icon_\(size)x\(size)@2x.png"
            try! render(size * scale).write(to: URL(fileURLWithPath: "\(out)/\(name)"))
        }
    }
}
