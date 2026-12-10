#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
app="dist/Orca Island.app"
# What this build is made from; install.sh builds a detached worktree, so it passes the ref it asked for.
ref="${ORCA_REF:-$(git branch --show-current)}"
build="${ref:-détaché} · $(git rev-parse --short HEAD)"
mkdir -p "$app/Contents/MacOS"
cp .build/release/OrcaIsland "$app/Contents/MacOS/OrcaIsland"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.orcaisland.app</string>
<key>CFBundleName</key><string>Orca Island</string>
<key>CFBundleDisplayName</key><string>Orca Island</string>
<key>CFBundleExecutable</key><string>OrcaIsland</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>OrcaBuild</key><string>$build</string>
<key>OrcaRef</key><string>$ref</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
echo "$app"
