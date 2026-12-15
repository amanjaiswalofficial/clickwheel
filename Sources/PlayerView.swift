import AppKit
import IOKit.ps

func batteryLevel() -> Int? {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
    for item in sources {
        guard let details = IOPSGetPowerSourceDescription(info,item)?.takeUnretainedValue() as? [String:Any],
              details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
              let level = details[kIOPSCurrentCapacityKey] as? Int,
              let capacity = details[kIOPSMaxCapacityKey] as? Int, capacity > 0 else { continue }
        return min(100,max(0,level * 100 / capacity))
    }
    return nil
}

final class PlayerView: NSView {
    let spotify = Spotify()
    let artwork = Artwork()
    var player = Playback()
    var face = Face()
    var showMenu: ((P) -> Void)?
    var toggleCompact: (() -> Void)?
    private var shell: NSImage?
    private var pressed: Button?
    private var origin = P.zero
    private var screenOrigin = P.zero
    private var windowOrigin = P.zero
    private var moved = false
    private var seek: Double?
    private(set) var seeking = false
    private var modeTimer: Timer?
    private var scrollCommit: Timer?
    private var touch: TouchCircle?
    private var gesture: WheelGesture?
    private var lastHaptic = 0.0
    private let ringRect = R(x:30,y:202,width:196,height:196)
    private var volume: Double?
    private var volumeTimer: Timer?
    private var volumeCommit: Timer?
    private var ticker: Timer?
    private var battery = batteryLevel()
    private var lastCheck = Date()
    private var scrollStart: Date?
    private var marquee: Timer?
    private var offset: CGFloat = 0
    private var tracking: NSTrackingArea?

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func connect() {
        allowedTouchTypes = [.indirect]
        spotify.receive = { [weak self] result in
            guard let self else { return }
            let changed = self.player.track != result.track
            self.player = result
            if changed {
                self.returnToPlayback()
                self.stopMarquee()
            }
            self.artwork.load(result.track?.artwork ?? "") { [weak self] in self?.refreshLCD() }
            if Date().timeIntervalSince(self.lastCheck) > 60 {
                self.lastCheck = Date()
                self.battery = batteryLevel()
            }
            let description = result.track.map { [$0.title, $0.artist, $0.album].joined(separator:"\n") }
            self.toolTip = description.map { $0 + "\n\nTurn for volume • Center for seeking • Double-click display for compact view" }
            self.setAccessibilityLabel(description ?? "Spotify player")
            self.refreshLCD()
        }
        spotify.start()
        ticker = Timer.scheduledTimer(withTimeInterval:0.5,repeats:true) { [weak self] _ in
            guard let self, self.player.playing, self.window?.isVisible == true else { return }
            self.refreshLCD()
        }
    }

    func configure(_ newFace: Face, scale: CGFloat) {
        returnToPlayback()
        face = newFace
        frame.size = NSSize(width:face.size.width*scale,height:face.size.height*scale)
        bounds = R(origin:.zero,size:face.size)
        shell = nil
        needsDisplay = true
        window?.invalidateShadow()
    }

    private func refreshLCD() {
        setNeedsDisplay(Face.lcd)
        if !face.compact { setNeedsDisplay(R(x:83,y:255,width:90,height:90)) }
    }

    override func draw(_ dirtyRect: NSRect) {
        if shell == nil {
            let copy = face
            shell = NSImage(size:face.size,flipped:true) { _ in copy.shell(); return true }
        }
        shell?.draw(in: bounds, from:.zero, operation:.sourceOver, fraction:1, respectFlipped:true, hints:nil)
        if pressed == .center { face.drawCenter(true) }
        if dirtyRect.intersects(ringRect) {
            face.trackingWheel(player,gesture:gesture,seek:seek,volume:volume.map { Int($0.rounded()) },seeking:seeking)
        }
        if dirtyRect.intersects(Face.lcd) {
            face.display(player, image:artwork.image, battery:battery, volume:volume.map { Int($0.rounded()) },
                         seek:seek, offset:offset, seeking:seeking)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect:Face.lcd,options:[.mouseEnteredAndExited,.activeAlways],owner:self,userInfo:nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard player.track != nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        stopMarquee()
        scrollStart = Date()
        marquee = Timer.scheduledTimer(withTimeInterval:1/30,repeats:true) { [weak self] t in
            guard let self, let start = self.scrollStart else { t.invalidate(); return }
            let elapsed = Date().timeIntervalSince(start)
            self.offset = max(0, elapsed-0.65)*26
            self.refreshLCD()
            if elapsed > 24 { t.invalidate() }
        }
    }

    private func stopMarquee() {
        marquee?.invalidate()
        scrollStart = nil
        offset = 0
        refreshLCD()
    }

    override func mouseExited(with event: NSEvent) { stopMarquee() }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds,cursor:.openHand)
        if !face.compact { addCursorRect(R(x:32,y:204,width:192,height:192),cursor:.pointingHand) }
        addCursorRect(Face.rail.insetBy(dx:-4,dy:-6),cursor:.pointingHand)
    }

    private func actionForScreen() {
        switch player.connection {
        case .denied: spotify.settings()
        case .offline, .connecting: spotify.refresh()
        default: spotify.open()
        }
    }

    private func returnToPlayback() {
        modeTimer?.invalidate()
        scrollCommit?.invalidate()
        seek = nil
        seeking = false
        gesture = nil
        touch = nil
        volume = nil
        needsDisplay = true
    }

    private func scheduleReturn() {
        modeTimer?.invalidate()
        modeTimer = Timer.scheduledTimer(withTimeInterval:6,repeats:false) { [weak self] _ in
            self?.returnToPlayback()
        }
    }

    func toggleSeek() {
        guard let song = player.track, song.duration > 0 else { actionForScreen(); return }
        if seeking { finishSeek(); returnToPlayback(); return }
        volume = nil
        seeking = true
        scheduleReturn()
        refreshLCD()
    }

    private func wheel(at point: P) -> WheelGesture? {
        guard let song = player.track else { return nil }
        if seeking { return WheelGesture(point:point,elapsed:seek ?? player.elapsed(),duration:song.duration) }
        return WheelGesture(point:point,elapsed:volume ?? Double(player.volume),duration:100,isVolume:true)
    }

    private func turn(to point: P) {
        guard var wheel = gesture else { return }
        let before = wheel.target
        wheel.update(point)
        gesture = wheel
        guard wheel.active else { return }
        if wheel.isVolume {
            changeVolume(wheel.target - (volume ?? Double(player.volume)))
        } else {
            modeTimer?.invalidate()
            scrollCommit?.invalidate()
            seek = wheel.target
        }
        let now = ProcessInfo.processInfo.systemUptime
        let tick = wheel.isVolume ? 5.0 : 15.0
        if Int(before/tick) != Int(wheel.target/tick), now-lastHaptic > 0.09 {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment,performanceTime:.now)
            lastHaptic = now
        }
        setNeedsDisplay(ringRect)
        refreshLCD()
    }

    private func endTurn(cancelled: Bool = false) {
        let active = gesture?.active == true
        gesture = nil
        guard active else { return }
        if cancelled { seek = nil }
        else if seeking { finishSeek() }
        if seeking { scheduleReturn() }
        setNeedsDisplay(ringRect)
        refreshLCD()
    }

    // Only subscribe to touches delivered to Clickwheel. Start a circle with the
    // pointer on the wheel. Ordinary pointer movement and scrolling stay free.
    override func touchesBegan(with event: NSEvent) {
        let fingers = event.touches(matching:.touching,in:self)
        guard fingers.count == 1, let finger = fingers.first, !face.compact,
              pressed == nil, player.track != nil else {
            if touch != nil { touch = nil; endTurn(cancelled:true) }
            return
        }
        let point = convert(event.locationInWindow,from:nil)
        guard hypot(point.x-128,point.y-300) <= 96 else { return }
        touch = TouchCircle(finger.wheelPoint)
    }

    override func touchesMoved(with event: NSEvent) {
        let fingers = event.touches(matching:.touching,in:self)
        guard fingers.count == 1, pressed == nil, let finger = fingers.first,
              let point = touch?.sample(finger.wheelPoint) else { return }
        if gesture == nil { gesture = wheel(at:point) }
        turn(to:point)
    }

    override func touchesEnded(with event: NSEvent) {
        guard touch != nil else { return }
        touch = nil
        endTurn()
    }

    override func touchesCancelled(with event: NSEvent) {
        guard touch != nil else { return }
        touch = nil
        endTurn(cancelled:true)
    }

    private func finishSeek() {
        guard let position = seek else { return }
        player.position = position
        player.measured = ProcessInfo.processInfo.systemUptime
        seek = nil
        spotify.perform(.seek(position))
    }

    override func mouseDown(with event: NSEvent) {
        if touch != nil { touch = nil; endTurn() }
        if scrollCommit?.isValid == true { scrollCommit?.invalidate(); finishSeek() }
        origin = convert(event.locationInWindow, from:nil)
        screenOrigin = NSEvent.mouseLocation
        windowOrigin = window?.frame.origin ?? .zero
        moved = false
        pressed = face.button(at:origin)
        if pressed == .scrub {
            guard let song = player.track, song.duration > 0 else { pressed = .screen; return }
            modeTimer?.invalidate()
            volume = nil
            seek = Face.fraction(origin) * song.duration
        }
        gesture = nil
        if let key = pressed, [Button.back,.next,.play,.menu].contains(key) {
            gesture = wheel(at:origin)
            modeTimer?.invalidate()
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from:nil)
        let dx = NSEvent.mouseLocation.x-screenOrigin.x, dy = NSEvent.mouseLocation.y-screenOrigin.y
        if hypot(dx,dy) < 3 && !moved && pressed != .scrub { return }
        moved = true
        switch pressed {
        case .drag, .screen:
            window?.setFrameOrigin(P(x:windowOrigin.x+dx,y:windowOrigin.y+dy))
        case .scrub:
            seek = Face.fraction(point) * (player.track?.duration ?? 0)
            refreshLCD()
        case .menu, .play, .next, .back:
            turn(to:point)
        default: break
        }
    }

    override func mouseUp(with event: NSEvent) {
        let key = pressed
        pressed = nil
        needsDisplay = true
        if key == .scrub { finishSeek(); if seeking { scheduleReturn() }; return }
        let turning = gesture?.active == true
        endTurn()
        if seeking { scheduleReturn() }
        guard !turning, !moved else { return }
        switch key {
        case .screen, .drag:
            NSObject.cancelPreviousPerformRequests(withTarget:self, selector:#selector(compactClick), object:nil)
            if event.clickCount == 2 { toggleCompact?() }
            else if player.track == nil { actionForScreen() }
            else if face.compact && event.clickCount == 1 {
                perform(#selector(compactClick), with:nil, afterDelay:NSEvent.doubleClickInterval)
            }
        case .center: toggleSeek()
        case .menu: if seeking { returnToPlayback() } else { showMenu?(origin) }
        case .back, .next, .play:
            if player.connection == .denied || player.connection == .closed { actionForScreen() }
            else { spotify.perform(key == .back ? .previous : (key == .next ? .next : .toggle)) }
        default: break
        }
    }

    @objc private func compactClick() { if face.compact { spotify.perform(.toggle) } }

    override func rightMouseDown(with event: NSEvent) { showMenu?(convert(event.locationInWindow,from:nil)) }

    override func scrollWheel(with event: NSEvent) {
        guard event.momentumPhase.isEmpty, pressed == nil, gesture?.active != true else { return }
        let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY / 6 : event.scrollingDeltaY * 3
        guard delta != 0 else { return }
        if seeking, let song = player.track {
            seek = min(max(0,song.duration-0.1),max(0,(seek ?? player.elapsed()) + delta))
            refreshLCD()
            scrollCommit?.invalidate()
            scrollCommit = Timer.scheduledTimer(withTimeInterval:0.24,repeats:false) { [weak self] _ in self?.finishSeek() }
            scheduleReturn()
        } else { changeVolume(delta) }
    }

    private func changeVolume(_ delta: Double) {
        guard player.track != nil else { return }
        let new = min(100,max(0,(volume ?? Double(player.volume)) + delta))
        volume = new
        refreshLCD()
        if volumeCommit?.isValid != true {
            volumeCommit = Timer.scheduledTimer(withTimeInterval:0.085,repeats:false) { [weak self] _ in
                guard let self, let value = self.volume else { return }
                self.spotify.perform(.volume(Int(value.rounded())))
            }
        }
        volumeTimer?.invalidate()
        volumeTimer = Timer.scheduledTimer(withTimeInterval:1.35,repeats:false) { [weak self] _ in
            self?.volume = nil
            self?.refreshLCD()
        }
    }
}
