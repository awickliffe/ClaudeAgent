#!/bin/zsh
# Builds "Claude Agent.app" into ./build. Pass --install to also copy it to ~/Applications.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="build/Claude Agent.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/ClaudeAgent "$APP/Contents/MacOS/ClaudeAgent"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns Resources/MenuIcon.png Resources/MenuIcon@2x.png "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  mkdir -p "$HOME/Applications"
  rm -rf "$HOME/Applications/Claude Agent.app"
  ditto "$APP" "$HOME/Applications/Claude Agent.app"
  echo "Installed to ~/Applications/Claude Agent.app"
fi
