import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var controller: NotchController?
    var standby: StandbyController?
    var lockScreen: LockScreenController?
    var settings: SettingsWindowController?
    var onboarding: OnboardingWindowController?
    var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Sekali saja: matikan garis tepi & cahaya tepi pill (bisa dinyalakan lagi di Pengaturan > Umum)
        let d = UserDefaults.standard
        if !d.bool(forKey: "migratedNoOutline") {
            d.set(false, forKey: "contrastOutline")
            d.set(false, forKey: "accentGlow")
            d.set(true, forKey: "migratedNoOutline")
        }
        controller = NotchController()
        if let m = controller?.model {
            standby = StandbyController(model: m)
            settings = SettingsWindowController(
                model: m, standby: standby,
                actions: SettingsActions(
                    showStandbyNow: { [weak self] in self?.standby?.toggle() },
                    installSaver: { [weak self] in self?.installSaver() },
                    requestBrowserAccess: { [weak self] in self?.requestBrowserAccess() },
                    previewAirPods: { [weak self] in self?.controller?.model.previewDevice() },
                    showOnboarding: { [weak self] in self?.onboarding?.show() },
                    startSaverNow: { [weak self] in self?.startSaverNow() },
                    previewLockScreen: { [weak self] in self?.lockScreen?.preview() }))
            lockScreen = LockScreenController(model: m)
        }
        onboarding = OnboardingWindowController { [weak self] in
            self?.controller?.model.enablePermissionedServices()
        }
        if !OnboardingState.completed { onboarding?.show() }
        setupStatusItem()
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in self?.controller?.repositionForScreen() }
    }

    // MARK: Menu bar (ringkas: Layar, Versi, Pengaturan, Keluar)
    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = MenuBarIcon.make()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        rebuildMenu(menu)
    }

    func menuNeedsUpdate(_ menu: NSMenu) { rebuildMenu(menu) }

    private func symbol(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }

    private func add(_ menu: NSMenu, _ title: String, _ symbolName: String?, _ action: Selector, key: String = "") {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
        it.target = self
        if let s = symbolName { it.image = symbol(s) }
        menu.addItem(it)
    }

    private func rebuildMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        // Ringkas seperti Alcove: Layar > , Versi, Pengaturan, Keluar
        let displayItem = NSMenuItem(title: "Layar", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        let current = Pref.string("displayChoice", "auto")
        sub.addItem(displayEntry("Otomatis (layar dengan notch)", "auto", current, "laptopcomputer"))
        sub.addItem(displayEntry("Layar Utama", "main", current, "display"))
        sub.addItem(.separator())
        for s in NSScreen.screens {
            let builtin = (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID)
                .map { CGDisplayIsBuiltin($0) != 0 } ?? false
            sub.addItem(displayEntry(s.localizedName, "name:" + s.localizedName, current,
                                     builtin ? "laptopcomputer" : "display"))
        }
        displayItem.submenu = sub
        menu.addItem(displayItem)

        menu.addItem(.separator())
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let ver = NSMenuItem(title: "Versi \(version)", action: nil, keyEquivalent: "")
        ver.isEnabled = false
        menu.addItem(ver)
        add(menu, "Pengaturan\u{2026}", nil, #selector(openSettings), key: ",")
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Keluar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func displayEntry(_ title: String, _ value: String, _ current: String, _ symbolName: String) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: #selector(chooseDisplay(_:)), keyEquivalent: "")
        it.target = self
        it.image = symbol(symbolName)
        it.representedObject = value
        it.state = (current == value) ? .on : .off
        return it
    }

    private func sourceIcon(_ name: String) -> NSImage? {
        let ids = ["Spotify": "com.spotify.client", "Music": "com.apple.Music", "Chrome": "com.google.Chrome",
                   "Safari": "com.apple.Safari", "Dia": "company.thebrowser.dia", "Edge": "com.microsoft.edgemac"]
        guard let id = ids[name], let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        let img = NSWorkspace.shared.icon(forFile: url.path)
        img.size = NSSize(width: 16, height: 16)
        return img
    }

    @objc private func menuPlayPause() { controller?.model.media("playpause") }
    @objc private func menuNext() { controller?.model.media("next track") }
    @objc private func menuPrevious() { controller?.model.media("previous track") }
    @objc private func menuShuffle() { controller?.model.toggleShuffle() }
    @objc private func menuShowSource() { controller?.model.showSource() }
    @objc private func openSettings() { settings?.show() }

    @objc private func chooseDisplay(_ sender: NSMenuItem) {
        if let v = sender.representedObject as? String { UserDefaults.standard.set(v, forKey: "displayChoice") }
    }

    /// Menjalankan screen saver yang sedang dipilih (pilih "NotchIsland Standby"). Kalau kata sandi diminta
    /// segera setelah screen saver dimulai, ini sama dengan mengunci layar sambil menampilkan lagu.
    private func startSaverNow() {
        let url = URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app")
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }

    private func installSaver() {
        NSApp.activate(ignoringOtherApps: true)
        if let url = Bundle.main.url(forResource: "NotchIslandStandby", withExtension: "saver") {
            NSWorkspace.shared.open(url)   // macOS menawarkan "Install"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                if let pane = URL(string: "x-apple.systempreferences:com.apple.ScreenSaver-Settings.extension") {
                    NSWorkspace.shared.open(pane)
                }
            }
        } else {
            let a = NSAlert()
            a.messageText = "Screen saver belum ada di dalam aplikasi"
            a.informativeText = "Build ulang dengan ./build_dmg.sh (butuh Xcode / Command Line Tools), atau jalankan ./build_saver.sh lalu buka build/NotchIslandStandby.saver."
            a.runModal()
        }
    }

    private func requestBrowserAccess() {
        NSApp.activate(ignoringOtherApps: true)
        var lines: [String] = []
        for b in Browser.allCases {
            if !BrowserMedia.isInstalled(b) { lines.append("\u{2022} \(b.name): tidak terpasang"); continue }
            if !BrowserMedia.isRunningPublic(b) { lines.append("\u{2022} \(b.name): belum berjalan \u{2014} buka dulu, lalu ulangi"); continue }
            let st = BrowserMedia.permissionStatus(b, ask: true)
            switch st {
            case 0: lines.append("\u{2022} \(b.name): diizinkan \u{2713}")
            case -1743: lines.append("\u{2022} \(b.name): DITOLAK \u{2014} aktifkan di Pengaturan > Privasi > Automation")
            default: lines.append("\u{2022} \(b.name): status \(st)")
            }
        }
        lines.append("")
        lines.append("Agar musik di browser terdeteksi, aktifkan juga:")
        lines.append("\u{2022} Safari: Pengaturan > Lanjutan > centang fitur pengembang web, lalu menu Pengembang > Izinkan JavaScript dari Apple Events")
        lines.append("\u{2022} Chrome / Dia: menu Lihat > Pengembang > Izinkan JavaScript dari Apple Events")
        let alert = NSAlert()
        alert.messageText = "Akses browser"
        alert.informativeText = lines.joined(separator: "\n")
        alert.addButton(withTitle: "Selesai")
        alert.addButton(withTitle: "Buka Pengaturan Automation")
        if alert.runModal() == .alertSecondButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }
}
