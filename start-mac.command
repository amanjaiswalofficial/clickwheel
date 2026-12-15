#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
if [[ ! -x Clickwheel.app/Contents/MacOS/Clickwheel ]] || [[ -n "$(find Sources Tests web build.command Info.plist -newer Clickwheel.app/Contents/MacOS/Clickwheel -print -quit)" ]]; then
  if ! xcode-select -p >/dev/null 2>&1; then
    echo "Install Apple's Command Line Tools with xcode-select --install, then try again."
    exit 1
  fi
  if pgrep -f -x "$PWD/Clickwheel.app/Contents/MacOS/Clickwheel" >/dev/null; then
    echo "Quit Clickwheel from its menu, then run this launcher again to update."
    exit 1
  fi
  ./build.command
fi
open "$PWD/Clickwheel.app"
