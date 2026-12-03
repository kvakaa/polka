import AppKit
import SwiftUI
import ServiceManagement
import Combine

enum SettingsWindow {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 640),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.contentView = NSHostingView(rootView: SettingsView())
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        window?.title = T("Polka Settings", "Настройки Polka")
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @AppStorage("language") private var language = "en"
    @AppStorage("glassMatte") private var glassMatte = 0.35
    @AppStorage("showInDock") private var showInDock = false
    @AppStorage("shakeEnabled") private var shakeEnabled = true
    @AppStorage("shakeSensitivity") private var sensitivity = 1
    @AppStorage("edgeTrigger") private var edgeTrigger = false
    @AppStorage("removeAfterDragOut") private var removeAfterDragOut = true
    @AppStorage("closeWhenEmpty") private var closeWhenEmpty = true
    @AppStorage("restoreShelves") private var restoreShelves = true
    @State private var loginStatus = Permissions.launchAtLoginStatus
    @State private var screenOK = Permissions.screenRecordingGranted
    @State private var foldersOK: [Bool] = Permissions.folders.map { Permissions.folderAccessible($0.url) }
    private let refresh = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Polka").font(.title2.bold())
                        Text(T("A shelf for your files, no limits. Start dragging a file and shake the mouse.",
                               "Полка для файлов без лимитов. Начните тащить файл и встряхните мышь."))
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
            }

            Section(T("Appearance", "Внешний вид")) {
                Toggle(T("Show in Dock", "Показывать в Доке"), isOn: $showInDock)
                Picker(T("Language", "Язык"), selection: $language) {
                    Text("English").tag("en")
                    Text("Русский").tag("ru")
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Liquid Glass")
                    HStack(spacing: 10) {
                        Image(systemName: "drop").foregroundStyle(.secondary)
                            .help(T("Fully transparent", "Максимально прозрачный"))
                        Slider(value: $glassMatte, in: 0...1)
                        Image(systemName: "square.fill").foregroundStyle(.secondary)
                            .help(T("Fully matte", "Максимально матовый"))
                    }
                    HStack {
                        Text(T("Transparent", "Прозрачный"))
                        Spacer()
                        Text(T("Matte", "Матовый"))
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
            }

            Section(T("Open a shelf", "Как открыть полку")) {
                Toggle(T("Shake the cursor while dragging", "Встряхнуть курсор во время перетаскивания"), isOn: $shakeEnabled)
                Picker(T("Sensitivity", "Чувствительность"), selection: $sensitivity) {
                    Text(T("Low", "Низкая")).tag(0)
                    Text(T("Medium", "Средняя")).tag(1)
                    Text(T("High", "Высокая")).tag(2)
                }
                .pickerStyle(.segmented)
                .disabled(!shakeEnabled)
                Toggle(T("Drag a file to the left/right screen edge", "Довести файл до левого/правого края экрана"),
                       isOn: $edgeTrigger)
                Text(T("You can also drop files onto the menu bar icon.", "Также можно бросить файлы на значок в строке меню."))
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section(T("Behavior", "Поведение")) {
                Toggle(T("Remove items after dragging them out", "Убирать объекты с полки после перетаскивания"),
                       isOn: $removeAfterDragOut)
                Toggle(T("Close a shelf when it becomes empty (unless pinned)", "Закрывать опустевшую полку (кроме закреплённых)"),
                       isOn: $closeWhenEmpty)
                Toggle(T("Restore shelves after restart", "Восстанавливать полки после перезапуска"), isOn: $restoreShelves)
                Toggle(T("Launch at login", "Запускать при входе в систему"), isOn: Binding(
                    get: { loginStatus == .enabled || loginStatus == .requiresApproval },
                    set: { on in
                        if on { Permissions.enableLaunchAtLogin() } else { Permissions.disableLaunchAtLogin() }
                        loginStatus = Permissions.launchAtLoginStatus
                    }))
            }

            Section(T("Permissions", "Доступы")) {
                permissionRow(T("Launch at login", "Автозапуск"), ok: loginStatus == .enabled,
                              hint: loginStatus == .requiresApproval ? T("Approve in Login Items", "Одобрите в «Объектах входа»") : nil) {
                    Permissions.enableLaunchAtLogin()
                    SMAppService.openSystemSettingsLoginItems()
                }
                ForEach(Array(Permissions.folders.enumerated()), id: \.offset) { i, f in
                    permissionRow(T("Folder: \(f.en)", "Папка: \(f.ru)"), ok: foldersOK[i], hint: nil) {
                        Permissions.requestFolder(f.url)
                    }
                }
                permissionRow(T("Screen Recording (for screenshots)", "Запись экрана (для снимков)"), ok: screenOK,
                              hint: T("Restart Polka after granting", "После выдачи перезапустите Polka")) {
                    Permissions.requestScreenRecording()
                }
                Text(T("Polka doesn't need Accessibility: shake detection works without it.",
                       "Polka не нужен «Универсальный доступ»: встряхивание работает и без него."))
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section(T("Global shortcuts", "Горячие клавиши (работают везде)")) {
                shortcut("⌃⌥⌘D", T("New shelf at cursor", "Новая полка у курсора"))
                shortcut("⌃⌥⌘V", T("Shelf from clipboard", "Полка из буфера обмена"))
                shortcut("⌃⌥⌘S", T("Screenshot area → shelf", "Снимок области экрана → на полку"))
                shortcut("⌃⌥⌘B", T("Show / hide all shelves", "Показать / скрыть все полки"))
            }

            Section(T("Inside a shelf", "Внутри полки")) {
                shortcut(T("Click", "Клик"), T("Show items and actions", "Показать файлы и действия"))
                shortcut(T("Space", "Пробел"), T("Quick Look", "Быстрый просмотр"))
                shortcut("⌘A / Esc", T("Select all / deselect", "Выбрать всё / снять выбор"))
                shortcut("⌫ / ⌘⌫", T("Remove / move to Trash", "Убрать с полки / в корзину"))
                shortcut("⌘C / ⌘V", T("Copy files / paste", "Копировать файлы / вставить"))
                shortcut(T("Right click", "Правый клик"), T("ZIP, PDF, OCR, convert, AirDrop…", "ZIP, PDF, OCR, конвертация, AirDrop…"))
            }
        }
        .formStyle(.grouped)
        .onReceive(refresh) { _ in
            loginStatus = Permissions.launchAtLoginStatus
            screenOK = Permissions.screenRecordingGranted
            foldersOK = Permissions.folders.map { Permissions.folderAccessible($0.url) }
        }
        .frame(width: 480, height: 640)
        .id(language)
        .onChange(of: language) { _, _ in SettingsWindow.show() } // refresh window title
    }

    private func permissionRow(_ title: String, ok: Bool, hint: String?, action: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(ok ? .green : .orange)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if !ok, let hint { Text(hint).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            if !ok { Button(T("Allow…", "Разрешить…"), action: action) }
        }
    }

    private func shortcut(_ keys: String, _ title: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(keys).font(.system(.body, design: .rounded).weight(.medium)).foregroundStyle(.secondary)
        }
    }
}
