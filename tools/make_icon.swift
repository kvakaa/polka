import AppKit

// Usage: swift make_icon.swift <out.png>
// Liquid-glass style icon: deep gradient squircle, frosted glass tray with file cards, a glossy drop falling in.
let out = CommandLine.arguments[1]
let S: CGFloat = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = ctx
let cg = ctx.cgContext

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

/// Apple-style continuous-corner squircle (superellipse).
func squircle(_ r: NSRect, n: CGFloat = 5) -> NSBezierPath {
    let p = NSBezierPath()
    let a = r.width / 2, b = r.height / 2, cx = r.midX, cy = r.midY
    for i in 0...720 {
        let t = CGFloat(i) / 720 * 2 * .pi
        let c = cos(t), s = sin(t)
        let x = cx + a * (c < 0 ? -1 : 1) * pow(abs(c), 2 / n)
        let y = cy + b * (s < 0 ? -1 : 1) * pow(abs(s), 2 / n)
        i == 0 ? p.move(to: NSPoint(x: x, y: y)) : p.line(to: NSPoint(x: x, y: y))
    }
    p.close()
    return p
}

func shadow(_ color: NSColor, blur: CGFloat, dy: CGFloat, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let s = NSShadow()
    s.shadowColor = color
    s.shadowBlurRadius = blur
    s.shadowOffset = NSSize(width: 0, height: dy)
    s.set()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}

// MARK: Background
let bgRect = NSRect(x: 100, y: 100, width: 824, height: 824)
let bg = squircle(bgRect)
shadow(.black.withAlphaComponent(0.35), blur: 40, dy: -18) {
    rgb(40, 30, 120).setFill(); bg.fill()
}
NSGraphicsContext.saveGraphicsState()
bg.addClip()
NSGradient(colors: [rgb(30, 22, 110), rgb(98, 52, 230), rgb(40, 170, 240)],
           atLocations: [0, 0.55, 1], colorSpace: .sRGB)!.draw(in: bgRect, angle: 60)
// soft colour blobs for depth
NSGradient(colors: [rgb(255, 120, 220, 0.55), rgb(255, 120, 220, 0)])!
    .draw(fromCenter: NSPoint(x: 260, y: 820), radius: 0, toCenter: NSPoint(x: 260, y: 820), radius: 420, options: [])
NSGradient(colors: [rgb(90, 240, 255, 0.5), rgb(90, 240, 255, 0)])!
    .draw(fromCenter: NSPoint(x: 820, y: 210), radius: 0, toCenter: NSPoint(x: 820, y: 210), radius: 420, options: [])
// top sheen
NSGradient(colors: [.white.withAlphaComponent(0.22), .white.withAlphaComponent(0)])!
    .draw(in: NSRect(x: 100, y: 560, width: 824, height: 364), angle: -90)
NSGraphicsContext.restoreGraphicsState()
// glass rim
NSGraphicsContext.saveGraphicsState()
bg.addClip()
let rim = squircle(bgRect.insetBy(dx: 3, dy: 3))
rim.lineWidth = 6
NSGradient(colors: [.white.withAlphaComponent(0.7), .white.withAlphaComponent(0.05), .white.withAlphaComponent(0.35)])!
    .draw(in: rim, angle: -90) // fills; draw stroke instead below
NSGraphicsContext.restoreGraphicsState()
// redo background interior over the gradient fill (keep only the stroke look)
NSGraphicsContext.saveGraphicsState()
squircle(bgRect.insetBy(dx: 6, dy: 6)).addClip()
NSGradient(colors: [rgb(30, 22, 110), rgb(98, 52, 230), rgb(40, 170, 240)],
           atLocations: [0, 0.55, 1], colorSpace: .sRGB)!.draw(in: bgRect, angle: 60)
NSGradient(colors: [rgb(255, 120, 220, 0.55), rgb(255, 120, 220, 0)])!
    .draw(fromCenter: NSPoint(x: 260, y: 820), radius: 0, toCenter: NSPoint(x: 260, y: 820), radius: 420, options: [])
NSGradient(colors: [rgb(90, 240, 255, 0.5), rgb(90, 240, 255, 0)])!
    .draw(fromCenter: NSPoint(x: 820, y: 210), radius: 0, toCenter: NSPoint(x: 820, y: 210), radius: 420, options: [])
NSGradient(colors: [.white.withAlphaComponent(0.20), .white.withAlphaComponent(0)])!
    .draw(in: NSRect(x: 100, y: 600, width: 824, height: 324), angle: -90)
NSGraphicsContext.restoreGraphicsState()

// MARK: File cards peeking out of the tray
func card(center: NSPoint, angle: CGFloat, tint: NSColor) {
    NSGraphicsContext.saveGraphicsState()
    let t = NSAffineTransform()
    t.translateX(by: center.x, yBy: center.y)
    t.rotate(byDegrees: angle)
    t.concat()
    let r = NSRect(x: -120, y: -150, width: 240, height: 300)
    let p = NSBezierPath(roundedRect: r, xRadius: 34, yRadius: 34)
    shadow(.black.withAlphaComponent(0.3), blur: 24, dy: -8) { NSColor.white.setFill(); p.fill() }
    NSGradient(colors: [.white, rgb(232, 236, 255)])!.draw(in: p, angle: -90)
    // header stripe + lines
    let stripe = NSBezierPath(roundedRect: NSRect(x: -84, y: 70, width: 168, height: 34), xRadius: 17, yRadius: 17)
    tint.setFill(); stripe.fill()
    rgb(200, 205, 235).setFill()
    for (i, w) in [150.0, 120, 140].enumerated() {
        NSBezierPath(roundedRect: NSRect(x: -84, y: 10 - CGFloat(i) * 44, width: CGFloat(w), height: 20),
                     xRadius: 10, yRadius: 10).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
}
card(center: NSPoint(x: 405, y: 430), angle: 12, tint: rgb(255, 120, 200))
card(center: NSPoint(x: 619, y: 430), angle: -12, tint: rgb(70, 200, 255))
card(center: NSPoint(x: 512, y: 452), angle: 0, tint: rgb(130, 90, 255))

// MARK: Frosted glass tray (front)
let tray = NSBezierPath(roundedRect: NSRect(x: 230, y: 200, width: 564, height: 250), xRadius: 70, yRadius: 70)
shadow(rgb(20, 10, 80, 0.45), blur: 40, dy: -16) { NSColor.white.withAlphaComponent(0.18).setFill(); tray.fill() }
NSGraphicsContext.saveGraphicsState()
tray.addClip()
NSGradient(colors: [.white.withAlphaComponent(0.42), .white.withAlphaComponent(0.14)])!.draw(in: tray, angle: -90)
// inner top highlight line
NSGradient(colors: [.white.withAlphaComponent(0.55), .white.withAlphaComponent(0)])!
    .draw(in: NSRect(x: 230, y: 380, width: 564, height: 70), angle: -90)
NSGraphicsContext.restoreGraphicsState()
tray.lineWidth = 5
NSColor.white.withAlphaComponent(0.65).setStroke()
tray.stroke()
// slot on the tray front
let slot = NSBezierPath(roundedRect: NSRect(x: 412, y: 300, width: 200, height: 26), xRadius: 13, yRadius: 13)
NSColor.white.withAlphaComponent(0.75).setFill()
slot.fill()

// MARK: Falling drop
func drop(cx: CGFloat, cy: CGFloat, r: CGFloat) -> NSBezierPath {
    let p = NSBezierPath()
    let tip = NSPoint(x: cx, y: cy + r * 2.05)
    p.move(to: tip)
    p.curve(to: NSPoint(x: cx - r, y: cy), controlPoint1: NSPoint(x: cx - r * 0.25, y: cy + r * 1.45),
            controlPoint2: NSPoint(x: cx - r, y: cy + r * 0.75))
    p.appendArc(withCenter: NSPoint(x: cx, y: cy), radius: r, startAngle: 180, endAngle: 360, clockwise: false)
    p.curve(to: tip, controlPoint1: NSPoint(x: cx + r, y: cy + r * 0.75),
            controlPoint2: NSPoint(x: cx + r * 0.25, y: cy + r * 1.45))
    p.close()
    return p
}
let d = drop(cx: 512, cy: 715, r: 70)
shadow(rgb(10, 40, 120, 0.5), blur: 30, dy: -14) { rgb(120, 220, 255).setFill(); d.fill() }
NSGraphicsContext.saveGraphicsState()
d.addClip()
NSGradient(colors: [rgb(235, 250, 255), rgb(120, 215, 255), rgb(60, 140, 255)],
           atLocations: [0, 0.5, 1], colorSpace: .sRGB)!.draw(in: d.bounds, angle: -70)
// specular highlight
NSColor.white.withAlphaComponent(0.85).setFill()
NSBezierPath(ovalIn: NSRect(x: 472, y: 712, width: 26, height: 50)).fill()
NSColor.white.withAlphaComponent(0.5).setFill()
NSBezierPath(ovalIn: NSRect(x: 478, y: 684, width: 14, height: 14)).fill()
NSGraphicsContext.restoreGraphicsState()
d.lineWidth = 3
NSColor.white.withAlphaComponent(0.7).setStroke()
d.stroke()

// little splash droplets
for (x, y, r) in [(430.0, 660.0, 9.0), (598, 676, 7), (622, 648, 5)] {
    let o = NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    NSColor.white.withAlphaComponent(0.8).setFill()
    o.fill()
}

NSGraphicsContext.restoreGraphicsState()
_ = cg
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
