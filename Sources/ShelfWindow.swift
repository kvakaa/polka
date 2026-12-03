import AppKit
import SwiftUI
import Quartz
import Combine

// MARK: - Panel

final class ShelfPanel: NSPanel, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    weak var shelf: Shelf?
    private var previewURLs: [URL] = []

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    func toggleQuickLook() {
        guard let shelf, let ql = QLPreviewPanel.shared() else { return }
        if ql.isVisible {
            ql.orderOut(nil)
            return
        }
        previewURLs = shelf.targetItems.map(\.url)
        guard !previewURLs.isEmpty else { return }
        NSApp.activate()
        makeKey()
        ql.makeKeyAndOrderFront(nil)
        ql.reloadData()
    }

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        if previewURLs.isEmpty { previewURLs = shelf?.targetItems.map(\.url) ?? [] }
        panel.dataSource = self
        panel.delegate = self
        QLPreviewPanelHelper.owner = self
    }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = nil
        panel.delegate = nil
        previewURLs = []
        QLPreviewPanelHelper.owner = nil
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { previewURLs.count }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        previewURLs[index] as NSURL
    }
}

enum QLPreviewPanelHelper {
    static weak var owner: ShelfPanel?
    static func isShowing(for panel: ShelfPanel) -> Bool {
        owner === panel && (QLPreviewPanel.sharedPreviewPanelExists() && QLPreviewPanel.shared().isVisible)
    }
    static func close() { QLPreviewPanel.shared()?.orderOut(nil) }
}

// MARK: - Window controller

final class ShelfWindowController: NSObject, NSWindowDelegate {
    let shelf: Shelf
    let panel: ShelfPanel
    private var cancellables = Set<AnyCancellable>()

    static let normalSize = NSSize(width: 300, height: 360)
    static let compactSize = NSSize(width: 184, height: 196)

    init(shelf: Shelf) {
        self.shelf = shelf
        let size = shelf.compact ? Self.compactSize : Self.normalSize
        panel = ShelfPanel(contentRect: NSRect(origin: .zero, size: size),
                           styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        super.init()

        panel.shelf = shelf
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.animationBehavior = .utilityWindow
        panel.delegate = self
        panel.contentView = DropHostView(shelf: shelf)
        shelf.controller = self

        shelf.$compact.dropFirst().removeDuplicates().sink { [weak self] c in
            DispatchQueue.main.async { self?.applyCompact(c) }
        }.store(in: &cancellables)
    }

    func show(near point: NSPoint?, cascadeIndex: Int) {
        let size0 = shelf.compact ? Self.compactSize : Self.normalSize
        if let f = shelf.frame, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(f) }) {
            panel.setFrame(NSRect(x: f.minX, y: f.maxY - size0.height, width: size0.width, height: size0.height),
                           display: false)
        } else {
            let size = panel.frame.size
            let screen: NSScreen? = point.flatMap { p in NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) } }
                ?? NSScreen.main
            let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            var origin: NSPoint
            if let p = point {
                origin = NSPoint(x: p.x - size.width / 2, y: p.y - size.height / 2)
            } else {
                let off = CGFloat(cascadeIndex) * 26
                origin = NSPoint(x: vf.maxX - size.width - 24 - off, y: vf.maxY - size.height - 24 - off)
            }
            origin.x = min(max(origin.x, vf.minX + 8), vf.maxX - size.width - 8)
            origin.y = min(max(origin.y, vf.minY + 8), vf.maxY - size.height - 8)
            panel.setFrameOrigin(origin)
        }
        shelf.frame = panel.frame
        panel.orderFrontRegardless()
        (panel.contentView as? DropHostView)?.playAppear()
    }

    func recenter(at p: NSPoint) {
        let size = panel.frame.size
        var o = NSPoint(x: p.x - size.width / 2, y: p.y - size.height / 2)
        if let vf = (NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) } ?? NSScreen.main)?.visibleFrame {
            o.x = min(max(o.x, vf.minX + 8), vf.maxX - size.width - 8)
            o.y = min(max(o.y, vf.minY + 8), vf.maxY - size.height - 8)
        }
        panel.setFrameOrigin(o)
        panel.orderFrontRegardless()
        (panel.contentView as? DropHostView)?.playAppear()
    }

    /// Shrinks back into a droplet, then closes.
    func dismiss() {
        guard let host = panel.contentView as? DropHostView, panel.isVisible else {
            panel.orderOut(nil); panel.close(); return
        }
        host.playDisappear { [panel] in
            panel.orderOut(nil)
            panel.close()
        }
    }

    private func applyCompact(_ compact: Bool) {
        let old = panel.frame
        let size = compact ? Self.compactSize : Self.normalSize
        var frame = NSRect(x: old.midX - size.width / 2, y: old.maxY - size.height, width: size.width, height: size.height)
        if let vf = (panel.screen ?? NSScreen.main)?.visibleFrame {
            frame.origin.x = min(max(frame.minX, vf.minX + 4), vf.maxX - size.width - 4)
            frame.origin.y = min(max(frame.minY, vf.minY + 4), vf.maxY - size.height - 4)
        }
        panel.setFrame(frame, display: true, animate: true)
        panel.invalidateShadow()
    }

    func windowDidMove(_ notification: Notification) { shelf.frame = panel.frame }
    func windowDidResize(_ notification: Notification) { shelf.frame = panel.frame }
    func windowShouldZoom(_ window: NSWindow, toFrame newFrame: NSRect) -> Bool { false }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        ShelfManager.shared.close(shelf)
        return false
    }
}

// MARK: - Root view: background + SwiftUI + drop target

final class DropHostView: NSView {
    let shelf: Shelf

    init(shelf: Shelf) {
        self.shelf = shelf
        super.init(frame: .zero)

        wantsLayer = true
        layer?.cornerRadius = Self.radius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true

        if #available(macOS 26.0, *) {
            let g = NSGlassEffectView()
            g.cornerRadius = Self.radius
            glass = g
        } else {
            glass = NSView()
        }
        frost.material = .hudWindow
        frost.blendingMode = .behindWindow
        frost.state = .active
        tint.wantsLayer = true
        let host = NSHostingView(rootView: ShelfView(shelf: shelf))
        for v in [glass, frost, tint, host] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
            NSLayoutConstraint.activate([
                v.leadingAnchor.constraint(equalTo: leadingAnchor),
                v.trailingAnchor.constraint(equalTo: trailingAnchor),
                v.topAnchor.constraint(equalTo: topAnchor),
                v.bottomAnchor.constraint(equalTo: bottomAnchor),
            ])
        }
        registerForDraggedTypes(Ingest.types)
        applyGlass()
        NotificationCenter.default.addObserver(self, selector: #selector(prefsChanged),
                                               name: UserDefaults.didChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    static let radius: CGFloat = 22
    private var glass: NSView!
    private let frost = NSVisualEffectView()
    private let tint = NSView()
    private var lastMatte: Double = -1

    // MARK: Droplet animations

    /// Transform that scales around the view's center (AppKit layers are anchored at the corner).
    private func dropTransform(_ sx: CGFloat, _ sy: CGFloat, dy: CGFloat = 0) -> NSValue {
        let cx = bounds.midX, cy = bounds.midY
        var m = CATransform3DMakeTranslation(cx, cy + dy, 0)
        m = CATransform3DScale(m, sx, sy, 1)
        m = CATransform3DTranslate(m, -cx, -cy, 0)
        return NSValue(caTransform3D: m)
    }

    /// A droplet lands and splashes into the shelf: tiny circle → stretched drop → wobbly jelly settle.
    func playAppear() {
        guard let layer else { return }
        layoutSubtreeIfNeeded()
        displayIfNeeded()
        let round = min(bounds.width, bounds.height) / 2
        let duration = 0.7

        let shape = CAKeyframeAnimation(keyPath: "transform")
        shape.values = [
            dropTransform(0.06, 0.06, dy: 14),
            dropTransform(0.30, 0.42, dy: 8),   // falling drop, stretched vertically
            dropTransform(1.10, 0.90),          // splash: squashed wide
            dropTransform(0.95, 1.06),          // rebound
            dropTransform(1.025, 0.98),
            dropTransform(0.995, 1.005),
            dropTransform(1, 1),
        ]
        shape.keyTimes = [0, 0.16, 0.38, 0.56, 0.72, 0.86, 1]
        shape.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 6)
        shape.timingFunctions?[0] = CAMediaTimingFunction(name: .easeIn)

        let corners = CAKeyframeAnimation(keyPath: "cornerRadius")
        corners.values = [round, round, Self.radius * 1.8, Self.radius * 1.1, Self.radius]
        corners.keyTimes = [0, 0.16, 0.38, 0.6, 1]

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 1]
        fade.keyTimes = [0, 0.14, 1]

        let group = CAAnimationGroup()
        group.animations = [shape, corners, fade]
        group.duration = duration
        group.isRemovedOnCompletion = true

        window?.hasShadow = false
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            self?.window?.hasShadow = true
            self?.window?.invalidateShadow()
        }
        layer.add(group, forKey: "droplet")
        CATransaction.commit()
    }

    /// Reverse: the shelf gathers into a drop and vanishes.
    func playDisappear(completion: @escaping () -> Void) {
        guard let layer else { completion(); return }
        let round = min(bounds.width, bounds.height) / 2

        let shape = CAKeyframeAnimation(keyPath: "transform")
        shape.values = [dropTransform(1, 1), dropTransform(1.05, 0.95), dropTransform(0.42, 0.5), dropTransform(0.04, 0.04, dy: 10)]
        shape.keyTimes = [0, 0.25, 0.7, 1]
        shape.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn),
                                 CAMediaTimingFunction(name: .easeIn)]

        let corners = CAKeyframeAnimation(keyPath: "cornerRadius")
        corners.values = [Self.radius, Self.radius * 1.3, round, round]
        corners.keyTimes = [0, 0.25, 0.7, 1]

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0]
        fade.keyTimes = [0, 0.6, 1]

        let group = CAAnimationGroup()
        group.animations = [shape, corners, fade]
        group.duration = 0.36
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false

        window?.hasShadow = false
        CATransaction.begin()
        CATransaction.setCompletionBlock(completion)
        layer.add(group, forKey: "droplet")
        CATransaction.commit()
    }

    @objc private func prefsChanged() { DispatchQueue.main.async { self.applyGlass() } }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        lastMatte = -1
        applyGlass()
    }

    /// 0 = fully transparent liquid glass … 1 = fully matte (frosted + solid tint).
    private func applyGlass() {
        let m = UserDefaults.standard.double(forKey: "glassMatte")
        guard m != lastMatte else { return }
        lastMatte = m
        frost.alphaValue = CGFloat(min(1, m * 1.6))
        let solid = max(0, (m - 0.55) / 0.45) * 0.75
        effectiveAppearance.performAsCurrentDrawingAppearance {
            tint.layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(solid).cgColor
        }
        if #available(macOS 26.0, *), let g = glass as? NSGlassEffectView {
            g.style = m < 0.35 ? .clear : .regular
        }
        window?.invalidateShadow()
    }

    private func source(_ info: NSDraggingInfo) -> DragSourceNSView? { info.draggingSource as? DragSourceNSView }

    private func operation(for info: NSDraggingInfo) -> NSDragOperation {
        if let src = source(info) {
            return src.shelf === shelf ? [] : .move // items travel between shelves
        }
        return .copy
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let op = operation(for: sender)
        shelf.isDropTarget = !op.isEmpty
        return op
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { operation(for: sender) }

    override func draggingExited(_ sender: NSDraggingInfo?) { shelf.isDropTarget = false }
    override func draggingEnded(_ sender: NSDraggingInfo) { shelf.isDropTarget = false }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        shelf.isDropTarget = false
        shelf.transient = false // something was dropped in — keep it even if files arrive a bit later
        if let src = source(sender) {
            guard let from = src.shelf, from !== shelf else { return false }
            shelf.add(src.draggedItems.map(\.url))
            from.remove(Set(src.draggedItems.map(\.id)))
            return true
        }
        Ingest.read(sender.draggingPasteboard) { [weak shelf] urls in shelf?.add(urls) }
        return true
    }
}

// MARK: - Turning anything dropped/pasted into files

enum Ingest {
    static var types: [NSPasteboard.PasteboardType] {
        [.fileURL, .URL, .string, .png, .tiff, .pdf]
            + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }
    }

    private static let promiseQueue: OperationQueue = {
        let q = OperationQueue()
        q.qualityOfService = .userInitiated
        return q
    }()

    /// Reads the pasteboard and calls `completion` (on main) one or more times with file URLs.
    static func read(_ pb: NSPasteboard, completion: @escaping ([URL]) -> Void) {
        // 1. Real files (Finder, most apps)
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            completion(urls)
            return
        }
        // 2. File promises (Photos, Mail attachments, Safari images, Telegram…)
        if let receivers = pb.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver],
           !receivers.isEmpty {
            let dir = Storage.newDropDir()
            for r in receivers {
                r.receivePromisedFiles(atDestination: dir, options: [:], operationQueue: promiseQueue) { url, error in
                    guard error == nil else { return }
                    DispatchQueue.main.async { completion([url]) }
                }
            }
            return
        }
        // 3. Web links → .webloc
        if let urls = pb.readObjects(forClasses: [NSURL.self]) as? [URL] {
            let web = urls.filter { !$0.isFileURL }
            if !web.isEmpty {
                completion(web.compactMap(writeWebloc))
                return
            }
        }
        // 4. Raw image data → .png
        if let data = pb.data(forType: .png) ?? pb.data(forType: .tiff),
           let rep = NSBitmapImageRep(data: data),
           let png = rep.representation(using: .png, properties: [:]) {
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd HH.mm.ss"
            let url = Storage.newDropDir().appendingPathComponent(T("Image", "Изображение") + " \(f.string(from: Date())).png")
            if (try? png.write(to: url)) != nil { completion([url]) }
            return
        }
        if let pdf = pb.data(forType: .pdf) {
            let url = Storage.newDropDir().appendingPathComponent(T("Document", "Документ") + ".pdf")
            if (try? pdf.write(to: url)) != nil { completion([url]) }
            return
        }
        // 5. Text → .txt (or .webloc if it is just a link)
        if let s = pb.string(forType: .string), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.contains(where: \.isWhitespace), let u = URL(string: trimmed),
               let scheme = u.scheme?.lowercased(), ["http", "https"].contains(scheme), let w = writeWebloc(u) {
                completion([w])
                return
            }
            let name = Storage.sanitize(trimmed, fallback: T("Text", "Текст")) + ".txt"
            let url = Storage.newDropDir().appendingPathComponent(name)
            if (try? s.write(to: url, atomically: true, encoding: .utf8)) != nil { completion([url]) }
        }
    }

    static func writeWebloc(_ url: URL) -> URL? {
        let host = url.host?.replacingOccurrences(of: "www.", with: "") ?? T("Link", "Ссылка")
        var name = host
        let path = url.path.split(separator: "/").last.map(String.init) ?? ""
        if !path.isEmpty { name += " — " + path }
        let file = Storage.newDropDir().appendingPathComponent(Storage.sanitize(name, fallback: T("Link", "Ссылка")) + ".webloc")
        guard let data = try? PropertyListSerialization.data(fromPropertyList: ["URL": url.absoluteString],
                                                             format: .xml, options: 0),
              (try? data.write(to: file)) != nil else { return nil }
        return file
    }
}
