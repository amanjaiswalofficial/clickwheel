import AppKit
import Network

// One short HTTP request per connection. Only the bundled files and the
// current player's small set of commands are available.
final class WebPlayer {
    #if STUDIO
    private static let port: NWEndpoint.Port = 18766
    #else
    private static let port: NWEndpoint.Port = 18765
    #endif
    private static let host = "127.0.0.1:\(port.rawValue)"
    private var listener: NWListener?
    private var secret = ""
    private weak var player: PlayerView?
    private var connections = Set<ObjectIdentifier>()
    var running: Bool { listener != nil }

    func open(_ player: PlayerView) {
        self.player = player
        if running { show(); return }
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host:"127.0.0.1",port:Self.port)
        params.acceptLocalOnly = true
        params.allowLocalEndpointReuse = true
        do {
            let server = try NWListener(using:params)
            listener = server
            secret = UUID().uuidString + UUID().uuidString
            server.newConnectionHandler = { [weak self] c in self?.accept(c) }
            server.stateUpdateHandler = { [weak self,weak server] state in
                guard let self, self.listener === server else { return }
                switch state {
                case .ready: self.show()
                case .failed(let error): self.failure(error)
                default: break
                }
            }
            server.start(queue:.main)
        } catch { failure(error) }
    }

    private func show() {
        #if STUDIO
        if CommandLine.arguments.contains("--check") {
            Task {
                for path in ["/","/three.js","/studio.js","/state"] {
                    var request = URLRequest(url:URL(string:"http://"+Self.host+path)!)
                    if path == "/state" {
                        request.httpMethod = "POST"
                        request.setValue("http://"+Self.host,forHTTPHeaderField:"Origin")
                        request.setValue(secret,forHTTPHeaderField:"X-Clickwheel")
                    }
                    guard let (data,response) = try? await URLSession.shared.data(for:request),
                          (response as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty else { exit(1) }
                    print("Passed",path)
                }
                exit(0)
            }
            return
        }
        #endif
        if let url = URL(string:"http://\(Self.host)/#\(secret)") { NSWorkspace.shared.open(url) }
    }

    private func failure(_ error: Error) {
        stop()
        #if STUDIO
        print("Unable to open port 18766. Close the other Studio window and try again.",error)
        exit(1)
        #else
        let alert = NSAlert()
        alert.messageText = "Couldn’t start the web player"
        alert.informativeText = "Clickwheel needs local port \(Self.port.rawValue). \(error.localizedDescription)"
        alert.runModal()
        #endif
    }

    func stop() {
        listener?.cancel()
        listener = nil
        secret = ""
    }

    private func accept(_ connection:NWConnection) {
        guard running, connections.count < 24 else { connection.cancel(); return }
        let id = ObjectIdentifier(connection)
        connections.insert(id)
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: self?.connections.remove(id)
            default: break
            }
        }
        connection.start(queue:.main)
        DispatchQueue.main.asyncAfter(deadline:.now()+5) { [weak connection] in connection?.cancel() }
        read(connection,Data())
    }

    private func read(_ connection:NWConnection, _ prefix:Data) {
        connection.receive(minimumIncompleteLength:1,maximumLength:8192) { [weak self] chunk,_,done,error in
            guard let self, self.running, let chunk, error == nil else { connection.cancel(); return }
            let data = prefix + chunk
            guard data.count <= 16384 else { connection.cancel(); return }
            if let end = data.range(of:Data("\r\n\r\n".utf8)) {
                let raw = String(decoding:data[..<end.lowerBound],as:UTF8.self)
                let (status,mime,body) = self.route(raw)
                let headers = [
                    "HTTP/1.1 \(status)", "Content-Type: \(mime)", "Content-Length: \(body.count)",
                    "Connection: close", "Cache-Control: no-store", "X-Content-Type-Options: nosniff",
                    "Referrer-Policy: no-referrer", "Cross-Origin-Resource-Policy: same-origin",
                    "Content-Security-Policy: default-src 'self'; img-src 'self' https://*.scdn.co https://*.spotifycdn.com; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'"
                ].joined(separator:"\r\n")
                connection.send(content:Data((headers+"\r\n\r\n").utf8)+body,
                                completion:.contentProcessed { _ in connection.cancel() })
            } else if done { connection.cancel() }
            else { self.read(connection,data) }
        }
    }

    private func route(_ request:String) -> (String,String,Data) {
        let blocked = ("403 Forbidden","text/plain",Data())
        let lines = request.components(separatedBy:"\r\n")
        let first = lines[0].components(separatedBy:" ")
        guard first.count == 3 else { return blocked }
        var headers = [String:String]()
        for line in lines.dropFirst() {
            let fields = line.split(separator:":",maxSplits:1)
            guard fields.count == 2 else { continue }
            let name = fields[0].lowercased()
            if headers[name] != nil { return blocked }
            headers[name] = fields[1].trimmingCharacters(in:.whitespaces)
        }
        guard headers["host"] == Self.host, headers["transfer-encoding"] == nil,
              (headers["content-length"] ?? "0") == "0" else { return blocked }
        let path = first[1]
        let files = ["/three.js":"text/javascript", "/studio.js":"text/javascript", "/":"text/html; charset=utf-8", "/app.js":"text/javascript", "/app.css":"text/css",
                     "/icon.png":"image/png", "/icon-256.png":"image/png","/silver.png":"image/png",
                     "/graphite.png":"image/png", "/app.webmanifest":"application/manifest+json"]
        if first[0] == "GET", let mime = files[path],
           let resource = Bundle.main.resourceURL?.appendingPathComponent("web")
            .appendingPathComponent(path == "/" ? "index.html" : String(path.dropFirst())),
           let data = try? Data(contentsOf:resource) { return ("200 OK",mime,data) }
        guard first[0] == "POST", headers["origin"] == "http://"+Self.host,
              !secret.isEmpty, headers["x-clickwheel"] == secret, let player else { return blocked }
        let playback = player.player
        let song = playback.track
        switch path {
        case "/state":
            let info: [String:Any] = ["state":String(describing:playback.connection),
                "playing":playback.playing, "position":playback.elapsed(), "volume":playback.volume,
                "title":song?.title ?? "", "artist":song?.artist ?? "", "album":song?.album ?? "",
                "duration":song?.duration ?? 0, "artwork":song?.artwork ?? "", "battery":batteryLevel() ?? -1]
            return ("200 OK","application/json",(try? JSONSerialization.data(withJSONObject:info)) ?? Data())
        case "/open": player.spotify.open()
        case "/toggle": player.spotify.perform(.toggle)
        case "/previous": player.spotify.perform(.previous)
        case "/next": player.spotify.perform(.next)
        case "/seek", "/volume":
            guard let song, let raw = headers["x-value"], let value = Double(raw), value.isFinite,
                  value >= 0, value <= (path == "/volume" ? 100 : song.duration) else { return blocked }
            player.spotify.perform(path == "/volume" ? .volume(Int(value.rounded())) : .seek(value))
        default: return blocked
        }
        return ("204 No Content","text/plain",Data())
    }
}
