# Release checks

Start with a clean checkout on each platform. Use a test Spotify session and leave the system volume alone.

1. Start Clickwheel with Spotify closed. Open Spotify from the player or manually, then play a song. Verify the title, artist and artwork change on the next track.
2. Pause and resume from Clickwheel. Verify the progress bar stops, then advances. Test previous and next on a playlist.
3. Rotate slowly in each direction. Verify the volume display, the limits at 0 and 100, and the return to playback time. Test with headphones at a comfortable level.
4. Press the center, turn the wheel, and release. Check Spotify jumps once. Confirm the diamond disappears after six seconds. Test scrubbing while paused and during playback.
5. On a Mac trackpad, start one finger over the wheel. Check that straight movement has no effect and a deliberate circle activates the control. Check mouse dragging and two-finger scrolling independently.
6. Change finish and toggle compact mode twice. On Mac, move and relaunch the widget, then test the menu bar recovery actions.
7. Open the browser player from Clickwheel. Verify a new private browser window visiting the bare local address cannot see the song. Stop the helper and confirm the connected page goes offline.
8. Test the installed browser window in a supported browser. Pair again after restarting the helper. Verify the Windows volume mixer affects only Spotify.

## Local packages

On Apple silicon, run `./build.command --test` then `ditto -c -k --keepParent Clickwheel.app Clickwheel-Mac-arm64.zip`. The app uses a local ad hoc signature.

On Windows with the .NET 10 SDK, use PowerShell.

```powershell
dotnet publish Windows/Clickwheel.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -p:EnableCompressionInSingleFile=true -p:DebugType=None -o .build/Clickwheel-Windows-x64
Compress-Archive -Path .build/Clickwheel-Windows-x64 -DestinationPath Clickwheel-Windows-x64.zip
```

Keep the web directory beside Clickwheel.exe. Include applicable third-party notices for redistribution. Test an extracted build on a clean machine. For public downloads, sign the Windows binary and sign and notarize the Mac app.
