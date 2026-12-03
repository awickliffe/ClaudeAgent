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
cp Resources/MenuIcon.png Resources/MenuIcon@2x.png "$APP/Contents/Resources/"
# App icon: compile the Icon Composer file into Assets.car (Liquid Glass on macOS 26,
# pre-rendered images on older macOS) plus an AppIcon.icns fallback.
xcrun actool Resources/AppIcon.icon --compile "$APP/Contents/Resources" --platform macosx \
  --minimum-deployment-target 13.0 --app-icon AppIcon \
  --output-partial-info-plist "build/AppIcon-partial.plist" >/dev/null 2>&1 \
  || { echo "error: actool couldn't compile Resources/AppIcon.icon (needs Xcode 26 or later)" >&2; exit 1; }
mkdir -p "$APP/Contents/Resources/Fonts"
cp Resources/Fonts/*.ttf Resources/Fonts/OFL.txt "$APP/Contents/Resources/Fonts/"   # Courier Prime Code + its SIL OFL 1.1 license
# SwiftTerm is compiled into the app; its MIT license must ship with it.
mkdir -p "$APP/Contents/Resources/Licenses"
cp .build/checkouts/SwiftTerm/LICENSE "$APP/Contents/Resources/Licenses/SwiftTerm-LICENSE.txt"
cp Resources/Fonts/OFL.txt "$APP/Contents/Resources/Licenses/CourierPrimeCode-OFL.txt"
# Sign with a stable identity so macOS keeps the permissions you've granted across rebuilds.
# Ad-hoc signing ("-") changes the app's identity on every build, so macOS asks again each time.
# Override with SIGN_IDENTITY="<name or SHA-1>"; falls back to ad-hoc if no certificate is found.
IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null \
  | awk '/"(Apple Development|Developer ID Application):/ {print $2; exit}')}"
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="-"
  echo "warning: no code-signing certificate found; signing ad-hoc (macOS will re-ask for permissions after each build)" >&2
fi
codesign --force --sign "$IDENTITY" "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  mkdir -p "$HOME/Applications"
  rm -rf "$HOME/Applications/Claude Agent.app"
  ditto "$APP" "$HOME/Applications/Claude Agent.app"
  echo "Installed to ~/Applications/Claude Agent.app"
fi
