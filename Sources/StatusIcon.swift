import AppKit

/// Menu bar icon: a drop falling into a tray (matches the app icon). Template image → adapts to light/dark menu bar.
enum StatusIcon {
    static func make(filled: Bool = false) -> NSImage {
        let img = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()

            // Tray: open-top box with a slot on the front.
            let tray = NSBezierPath()
            tray.lineWidth = 1.6
            tray.lineCapStyle = .round
            tray.lineJoinStyle = .round
            tray.move(to: NSPoint(x: 2.8, y: 9.2))
            tray.line(to: NSPoint(x: 2.8, y: 4.4))
            tray.curve(to: NSPoint(x: 5.0, y: 2.2), controlPoint1: NSPoint(x: 2.8, y: 3.0), controlPoint2: NSPoint(x: 3.6, y: 2.2))
            tray.line(to: NSPoint(x: 15.0, y: 2.2))
            tray.curve(to: NSPoint(x: 17.2, y: 4.4), controlPoint1: NSPoint(x: 16.4, y: 2.2), controlPoint2: NSPoint(x: 17.2, y: 3.0))
            tray.line(to: NSPoint(x: 17.2, y: 9.2))
            tray.stroke()

            let slot = NSBezierPath()
            slot.lineWidth = 1.6
            slot.lineCapStyle = .round
            slot.lineJoinStyle = .round
            slot.move(to: NSPoint(x: 2.8, y: 6.8))
            slot.line(to: NSPoint(x: 6.6, y: 6.8))
            slot.line(to: NSPoint(x: 7.6, y: 5.2))
            slot.line(to: NSPoint(x: 12.4, y: 5.2))
            slot.line(to: NSPoint(x: 13.4, y: 6.8))
            slot.line(to: NSPoint(x: 17.2, y: 6.8))
            slot.stroke()

            // Drop.
            let cx: CGFloat = 10, cy: CGFloat = 11.2, r: CGFloat = 2.7
            let tip = NSPoint(x: cx, y: cy + r * 2.25)
            let drop = NSBezierPath()
            drop.move(to: tip)
            drop.curve(to: NSPoint(x: cx - r, y: cy), controlPoint1: NSPoint(x: cx - r * 0.3, y: cy + r * 1.5),
                       controlPoint2: NSPoint(x: cx - r, y: cy + r * 0.8))
            drop.appendArc(withCenter: NSPoint(x: cx, y: cy), radius: r, startAngle: 180, endAngle: 360, clockwise: false)
            drop.curve(to: tip, controlPoint1: NSPoint(x: cx + r, y: cy + r * 0.8),
                       controlPoint2: NSPoint(x: cx + r * 0.3, y: cy + r * 1.5))
            drop.close()
            if filled {
                drop.fill()
            } else {
                drop.lineWidth = 1.4
                drop.stroke()
            }
            return true
        }
        img.isTemplate = true
        return img
    }
}
