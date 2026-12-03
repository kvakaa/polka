import AppKit
import ServiceManagement
import CoreGraphics

/// Everything Polka may need, requested up front on first launch so no prompt pops up mid-drag later.
enum Permissions {
    private static let requestedKey = "permissionsRequestedV1"
    /// Mockup renderer: report everything as granted without touching protected folders.
    static var mockGranted = false

    static let folders: [(en: String, ru: String, url: URL)] = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [("Desktop", "Рабочий стол", home.appendingPathComponent("Desktop")),
                ("Documents", "Документы", home.appendingPathComponent("Documents")),
                ("Downloads", "Загрузки", home.appendingPathComponent("Downloads"))]
    }()

    static func requestAllIfFirstLaunch(then done: @escaping () -> Void) {
        guard !UserDefaults.standard.bool(forKey: requestedKey) else { done(); return }
        UserDefaults.standard.set(true, forKey: requestedKey)

        // 1. Launch at login (like Dropover). macOS may ask to approve it in Login Items.
        enableLaunchAtLogin()

        // 2. Files & Folders: touching each protected folder triggers its system prompt now, not later.
        DispatchQueue.global(qos: .userInitiated).async {
            for f in folders { _ = try? FileManager.default.contentsOfDirectory(atPath: f.url.path) }
            DispatchQueue.main.async {
                // 3. Screen Recording — needed for "Screenshot to Shelf".
                if !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess() }
                done()
            }
        }
    }

    // MARK: Launch at login

    static var launchAtLoginStatus: SMAppService.Status { mockGranted ? .enabled : SMAppService.mainApp.status }

    static func enableLaunchAtLogin() {
        try? SMAppService.mainApp.register()
        if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    static func disableLaunchAtLogin() { try? SMAppService.mainApp.unregister() }

    // MARK: Screen recording

    static var screenRecordingGranted: Bool { mockGranted || CGPreflightScreenCaptureAccess() }

    static func requestScreenRecording() {
        if !CGRequestScreenCaptureAccess() { openPrivacy("Privacy_ScreenCapture") }
    }

    // MARK: Folders

    static func folderAccessible(_ url: URL) -> Bool {
        if mockGranted { return true }
        return (try? FileManager.default.contentsOfDirectory(atPath: url.path)) != nil
    }

    static func requestFolder(_ url: URL) {
        if !folderAccessible(url) { openPrivacy("Privacy_FilesAndFolders") }
    }

    static func openPrivacy(_ anchor: String) {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(u)
        }
    }
}

/// Finder / any app: right-click → Services → "Add to Polka".
final class ServiceProvider: NSObject {
    @objc func addToPolka(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        ShelfManager.shared.newShelf(from: pboard, near: NSEvent.mouseLocation)
    }
}
