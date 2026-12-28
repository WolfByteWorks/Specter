#!/bin/bash
# Builds Specter, assembles the .app bundle in "Specter v<version>/", and makes the
# release zip and Sparkle update feed (appcast.xml) next to it for GitHub Releases.
set -euo pipefail
cd "$(dirname "$0")"

VERSION="01.04.26"
BUILD="28"
# Oldest macOS Specter runs on (also .macOS(.v13) in Package.swift). The About card reads it from Info.plist.
MIN_MACOS="13.0"
# GitHub repo whose Releases host the zip and appcast.xml.
REPO="WolfByteWorks/Specter"
# Sparkle public key. The private key is stored only locked (Signing/sparkle-key.locked); it is
# unlocked through the "Specter Sparkle" SSH key in Bitwarden to sign the update feed (never Keychain).
ED_KEY="wX6AfTLpt7q5OcZwMeVxb5fJNY/vnNWP4XIkgq8RHvA="
LOCKED_KEY="${SPARKLE_LOCKED_KEY:-Signing/sparkle-key.locked}"
SPARKLE_BIN=".build/artifacts/sparkle/Sparkle/bin"
# Developer ID signing and notarization use the "Developer ID Application" certificate and the
# "Specter-notary" notarytool profile, both in the login Keychain. Without the certificate the app
# is signed ad hoc and not notarized.
SIGN_ID="Developer ID Application"
NOTARY_PROFILE="Specter-notary"
OUT="Specter v$VERSION"
APP="$OUT/Specter_v$VERSION.app"

swift build -c release --arch arm64 --disable-sandbox
PRODUCTS="$(swift build -c release --arch arm64 --disable-sandbox --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$PRODUCTS/Specter" "$APP/Contents/MacOS/Specter"
cp -R "$PRODUCTS/Sparkle.framework" "$APP/Contents/Frameworks/"
# Sparkle's license (with its bsdiff and ed25519 notices) must ship with the app.
mkdir -p "$APP/Contents/Resources/Licenses"
cp .build/artifacts/sparkle/Sparkle/LICENSE "$APP/Contents/Resources/Licenses/Sparkle-LICENSE.txt"
# Everything in Resources ships with the app, except the app icon source, which actool compiles below.
rsync -a --exclude AppIcon.icon --exclude .DS_Store Resources/ "$APP/Contents/Resources/"
# App icon in the macOS 26 icon format (Icon Composer). actool writes Assets.car plus an
# AppIcon.icns fallback for older macOS. Absolute paths: actool works through a helper that can keep
# another folder as its working directory, so relative paths could land in a different repo.
xcrun actool "$PWD/Resources/AppIcon.icon" --compile "$PWD/$APP/Contents/Resources" --app-icon AppIcon \
    --platform macosx --minimum-deployment-target "$MIN_MACOS" \
    --output-partial-info-plist "${TMPDIR:-/tmp}/specter-actool-partial.plist" >/dev/null
# actool can report errors and still exit 0, so make sure the icon is really there.
if [ ! -f "$APP/Contents/Resources/Assets.car" ] || [ ! -f "$APP/Contents/Resources/AppIcon.icns" ]; then
    echo "App icon was not compiled (actool). Not building a release without it." >&2; exit 1
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Specter</string>
    <key>CFBundleDisplayName</key><string>Specter</string>
    <key>CFBundleExecutable</key><string>Specter</string>
    <key>CFBundleIdentifier</key><string>works.wolfbyte.Specter</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleIconName</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD</string>
    <key>LSMinimumSystemVersion</key><string>$MIN_MACOS</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>SUFeedURL</key><string>https://github.com/$REPO/releases/latest/download/appcast.xml</string>
    <key>SUPublicEDKey</key><string>$ED_KEY</string>
    <key>SUEnableAutomaticChecks</key><true/>
    <key>SUAutomaticallyUpdate</key><true/>
</dict>
</plist>
PLIST

ZIP="$OUT/Specter_v$VERSION.zip"
if security find-identity -v -p codesigning | grep -q "$SIGN_ID"; then
    # Inside out, hardened runtime and secure timestamp on every program (Sparkle's documented order).
    S="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
    for item in "$S/XPCServices/Installer.xpc" "$S/XPCServices/Downloader.xpc" "$S/Autoupdate" "$S/Updater.app" \
        "$APP/Contents/Frameworks/Sparkle.framework" "$APP"; do
        codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$item"
    done
    codesign --verify --strict --deep "$APP"
    ditto -c -k --keepParent "$APP" "$ZIP"
    xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$APP"
    echo "Signed with Developer ID and notarized"
else
    echo "No \"$SIGN_ID\" certificate in Keychain: signing ad hoc, not notarized."
    codesign --force --deep --sign - "$APP/Contents/Frameworks/Sparkle.framework"
    codesign --force --sign - "$APP"
fi

# Release zip and update feed for this version (upload both to the GitHub release v$VERSION).
rm -f "$ZIP" "$OUT/appcast.xml"
ditto -c -k --norsrc --noextattr --keepParent "$APP" "$ZIP"
# After Sparkle writes the feed, each download also gets a signed version number.
if python3 -I scripts/sparkle-key.py unlock "$LOCKED_KEY" | "$SPARKLE_BIN/generate_appcast" --ed-key-file - \
    --download-url-prefix "https://github.com/$REPO/releases/download/v$VERSION/" -o "$OUT/appcast.xml" "$OUT" \
    && python3 -I scripts/sparkle-key.py unlock "$LOCKED_KEY" \
    | python3 -I scripts/version-signature.py "$OUT/appcast.xml" "$SPARKLE_BIN/sign_update"; then
    echo "Built $APP, $ZIP and the signed $OUT/appcast.xml"
else
    rm -f "$OUT/appcast.xml"  # never leave a feed without the signed version
    echo "Built $APP and $ZIP, but NOT appcast.xml: unlock Bitwarden (with its SSH agent on) and run again." >&2
fi
