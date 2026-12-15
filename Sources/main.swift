import AppKit

struct Preferences: Codable {
    var dark = false
    var compact = false
    var floating = true
    var scale = 1.0
    var origin: NSPoint?
    static let file = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent(".clickwheel-settings.json")
    static func read() -> Self {
        guard let data = try? Data(contentsOf:file), let settings = try? JSONDecoder().decode(Self.self,from:data),
              (0.7...1.6).contains(settings.scale) else { return Self() }
        return settings
    }
    func save() { try? JSONEncoder().encode(self).write(to:Self.file,options:.atomic) }
}

class ClickwheelDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    let player = PlayerView(frame:R(x:0,y:0,width:256,height:414))
    let panel = NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    let web = WebPlayer()
    let status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
    var preferences = Preferences.read()
    var saveTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel.title = "Clickwheel"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.contentView = player
        panel.animationBehavior = .none
        player.showMenu = { [weak self] point in
            guard let self else { return }
            self.menu().popUp(positioning:nil,at:point,in:self.player)
        }
        player.toggleCompact = { [weak self] in self?.compact() }
        status.button?.image = NSImage(systemSymbolName:"ipod",accessibilityDescription:"Clickwheel")
            ?? NSImage(systemSymbolName:"music.note",accessibilityDescription:"Clickwheel")
        status.button?.toolTip = "Clickwheel • Spotify player"
        let mainMenu = NSMenu()
        mainMenu.delegate = self
        status.menu = mainMenu
        apply(initial:true)
        panel.delegate = self
        panel.orderFrontRegardless()
        player.connect()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panel.orderFrontRegardless()
        return true
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) { apply() }

    func apply(initial: Bool = false, reset: Bool = false) {
        let face = Face(compact:preferences.compact,dark:preferences.dark)
        let scale = preferences.scale
        let visible = (reset ? NSScreen.main : panel.screen ?? NSScreen.main)?.visibleFrame ?? .zero
        let w = face.size.width*scale, h = face.size.height*scale
        let home = P(x:visible.maxX-w-24,y:visible.maxY-h-24)
        var point = initial ? (preferences.origin ?? home) : P(x:panel.frame.midX-w/2,y:panel.frame.maxY-h)
        if reset { point = home }
        let area = NSScreen.screens.first { $0.frame.contains(P(x:point.x+w/2,y:point.y+h/2)) }?.visibleFrame ?? visible
        point.x = max(area.minX,min(point.x,area.maxX-w))
        point.y = max(area.minY,min(point.y,area.maxY-h))
        panel.level = preferences.floating ? .floating : .normal
        panel.setFrame(R(x:point.x.rounded(),y:point.y.rounded(),width:w,height:h),display:false)
        player.configure(face,scale:scale)
        if !initial { save() }
    }

    func windowDidMove(_ notification: Notification) {
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval:0.4,repeats:false) { [weak self] _ in self?.save() }
    }

    func save() {
        preferences.origin = panel.frame.origin
        preferences.save()
    }
    func applicationWillTerminate(_ notification: Notification) { save() }

    func menuNeedsUpdate(_ menu: NSMenu) { _ = self.menu(menu) }

    func menu(_ menu: NSMenu = NSMenu()) -> NSMenu {
        menu.removeAllItems()
        @discardableResult func add(_ label: String,_ action: Selector,_ checked: Bool = false) -> NSMenuItem {
            let item = menu.addItem(withTitle:label,action:action,keyEquivalent:"")
            item.target = self
            item.state = checked ? .on : .off
            return item
        }
        if let song = player.player.track {
            let heading = menu.addItem(withTitle:String((song.title + " — " + song.artist).prefix(46)),action:nil,keyEquivalent:"")
            heading.isEnabled = false
            add(player.player.playing ? "Pause" : "Play",#selector(play))
            add("Previous Track",#selector(previous))
            add("Next Track",#selector(next))
        }
        if player.player.connection == .denied { add("Allow Spotify Control…",#selector(allow)) }
        add("Open Spotify",#selector(openSpotify))
        add("Open Web Player…",#selector(openWeb))
        if web.running { add("Stop Web Player",#selector(stopWeb)) }
        menu.addItem(.separator())
        add("Compact View",#selector(compact),preferences.compact)
        add("Keep on Top",#selector(pin),preferences.floating)
        add("Graphite Finish",#selector(finish),preferences.dark)
        let sizes = NSMenu()
        for n in [80,100,120,140] {
            let item = sizes.addItem(withTitle:"\(n)%",action:#selector(resize(_:)),keyEquivalent:"")
            item.target = self
            item.tag = n
            item.state = Int((preferences.scale*100).rounded()) == n ? .on : .off
        }
        menu.addItem(withTitle:"Size",action:nil,keyEquivalent:"").submenu = sizes
        menu.addItem(.separator())
        add(panel.isVisible ? "Hide Clickwheel" : "Show Clickwheel",#selector(toggle))
        add("Reset Position",#selector(reset))
        add("Quit Clickwheel",#selector(quit))
        return menu
    }

    @objc func openWeb() { web.open(player) }
    @objc func stopWeb() { web.stop() }
    @objc func resize(_ sender:NSMenuItem) { preferences.scale = Double(sender.tag)/100; apply() }
    @objc func toggle() { if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() } }
    @objc func finish() { preferences.dark.toggle(); apply() }
    @objc func compact() { preferences.compact.toggle(); apply() }
    @objc func pin() { preferences.floating.toggle(); apply() }
    @objc func reset() { apply(reset:true); panel.orderFrontRegardless() }
    @objc func play() { player.spotify.perform(.toggle) }
    @objc func previous() { player.spotify.perform(.previous) }
    @objc func next() { player.spotify.perform(.next) }
    @objc func openSpotify() { player.spotify.open() }
    @objc func allow() { player.spotify.settings() }
    @objc func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = ClickwheelDelegate()
app.delegate = delegate
app.run()
