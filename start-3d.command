#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p .build/studio .build/tmp .build/modules
export TMPDIR="$PWD/.build/tmp"
app=".build/studio/Clickwheel Studio.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources/web"
if [[ ! -x "$app/MacOS/Studio" || index.html -nt "$app/MacOS/Studio" || Sources/WebPlayer.swift -nt "$app/MacOS/Studio" || Sources/Spotify.swift -nt "$app/MacOS/Studio" || Studio/main.swift -nt "$app/MacOS/Studio" || start-3d.command -nt "$app/MacOS/Studio" ]]; then
 echo "Building Clickwheel Studio…"
 python3 - "$app" <<'PY'
from pathlib import Path
import sys,plistlib
app=Path(sys.argv[1])
p=app/'Resources/web'
html=Path('index.html').read_text()
for name in ('three.js','studio.js'):
 a,tail=html.split('<script>',1)
 code,b=tail.split('</script>',1)
 (p/name).write_text(code)
 html=a+f'<script src="/{name}"></script>'+b
(p/'index.html').write_text(html)
info=plistlib.loads(Path('Info.plist').read_bytes())
info.update(CFBundleName='Clickwheel Studio',CFBundleDisplayName='Clickwheel Studio',CFBundleIdentifier='local.clickwheel.studio',CFBundleExecutable='Studio')
info.pop('CFBundleIconFile',None)
(app/'Info.plist').write_bytes(plistlib.dumps(info))
PY
 swiftc -D STUDIO -module-cache-path "$PWD/.build/modules" Sources/Spotify.swift Sources/WebPlayer.swift Studio/main.swift -o "$app/MacOS/Studio"
 codesign --force --sign - --timestamp=none "$app/.."
fi
echo "Keep this window open for Spotify. Press Control-C to stop."
exec "$app/MacOS/Studio" "$@"
