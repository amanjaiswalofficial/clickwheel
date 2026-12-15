import AppKit

struct Track: Equatable {
    var title: String
    var artist: String
    var album: String
    var artwork: String
    var duration: Double
}

enum Connection: Equatable {
    case connecting, closed, denied, empty, offline, ready
}

struct Playback {
    var connection = Connection.connecting
    var track: Track?
    var playing = false
    var volume = 0
    var position = 0.0
    var measured = ProcessInfo.processInfo.systemUptime

    func elapsed(at now: Double = ProcessInfo.processInfo.systemUptime) -> Double {
        let advance = playing ? max(0, now - measured) : 0
        return max(0, min(position + advance, track?.duration ?? 0))
    }

    static func time(_ seconds: Double) -> String {
        let s = Int(max(0, seconds))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

enum Command {
    case toggle, previous, next
    case seek(Double), volume(Int)
}

// The codes are from the scripting dictionary in Spotify.app. Address the running
// process so polling can never start Spotify or bring it to the foreground.
private typealias AE = NSAppleEventDescriptor
private func code(_ s: String) -> UInt32 {
    precondition(s.utf8.count == 4)
    return s.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
}

private struct SpotifyEvents {
    let pid: pid_t

    private func reference(_ key: String, in parent: AE? = nil) -> AE {
        let object = AE.record()
        object.setDescriptor(AE(typeCode: code("prop")), forKeyword: code("want"))
        object.setDescriptor(AE(enumCode: code("prop")), forKeyword: code("form"))
        object.setDescriptor(AE(typeCode: code(key)), forKeyword: code("seld"))
        object.setDescriptor(parent ?? AE.null(), forKeyword: code("from"))
        return object.coerce(toDescriptorType: code("obj "))!
    }

    @discardableResult
    private func send(_ suite: String, _ action: String, object: AE? = nil, value: AE? = nil) throws -> AE {
        let event = AE(eventClass: code(suite), eventID: code(action),
                       targetDescriptor: AE(processIdentifier: pid), returnID: -1, transactionID: 0)
        if let object { event.setParam(object, forKeyword: code("----")) }
        if let value { event.setParam(value, forKeyword: code("data")) }
        let result = try event.sendEvent(options: [.waitForReply, .canInteract], timeout: 2)
        if let error = result.paramDescriptor(forKeyword: code("errn")), error.int32Value != 0 {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(error.int32Value))
        }
        return result.paramDescriptor(forKeyword: code("----")) ?? AE.null()
    }

    func execute(_ command: Command) throws {
        switch command {
        case .toggle: try send("spfy", "PlPs")
        case .next: try send("spfy", "Next")
        case .previous: try send("spfy", "Prev")
        case .seek(let seconds):
            try send("core", "setd", object: reference("pPos"), value: AE(double: max(0, seconds)))
        case .volume(let value):
            try send("core", "setd", object: reference("pVol"), value: AE(int32: Int32(min(100, max(0, value)))))
        }
    }

    func read(cached: Track?) throws -> Playback {
        func get(_ key: String, _ parent: AE? = nil) throws -> AE {
            try send("core", "getd", object: reference(key, in: parent))
        }
        let state = try get("pPlS").enumCodeValue
        guard state != code("kPSS") else { return Playback(connection: .empty) }
        let current = reference("pTrk")
        func string(_ key: String) -> String {
            guard let field = try? get(key, current), field.descriptorType != code("msng") else { return "" }
            return field.stringValue ?? ""
        }
        let title = string("pnam")
        guard !title.isEmpty else { return Playback(connection: .empty) }
        let artist = string("pArt")
        let album = string("pAlb")
        var track: Track
        if let cached, cached.title == title, cached.artist == artist, cached.album == album,
           !cached.artwork.isEmpty, cached.duration > 0 {
            track = cached
        } else {
            // Spotify returns milliseconds for duration, seconds for player position.
            let ms = (try? get("pDur", current).int32Value) ?? 0
            track = Track(title: title, artist: artist, album: album,
                          artwork: string("aUrl"), duration: max(0, Double(ms) / 1000))
        }
        let volume = Int((try? get("pVol").int32Value) ?? 0)
        let position = (try? get("pPos").doubleValue) ?? 0
        return Playback(connection: .ready, track: track, playing: state == code("kPSP"),
                        volume: min(100, max(0, volume)), position: position.isFinite ? position : 0)
    }
}

final class Spotify {
    static let bundleID = "com.spotify.client"
    private let queue = DispatchQueue(label: "Clickwheel.Spotify")
    private var busy = false
    private var pending = false
    private var playing: Playback = Playback()
    private var timer: Timer?
    var receive: ((Playback) -> Void)?

    func start() {
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(changed),
            name: .init("com.spotify.client.PlaybackStateChanged"), object: nil)
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(self, selector: #selector(appChanged), name: name, object: nil)
        }
        refresh()
    }

    @objc private func appChanged(_ note: Notification) {
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        if app?.bundleIdentifier == Self.bundleID { changed() }
    }

    @objc private func changed() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self.refresh() }
    }

    private var client: SpotifyEvents? {
        NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).first.map {
            SpotifyEvents(pid: $0.processIdentifier)
        }
    }

    func refresh() {
        if busy { pending = true; return }
        timer?.invalidate()
        guard let client else { publish(Playback(connection: .closed)); return }
        busy = true
        let cached = playing.track
        queue.async {
            let result: Playback
            do { result = try client.read(cached: cached) }
            catch {
                let n = (error as NSError).code
                result = Playback(connection: n == -1743 || n == -1744 ? .denied : .offline)
            }
            DispatchQueue.main.async { self.publish(result) }
        }
    }

    private func publish(_ result: Playback) {
        busy = false
        playing = result
        receive?(result)
        if pending { pending = false; refresh(); return }
        let seconds = result.connection == .denied ? 12.0 : (result.playing ? 2.0 : 4.0)
        timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in self?.refresh() }
        timer?.tolerance = 0.25
    }

    func perform(_ command: Command) {
        guard let client else { open(); return }
        queue.async {
            try? client.execute(command)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { self.refresh() }
        }
    }

    func open() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        } else {
            NSWorkspace.shared.open(URL(string: "https://www.spotify.com/download/mac/")!)
        }
    }

    func settings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
    }
}

final class Artwork {
    private let session = URLSession(configuration: .ephemeral)
    private var task: URLSessionDataTask?
    private var key: String?
    private var retry = Date.distantPast
    private(set) var image: NSImage?

    func load(_ address: String, onChange: @escaping () -> Void) {
        guard key != address || (image == nil && task == nil && Date() >= retry) else { return }
        task?.cancel()
        task = nil
        key = address
        image = nil
        retry = Date().addingTimeInterval(30)
        guard let url = URL(string: address), url.scheme == "https" else { return }
        task = session.dataTask(with: url) { [weak self] data, _, _ in
            DispatchQueue.main.async {
                guard let self, self.key == address else { return }
                self.task = nil
                if let data, let cover = NSImage(data: data), cover.isValid {
                    self.image = cover
                    onChange()
                }
            }
        }
        task?.resume()
    }
}
