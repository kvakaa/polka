import AppKit

/// Watches the mouse while any app is dragging something and fires when the user
/// shakes the cursor (or holds it at a screen edge). Uses polling of the global
/// mouse state + drag pasteboard, so no Accessibility / Input Monitoring permission is needed.
final class DragWatcher {
    var onTrigger: ((NSPoint) -> Void)?
    /// Mouse released after a drag that opened a shelf.
    var onDragFinished: (() -> Void)?

    private var timer: Timer?
    private var wasDown = false
    private var startChangeCount = 0
    private var fired = false
    private var samples: [(t: TimeInterval, x: CGFloat)] = []
    private var edgeSince: TimeInterval?

    func start() {
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let down = NSEvent.pressedMouseButtons & 1 != 0
        let now = ProcessInfo.processInfo.systemUptime
        let dragPB = NSPasteboard(name: .drag)

        if !down && wasDown && fired {
            fired = false
            onDragFinished?()
        }
        if down && !wasDown {
            startChangeCount = dragPB.changeCount
            fired = false
            samples.removeAll()
            edgeSince = nil
        }
        wasDown = down
        guard down, !fired else { return }

        let p = NSEvent.mouseLocation
        samples.append((now, p.x))
        samples.removeAll { now - $0.t > 0.7 }

        // A drag session is in progress if the drag pasteboard was rewritten after mouse-down.
        guard dragPB.changeCount != startChangeCount else { return }

        let d = UserDefaults.standard
        if d.bool(forKey: "shakeEnabled"), isShake(sensitivity: d.integer(forKey: "shakeSensitivity")) {
            fire(at: p)
            return
        }
        if d.bool(forKey: "edgeTrigger") {
            if let screen = NSScreen.screens.first(where: { NSMouseInRect(p, $0.frame, false) }) {
                let f = screen.frame
                let atEdge = p.x <= f.minX + 2 || p.x >= f.maxX - 3
                if atEdge {
                    if let since = edgeSince {
                        if now - since > 0.35 {
                            let inward: CGFloat = p.x < f.midX ? 170 : -170
                            fire(at: NSPoint(x: p.x + inward, y: p.y))
                        }
                    } else {
                        edgeSince = now
                    }
                } else {
                    edgeSince = nil
                }
            }
        }
    }

    private func fire(at p: NSPoint) {
        fired = true
        onTrigger?(p)
    }

    /// Counts horizontal direction reversals within the sample window.
    private func isShake(sensitivity: Int) -> Bool {
        let s = max(0, min(2, sensitivity))
        let minDist: CGFloat = [70, 42, 26][s]
        let needed = [4, 3, 2][s]
        guard samples.count > 4 else { return false }

        var dir: CGFloat = 0
        var extreme = samples[0].x
        var reversals = 0
        for sample in samples.dropFirst() {
            let x = sample.x
            if dir == 0 {
                if abs(x - extreme) > minDist { dir = x > extreme ? 1 : -1; extreme = x }
                continue
            }
            if (x - extreme) * dir > 0 {
                extreme = x
            } else if abs(x - extreme) > minDist {
                reversals += 1
                dir = -dir
                extreme = x
                if reversals >= needed { return true }
            }
        }
        return false
    }
}
