#if MOCKUPS
import AppKit
import SwiftUI
import CoreImage

/// Renders README mockups from the real UI code. Build & run via tools/make_mockups.sh.
/// Never touches user data: persistence is disabled and sample files live in a temp folder.
enum Mockups {
    static var outDir = URL(fileURLWithPath: ".")
    static let samples = FileManager.default.temporaryDirectory.appendingPathComponent("polka-mockup-samples")
    static var keep: [Any] = []

    static func main(outDir: String) {
        self.outDir = URL(fileURLWithPath: outDir)
        try? FileManager.default.createDirectory(at: self.outDir, withIntermediateDirectories: true)
        ShelfManager.readOnly = true
        Permissions.mockGranted = true
        Prefs.registerDefaults()
        UserDefaults.standard.set("en", forKey: "language")

        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        if let icon = NSImage(contentsOfFile: "build/icon_1024.png") { app.applicationIconImage = icon }
        app.appearance = NSAppearance(named: .darkAqua)
        DispatchQueue.main.async { start() }
        app.run()
    }

    // MARK: Scenes

    static func start() {
        let files = makeSampleFiles()
        let empty = shelf([], compact: true)
        empty.isDropTarget = true
        let stack = shelf([files[0], files[1], files[2]], compact: true)
        let expanded = shelf(files, compact: false)
        expanded.selection = [expanded.items[2].id]
        expanded.toast = "Text copied to clipboard"
        let glass = (0..<3).map { _ in shelf([files[3], files[4], files[0]], compact: true) }

        let views: [(Shelf, NSSize)] = [(empty, ShelfWindowController.compactSize), (stack, ShelfWindowController.compactSize),
                                        (expanded, ShelfWindowController.normalSize)] + glass.map { ($0, ShelfWindowController.compactSize) }
        let hosts = views.map { host(ShelfView(shelf: $0.0), size: $0.1) }
        let settings = host(SettingsView(), size: NSSize(width: 480, height: 640))

        // Give QuickLook time to produce thumbnails, then render.
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            let shots = hosts.map(snapshot)
            renderHero(empty: shots[0], stack: shots[1], expanded: shots[2], dragged: files[1])
            renderGlass(shots: Array(shots[3...5]))
            renderSettings(snapshot(settings))
            print("✓ mockups written to \(outDir.path)")
            exit(0)
        }
    }

    static func shelf(_ urls: [URL], compact: Bool) -> Shelf {
        let r = ShelfRecord(id: UUID(), name: "Shelf", items: [], pinned: false, colorIndex: 0, compact: compact,
                            frame: nil, createdAt: Date(), closedAt: nil)
        let s = Shelf(record: r)
        s.add(urls)
        s.compact = compact
        keep.append(s)
        return s
    }

    static func host<V: View>(_ view: V, size: NSSize) -> NSView {
        let w = NSWindow(contentRect: NSRect(origin: NSPoint(x: -10000, y: -10000), size: size),
                         styleMask: [.borderless], backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: .darkAqua)
        w.backgroundColor = .clear
        w.isOpaque = false
        let h = NSHostingView(rootView: view.environment(\.colorScheme, .dark))
        h.frame = NSRect(origin: .zero, size: size)
        w.contentView = h
        keep.append(w)
        return h
    }

    static func snapshot(_ v: NSView) -> NSImage {
        v.layoutSubtreeIfNeeded()
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width * 2), pixelsHigh: Int(v.bounds.height * 2),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = v.bounds.size
        v.cacheDisplay(in: v.bounds, to: rep)
        let img = NSImage(size: v.bounds.size)
        img.addRepresentation(rep)
        return img
    }

    // MARK: Canvas helpers

    static func canvas(_ size: NSSize, _ draw: () -> Void) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw()
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    static func save(_ rep: NSBitmapImageRep, _ name: String) {
        try? rep.representation(using: .png, properties: [:])?.write(to: outDir.appendingPathComponent(name))
    }

    static func c(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: a)
    }

    static func blob(_ color: NSColor, _ center: NSPoint, _ radius: CGFloat) {
        NSGradient(colors: [color, color.withAlphaComponent(0)])!
            .draw(fromCenter: center, radius: 0, toCenter: center, radius: radius, options: [])
    }

    /// Wallpaper-like abstract background.
    static func background(_ size: NSSize, variant: Int = 0) -> NSBitmapImageRep {
        canvas(size) {
            let r = NSRect(origin: .zero, size: size)
            NSGradient(colors: [c(0x0B1030), c(0x1A0F3D), c(0x0A2440)])!.draw(in: r, angle: -35)
            let w = size.width, h = size.height
            let flip: CGFloat = variant == 0 ? 1 : -1
            blob(c(0x7B3FF2, 0.85), NSPoint(x: w * (0.5 - 0.28 * flip), y: h * 0.72), w * 0.42)
            blob(c(0x1FC8F0, 0.75), NSPoint(x: w * (0.5 + 0.32 * flip), y: h * 0.28), w * 0.38)
            blob(c(0xFF4FA0, 0.65), NSPoint(x: w * (0.5 + 0.22 * flip), y: h * 0.92), w * 0.30)
            blob(c(0xFF9F43, 0.45), NSPoint(x: w * (0.5 - 0.42 * flip), y: h * 0.08), w * 0.26)
            blob(c(0x3D5BFF, 0.55), NSPoint(x: w * 0.5, y: h * 0.45), w * 0.30)
        }
    }

    static func blurred(_ rep: NSBitmapImageRep, sigma: CGFloat) -> NSImage {
        let ci = CIImage(bitmapImageRep: rep)!
        let out = ci.clampedToExtent().applyingGaussianBlur(sigma: sigma * 2).cropped(to: ci.extent)
        let cg = CIContext().createCGImage(out, from: ci.extent)!
        return NSImage(cgImage: cg, size: rep.size)
    }

    /// Draws a shelf the way it looks on screen: blurred backdrop + tint + rim + real UI on top.
    static func glassShelf(_ ui: NSImage, at origin: NSPoint, bg: NSBitmapImageRep, matte: CGFloat = 0.35) {
        let rect = NSRect(origin: origin, size: ui.size)
        let path = NSBezierPath(roundedRect: rect, xRadius: 22, yRadius: 22)
        NSGraphicsContext.saveGraphicsState()
        let sh = NSShadow()
        sh.shadowColor = .black.withAlphaComponent(0.45)
        sh.shadowBlurRadius = 36
        sh.shadowOffset = NSSize(width: 0, height: -14)
        sh.set()
        NSColor.black.withAlphaComponent(0.3).setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        blurred(bg, sigma: 5 + matte * 30).draw(in: NSRect(origin: .zero, size: bg.size))
        NSColor(white: 0.10, alpha: 0.12 + matte * 0.62).setFill()
        rect.fill()
        NSGradient(colors: [.white.withAlphaComponent(0.16), .white.withAlphaComponent(0)])!
            .draw(in: NSRect(x: rect.minX, y: rect.maxY - 80, width: rect.width, height: 80), angle: -90)
        ui.draw(in: rect)
        NSGraphicsContext.restoreGraphicsState()

        let rim = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 22, yRadius: 22)
        rim.lineWidth = 1
        NSColor.white.withAlphaComponent(0.28).setStroke()
        rim.stroke()
    }

    static func text(_ s: String, at p: NSPoint, size: CGFloat, weight: NSFont.Weight = .medium,
                     color: NSColor = .white, centered: Bool = false) {
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color]
        let str = NSAttributedString(string: s, attributes: attrs)
        let w = str.size().width
        str.draw(at: NSPoint(x: centered ? p.x - w / 2 : p.x, y: p.y))
    }

    static func symbol(_ name: String, at r: NSRect, color: NSColor = .white, weight: NSFont.Weight = .regular) {
        let cfg = NSImage.SymbolConfiguration(pointSize: r.height, weight: weight).applying(.init(paletteColors: [color]))
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(cfg)?.draw(in: r)
    }

    static func menuBar(width: CGFloat, height: CGFloat, bg: NSBitmapImageRep) {
        let r = NSRect(x: 0, y: height - 30, width: width, height: 30)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: r).addClip()
        blurred(bg, sigma: 30).draw(in: NSRect(origin: .zero, size: bg.size))
        NSColor.black.withAlphaComponent(0.28).setFill()
        r.fill()
        NSGraphicsContext.restoreGraphicsState()
        var x: CGFloat = 22
        for (i, item) in ["Finder", "File", "Edit", "View", "Go", "Window", "Help"].enumerated() {
            text(item, at: NSPoint(x: x, y: r.minY + 7), size: 13, weight: i == 0 ? .bold : .regular)
            x += NSAttributedString(string: item, attributes: [.font: NSFont.systemFont(ofSize: 13, weight: i == 0 ? .bold : .regular)]).size().width + 20
        }
        let clock = "Thu Dec 3  22:55"
        let cw = NSAttributedString(string: clock, attributes: [.font: NSFont.systemFont(ofSize: 13)]).size().width
        text(clock, at: NSPoint(x: width - 18 - cw, y: r.minY + 7), size: 13, weight: .regular)
        var ix = width - 18 - cw - 30
        for s in ["switch.2", "wifi", "battery.75percent"] {
            symbol(s, at: NSRect(x: ix, y: r.minY + 8, width: 18, height: 14))
            ix -= 30
        }
        // Polka's own icon (filled drop = shelves open), highlighted.
        let hl = NSBezierPath(roundedRect: NSRect(x: ix - 6, y: r.minY + 3, width: 32, height: 24), xRadius: 6, yRadius: 6)
        NSColor.white.withAlphaComponent(0.2).setFill()
        hl.fill()
        let icon = StatusIcon.make(filled: true)
        let tinted = NSImage(size: icon.size, flipped: false) { rr in
            icon.draw(in: rr); NSColor.white.set(); rr.fill(using: .sourceAtop); return true
        }
        tinted.draw(in: NSRect(x: ix, y: r.minY + 6, width: 20, height: 18))
    }

    // MARK: Hero

    static func renderHero(empty: NSImage, stack: NSImage, expanded: NSImage, dragged: URL) {
        let size = NSSize(width: 1440, height: 860)
        let bg = background(size)
        let rep = canvas(size) {
            bg.draw(in: NSRect(origin: .zero, size: size))
            menuBar(width: size.width, height: size.height, bg: bg)

            // 1. Shake while dragging → empty shelf appears under the cursor.
            let p1 = NSPoint(x: 170, y: 300)
            glassShelf(empty, at: p1, bg: bg)
            let fileRect = NSRect(x: p1.x + 112, y: p1.y + 150, width: 84, height: 84)
            if let img = NSImage(contentsOf: dragged) {
                NSGraphicsContext.saveGraphicsState()
                let t = NSAffineTransform()
                t.translateX(by: fileRect.midX, yBy: fileRect.midY); t.rotate(byDegrees: -10)
                t.translateX(by: -fileRect.midX, yBy: -fileRect.midY); t.concat()
                let sh = NSShadow(); sh.shadowColor = .black.withAlphaComponent(0.5); sh.shadowBlurRadius = 16
                sh.shadowOffset = NSSize(width: 0, height: -6); sh.set()
                let clip = NSBezierPath(roundedRect: fileRect, xRadius: 10, yRadius: 10)
                NSColor.white.setFill(); clip.fill()
                clip.addClip()
                img.draw(in: fileRect.insetBy(dx: 3, dy: 3))
                NSGraphicsContext.restoreGraphicsState()
            }
            // shake motion lines
            for (i, dx) in [-30.0, 118.0].enumerated() {
                for k in 0..<3 {
                    let arc = NSBezierPath()
                    let cx = fileRect.minX + CGFloat(dx) + (i == 0 ? -CGFloat(k) * 9 : CGFloat(k) * 9)
                    arc.move(to: NSPoint(x: cx, y: fileRect.midY + 18 - CGFloat(k) * 2))
                    arc.curve(to: NSPoint(x: cx, y: fileRect.midY - 18 + CGFloat(k) * 2),
                              controlPoint1: NSPoint(x: cx + (i == 0 ? -10 : 10), y: fileRect.midY + 6),
                              controlPoint2: NSPoint(x: cx + (i == 0 ? -10 : 10), y: fileRect.midY - 6))
                    arc.lineWidth = 3
                    arc.lineCapStyle = .round
                    NSColor.white.withAlphaComponent(0.75 - CGFloat(k) * 0.2).setStroke()
                    arc.stroke()
                }
            }
            symbol("cursorarrow", at: NSRect(x: fileRect.midX - 4, y: fileRect.midY - 30, width: 26, height: 30), color: .white, weight: .bold)

            // 2. Stack: drag everything out in one go.
            let p2 = NSPoint(x: 560, y: 340)
            glassShelf(stack, at: p2, bg: bg)
            // 3. Click → items + actions.
            let p3 = NSPoint(x: 960, y: 260)
            glassShelf(expanded, at: p3, bg: bg)

            let cap: CGFloat = 15
            text("Shake while dragging", at: NSPoint(x: p1.x + 92, y: p1.y - 44), size: cap, weight: .semibold, centered: true)
            text("a shelf appears", at: NSPoint(x: p1.x + 92, y: p1.y - 64), size: 13, color: .white.withAlphaComponent(0.65), centered: true)
            text("Drop, then drag the stack", at: NSPoint(x: p2.x + 92, y: p2.y - 44), size: cap, weight: .semibold, centered: true)
            text("wherever you need it", at: NSPoint(x: p2.x + 92, y: p2.y - 64), size: 13, color: .white.withAlphaComponent(0.65), centered: true)
            text("Click for files & actions", at: NSPoint(x: p3.x + 150, y: p3.y - 44), size: cap, weight: .semibold, centered: true)
            text("AirDrop · ZIP · PDF · OCR · convert", at: NSPoint(x: p3.x + 150, y: p3.y - 64), size: 13,
                 color: .white.withAlphaComponent(0.65), centered: true)
        }
        save(rep, "hero.png")
    }

    // MARK: Glass

    static func renderGlass(shots: [NSImage]) {
        let size = NSSize(width: 1440, height: 520)
        let bg = background(size, variant: 1)
        let rep = canvas(size) {
            bg.draw(in: NSRect(origin: .zero, size: size))
            let labels = [("Transparent", 0.0), ("Balanced", 0.45), ("Matte", 1.0)]
            for (i, (label, m)) in labels.enumerated() {
                let x = 300 + CGFloat(i) * 330 - 92
                glassShelf(shots[i], at: NSPoint(x: x, y: 170), bg: bg, matte: m)
                text(label, at: NSPoint(x: x + 92, y: 118), size: 16, weight: .semibold, centered: true)
            }
            // slider illustration
            let track = NSRect(x: 300, y: 70, width: 660, height: 6)
            NSColor.white.withAlphaComponent(0.25).setFill()
            NSBezierPath(roundedRect: track, xRadius: 3, yRadius: 3).fill()
            NSGradient(colors: [c(0x8FE3FF), c(0xB58CFF)])!
                .draw(in: NSBezierPath(roundedRect: NSRect(x: 300, y: 70, width: 300, height: 6), xRadius: 3, yRadius: 3), angle: 0)
            NSColor.white.setFill()
            NSBezierPath(ovalIn: NSRect(x: 588, y: 62, width: 22, height: 22)).fill()
            symbol("drop", at: NSRect(x: 262, y: 62, width: 20, height: 22))
            symbol("square.fill", at: NSRect(x: 980, y: 63, width: 20, height: 20))
            text("Liquid Glass — from crystal clear to fully matte, live", at: NSPoint(x: 1050, y: 66), size: 14,
                 color: .white.withAlphaComponent(0.8))
        }
        save(rep, "glass.png")
    }

    // MARK: Settings

    static func renderSettings(_ ui: NSImage) {
        let size = NSSize(width: 1000, height: 780)
        let bg = background(size, variant: 1)
        let rep = canvas(size) {
            bg.draw(in: NSRect(origin: .zero, size: size))
            let win = NSRect(x: (size.width - ui.size.width) / 2, y: 50, width: ui.size.width, height: ui.size.height + 28)
            let path = NSBezierPath(roundedRect: win, xRadius: 14, yRadius: 14)
            NSGraphicsContext.saveGraphicsState()
            let sh = NSShadow(); sh.shadowColor = .black.withAlphaComponent(0.55); sh.shadowBlurRadius = 50
            sh.shadowOffset = NSSize(width: 0, height: -20); sh.set()
            c(0x1E1E22).setFill(); path.fill()
            NSGraphicsContext.restoreGraphicsState()
            NSGraphicsContext.saveGraphicsState()
            path.addClip()
            c(0x1E1E22).setFill(); win.fill()
            ui.draw(in: NSRect(x: win.minX, y: win.minY, width: ui.size.width, height: ui.size.height))
            NSGraphicsContext.restoreGraphicsState()
            for (i, col) in [c(0xFF5F57), c(0xFEBC2E), c(0x28C840)].enumerated() {
                col.setFill()
                NSBezierPath(ovalIn: NSRect(x: win.minX + 14 + CGFloat(i) * 20, y: win.maxY - 20, width: 12, height: 12)).fill()
            }
            text("Polka Settings", at: NSPoint(x: win.midX, y: win.maxY - 21), size: 13, weight: .semibold,
                 color: .white.withAlphaComponent(0.85), centered: true)
            let rim = NSBezierPath(roundedRect: win.insetBy(dx: 0.5, dy: 0.5), xRadius: 14, yRadius: 14)
            NSColor.white.withAlphaComponent(0.15).setStroke(); rim.stroke()
        }
        save(rep, "settings.png")
    }

    // MARK: Sample files

    static func makeSampleFiles() -> [URL] {
        try? FileManager.default.removeItem(at: samples)
        try? FileManager.default.createDirectory(at: samples, withIntermediateDirectories: true)
        let photos: [(String, [UInt32], UInt32)] = [
            ("Sunset over the bay.jpg", [0xFF7E5F, 0xFEB47B, 0x6A3093], 0xFFE29A),
            ("Mountains.jpg", [0x89F7FE, 0x66A6FF, 0x2B3A67], 0xFFFFFF),
            ("Moodboard.png", [0xF093FB, 0xF5576C, 0x4A1942], 0xFFD1E8),
            ("Northern lights.jpg", [0x0F2027, 0x2C5364, 0x00F5A0], 0xD4FFF0),
            ("Desert.jpg", [0xF7971E, 0xFFD200, 0x8E2E00], 0xFFF4C2),
        ]
        var urls: [URL] = []
        for (i, (name, grad, sun)) in photos.enumerated() {
            let rep = canvas(NSSize(width: 600, height: 400)) {
                let r = NSRect(x: 0, y: 0, width: 600, height: 400)
                NSGradient(colors: grad.map { c($0) })!.draw(in: r, angle: -90)
                c(sun, 0.9).setFill()
                NSBezierPath(ovalIn: NSRect(x: 380 - CGFloat(i) * 40, y: 220, width: 110, height: 110)).fill()
                for (k, shade) in [0.35, 0.55, 0.8].enumerated() {
                    let m = NSBezierPath()
                    let base = CGFloat(140 - k * 45)
                    m.move(to: NSPoint(x: 0, y: 0))
                    m.line(to: NSPoint(x: 0, y: base))
                    for j in 0...6 {
                        m.line(to: NSPoint(x: CGFloat(j) * 100 + 50, y: base + CGFloat((j + k + i) % 3) * 45 + 20))
                    }
                    m.line(to: NSPoint(x: 600, y: base))
                    m.line(to: NSPoint(x: 600, y: 0))
                    m.close()
                    NSColor.black.withAlphaComponent(shade).setFill()
                    m.fill()
                }
            }
            let url = samples.appendingPathComponent(name)
            let type: NSBitmapImageRep.FileType = name.hasSuffix(".png") ? .png : .jpeg
            try? rep.representation(using: type, properties: [.compressionFactor: 0.9])?.write(to: url)
            urls.append(url)
        }
        // A PDF brief
        let pdf = samples.appendingPathComponent("Project brief.pdf")
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        if let ctx = CGContext(pdf as CFURL, mediaBox: &box, nil) {
            ctx.beginPDFPage(nil)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            c(0x7B3FF2).setFill(); NSRect(x: 0, y: 692, width: 612, height: 100).fill()
            text("Project Brief", at: NSPoint(x: 48, y: 728), size: 34, weight: .bold)
            for k in 0..<14 {
                NSColor(white: 0.82, alpha: 1).setFill()
                NSBezierPath(roundedRect: NSRect(x: 48, y: 620 - CGFloat(k) * 34, width: CGFloat(380 + (k * 53) % 140), height: 12),
                             xRadius: 6, yRadius: 6).fill()
            }
            NSGraphicsContext.restoreGraphicsState()
            ctx.endPDFPage()
            ctx.closePDF()
        }
        let notes = samples.appendingPathComponent("Notes.txt")
        try? "Shopping list\n— oat milk\n— coffee beans\n— new notebook\n\nCall Max at 6 pm".write(to: notes, atomically: true, encoding: .utf8)
        return [urls[0], urls[1], pdf, urls[2], urls[3], notes]
    }
}
#endif
