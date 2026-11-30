#!/bin/bash
# apps/HakiReboot/build.sh: out/HakiReboot.tipa, for TrollStore on HakiOS.
#
# Xcode builds the app and its root helper unsigned (project.yml: CODE_SIGNING_ALLOWED=NO); here each is signed ad hoc
# with its entitlements (HakiOS's kernel reads them from the signature, as it does TrollStore's own), and the app is
# packed as a .tipa. TrollStore signs it again when it installs it, keeping the entitlements.
set -euo pipefail
cd "$(dirname "$0")"
if command -v xcodegen >/dev/null; then
	xcodegen generate --quiet       # the project as project.yml says
fi
rm -rf out/build out/Payload out/HakiReboot.tipa
xcodebuild -quiet -project HakiReboot.xcodeproj -target HakiReboot -configuration Release -sdk iphoneos \
	SYMROOT="$PWD/out/build" CODE_SIGNING_ALLOWED=NO build
APP=out/build/Release-iphoneos/HakiReboot.app
[ -x "$APP/hakireboot-helper" ] || { echo "build.sh: the helper is not in $APP" >&2; exit 1; }
codesign -f -s - --entitlements Helper/hakireboot-helper.entitlements "$APP/hakireboot-helper"
codesign -f -s - --entitlements HakiReboot.entitlements "$APP"
mkdir -p out/Payload
cp -R "$APP" out/Payload/
(cd out && zip -qry HakiReboot.tipa Payload)
rm -rf out/Payload
echo "build.sh: $(du -h out/HakiReboot.tipa | cut -f1) out/HakiReboot.tipa"
# ... and the same app as a rootless package (/var/jb/Applications; dpkg -i, then uicache), for a phone where TrollStore
# cannot install it
VERSION=$(plutil -extract CFBundleShortVersionString raw "$APP/Info.plist")
DEB=out/com.hakios.reboot_${VERSION}_iphoneos-arm64.deb
python3 -I mkdeb.py "$APP" "$DEB" "$VERSION"
echo "build.sh: $(du -h "$DEB" | cut -f1) $DEB"
