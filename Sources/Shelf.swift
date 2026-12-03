import AppKit
import SwiftUI
import Combine

struct ShelfItem: Identifiable, Codable, Hashable {
    var id = UUID()
    var path: String
    var addedAt = Date()
    /// Bookmark follows the file if it's moved/renamed (e.g. dragged out of the shelf into a folder).
    var bookmark: Data?

    init(path: String) {
        self.path = path
        bookmark = ShelfItem.makeBookmark(path)
    }

    static func makeBookmark(_ path: String) -> Data? {
        try? URL(fileURLWithPath: path).bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    /// Where the file lives now, if it was moved (nil if it's gone or in the Trash).
    func resolvedMovedPath() -> String? {
        guard let bookmark else { return nil }
        var stale = false
        guard let u = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting],
                               relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        let p = u.standardizedFileURL.path
        guard FileManager.default.fileExists(atPath: p), !p.contains("/.Trash/"), !p.contains("/.Trashes/") else { return nil }
        return p
    }

    /// File lives on a drive/share that's currently not mounted — keep it, it may come back.
    var isOnUnmountedVolume: Bool {
        let parts = path.split(separator: "/")
        guard parts.count >= 2, parts[0] == "Volumes" else { return false }
        return !FileManager.default.fileExists(atPath: "/Volumes/\(parts[1])")
    }

    /// The item at its current location: as-is, followed to where it was moved, or nil if it's gone.
    func relocated() -> ShelfItem? {
        if exists || isOnUnmountedVolume { return self }
        guard let p = resolvedMovedPath() else { return nil }
        var moved = self
        moved.path = p
        return moved
    }

    var url: URL { URL(fileURLWithPath: path) }
    var name: String { FileManager.default.displayName(atPath: path) }
    var exists: Bool { FileManager.default.fileExists(atPath: path) }
}

struct ShelfRecord: Codable, Identifiable {
    var id: UUID
    var name: String
    var items: [ShelfItem]
    var pinned: Bool
    var colorIndex: Int
    var compact: Bool
    var frame: [Double]?
    var createdAt: Date
    var closedAt: Date?
}

let shelfColors: [Color] = [.blue, .purple, .pink, .orange, .green, .teal, .indigo, .gray]

final class Shelf: ObservableObject, Identifiable {
    let id: UUID
    let createdAt: Date

    @Published var name: String { didSet { changed() } }
    @Published var items: [ShelfItem] = [] {
        didSet {
            changed()
            recomputeSize()
            let ids = Set(items.map(\.id))
            if !selection.isSubset(of: ids) { selection.formIntersection(ids) }
            if items.isEmpty && !compact { compact = true }
        }
    }
    @Published var selection: Set<UUID> = []
    @Published var pinned: Bool { didSet { changed() } }
    @Published var colorIndex: Int { didSet { changed() } }
    @Published var compact: Bool { didSet { changed() } }
    @Published var isDropTarget = false
    @Published var toast: String?
    @Published var busy: String?
    @Published var totalSize: Int64 = 0

    var frame: NSRect? { didSet { changed() } }
    /// Opened by a shake; disappears if the drag ends without dropping anything into it.
    var transient = false
    weak var controller: ShelfWindowController?
    private var toastToken = UUID()
    private var sizeToken = 0

    init(record r: ShelfRecord) {
        id = r.id
        createdAt = r.createdAt
        name = r.name
        pinned = r.pinned
        colorIndex = r.colorIndex
        compact = r.compact
        if let f = r.frame, f.count == 4 { frame = NSRect(x: f[0], y: f[1], width: f[2], height: f[3]) }
        items = r.items.map { var i = $0; if i.bookmark == nil { i.bookmark = ShelfItem.makeBookmark(i.path) }; return i }
        recomputeSize()
    }

    var record: ShelfRecord {
        ShelfRecord(id: id, name: name, items: items, pinned: pinned, colorIndex: colorIndex, compact: compact,
                    frame: frame.map { [$0.minX, $0.minY, $0.width, $0.height] }, createdAt: createdAt, closedAt: nil)
    }

    var color: Color { shelfColors[colorIndex % shelfColors.count] }
    var selectedItems: [ShelfItem] { items.filter { selection.contains($0.id) } }
    /// Items an action applies to: the selection, or everything when nothing is selected.
    var targetItems: [ShelfItem] { selection.isEmpty ? items : selectedItems }

    var summary: String {
        "\(countLabel(items.count)) · \(sizeString(totalSize))"
    }

    func add(_ urls: [URL]) {
        var seen = Set(items.map(\.path))
        var new: [ShelfItem] = []
        for u in urls {
            let p = u.standardizedFileURL.path
            if seen.insert(p).inserted { new.append(ShelfItem(path: p)) }
        }
        guard !new.isEmpty else { return }
        transient = false
        items.append(contentsOf: new)
    }

    func remove(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        items.removeAll { ids.contains($0.id) }
    }

    func replacePath(of id: UUID, with url: URL) {
        if let i = items.firstIndex(where: { $0.id == id }) { items[i].path = url.standardizedFileURL.path }
    }

    /// Follows moved files to their new location; drops only files that are really gone (deleted / trashed).
    func pruneMissing() {
        guard items.contains(where: { !$0.exists && !$0.isOnUnmountedVolume }) else { return }
        var updated = items
        for i in updated.indices where !updated[i].exists && !updated[i].isOnUnmountedVolume {
            if let p = updated[i].resolvedMovedPath(), !updated.contains(where: { $0.path == p }) {
                updated[i].path = p
            } else {
                updated[i].path = ""
            }
        }
        updated.removeAll { $0.path.isEmpty }
        items = updated
    }

    func showToast(_ text: String) {
        let token = UUID()
        toastToken = token
        toast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            if self?.toastToken == token { self?.toast = nil }
        }
    }

    /// Called by the drag source when a drag out of this shelf finishes.
    /// Dropped somewhere successfully → those items leave the shelf; an empty shelf vanishes right away.
    func dragEnded(ids: Set<UUID>, operation: NSDragOperation) {
        guard !operation.isEmpty else { return } // cancelled / dropped back
        let remaining = Prefs.removeAfterDragOut ? items.filter { !ids.contains($0.id) } : items
        if remaining.isEmpty && !pinned && Prefs.closeWhenEmpty {
            ShelfManager.shared.close(self) // keeps the items in "Recent Shelves" just in case
            return
        }
        if Prefs.removeAfterDragOut { remove(ids) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.pruneMissing() }
    }

    private func recomputeSize() {
        let paths = items.map(\.path)
        sizeToken += 1
        let token = sizeToken
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let total = paths.reduce(Int64(0)) { $0 + Shelf.size(atPath: $1) }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.sizeToken == token else { return } // a newer calculation is running
                self.totalSize = total
            }
        }
    }

    static func size(atPath path: String) -> Int64 {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: path, isDirectory: &isDir) else { return 0 }
        if !isDir.boolValue {
            return (try? fm.attributesOfItem(atPath: path)[.size] as? Int64) ?? 0
        }
        var total: Int64 = 0
        var count = 0
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .isRegularFileKey]
        if let e = fm.enumerator(at: URL(fileURLWithPath: path), includingPropertiesForKeys: keys) {
            for case let u as URL in e {
                count += 1
                if count > 50_000 { break }
                if let v = try? u.resourceValues(forKeys: Set(keys)), v.isRegularFile == true {
                    total += Int64(v.totalFileAllocatedSize ?? 0)
                }
            }
        }
        return total
    }

    private func changed() { ShelfManager.shared.scheduleSave() }
}

// MARK: - Storage

enum Storage {
    static let support: URL = {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Polka", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    static var drops: URL {
        let u = support.appendingPathComponent("Drops", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    static var storeURL: URL { support.appendingPathComponent("shelves.json") }

    /// Every generated file lives in its own folder so it can keep a clean name.
    static func newDropDir() -> URL {
        let u = drops.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    static func uniqueURL(in dir: URL, name: String) -> URL {
        let fm = FileManager.default
        var candidate = dir.appendingPathComponent(name)
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var i = 2
        while fm.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent(ext.isEmpty ? "\(base) \(i)" : "\(base) \(i).\(ext)")
            i += 1
        }
        return candidate
    }

    static func sanitize(_ s: String, fallback: String) -> String {
        var t = s.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        t = t.components(separatedBy: .newlines).first ?? ""
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count > 40 { t = String(t.prefix(40)) + "…" }
        return t.isEmpty ? fallback : t
    }
}

// MARK: - Manager

final class ShelfManager {
    static let shared = ShelfManager()

    private(set) var controllers: [ShelfWindowController] = []
    private(set) var history: [ShelfRecord] = []
    /// Fires when shelves open/close (menu bar icon shows a filled drop while any shelf is open).
    var onShelvesChanged: (() -> Void)?
    private var saveWork: DispatchWorkItem?
    private var pruneTimer: Timer?
    private var cascade = 0

    var shelves: [Shelf] { controllers.map(\.shelf) }

    private init() {
        pruneTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            self?.shelves.forEach { $0.pruneMissing() }
        }
    }

    @discardableResult
    func newShelf(near point: NSPoint?, urls: [URL] = [], record: ShelfRecord? = nil) -> Shelf {
        let rec = record ?? ShelfRecord(id: UUID(), name: nextName(), items: [], pinned: false,
                                        colorIndex: nextColor(), compact: true, frame: nil,
                                        createdAt: Date(), closedAt: nil)
        let shelf = Shelf(record: rec)
        shelf.add(urls)
        let c = ShelfWindowController(shelf: shelf)
        controllers.append(c)
        c.show(near: point, cascadeIndex: cascade)
        onShelvesChanged?()
        cascade = (cascade + 1) % 8
        scheduleSave()
        return shelf
    }

    /// Shake gesture: reuse a still-empty shake shelf instead of stacking duplicates.
    func shakeShelf(at point: NSPoint) {
        dragGeneration += 1
        if let s = shelves.first(where: { $0.transient && $0.items.isEmpty }) {
            s.controller?.recenter(at: point)
            return
        }
        newShelf(near: point).transient = true
    }
    private var dragGeneration = 0

    /// The drag that opened a shelf is over: if nothing was dropped into it, it goes away.
    func dragFinished() {
        dragGeneration += 1
        let gen = dragGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [self] in
            // A new drag started meanwhile (mouse down again) — that drag owns the shelf now.
            guard gen == dragGeneration, NSEvent.pressedMouseButtons & 1 == 0 else { return }
            for s in shelves where s.transient && s.items.isEmpty { close(s, keepInHistory: false) }
        }
    }

    func newShelf(from pb: NSPasteboard, near: NSPoint?) {
        let shelf = newShelf(near: near)
        Ingest.read(pb) { [weak shelf] urls in shelf?.add(urls) }
    }

    func close(_ shelf: Shelf, keepInHistory: Bool = true) {
        guard let i = controllers.firstIndex(where: { $0.shelf === shelf }) else { return }
        let c = controllers.remove(at: i)
        if keepInHistory && !shelf.items.isEmpty {
            var r = shelf.record
            r.closedAt = Date()
            history.removeAll { $0.id == r.id }
            history.insert(r, at: 0)
            if history.count > 30 { history.removeLast(history.count - 30) }
        }
        if QLPreviewPanelHelper.isShowing(for: c.panel) { QLPreviewPanelHelper.close() }
        c.dismiss()
        onShelvesChanged?()
        scheduleSave()
    }

    func reopen(_ r: ShelfRecord) {
        history.removeAll { $0.id == r.id }
        var rec = r
        rec.items = rec.items.compactMap { $0.relocated() }
        rec.closedAt = nil
        newShelf(near: nil, record: rec)
    }

    func clearHistory() {
        history.removeAll()
        save()
        cleanupDrops()
    }

    func toggleAll() {
        let anyVisible = controllers.contains { $0.panel.isVisible }
        for c in controllers {
            if anyVisible { c.panel.orderOut(nil) } else { c.panel.orderFrontRegardless() }
        }
    }

    func mergeAll() {
        guard controllers.count > 1 else { return }
        let urls = shelves.flatMap(\.items).map(\.url)
        for s in shelves { close(s, keepInHistory: false) }
        let merged = newShelf(near: nil, urls: urls)
        merged.name = T("All together", "Всё вместе")
    }

    func closeAll() { for s in shelves { close(s) } }

    // MARK: Persistence

    private struct Store: Codable {
        var open: [ShelfRecord]
        var history: [ShelfRecord]
    }

    func scheduleSave() {
        saveWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.save() }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: w)
    }

    /// Set by the mockup renderer so it never touches the user's saved shelves.
    static var readOnly = false

    func save() {
        guard !Self.readOnly else { return }
        let store = Store(open: shelves.map(\.record), history: history)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(store) { try? data.write(to: Storage.storeURL, options: .atomic) }
    }

    func restore() {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: Storage.storeURL), let store = try? dec.decode(Store.self, from: data) {
            history = store.history
            for var r in store.open {
                r.items = r.items.compactMap { $0.relocated() }
                if !Prefs.restoreShelves {
                    if !r.items.isEmpty { r.closedAt = Date(); history.insert(r, at: 0) }
                    continue
                }
                if !r.items.isEmpty || r.pinned { newShelf(near: nil, record: r) }
            }
        }
        cleanupDrops()
    }

    /// Delete generated files (texts, converted images, zips…) no shelf refers to anymore.
    func cleanupDrops() {
        let referenced = (shelves.map(\.record) + history).flatMap(\.items).map(\.path)
        let fm = FileManager.default
        guard let dirs = try? fm.contentsOfDirectory(at: Storage.drops, includingPropertiesForKeys: [.creationDateKey])
        else { return }
        for dir in dirs {
            // Leave fresh folders alone: a zip / conversion / promised file may still be in progress.
            let created = (try? dir.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            if Date().timeIntervalSince(created) < 600 { continue }
            let prefix = dir.standardizedFileURL.path + "/"
            if !referenced.contains(where: { $0.hasPrefix(prefix) }) { try? fm.removeItem(at: dir) }
        }
    }

    private func nextName() -> String {
        let used = Set(shelves.map(\.name))
        var n = 1
        while used.contains(T("Shelf \(n)", "Полка \(n)")) { n += 1 }
        return T("Shelf \(n)", "Полка \(n)")
    }

    private func nextColor() -> Int {
        let used = shelves.map(\.colorIndex)
        return (0..<shelfColors.count).first { !used.contains($0) } ?? controllers.count % shelfColors.count
    }
}
