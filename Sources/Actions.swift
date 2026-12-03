import AppKit
import SwiftUI
import PDFKit
import Vision
import UniformTypeIdentifiers

enum Actions {
    // MARK: Basics

    static func open(_ items: [ShelfItem]) {
        for i in items { NSWorkspace.shared.open(i.url) }
    }

    static func reveal(_ items: [ShelfItem]) {
        NSWorkspace.shared.activateFileViewerSelecting(items.map(\.url))
    }

    static func copyFiles(_ shelf: Shelf, _ items: [ShelfItem]) {
        guard !items.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects(items.map { $0.url as NSURL })
        shelf.showToast(T("Copied \(items.count)", "Скопировано: \(items.count)"))
    }

    static func copyPaths(_ shelf: Shelf, _ items: [ShelfItem]) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(items.map(\.path).joined(separator: "\n"), forType: .string)
        shelf.showToast(T("Paths copied", "Пути скопированы"))
    }

    private static var picker: NSSharingServicePicker?

    static func share(_ shelf: Shelf, _ items: [ShelfItem]) {
        guard !items.isEmpty, let panel = shelf.controller?.panel, let view = panel.contentView else { return }
        let p = view.convert(panel.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        let picker = NSSharingServicePicker(items: items.map(\.url))
        self.picker = picker
        picker.show(relativeTo: NSRect(x: p.x, y: p.y, width: 1, height: 1), of: view, preferredEdge: .minY)
    }

    static func airDrop(_ items: [ShelfItem]) {
        NSSharingService(named: .sendViaAirDrop)?.perform(withItems: items.map(\.url))
    }

    static func trash(_ shelf: Shelf, _ items: [ShelfItem]) {
        guard !items.isEmpty else { return }
        NSWorkspace.shared.recycle(items.map(\.url)) { _, _ in
            DispatchQueue.main.async {
                shelf.pruneMissing()
                shelf.showToast(T("Moved to Trash", "Перемещено в корзину"))
            }
        }
    }

    static func split(_ shelf: Shelf) {
        let items = shelf.selectedItems
        guard !items.isEmpty else { return }
        shelf.remove(Set(items.map(\.id)))
        ShelfManager.shared.newShelf(near: NSEvent.mouseLocation, urls: items.map(\.url))
    }

    static func copyOrMove(_ shelf: Shelf, _ items: [ShelfItem], move: Bool) {
        guard !items.isEmpty else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = move ? T("Move Here", "Переместить сюда") : T("Copy Here", "Скопировать сюда")
        panel.message = "\(move ? T("Move", "Переместить") : T("Copy", "Скопировать")) \(countLabel(items.count))"
        NSApp.activate()
        guard panel.runModal() == .OK, let dir = panel.url else { return }
        runBusy(shelf, move ? T("Moving…", "Перемещение…") : T("Copying…", "Копирование…")) {
            var done: [(UUID, URL)] = []
            for item in items {
                let dst = Storage.uniqueURL(in: dir, name: item.url.lastPathComponent)
                do {
                    if move { try FileManager.default.moveItem(at: item.url, to: dst) }
                    else { try FileManager.default.copyItem(at: item.url, to: dst) }
                    done.append((item.id, dst))
                } catch {}
            }
            return {
                if move { for (id, url) in done { shelf.replacePath(of: id, with: url) } }
                shelf.showToast(done.count == items.count ? T("Done", "Готово") : T("Done with errors: \(done.count)/\(items.count)", "Готово с ошибками: \(done.count)/\(items.count)"))
            }
        }
    }

    // MARK: Screenshot

    static func screenshotToShelf() {
        let f = DateFormatter()
        f.dateFormat = T("yyyy-MM-dd 'at' HH.mm.ss", "yyyy-MM-dd 'в' HH.mm.ss")
        let out = Storage.newDropDir().appendingPathComponent(T("Screenshot", "Снимок экрана") + " \(f.string(from: Date())).png")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-i", "-x", out.path]
        p.terminationHandler = { _ in
            DispatchQueue.main.async {
                if FileManager.default.fileExists(atPath: out.path) {
                    ShelfManager.shared.newShelf(near: NSEvent.mouseLocation, urls: [out])
                }
            }
        }
        try? p.run()
    }

    // MARK: ZIP

    static func zip(_ shelf: Shelf, _ items: [ShelfItem]) {
        let urls = items.filter(\.exists).map(\.url)
        guard !urls.isEmpty else { return }
        let shelfName = shelf.name
        runBusy(shelf, T("Compressing…", "Сжатие…")) {
            let dir = Storage.newDropDir()
            var ok = false
            var out: URL
            if urls.count == 1 {
                out = dir.appendingPathComponent(urls[0].lastPathComponent + ".zip")
                ok = run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", urls[0].path, out.path])
            } else {
                out = dir.appendingPathComponent("\(Storage.sanitize(shelfName, fallback: T("Archive", "Архив"))).zip")
                let staging = dir.appendingPathComponent(".staging", isDirectory: true)
                try? FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
                for u in urls {
                    // On APFS this is a near-instant clone, not a real copy.
                    try? FileManager.default.copyItem(at: u, to: Storage.uniqueURL(in: staging, name: u.lastPathComponent))
                }
                ok = run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", staging.path, out.path])
                try? FileManager.default.removeItem(at: staging)
            }
            return {
                if ok { shelf.add([out]); shelf.showToast(T("ZIP ready", "ZIP готов")) } else { shelf.showToast(T("Compression failed", "Не удалось сжать")) }
            }
        }
    }

    // MARK: Images

    static func isImage(_ item: ShelfItem) -> Bool {
        guard let t = UTType(filenameExtension: item.url.pathExtension) else { return false }
        return t.conforms(to: .image) && !t.conforms(to: .pdf)
    }

    static func isPDF(_ item: ShelfItem) -> Bool {
        UTType(filenameExtension: item.url.pathExtension)?.conforms(to: .pdf) ?? false
    }

    /// Convert and/or downscale images. Results are added to the shelf next to the originals.
    static func convertImages(_ shelf: Shelf, _ items: [ShelfItem], to type: UTType?, maxPixel: Int? = nil,
                              scale: Double? = nil) {
        let images = items.filter(isImage)
        guard !images.isEmpty else { return }
        runBusy(shelf, T("Processing images…", "Обработка изображений…")) {
            var results: [URL] = []
            for item in images {
                guard let src = CGImageSourceCreateWithURL(item.url as CFURL, nil) else { continue }
                let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
                let w = props?[kCGImagePropertyPixelWidth] as? Int ?? 0
                let h = props?[kCGImagePropertyPixelHeight] as? Int ?? 0
                var target: Int? = maxPixel ?? scale.map { Int(Double(max(w, h)) * $0) }
                if let t = target, t >= max(w, h) { target = nil } // never upscale

                let srcType = (CGImageSourceGetType(src) as String?).flatMap { UTType($0) } ?? .png
                let outType = type ?? srcType
                let ext = outType.preferredFilenameExtension ?? "png"
                var base = item.url.deletingPathExtension().lastPathComponent
                if let target { base += " (\(target)px)" }
                let out = Storage.newDropDir().appendingPathComponent("\(base).\(ext)")
                guard let dest = CGImageDestinationCreateWithURL(out as CFURL, outType.identifier as CFString, 1, nil)
                else { continue }
                let opts = [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary
                if let target {
                    let thumbOpts = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceThumbnailMaxPixelSize: target,
                                     kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary
                    guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, thumbOpts) else { continue }
                    CGImageDestinationAddImage(dest, cg, opts)
                } else {
                    CGImageDestinationAddImageFromSource(dest, src, 0, opts)
                }
                if CGImageDestinationFinalize(dest) { results.append(out) }
            }
            return {
                shelf.add(results)
                shelf.showToast(T("Done: \(results.count)", "Готово: \(results.count)"))
            }
        }
    }

    // MARK: PDF

    static func mergePDF(_ shelf: Shelf, _ items: [ShelfItem]) {
        let sources = items.filter { isPDF($0) || isImage($0) }
        guard !sources.isEmpty else { return }
        let shelfName = shelf.name
        runBusy(shelf, T("Building PDF…", "Сборка PDF…")) {
            let doc = PDFDocument()
            for item in sources {
                if isPDF(item), let d = PDFDocument(url: item.url) {
                    for i in 0..<d.pageCount { if let p = d.page(at: i) { doc.insert(p, at: doc.pageCount) } }
                } else if let img = NSImage(contentsOf: item.url), let page = PDFPage(image: img) {
                    doc.insert(page, at: doc.pageCount)
                }
            }
            let out = Storage.newDropDir().appendingPathComponent("\(Storage.sanitize(shelfName, fallback: T("Document", "Документ"))).pdf")
            let ok = doc.pageCount > 0 && doc.write(to: out)
            return {
                if ok { shelf.add([out]); shelf.showToast(T("PDF: \(doc.pageCount) pages", "PDF: \(doc.pageCount) стр.")) }
                else { shelf.showToast(T("Couldn't build PDF", "Не удалось собрать PDF")) }
            }
        }
    }

    // MARK: OCR

    static func recognizeText(_ shelf: Shelf, _ items: [ShelfItem]) {
        let sources = items.filter { isImage($0) || isPDF($0) }
        guard !sources.isEmpty else { return }
        runBusy(shelf, T("Recognizing text…", "Распознаю текст…")) {
            var chunks: [String] = []
            for item in sources {
                if isPDF(item) {
                    if let s = PDFDocument(url: item.url)?.string, !s.isEmpty { chunks.append(s) }
                    continue
                }
                guard let src = CGImageSourceCreateWithURL(item.url as CFURL, nil),
                      let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                          kCGImageSourceCreateThumbnailFromImageAlways: true,
                          kCGImageSourceThumbnailMaxPixelSize: 4096,
                          kCGImageSourceCreateThumbnailWithTransform: true,
                      ] as CFDictionary) else { continue }
                let req = VNRecognizeTextRequest()
                req.recognitionLevel = .accurate
                req.usesLanguageCorrection = true
                req.recognitionLanguages = ["ru-RU", "en-US"]
                try? VNImageRequestHandler(cgImage: cg).perform([req])
                let text = (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
                if !text.isEmpty { chunks.append(text) }
            }
            let all = chunks.joined(separator: "\n\n")
            var file: URL?
            if !all.isEmpty {
                let name = T("Text — ", "Текст — ") + Storage.sanitize(all, fallback: T("recognized", "распознанный")) + ".txt"
                let url = Storage.newDropDir().appendingPathComponent(name)
                if (try? all.write(to: url, atomically: true, encoding: .utf8)) != nil { file = url }
            }
            return {
                guard !all.isEmpty else { shelf.showToast(T("No text found", "Текст не найден")); return }
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setString(all, forType: .string)
                if let file { shelf.add([file]) }
                shelf.showToast(T("Text copied to clipboard", "Текст скопирован в буфер"))
            }
        }
    }

    // MARK: Helpers

    /// Runs `work` in the background with a spinner; `work` returns a closure applied on main.
    static func runBusy(_ shelf: Shelf, _ label: String, _ work: @escaping () -> () -> Void) {
        shelf.busy = label
        DispatchQueue.global(qos: .userInitiated).async {
            let finish = work()
            DispatchQueue.main.async {
                shelf.busy = nil
                finish()
            }
        }
    }

    @discardableResult
    static func run(_ path: String, _ args: [String]) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
            p.waitUntilExit()
            return p.terminationStatus == 0
        } catch { return false }
    }
}

// MARK: - Menus

enum ShelfMenus {
    static func popUp(for shelf: Shelf) {
        actionsMenu(for: shelf).popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    static func actionsMenu(for shelf: Shelf) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let items = shelf.targetItems
        let has = !items.isEmpty
        let hasImages = items.contains(where: Actions.isImage)
        let hasDocs = items.contains { Actions.isImage($0) || Actions.isPDF($0) }

        let scope = shelf.selection.isEmpty ? T("All items (\(items.count))", "Все объекты (\(items.count))") : T("Selected: \(items.count)", "Выбрано: \(items.count)")
        menu.addItem(MenuAction(scope, enabled: false) {})
        menu.addItem(MenuAction(T("Open", "Открыть"), key: "o", symbol: "arrow.up.forward.app", enabled: has) { Actions.open(items) })
        menu.addItem(MenuAction(T("Show in Finder", "Показать в Finder"), key: "r", symbol: "folder", enabled: has) { Actions.reveal(items) })
        menu.addItem(MenuAction(T("Quick Look", "Быстрый просмотр"), key: " ", mods: [], symbol: "eye", enabled: has) {
            shelf.controller?.panel.toggleQuickLook()
        })
        menu.addItem(.separator())
        menu.addItem(MenuAction("AirDrop", symbol: "airplayaudio", enabled: has) { Actions.airDrop(items) })
        menu.addItem(MenuAction(T("Share…", "Поделиться…"), symbol: "square.and.arrow.up", enabled: has) { Actions.share(shelf, items) })
        menu.addItem(MenuAction(T("Copy Files", "Скопировать файлы"), key: "c", symbol: "doc.on.doc", enabled: has) { Actions.copyFiles(shelf, items) })
        menu.addItem(MenuAction(T("Copy Paths", "Скопировать пути"), symbol: "text.page", enabled: has) { Actions.copyPaths(shelf, items) })
        menu.addItem(.separator())
        menu.addItem(MenuAction(T("Compress to ZIP", "Сжать в ZIP"), symbol: "doc.zipper", enabled: has) { Actions.zip(shelf, items) })
        menu.addItem(MenuAction(T("Combine into PDF", "Собрать в один PDF"), symbol: "doc.richtext", enabled: hasDocs) { Actions.mergePDF(shelf, items) })
        menu.addItem(MenuAction(T("Extract Text (OCR)", "Распознать текст (OCR)"), symbol: "text.viewfinder", enabled: hasDocs) { Actions.recognizeText(shelf, items) })

        let img = NSMenuItem(title: T("Images", "Изображения"), action: nil, keyEquivalent: "")
        img.image = NSImage(systemSymbolName: "photo", accessibilityDescription: nil)
        img.isEnabled = hasImages
        let imgMenu = NSMenu()
        imgMenu.addItem(MenuAction(T("Convert to JPEG", "Конвертировать в JPEG")) { Actions.convertImages(shelf, items, to: .jpeg) })
        imgMenu.addItem(MenuAction(T("Convert to PNG", "Конвертировать в PNG")) { Actions.convertImages(shelf, items, to: .png) })
        imgMenu.addItem(MenuAction(T("Convert to HEIC", "Конвертировать в HEIC")) { Actions.convertImages(shelf, items, to: .heic) })
        imgMenu.addItem(.separator())
        imgMenu.addItem(MenuAction(T("Shrink by 50%", "Уменьшить в 2 раза")) { Actions.convertImages(shelf, items, to: nil, scale: 0.5) })
        imgMenu.addItem(MenuAction(T("Shrink to 1920 px", "Уменьшить до 1920 px")) { Actions.convertImages(shelf, items, to: nil, maxPixel: 1920) })
        imgMenu.addItem(MenuAction(T("Shrink to 1080 px", "Уменьшить до 1080 px")) { Actions.convertImages(shelf, items, to: nil, maxPixel: 1080) })
        img.submenu = imgMenu
        menu.addItem(img)
        menu.addItem(.separator())

        menu.addItem(MenuAction(T("Copy to Folder…", "Скопировать в папку…"), symbol: "folder.badge.plus", enabled: has) {
            Actions.copyOrMove(shelf, items, move: false)
        })
        menu.addItem(MenuAction(T("Move to Folder…", "Переместить в папку…"), symbol: "arrow.right.doc.on.clipboard", enabled: has) {
            Actions.copyOrMove(shelf, items, move: true)
        })
        menu.addItem(MenuAction(T("Split into New Shelf", "Вынести в новую полку"), symbol: "rectangle.split.2x1", enabled: !shelf.selection.isEmpty) {
            Actions.split(shelf)
        })
        menu.addItem(.separator())
        menu.addItem(MenuAction(T("Remove from Shelf", "Убрать с полки"), key: "\u{8}", mods: [], symbol: "minus.circle", enabled: has) {
            shelf.remove(Set(items.map(\.id)))
        })
        // Only ever trashes an explicit selection, never "everything" by accident.
        let selected = shelf.selectedItems
        menu.addItem(MenuAction(T("Move to Trash", "Переместить в корзину"), key: "\u{8}", symbol: "trash",
                                enabled: !selected.isEmpty) {
            Actions.trash(shelf, selected)
        })
        menu.addItem(.separator())

        let shelfItem = NSMenuItem(title: T("Shelf", "Полка"), action: nil, keyEquivalent: "")
        shelfItem.image = NSImage(systemSymbolName: "tray", accessibilityDescription: nil)
        let sm = NSMenu()
        sm.addItem(MenuAction(T("Pin Shelf", "Закрепить"), state: shelf.pinned ? .on : .off) { shelf.pinned.toggle() })
        sm.addItem(MenuAction(T("Collapse", "Компактный вид"), state: .off) { shelf.compact = true })
        sm.addItem(MenuAction(T("Paste from Clipboard", "Вставить из буфера"), key: "v") {
            Ingest.read(.general) { shelf.add($0) }
        })
        sm.addItem(.separator())
        sm.addItem(MenuAction(T("Clear Shelf", "Очистить полку"), enabled: !shelf.items.isEmpty) { shelf.items.removeAll() })
        sm.addItem(MenuAction(T("Close Shelf", "Закрыть полку"), key: "w") { ShelfManager.shared.close(shelf) })
        shelfItem.submenu = sm
        menu.addItem(shelfItem)
        return menu
    }
}
