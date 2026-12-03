import AppKit
import SwiftUI
import Carbon.HIToolbox

@main
struct PolkaMain {
    static func main() {
        #if MOCKUPS
        if CommandLine.arguments.count > 1 { Mockups.main(outDir: CommandLine.arguments[1]); return }
        #endif
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate, NSDraggingDestination {
    private var statusItem: NSStatusItem!
    private let watcher = DragWatcher()
    private let serviceProvider = ServiceProvider()
    private var keyMonitor: Any?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Restore before any "open files" events so new shelves don't clash with restored ones.
        Prefs.registerDefaults()
        ShelfManager.shared.restore()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        applyDockVisibility()
        NotificationCenter.default.addObserver(self, selector: #selector(applyDockVisibility),
                                               name: UserDefaults.didChangeNotification, object: nil)
        setupMainMenu()
        setupStatusItem()

        let mods = cmdKey | optionKey | controlKey
        HotKeys.shared.register(kVK_ANSI_D, mods: mods) { ShelfManager.shared.newShelf(near: NSEvent.mouseLocation) }
        HotKeys.shared.register(kVK_ANSI_V, mods: mods) { ShelfManager.shared.newShelf(from: .general, near: NSEvent.mouseLocation) }
        HotKeys.shared.register(kVK_ANSI_S, mods: mods) { Actions.screenshotToShelf() }
        HotKeys.shared.register(kVK_ANSI_B, mods: mods) { ShelfManager.shared.toggleAll() }

        watcher.onTrigger = { point in ShelfManager.shared.shakeShelf(at: point) }
        watcher.onDragFinished = { ShelfManager.shared.dragFinished() }
        watcher.start()
        installKeyMonitor()

        NSApp.servicesProvider = serviceProvider
        NSUpdateDynamicServices()

        let firstLaunch = !UserDefaults.standard.bool(forKey: "launchedBefore")
        UserDefaults.standard.set(true, forKey: "launchedBefore")
        Permissions.requestAllIfFirstLaunch {
            if firstLaunch { SettingsWindow.show() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        ShelfManager.shared.save()
    }

    /// "Open With → Polka", `open -a Polka files…`, dropping onto the app icon.
    func application(_ application: NSApplication, open urls: [URL]) {
        let files = urls.filter(\.isFileURL)
        guard !files.isEmpty else { return }
        ShelfManager.shared.newShelf(near: NSEvent.mouseLocation, urls: files)
    }

    /// Click on the Dock icon: new shelf if there are none, otherwise bring all shelves forward.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        let m = ShelfManager.shared
        if m.shelves.isEmpty { m.newShelf(near: nil) } else { m.shelves.forEach { $0.controller?.panel.orderFrontRegardless() } }
        return false
    }

    @objc private func applyDockVisibility() {
        let policy: NSApplication.ActivationPolicy = UserDefaults.standard.bool(forKey: "showInDock") ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        if policy == .accessory { SettingsWindow.show() } // keep Settings in front after the Dock icon disappears
    }

    // MARK: Status item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = StatusIcon.make(filled: !ShelfManager.shared.shelves.isEmpty)
            ShelfManager.shared.onShelvesChanged = { [weak button] in
                button?.image = StatusIcon.make(filled: !ShelfManager.shared.shelves.isEmpty)
            }
            button.toolTip = T("Polka — drop files here to create a shelf", "Polka — перетащите сюда файлы, чтобы создать полку")
            // Drop files onto the menu bar icon → new shelf.
            button.window?.registerForDraggedTypes(Ingest.types)
            button.window?.delegate = self
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }
    func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }
    func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let shelf = ShelfManager.shared.newShelf(near: nil)
        Ingest.read(sender.draggingPasteboard) { [weak shelf] urls in shelf?.add(urls) }
        return true
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let m = ShelfManager.shared
        let hyper: NSEvent.ModifierFlags = [.command, .option, .control]

        menu.addItem(MenuAction(T("New Shelf", "Новая полка"), key: "d", mods: hyper, symbol: "plus.rectangle.on.rectangle") { m.newShelf(near: nil) })
        menu.addItem(MenuAction(T("Shelf from Clipboard", "Полка из буфера обмена"), key: "v", mods: hyper, symbol: "doc.on.clipboard") { m.newShelf(from: .general, near: nil) })
        menu.addItem(MenuAction(T("Screenshot to Shelf", "Снимок экрана на полку"), key: "s", mods: hyper, symbol: "camera.viewfinder") { Actions.screenshotToShelf() })
        menu.addItem(.separator())

        let count = m.shelves.count
        menu.addItem(MenuAction(count == 0 ? T("No open shelves", "Нет открытых полок") : T("Show/Hide Shelves (\(count))", "Показать/скрыть полки (\(count))"), key: "b", mods: hyper, symbol: "eye", enabled: count > 0) { m.toggleAll() })
        menu.addItem(MenuAction(T("Merge All Shelves", "Собрать всё в одну полку"), symbol: "square.stack.3d.down.right", enabled: count > 1) { m.mergeAll() })
        menu.addItem(MenuAction(T("Close All Shelves", "Закрыть все полки"), symbol: "xmark.rectangle", enabled: count > 0) { m.closeAll() })

        let recent = NSMenuItem(title: T("Recent Shelves", "Недавние полки"), action: nil, keyEquivalent: "")
        recent.image = NSImage(systemSymbolName: "clock.arrow.circlepath", accessibilityDescription: nil)
        let sub = NSMenu()
        if m.history.isEmpty {
            sub.addItem(MenuAction(T("Nothing yet", "Пока пусто"), enabled: false) {})
        } else {
            let rel = RelativeDateTimeFormatter()
            rel.locale = Locale(identifier: T("en_US", "ru_RU"))
            rel.unitsStyle = .short
            for rec in m.history {
                let when = rec.closedAt.map { rel.localizedString(for: $0, relativeTo: Date()) } ?? ""
                let title = "\(rec.name) — \(countLabel(rec.items.count)), \(when)"
                sub.addItem(MenuAction(title) { m.reopen(rec) })
            }
            sub.addItem(.separator())
            sub.addItem(MenuAction(T("Clear History", "Очистить историю")) { m.clearHistory() })
        }
        recent.submenu = sub
        menu.addItem(recent)

        menu.addItem(.separator())
        menu.addItem(MenuAction(T("Settings…", "Настройки…"), key: ",", symbol: "gearshape") { SettingsWindow.show() })
        menu.addItem(MenuAction(T("Quit Polka", "Выйти из Polka"), key: "q", symbol: "power") { NSApp.terminate(nil) })
    }

    // MARK: Main menu (for text editing shortcuts in rename fields)

    private func setupMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(MenuAction(T("Settings…", "Настройки…"), key: ",") { SettingsWindow.show() })
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: T("Quit", "Выйти"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: T("Edit", "Правка"))
        edit.addItem(withTitle: T("Undo", "Отменить"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: T("Cut", "Вырезать"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: T("Copy", "Копировать"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: T("Paste", "Вставить"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: T("Select All", "Выбрать всё"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
    }

    // MARK: Keyboard inside shelves

    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let panel = event.window as? ShelfPanel, let shelf = panel.shelf else { return event }
            if panel.firstResponder is NSText { return event } // editing shelf name
            let cmd = event.modifierFlags.contains(.command)
            switch event.keyCode {
            case UInt16(kVK_Space): panel.toggleQuickLook(); return nil
            case UInt16(kVK_Delete), UInt16(kVK_ForwardDelete):
                if cmd { Actions.trash(shelf, shelf.selectedItems) } else { shelf.remove(shelf.selection) }
                return nil
            case UInt16(kVK_Escape): shelf.selection = []; return nil
            case UInt16(kVK_Return): Actions.open(shelf.targetItems); return nil
            default: break
            }
            guard cmd, let ch = event.charactersIgnoringModifiers?.lowercased() else { return event }
            switch ch {
            case "a", "ф": shelf.selection = Set(shelf.items.map(\.id))
            case "c", "с": Actions.copyFiles(shelf, shelf.targetItems)
            case "v", "м": Ingest.read(.general) { [weak shelf] in shelf?.add($0) }
            case "w", "ц": ShelfManager.shared.close(shelf)
            case "o", "щ": Actions.open(shelf.targetItems)
            case "r", "к": Actions.reveal(shelf.targetItems)
            default: return event
            }
            return nil
        }
    }
}

// MARK: - Closure-based menu item

final class MenuAction: NSMenuItem {
    private let handler: () -> Void
    init(_ title: String, key: String = "", mods: NSEvent.ModifierFlags = .command,
         symbol: String? = nil, enabled: Bool = true, state: NSControl.StateValue = .off,
         handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: enabled ? #selector(fire) : nil, keyEquivalent: key)
        target = self
        keyEquivalentModifierMask = mods
        isEnabled = enabled
        self.state = state
        if let symbol { image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func fire() { handler() }
}

// MARK: - Global hotkeys (Carbon, no permissions required)

final class HotKeys {
    static let shared = HotKeys()
    private var handlers: [UInt32: () -> Void] = [:]
    private var refs: [EventHotKeyRef?] = []
    private var installed = false

    func register(_ keyCode: Int, mods: Int, _ handler: @escaping () -> Void) {
        if !installed { install() }
        let id = UInt32(handlers.count + 1)
        handlers[id] = handler
        var ref: EventHotKeyRef?
        let hkID = EventHotKeyID(signature: OSType(0x504F_4C4B), id: id) // 'POLK'
        RegisterEventHotKey(UInt32(keyCode), UInt32(mods), hkID, GetApplicationEventTarget(), 0, &ref)
        refs.append(ref)
    }

    private func install() {
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            DispatchQueue.main.async { HotKeys.shared.handlers[id]?() }
            return noErr
        }, 1, &spec, nil, nil)
    }
}

// MARK: - Helpers

func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
    let n10 = n % 10, n100 = n % 100
    if n10 == 1 && n100 != 11 { return one }
    if (2...4).contains(n10) && !(12...14).contains(n100) { return few }
    return many
}

enum Prefs {
    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            "language": "en",
            "showInDock": false,
            "glassMatte": 0.35,
            "shakeEnabled": true,
            "shakeSensitivity": 1,
            "edgeTrigger": false,
            "removeAfterDragOut": true,
            "closeWhenEmpty": true,
            "restoreShelves": true,
        ])
    }
    static var removeAfterDragOut: Bool { UserDefaults.standard.bool(forKey: "removeAfterDragOut") }
    static var closeWhenEmpty: Bool { UserDefaults.standard.bool(forKey: "closeWhenEmpty") }
    static var restoreShelves: Bool { UserDefaults.standard.bool(forKey: "restoreShelves") }
}
