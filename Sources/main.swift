import Cocoa
import WebKit
import ServiceManagement

// MARK: - Settings

final class Settings {
    static let shared = Settings()
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let folderBookmark = "folderBookmark"
        static let refreshSeconds = "refreshSeconds"
        static let wallpaperVisible = "wallpaperVisible"
        static let reloadPage = "reloadPage"
    }

    var refreshSeconds: Int {
        get {
            let v = defaults.integer(forKey: Keys.refreshSeconds)
            return v > 0 ? v : 60
        }
        set { defaults.set(newValue, forKey: Keys.refreshSeconds) }
    }

    var wallpaperVisible: Bool {
        get { defaults.object(forKey: Keys.wallpaperVisible) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Keys.wallpaperVisible) }
    }

    var reloadPage: Bool {
        get { defaults.object(forKey: Keys.reloadPage) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Keys.reloadPage) }
    }

    var folderBookmark: Data? {
        get { defaults.data(forKey: Keys.folderBookmark) }
        set { defaults.set(newValue, forKey: Keys.folderBookmark) }
    }

    func resolveFolderBookmark() -> URL? {
        guard let data = folderBookmark else { return nil }
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: data,
                                 options: [.withSecurityScope],
                                 relativeTo: nil,
                                 bookmarkDataIsStale: &isStale) else { return nil }
        if isStale { folderBookmark = try? url.bookmarkData(options: .withSecurityScope) }
        return url
    }
}

// MARK: - Wallpaper window

final class WallpaperWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

// MARK: - Wallpaper controller

final class WallpaperController: NSObject, WKNavigationDelegate {
    private var windows: [WallpaperWindow] = []
    private var webViews: [WKWebView] = []
    private var timer: Timer?
    private var folderURL: URL?

    var onStatus: ((String) -> Void)?

    func start(folder: URL) {
        folderURL = folder
        rebuildWindows()
        restartTimer()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        for w in windows { w.orderOut(nil) }
        windows.removeAll()
        webViews.removeAll()
        folderURL = nil
    }

    func setVisible(_ visible: Bool) {
        if visible {
            if folderURL != nil { rebuildWindows(); restartTimer() }
        } else {
            timer?.invalidate()
            timer = nil
            for w in windows { w.orderOut(nil) }
        }
    }

    func refreshNow() {
        for v in webViews { v.reload() }
    }

    private func restartTimer() {
        timer?.invalidate()
        guard Settings.shared.reloadPage else { return }
        let interval = TimeInterval(Settings.shared.refreshSeconds)
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.refreshNow()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func rebuildWindows() {
        guard let folder = folderURL else { return }
        for w in windows { w.orderOut(nil) }
        windows.removeAll()
        webViews.removeAll()

        let indexURL = folder.appendingPathComponent("index.html")
        guard FileManager.default.fileExists(atPath: indexURL.path) else {
            onStatus?("No index.html found in the selected folder — pick a folder that contains index.html")
            return
        }

        for screen in NSScreen.screens {
            let frame = screen.frame
            let win = WallpaperWindow(contentRect: frame,
                                      styleMask: [.borderless],
                                      backing: .buffered,
                                      defer: false)
            win.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
            win.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            win.backgroundColor = .black
            win.isOpaque = true
            win.hasShadow = false
            win.ignoresMouseEvents = true
            win.setFrame(frame, display: true)

            let config = WKWebViewConfiguration()
            let web = WKWebView(frame: win.contentView!.bounds, configuration: config)
            web.autoresizingMask = [.width, .height]
            web.navigationDelegate = self
            win.contentView?.addSubview(web)

            web.loadFileURL(indexURL, allowingReadAccessTo: folder)

            win.orderFront(nil)
            windows.append(win)
            webViews.append(web)
        }
        onStatus?("Wallpaper active: \(folder.lastPathComponent)")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {}
}

// MARK: - App delegate

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let controller = WallpaperController()
    private var menu: NSMenu!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "display", accessibilityDescription: "Web Wallpaper")
            button.image?.isTemplate = true
            button.toolTip = "Web Wallpaper"
        }

        menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        controller.onStatus = { [weak self] status in
            self?.statusItem.button?.toolTip = status
        }

        if settings.wallpaperVisible, let url = resolveBookmark() {
            _ = url.startAccessingSecurityScopedResource()
            controller.start(folder: url)
        }
    }

    private var settings: Settings { Settings.shared }

    private func saveBookmark(for url: URL) {
        settings.folderBookmark = try? url.bookmarkData(options: .withSecurityScope,
                                                        includingResourceValuesForKeys: nil,
                                                        relativeTo: nil)
    }

    private func resolveBookmark() -> URL? { settings.resolveFolderBookmark() }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let choose = NSMenuItem(title: "Choose Website Folder…", action: #selector(chooseFolder), keyEquivalent: "")
        choose.target = self
        menu.addItem(choose)

        let visible = NSMenuItem(title: settings.wallpaperVisible ? "Hide Wallpaper" : "Show Wallpaper",
                                 action: #selector(toggleVisible), keyEquivalent: "")
        visible.target = self
        visible.state = settings.wallpaperVisible ? .on : .off
        menu.addItem(visible)

        let refresh = NSMenuItem(title: "Refresh Now", action: #selector(refreshNow), keyEquivalent: "r")
        refresh.target = self
        menu.addItem(refresh)

        let intervalMenu = NSMenu()
        for (label, seconds) in [("Every 5 s", 5), ("Every 15 s", 15), ("Every 30 s", 30),
                                 ("Every minute", 60), ("Every 5 minutes", 300),
                                 ("Every 15 minutes", 900), ("Every hour", 3600)] {
            let item = NSMenuItem(title: label, action: #selector(setInterval(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = seconds
            item.state = (seconds == settings.refreshSeconds) ? .on : .off
            intervalMenu.addItem(item)
        }
        let intervalParent = NSMenuItem(title: "Auto-Refresh", action: nil, keyEquivalent: "")
        intervalParent.submenu = intervalMenu
        menu.addItem(intervalParent)

        let reloadMode = NSMenuItem(title: "Reload Page to Refresh", action: #selector(toggleReload), keyEquivalent: "")
        reloadMode.target = self
        reloadMode.state = settings.reloadPage ? .on : .off
        menu.addItem(reloadMode)

        let login = NSMenuItem(title: "Start at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = isLoginItemEnabled() ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    // MARK: Actions

    @objc private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Use as Wallpaper"
        panel.message = "Pick the folder that contains index.html of your website"
        // Menu bar-only apps have no key window; activate so the panel can appear.
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else {
                NSApp.setActivationPolicy(.accessory)
                return
            }
            self?.saveBookmark(for: url)
            _ = url.startAccessingSecurityScopedResource()
            self?.settings.wallpaperVisible = true
            self?.controller.start(folder: url)
            NSApp.setActivationPolicy(.accessory)
        }
    }

    @objc private func toggleVisible() {
        settings.wallpaperVisible.toggle()
        if settings.wallpaperVisible {
            if let url = resolveBookmark() {
                _ = url.startAccessingSecurityScopedResource()
                controller.start(folder: url)
            } else {
                chooseFolder()
            }
        } else {
            controller.setVisible(false)
        }
    }

    @objc private func refreshNow() {
        controller.refreshNow()
    }

    @objc private func setInterval(_ sender: NSMenuItem) {
        guard let seconds = sender.representedObject as? Int else { return }
        settings.refreshSeconds = seconds
        controller.setVisible(settings.wallpaperVisible)
    }

    @objc private func toggleReload() {
        settings.reloadPage.toggle()
        controller.setVisible(settings.wallpaperVisible)
    }

    @objc private func toggleLogin() {
        if #available(macOS 13.0, *) {
            do {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                } else {
                    try SMAppService.mainApp.register()
                }
            } catch {
                NSSound.beep()
            }
        }
    }

    private func isLoginItemEnabled() -> Bool {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return false
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

// MARK: - Main

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()