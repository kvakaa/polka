import AppKit
import SwiftUI
import QuickLookThumbnailing

// MARK: - Localization (English by default, Russian optional)

func T(_ en: String, _ ru: String) -> String {
    UserDefaults.standard.string(forKey: "language") == "ru" ? ru : en
}

func countLabel(_ n: Int) -> String {
    T(n == 1 ? "1 item" : "\(n) items", "\(n) \(plural(n, "объект", "объекта", "объектов"))")
}

// MARK: - Root

struct ShelfView: View {
    @ObservedObject var shelf: Shelf
    @AppStorage("language") private var lang = "en"
    @State private var hover = false

    var body: some View {
        ZStack {
            // Grab anywhere that isn't a file or a button to move the shelf around.
            WindowMover(shelf: shelf)

            Group {
                if shelf.items.isEmpty {
                    EmptyState().allowsHitTesting(false)
                } else if shelf.compact {
                    StackView(shelf: shelf)
                } else {
                    ExpandedView(shelf: shelf)
                }
            }

            // Floating controls, visible on hover only (stack / empty states).
            if hover && (shelf.compact || shelf.items.isEmpty) {
                VStack {
                    HStack {
                        RoundButton(symbol: "xmark", help: T("Close shelf", "Закрыть полку")) {
                            ShelfManager.shared.close(shelf)
                        }
                        Spacer()
                        if shelf.pinned {
                            Image(systemName: "pin.fill").font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                        RoundButton(symbol: "ellipsis", help: T("More", "Ещё")) { ShelfMenus.popUp(for: shelf) }
                    }
                    Spacer()
                }
                .padding(8)
                .transition(.opacity)
            }

            if shelf.isDropTarget {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: 2.5)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.accentColor.opacity(0.10)))
                    .padding(4)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            if let t = shelf.toast {
                VStack {
                    Spacer()
                    Text(t)
                        .font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, shelf.compact ? 10 : 52)
                }
                .allowsHitTesting(false)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if let busy = shelf.busy {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(busy).font(.system(size: 11))
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.regularMaterial, in: Capsule())
                .allowsHitTesting(false)
            }
        }
        .id(lang)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hover = h } }
        .animation(.easeOut(duration: 0.15), value: shelf.isDropTarget)
        .animation(.spring(duration: 0.3), value: shelf.toast)
    }
}

// MARK: - Empty

private struct EmptyState: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "tray.and.arrow.down")
                .font(.system(size: 30, weight: .light))
            Text(T("Drop here", "Бросьте сюда"))
                .font(.system(size: 12, weight: .medium))
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .foregroundStyle(.secondary.opacity(0.45))
        )
        .padding(12)
    }
}

// MARK: - Stack (default look): drag it out, click it for actions

private struct StackView: View {
    @ObservedObject var shelf: Shelf

    var body: some View {
        let shown = Array(shelf.items.suffix(3))
        VStack(spacing: 8) {
            ZStack {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, item in
                    Thumb(url: item.url, size: 84)
                        .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                        .rotationEffect(.degrees((Double(i) - Double(shown.count - 1) / 2) * 8))
                }
            }
            .frame(width: 110, height: 100)
            .contentShape(Rectangle())
            // Only the stack itself drags files; the rest of the window moves the shelf.
            .overlay(DragSource(shelf: shelf, itemID: nil, onClick: { shelf.compact = false }))
            .help(T("Drag to take everything · Click for actions", "Потяните, чтобы забрать всё · Клик — действия"))
            VStack(spacing: 1) {
                Text(shelf.items.count == 1 ? shelf.items[0].name : countLabel(shelf.items.count))
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(sizeString(shelf.totalSize))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 6)
    }
}

// MARK: - Expanded: items + actions

private struct ExpandedView: View {
    @ObservedObject var shelf: Shelf

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                RoundButton(symbol: "chevron.down", help: T("Collapse", "Свернуть")) { shelf.compact = true }
                Spacer()
                Text(shelf.selection.isEmpty ? countLabel(shelf.items.count)
                                             : T("\(shelf.selection.count) selected", "Выбрано: \(shelf.selection.count)"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                RoundButton(symbol: "xmark", help: T("Close shelf", "Закрыть полку")) { ShelfManager.shared.close(shelf) }
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 80, maximum: 110), spacing: 6)], spacing: 6) {
                    ForEach(shelf.items) { item in TileView(item: item, shelf: shelf) }
                }
                .padding(8)
            }
            .background(Color.clear.contentShape(Rectangle()).onTapGesture { shelf.selection = [] })

            ActionBar(shelf: shelf)
        }
    }
}

private struct ActionBar: View {
    @ObservedObject var shelf: Shelf

    var body: some View {
        let items = shelf.targetItems
        HStack(spacing: 6) {
            ActionButton(symbol: "dot.radiowaves.up.forward", help: "AirDrop") { Actions.airDrop(items) }
            ActionButton(symbol: "square.and.arrow.up", help: T("Share", "Поделиться")) { Actions.share(shelf, items) }
            ActionButton(symbol: "doc.on.doc", help: T("Copy", "Копировать")) { Actions.copyFiles(shelf, items) }
            ActionButton(symbol: "doc.zipper", help: T("Compress to ZIP", "Сжать в ZIP")) { Actions.zip(shelf, items) }
            ActionButton(symbol: "eye", help: T("Quick Look", "Быстрый просмотр")) { shelf.controller?.panel.toggleQuickLook() }
            ActionButton(symbol: "folder", help: T("Show in Finder", "Показать в Finder")) { Actions.reveal(items) }
            ActionButton(symbol: "ellipsis", help: T("More actions", "Другие действия")) { ShelfMenus.popUp(for: shelf) }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
        .padding(.top, 4)
    }
}

private struct TileView: View {
    let item: ShelfItem
    @ObservedObject var shelf: Shelf
    @State private var hover = false

    var body: some View {
        let selected = shelf.selection.contains(item.id)
        VStack(spacing: 3) {
            Thumb(url: item.url, size: 54)
                .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
            Text(item.name)
                .font(.system(size: 10))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .padding(5)
        .frame(height: 92)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(selected ? Color.accentColor.opacity(0.3) : (hover ? Color.primary.opacity(0.07) : .clear))
        )
        .overlay(DragSource(shelf: shelf, itemID: item.id))
        .overlay(alignment: .topTrailing) {
            if hover {
                Button { shelf.remove([item.id]) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(T("Remove from shelf", "Убрать с полки"))
                .padding(1)
            }
        }
        .onHover { hover = $0 }
        .help(item.path)
    }
}

// MARK: - Buttons

struct RoundButton: View {
    let symbol: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .bold))
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.primary.opacity(0.12)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(help)
    }
}

struct ActionButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.primary.opacity(hover ? 0.16 : 0.08)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .onHover { hover = $0 }
        .help(help)
    }
}

// MARK: - Thumbnails

struct Thumb: View {
    let url: URL
    var size: CGFloat = 56
    @State private var image: NSImage?

    var body: some View {
        Image(nsImage: image ?? NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .task(id: url) { image = await ThumbCache.shared.thumbnail(for: url, size: size) }
    }
}

final class ThumbCache {
    static let shared = ThumbCache()
    private let cache = NSCache<NSString, NSImage>()
    private let latest = NSCache<NSString, NSImage>()

    func cached(_ url: URL) -> NSImage? { latest.object(forKey: url.path as NSString) }

    func thumbnail(for url: URL, size: CGFloat) async -> NSImage {
        let key = "\(url.path)#\(Int(size))" as NSString
        if let c = cache.object(forKey: key) { return c }
        let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: size, height: size),
                                               scale: 2, representationTypes: .all)
        let img: NSImage
        if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req) {
            img = rep.nsImage
        } else {
            img = NSWorkspace.shared.icon(forFile: url.path)
        }
        cache.setObject(img, forKey: key)
        latest.setObject(img, forKey: url.path as NSString)
        return img
    }
}

// MARK: - AppKit drag source (multi-file drag out, click, context menu)

struct DragSource: NSViewRepresentable {
    let shelf: Shelf
    var itemID: UUID?
    var onClick: (() -> Void)? = nil

    func makeNSView(context: Context) -> DragSourceNSView { DragSourceNSView() }

    func updateNSView(_ v: DragSourceNSView, context: Context) {
        v.shelf = shelf
        v.itemID = itemID
        v.onClick = onClick
    }
}

final class DragSourceNSView: NSView, NSDraggingSource {
    weak var shelf: Shelf?
    var itemID: UUID?
    var onClick: (() -> Void)?
    private(set) var draggedItems: [ShelfItem] = []
    private var downEvent: NSEvent?
    private var didDrag = false

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        downEvent = event
        didDrag = false
        if event.clickCount == 2, let shelf, let id = itemID,
           let item = shelf.items.first(where: { $0.id == id }) {
            Actions.open([item])
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didDrag, let down = downEvent else { return }
        let a = down.locationInWindow, b = event.locationInWindow
        guard hypot(a.x - b.x, a.y - b.y) > 4 else { return }
        didDrag = true
        startDrag(with: down)
    }

    override func mouseUp(with event: NSEvent) {
        defer { downEvent = nil }
        guard !didDrag, event.clickCount == 1, let shelf else { return }
        guard let id = itemID else { onClick?(); return }
        let mods = event.modifierFlags
        if mods.contains(.command) || mods.contains(.shift) {
            if shelf.selection.contains(id) { shelf.selection.remove(id) } else { shelf.selection.insert(id) }
        } else {
            shelf.selection = shelf.selection == [id] ? [] : [id]
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let shelf else { return nil }
        if let id = itemID, !shelf.selection.contains(id) { shelf.selection = [id] }
        if itemID == nil { shelf.selection = [] }
        return ShelfMenus.actionsMenu(for: shelf)
    }

    private func itemsToDrag() -> [ShelfItem] {
        guard let shelf else { return [] }
        if let id = itemID {
            if shelf.selection.contains(id) { return shelf.selectedItems }
            return shelf.items.filter { $0.id == id }
        }
        return shelf.items
    }

    private func startDrag(with event: NSEvent) {
        let items = itemsToDrag().filter(\.exists)
        guard !items.isEmpty else { return }
        draggedItems = items
        let p = convert(event.locationInWindow, from: nil)
        let draggingItems: [NSDraggingItem] = items.enumerated().map { i, item in
            let di = NSDraggingItem(pasteboardWriter: item.url as NSURL)
            let img = ThumbCache.shared.cached(item.url) ?? NSWorkspace.shared.icon(forFile: item.path)
            let s: CGFloat = 64
            let off = CGFloat(min(i, 6)) * 4
            di.setDraggingFrame(NSRect(x: p.x - s / 2 + off, y: p.y - s / 2 - off, width: s, height: s), contents: img)
            return di
        }
        let session = beginDraggingSession(with: draggingItems, event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
        session.draggingFormation = items.count > 1 ? .stack : .none
    }

    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .move, .link, .generic, .delete] : [.move, .copy, .generic]
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        let ids = Set(draggedItems.map(\.id))
        draggedItems = []
        shelf?.dragEnded(ids: ids, operation: operation)
    }
}

/// File size in the app's language (ByteCountFormatter always follows the system locale).
func sizeString(_ bytes: Int64) -> String {
    let units = T("B KB MB GB TB", "Б КБ МБ ГБ ТБ").split(separator: " ")
    var v = Double(bytes), i = 0
    while v >= 1000 && i < units.count - 1 { v /= 1000; i += 1 }
    let num = i == 0 ? "\(Int(v))" : String(format: v < 10 ? "%.1f" : "%.0f", v)
    return "\(T(num, num.replacingOccurrences(of: ".", with: ","))) \(units[i])"
}

// MARK: - Move the shelf by dragging its background

struct WindowMover: NSViewRepresentable {
    let shelf: Shelf
    func makeNSView(context: Context) -> MoverView { MoverView() }
    func updateNSView(_ v: MoverView, context: Context) { v.shelf = shelf }
}

final class MoverView: NSView {
    weak var shelf: Shelf?
    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        if event.clickCount == 1 { shelf?.selection = [] }
        window?.performDrag(with: event)
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        guard let shelf else { return nil }
        shelf.selection = []
        return ShelfMenus.actionsMenu(for: shelf)
    }
}
