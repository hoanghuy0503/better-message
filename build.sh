#!/bin/bash
#
# Builds Better Message from the command line.
#
#   ./build.sh            build "build/Better Message.app"
#   ./build.sh test       run the tests (no Facebook account or network needed)
#   ./build.sh install    build, then copy the app to /Applications
#   ./build.sh dmg        build, then package the app as a .dmg with a SHA-256 checksum
#   ./build.sh version    print the app's version
#   ./build.sh clean      delete everything this script created
#
set -euo pipefail
cd "$(dirname "$0")"

readonly NAME="Better Message"
readonly EXECUTABLE="BetterMessage"
readonly APP="build/$NAME.app"

plist() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Info.plist"; }
fail() { echo "error: $1" >&2; exit 1; }

build_app() {
  swift build --configuration release --product "$EXECUTABLE"
  local binaries
  binaries="$(swift build --configuration release --show-bin-path)"

  rm -rf "$APP"
  mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
  cp App/Info.plist "$APP/Contents/"
  cp -R App/AppIcon.icns App/*.lproj "$APP/Contents/Resources/"
  cp "$binaries/$EXECUTABLE" "$APP/Contents/MacOS/"
  # Debug symbols contain the path of this folder, and with it your user name.
  strip -S -x "$APP/Contents/MacOS/$EXECUTABLE"

  # "-" is an ad-hoc signature: it needs no certificate, and it does not identify the author.
  codesign --force --sign - --options runtime --entitlements App/BetterMessage.entitlements "$APP"
  codesign --verify --strict "$APP"
  echo "Built $APP"
}

install_app() {
  local target="${INSTALL_DIR:-/Applications}/$NAME.app"
  if pgrep -xq "$EXECUTABLE"; then fail "$NAME is running. Quit it with Cmd+Q, then try again."; fi
  if [ -e "$target" ] && [ "$(plist "$target/Contents" CFBundleIdentifier)" != "$(plist App CFBundleIdentifier)" ]; then
    fail "$target is a different app. Move it away first."
  fi
  build_app
  rm -rf "$target"
  ditto "$APP" "$target"
  echo "Installed $target"
}

package_dmg() {
  build_app
  local dmg contents
  dmg="Better-Message-$(plist App CFBundleShortVersionString)-$(uname -m).dmg"
  contents="$(mktemp -d)"
  trap 'rm -rf "$contents"' RETURN
  ditto "$APP" "$contents/$NAME.app"
  ln -s /Applications "$contents/Applications"

  hdiutil create -quiet -ov -fs HFS+ -format UDZO -volname "$NAME" -srcfolder "$contents" "build/$dmg"
  hdiutil verify -quiet "build/$dmg"
  # Run from inside build/ so that the checksum file names the .dmg without a folder.
  (cd build && shasum -a 256 "$dmg" > "$dmg.sha256")
  echo "Packaged build/$dmg"
  cat "build/$dmg.sha256"
}

case "${1:-build}" in
  build) build_app ;;
  test) shift; swift test --parallel "$@" ;;
  install) install_app ;;
  dmg) package_dmg ;;
  version) plist App CFBundleShortVersionString ;;
  clean) rm -rf build .build ;;
  *) sed -n '3,11p' "$0" | cut -c3-; exit 2 ;;
esac
