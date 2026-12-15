# Clickwheel

A click-wheel controller for Spotify Desktop. See the current cover, track and time, turn the wheel for volume and press the center to seek. On Mac, Clickwheel floats over your other windows. On Mac and Windows, it can run in a local browser window.

![Silver Clickwheel showing volume and graphite Clickwheel showing the seek position](docs/wheel.png)

**Start with Spotify Desktop.** Sign in to your own account and play a song on this computer. Clickwheel uses that session. You never enter a Spotify password, developer key or client ID into Clickwheel. Spotify keeps playing the audio.

## Open the 3D player

Open [index.html](index.html) in a browser on Mac or Windows to try the offline demo. You can also serve the repository root with any static web server. Drag the case to rotate it, scroll to zoom, and click or turn the wheel to play and control the demo tracks.

| What you want | Mac | Windows |
| --- | --- | --- |
| Offline 3D demo | Open `index.html` | Open `index.html` |
| Live Spotify in 3D | Run `start-3d.command` | Use the Windows browser player for live Spotify |
| Live Spotify desktop controls | Run `start-mac.command` | Run `start-windows.cmd` to open the browser player |

For live controls, sign in to Spotify Desktop and play a track on the same computer. Follow the setup steps below for your platform.

## Quick start

Already cloned the repository? Open its folder and go straight to your platform below. Otherwise, run these commands.

```sh
git clone https://github.com/amanjaiswalofficial/clickwheel.git
cd clickwheel
```

### Mac

1. Use macOS 14 or later. Install the Xcode Command Line Tools if needed with `xcode-select --install`. Let the installer finish.
2. Double-click **start-mac.command** in Finder or run `./start-mac.command` in Terminal. The first run builds Clickwheel.app for your Mac. You can open Clickwheel.app directly on subsequent launches.
3. Accept the macOS Automation prompt for Spotify. Compare the title with the one in Spotify. Click the bottom of the wheel to pause, then again to resume.
4. Optionally choose **MENU → Open Web Player**. To close the local connection, choose **Stop Web Player**. The Mac menu bar icon also offers Show, Hide, Reset Position and Quit.

### Windows

1. Use Windows 11 or Windows 10 version 2004 or later. For a source checkout install the [Microsoft .NET 10 SDK](https://dotnet.microsoft.com/download/dotnet/10.0) and reopen your terminal. The SDK includes the build tools.
2. Double-click **start-windows.cmd** or run `.\start-windows.cmd` in PowerShell. The first build downloads NuGet packages. Leave the terminal open.
3. In the browser, check that the track title matches Spotify, then try pause and resume. Press **Ctrl+C** in the terminal to stop Clickwheel.

The Windows player uses the system media session published by the Spotify app. Windows must report the track timeline for seeking. Volume controls Spotify in the Windows audio mixer on the default output device. No other app's volume is changed.

## Optional prebuilt packages

These are local build outputs. If you downloaded GitHub’s source ZIP, follow Quick start above.

Extract the whole archive into a writable folder. Use only builds you trust.

| Download | Open | What happens |
| --- | --- | --- |
| Clickwheel-Mac-arm64.zip | Clickwheel.app on an Apple silicon Mac with macOS 14+ | Allow Clickwheel to control Spotify. The floating player appears near the top right. |
| Clickwheel-Windows-x64.zip | Clickwheel.exe on 64-bit Windows 10 version 2004+ or Windows 11 | A terminal opens and launches the player in your default browser. Keep the terminal open. |

Local builds are not notarized or publisher-signed for public distribution. If your operating system blocks a downloaded build, use the source instructions below. Windows support is experimental. The Windows project has been cross-compiled on a Mac and needs playback testing on Windows hardware.

## Clickwheel: The iPod in 2026

For live 3D controls on macOS, play a track in Spotify Desktop and double-click **start-3d.command**. It uses the Mac build tools above and Python 3 to prepare a separate local helper on port 18766. Keep Terminal open. Allow Spotify control if macOS asks. The floating app can stay closed. Press Control-C in Terminal to stop the helper.

Drag the metal case to rotate, scroll to zoom, and click Front or Back to snap into view. Turn the wheel to set volume, or press the center first to seek. Release to send the change. The top edge switch locks the controls.

Opening **index.html** directly runs an offline demo with synthesized music. It does not send commands to Spotify.

## Controls

| Gesture | Result |
| --- | --- |
| Turn the white or graphite wheel clockwise or counterclockwise | Raise or lower volume |
| Click the center | Enter seek mode. A diamond marks the position. |
| Turn in seek mode | Preview a time, then release to jump there. Click the center again or wait six seconds to return to volume. |
| Click or drag the progress bar | Jump directly within the song |
| Press left, right or bottom | Previous, next or play/pause |
| Double-click the display | Switch between full and compact views. Double-click again to restore the wheel. |
| Click MENU or right-click | Show options. MENU also leaves seek mode. |
| Drag the metal edge or display on Mac | Move the floating widget |

On the native Mac widget, put the pointer over the wheel, lift your finger, then trace a circle on the trackpad with one finger. The first part of the arc distinguishes a turn from ordinary pointer motion. You can also click and drag around the ring or use two-finger scrolling. In the browser, drag the wheel with the mouse or a touch screen. Use Space to toggle playback, arrow keys to skip, or M for the menu.

## Using the browser version

Start the player through the launcher above. The launcher pairs your browser with this computer. The browser's **Install app** button offers installation or browser-specific instructions. An installed window still needs the local helper. Reopen through the launcher after a restart to reconnect.

Opening `web/index.html` by itself or hosting the files on a static website cannot control desktop Spotify. The player runs on the same computer as the music. There is no account server, shared listening feed or phone remote.

## Troubleshooting

| Symptom | Try this |
| --- | --- |
| No track or controls unavailable | Start a regular music track in the Spotify desktop app on this device. The Spotify browser tab alone won't work. |
| Mac permission denied | Open System Settings → Privacy & Security → Automation → Clickwheel and allow Spotify. A rebuild may trigger a new prompt. |
| Lost wheel or hidden window | Double-click the album art. On Mac, use the menu bar icon to show Clickwheel or reset its position. |
| Reconnect Clickwheel | Choose Open Web Player again on Mac. On Windows close the old terminal and relaunch. Use the same browser profile for the installed window. |
| Port 18765 is busy | Stop the other Clickwheel instance before starting another. |
| Windows has no volume or seeking | Check the Windows media controls and volume mixer while Spotify plays locally. Some devices expose only basic transport controls. |

## Privacy and development

The helper listens on `127.0.0.1:18765` only. It checks the browser origin and a random per-launch key for playback requests. Keep the initial launch link private. The browser stores the pairing key and finish locally. Stopping the helper invalidates the key. Mac artwork loads from Spotify's image service. Clickwheel keeps no listening history. The Mac saves layout preferences beside the app in `.clickwheel-settings.json`.

- `Sources/` contains the Swift/AppKit widget, Spotify integration and Mac web helper.
- `Windows/` contains the .NET helper using Windows media sessions and [NAudio](https://github.com/naudio/NAudio).
- `web/` contains the shared browser UI. There is no JavaScript build step.
- `Tests/` contains the Mac rendering, gesture, hit target and timing checks.

Quit Clickwheel before updating. Run `git pull` and start the launcher again. To run the Mac checks use `./build.command --test`. To build the Windows helper use `dotnet build Windows/Clickwheel.csproj -c Release`. See [release checks](docs/TESTING.md) for manual tests and packaging.

Clickwheel is an independent project. Apple and Spotify do not sponsor it.
