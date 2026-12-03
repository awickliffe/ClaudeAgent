#!/bin/zsh
# Builds a notarized, universal "Agent CLI.app" and publishes it as a GitHub release.
#
#   ./release.sh               build, notarize, staple and publish the version in Info.plist
#   ./release.sh --no-publish  stop after notarizing; the zip is left in ./build
#
# One-time setup (both are yours to do; this script never handles passwords):
#   1. A "Developer ID Application" certificate:
#      Xcode › Settings › Accounts › Manage Certificates… › + › Developer ID Application
#   2. Notarization credentials saved in your keychain under the profile name "AgentCLI":
#      xcrun notarytool store-credentials AgentCLI --apple-id <your Apple ID> --team-id <team ID>
#      (it asks for an app-specific password from account.apple.com)
#      Use NOTARY_PROFILE=<name> for a different profile name.
set -euo pipefail
cd "$(dirname "$0")"

PUBLISH=1
for arg in "$@"; do
  case "$arg" in
    --no-publish) PUBLISH=0 ;;
    *) echo "usage: $0 [--no-publish]" >&2; exit 2 ;;
  esac
done

PROFILE="${NOTARY_PROFILE:-AgentCLI}"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
TAG="v$VERSION"
APP="build/Agent CLI.app"
ZIP="build/Agent-CLI.zip"   # same name every release, so .../releases/latest/download/Agent-CLI.zip always works

# Check the setup before spending minutes on a build.
if ! xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1; then
  echo "error: no notarization credentials in the keychain profile \"$PROFILE\"." >&2
  echo "Run: xcrun notarytool store-credentials $PROFILE --apple-id <your Apple ID> --team-id <team ID>" >&2
  exit 1
fi
if (( PUBLISH )) && gh release view "$TAG" >/dev/null 2>&1; then
  echo "error: release $TAG already exists. Raise CFBundleShortVersionString in Resources/Info.plist first." >&2
  exit 1
fi

./build.sh --distribution

echo "Submitting to Apple for notarization (usually a few minutes)…"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait

# Staple the ticket so the app opens without a network check, then zip the stapled app.
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose=2 "$APP"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
echo "Notarized: $ZIP ($(du -h "$ZIP" | cut -f1))"

if (( PUBLISH )); then
  gh release create "$TAG" "$ZIP" --title "Agent CLI $VERSION" --notes "$(cat <<EOF
Universal app for Apple silicon and Intel Macs, macOS 13 or later. Signed with Developer ID and notarized by Apple.

**Install:** download **Agent-CLI.zip**, unzip it, and move **Agent CLI** to your Applications folder.

Requires the [Claude Code](https://docs.claude.com/en/docs/claude-code) CLI, installed and signed in.
EOF
)"
  echo "Published: $(gh release view "$TAG" --json url -q .url)"
fi
