#!/bin/zsh
# Builds a notarized, universal "Agent CLI.app" and publishes it as a GitHub release.
#
#   ./release.sh               build, notarize, staple and publish the version in Info.plist
#   ./release.sh --no-publish  stop after notarizing; the zip is left in ./build
#
# Publishing also adds the release to appcast.xml, the feed the app's automatic updates
# (Sparkle) read, and pushes it. Write the version's "### x.y.z" notes in README.md first:
# they're what the update window shows.
#
# One-time setup (both are yours to do; this script never handles passwords):
#   1. A "Developer ID Application" certificate:
#      Xcode › Settings › Accounts › Manage Certificates… › + › Developer ID Application
#   2. Notarization credentials saved in your keychain under the profile name "AgentCLI":
#      xcrun notarytool store-credentials AgentCLI --apple-id <your Apple ID> --team-id <team ID>
#      (it asks for an app-specific password from account.apple.com)
#      Use NOTARY_PROFILE=<name> for a different profile name.
#   3. The Sparkle update-signing key in your keychain (made once with
#      .build/artifacts/sparkle/Sparkle/bin/generate_keys). Its public half is SUPublicEDKey
#      in Resources/Info.plist. Without the private key, updates can't be published.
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
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Resources/Info.plist)"
SPARKLE_BIN=".build/artifacts/sparkle/Sparkle/bin"
TAG="v$VERSION"
APP="build/Agent CLI.app"
ZIP="build/Agent-CLI.zip"   # same name every release, so .../releases/latest/download/Agent-CLI.zip always works

# Check the setup before spending minutes on a build.
if ! xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1; then
  echo "error: no notarization credentials in the keychain profile \"$PROFILE\"." >&2
  echo "Run: xcrun notarytool store-credentials $PROFILE --apple-id <your Apple ID> --team-id <team ID>" >&2
  exit 1
fi
if (( PUBLISH )) && ! git diff --quiet HEAD -- appcast.xml 2>/dev/null; then
  echo "error: appcast.xml has uncommitted changes. Commit or discard them first." >&2
  exit 1
fi
if (( PUBLISH )) && grep -q "<sparkle:version>$BUILD</sparkle:version>" appcast.xml 2>/dev/null; then
  echo "error: build $BUILD is already in appcast.xml. Raise CFBundleVersion in Resources/Info.plist first." >&2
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
# Sign the zip for Sparkle (uses the private key in your keychain).
SIGNATURE="$("$SPARKLE_BIN/sign_update" "$ZIP")"

if (( PUBLISH )); then
  gh release create "$TAG" "$ZIP" --title "Agent CLI $VERSION" --notes "$(cat <<EOF
Universal app for Apple silicon and Intel Macs, macOS 13 or later. Signed with Developer ID and notarized by Apple.

**Install:** download **Agent-CLI.zip**, unzip it, and move **Agent CLI** to your Applications folder.

Requires the [Claude Code](https://docs.claude.com/en/docs/claude-code) CLI, installed and signed in.
EOF
)"
  echo "Published: $(gh release view "$TAG" --json url -q .url)"

  # Only now that the download exists, tell installed apps about it.
  python3 scripts/update_appcast.py appcast.xml "$VERSION" "$BUILD" \
    "https://github.com/orangemacdotcom/AgentCLI/releases/download/$TAG/Agent-CLI.zip" "$SIGNATURE" README.md
  git add appcast.xml
  git commit -q -m "Appcast: $VERSION" -- appcast.xml
  git push -q origin HEAD
  echo "Update feed: appcast.xml now offers $VERSION (build $BUILD)"
fi
