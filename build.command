#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
mkdir -p .build/{tmp,modules,Clickwheel.iconset} Clickwheel.app/Contents/{MacOS,Resources}
export TMPDIR="$PWD/.build/tmp"
flags=(-module-cache-path "$PWD/.build/modules" -target "$(uname -m)-apple-macosx14.0")
swiftc "${flags[@]}" Sources/{Face,PlayerView,Spotify,TouchCircle}.swift Tests/main.swift -o .build/Render
.build/Render
iconutil -c icns .build/Clickwheel.iconset -o Clickwheel.app/Contents/Resources/Clickwheel.icns
mkdir -p Clickwheel.app/Contents/Resources/web
cp web/* Clickwheel.app/Contents/Resources/web/
cp Info.plist Clickwheel.app/Contents/
swiftc "${flags[@]}" -O Sources/*.swift -o Clickwheel.app/Contents/MacOS/Clickwheel
codesign --force --sign - --timestamp=none Clickwheel.app
codesign --verify --strict Clickwheel.app
if [[ "${1:-}" == "--test" ]]; then
    .build/Render --test
fi
echo "Built $PWD/Clickwheel.app"
