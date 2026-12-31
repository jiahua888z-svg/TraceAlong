#!/bin/bash
# Local, offline macOS build. The app and its MCP server have no package dependencies.
set -euo pipefail
cd "$(dirname "$0")"
. scripts/version.sh
arch=$(uname -m)
case "${1:-}" in
  --universal) archs=(arm64 x86_64); flavor=universal ;;
  '') archs=("$arch"); flavor="$arch" ;;
  *) echo "Usage: ./build.sh [--universal]" >&2; exit 2 ;;
esac
ID=org.tracealong.space
NAME=TraceAlong
BASE="dist/$VERSION-$flavor"
OUT="$BASE/$NAME.app"
for d in dist "$BASE" "$OUT" web src mcp examples; do
    if [[ -L "$d" ]]; then echo "Refusing symbolic link: $d" >&2; exit 1; fi
done
mkdir -p "$BASE"
if [[ -e "$OUT" ]]; then
    [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$OUT/Contents/Info.plist")" == "$ID" ]] || {
        echo "Unrecognized app already exists at $OUT" >&2; exit 1;
    }
fi
grep -q "connect-src 'none'" web/index.html
grep -q "let version = \"$VERSION\"" src/Models.swift
BUILD=$(mktemp -d dist/.stage.XXXXXXXX)
APP="$BUILD/$NAME.app"
RES="$APP/Contents/Resources"
EXE="$APP/Contents/MacOS"
HELP="$APP/Contents/Helpers"
mkdir -p "$RES/web/assets" "$EXE" "$HELP" "$BUILD/AppIcon.iconset"
build_executable() {
    local module="$1" main="$2" output="$3" cpu
    local slices=()
    for cpu in "${archs[@]}"; do
        echo "Building $module for $cpu"
        xcrun swiftc -swift-version 5 -target "$cpu-apple-macosx13.0" -O -whole-module-optimization \
            -file-prefix-map "$PWD"=. -debug-prefix-map "$PWD"=. \
            -module-name "$module" "${CORE[@]}" "$main" -o "$BUILD/$module-$cpu"
        slices+=("$BUILD/$module-$cpu")
    done
    if [[ "${#slices[@]}" == 1 ]]; then
        mv "${slices[0]}" "$output"
    else
        xcrun lipo -create "${slices[@]}" -output "$output"
        xcrun lipo "$output" -verify_arch arm64 x86_64
        for f in "${slices[@]}"; do unlink "$f"; done
    fi
}
for f in "${CORE[@]}" src/main.swift mcp/main.swift "${WEB[@]}" "${EXAMPLES[@]}" LICENSE; do
    [[ -f "$f" && ! -L "$f" ]] || { echo "Missing or unsafe input: $f" >&2; exit 1; }
done
[[ ! -L web/assets ]] || exit 1
build_executable TraceAlong src/main.swift "$EXE/$NAME"
build_executable TraceAlongMCP mcp/main.swift "$HELP/tracealong-mcp"
for f in "${WEB[@]}" "${EXAMPLES[@]}" LICENSE; do
    mkdir -p "$RES/$(dirname "$f")"
    /bin/cp -X "$f" "$RES/$f"
done
for s in 16 32 128 256 512; do
    for k in 1 2; do
        suffix=''
        if [[ $k -eq 2 ]]; then suffix='@2x'; fi
        n=$((s*k))
        sips -z "$n" "$n" web/assets/logo.png --out "$BUILD/AppIcon.iconset/icon_${s}x${s}${suffix}.png" >/dev/null
    done
done
iconutil -c icns "$BUILD/AppIcon.iconset" -o "$RES/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIdentifier</key><string>$ID</string>
<key>CFBundleName</key><string>$NAME</string>
<key>CFBundleDisplayName</key><string>$NAME</string>
<key>CFBundleExecutable</key><string>$NAME</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
<key>CFBundleLocalizations</key><array><string>zh-Hans</string></array>
<key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
<key>CFBundleShortVersionString</key><string>$SHORT</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>NSHumanReadableCopyright</key><string>TraceAlong contributors · $VERSION</string>
</dict></plist>
PLIST
plutil -lint "$APP/Contents/Info.plist"
if [[ -n "${SIGN_IDENTITY:-}" ]]; then
    identity=("$SIGN_IDENTITY" --timestamp)
else
    identity=(- --timestamp=none)
fi
codesign --force --sign "${identity[@]}" --options runtime --identifier org.tracealong.space.mcp "$HELP/tracealong-mcp"
codesign --force --sign "${identity[@]}" --options runtime "$APP"
codesign --verify --deep --strict --verbose=1 "$APP"
[[ "$("$HELP/tracealong-mcp" --version)" == "$VERSION" ]]
if [[ -e "$OUT" ]]; then
    mv "$OUT" "$BUILD/previous.app"
fi
if ! mv "$APP" "$OUT"; then
    if [[ -e "$BUILD/previous.app" && ! -e "$OUT" ]]; then mv "$BUILD/previous.app" "$OUT"; fi
    exit 1
fi
find "$BUILD/AppIcon.iconset" -type f -name 'icon_*.png' -delete
rmdir "$BUILD/AppIcon.iconset"
if [[ -e "$BUILD/previous.app" ]]; then
    echo "Prior local build remains at $BUILD/previous.app"
else
    rmdir "$BUILD"
fi
echo "$OUT ($flavor)"
