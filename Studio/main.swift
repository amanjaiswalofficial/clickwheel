import AppKit

// The 3D browser helper has no floating window or menu bar item.
final class PlayerView {
    let spotify = Spotify()
    var player = Playback()
}
func batteryLevel() -> Int? { nil }
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let player = PlayerView()
let server = WebPlayer()
player.spotify.receive = { player.player = $0 }
if !CommandLine.arguments.contains("--check") { player.spotify.start() }
server.open(player)
app.run()
