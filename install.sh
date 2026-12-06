#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="DevClipboard"
RESOURCES_DIR="$SCRIPT_DIR/Resources"
LOGO_PNG="$RESOURCES_DIR/logo.png"
ICNS_PATH="$RESOURCES_DIR/AppIcon.icns"
INFO_PLIST="$RESOURCES_DIR/Info.plist"
ENTITLEMENTS="$RESOURCES_DIR/DevClipboard.entitlements"
BUILD_ROOT="$SCRIPT_DIR/build"
APP_BUNDLE="$BUILD_ROOT/$APP_NAME.app"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/devclipboard-install.XXXXXX")"
cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

# ---------------------------------------------------------------------------
# 1. Generate AppIcon.icns from Resources/logo.png (when missing or outdated)
# ---------------------------------------------------------------------------
ICON_STATUS="none (Resources/logo.png not found)"
if [[ -f "$LOGO_PNG" ]]; then
    if [[ ! -f "$ICNS_PATH" || "$LOGO_PNG" -nt "$ICNS_PATH" ]]; then
        echo "==> Generating AppIcon.icns from Resources/logo.png..."
        ICONSET_DIR="$TMP_DIR/AppIcon.iconset"
        mkdir -p "$ICONSET_DIR"

        sips -s format png -z 16   16   "$LOGO_PNG" --out "$ICONSET_DIR/icon_16x16.png"      >/dev/null
        sips -s format png -z 32   32   "$LOGO_PNG" --out "$ICONSET_DIR/icon_16x16@2x.png"   >/dev/null
        sips -s format png -z 32   32   "$LOGO_PNG" --out "$ICONSET_DIR/icon_32x32.png"      >/dev/null
        sips -s format png -z 64   64   "$LOGO_PNG" --out "$ICONSET_DIR/icon_32x32@2x.png"   >/dev/null
        sips -s format png -z 128  128  "$LOGO_PNG" --out "$ICONSET_DIR/icon_128x128.png"    >/dev/null
        sips -s format png -z 256  256  "$LOGO_PNG" --out "$ICONSET_DIR/icon_128x128@2x.png" >/dev/null
        sips -s format png -z 256  256  "$LOGO_PNG" --out "$ICONSET_DIR/icon_256x256.png"    >/dev/null
        sips -s format png -z 512  512  "$LOGO_PNG" --out "$ICONSET_DIR/icon_256x256@2x.png" >/dev/null
        sips -s format png -z 512  512  "$LOGO_PNG" --out "$ICONSET_DIR/icon_512x512.png"    >/dev/null
        sips -s format png -z 1024 1024 "$LOGO_PNG" --out "$ICONSET_DIR/icon_512x512@2x.png" >/dev/null

        iconutil -c icns "$ICONSET_DIR" -o "$ICNS_PATH"
        ICON_STATUS="generated AppIcon.icns from Resources/logo.png"
    else
        ICON_STATUS="up-to-date Resources/AppIcon.icns"
    fi
elif [[ -f "$ICNS_PATH" ]]; then
    ICON_STATUS="using existing Resources/AppIcon.icns"
else
    echo "==> Skipping icon generation (Resources/logo.png not found)."
fi

# ---------------------------------------------------------------------------
# 2. Build Release binary via SwiftPM
# ---------------------------------------------------------------------------
cd "$SCRIPT_DIR"

BUILD_MODE="online (KeyboardShortcuts)"
EFFECTIVE_OFFLINE=""
OFFLINE_SCRATCH_PATH="$SCRIPT_DIR/.build-offline"
EXTRA_SWIFT_ARGS=()
if [[ -n "${SWIFT_BUILD_ARGS:-}" ]]; then
    # shellcheck disable=SC2206
    EXTRA_SWIFT_ARGS=(${SWIFT_BUILD_ARGS})
fi

if [[ -n "${DEVCLIPBOARD_OFFLINE+x}" ]]; then
    EFFECTIVE_OFFLINE="$DEVCLIPBOARD_OFFLINE"
    if [[ "$EFFECTIVE_OFFLINE" == "1" ]]; then
        BUILD_MODE="offline (DEVCLIPBOARD_OFFLINE=1)"
        echo "==> Building $APP_NAME (Release, $BUILD_MODE)..."
        DEVCLIPBOARD_OFFLINE=1 swift build -c release --scratch-path "$OFFLINE_SCRATCH_PATH" ${EXTRA_SWIFT_ARGS[@]+"${EXTRA_SWIFT_ARGS[@]}"}
    else
        echo "==> Building $APP_NAME (Release, $BUILD_MODE)..."
        DEVCLIPBOARD_OFFLINE="$EFFECTIVE_OFFLINE" swift build -c release ${EXTRA_SWIFT_ARGS[@]+"${EXTRA_SWIFT_ARGS[@]}"}
    fi
else
    echo "==> Building $APP_NAME (Release)..."
    BUILD_LOG="$TMP_DIR/swift-build.log"
    if ! swift build -c release ${EXTRA_SWIFT_ARGS[@]+"${EXTRA_SWIFT_ARGS[@]}"} 2>&1 | tee "$BUILD_LOG"; then
        if grep -Eqi 'fetch|clone|network|offline|resolve|could not resolve|connect|timeout|timed out|operation not permitted|tls|ssl|dns|repository|github\.com|KeyboardShortcuts' "$BUILD_LOG"; then
            echo ""
            echo "==> Package resolution failed (likely offline/network restricted)."
            echo "==> Falling back to offline build (DEVCLIPBOARD_OFFLINE=1)..."
            EFFECTIVE_OFFLINE="1"
            BUILD_MODE="offline fallback (DEVCLIPBOARD_OFFLINE=1)"
            DEVCLIPBOARD_OFFLINE=1 swift build -c release --scratch-path "$OFFLINE_SCRATCH_PATH" ${EXTRA_SWIFT_ARGS[@]+"${EXTRA_SWIFT_ARGS[@]}"}
        else
            echo "error: Release build failed." >&2
            exit 1
        fi
    fi
fi

if [[ "$EFFECTIVE_OFFLINE" == "1" ]]; then
    BIN_PATH="$(DEVCLIPBOARD_OFFLINE=1 swift build -c release --scratch-path "$OFFLINE_SCRATCH_PATH" ${EXTRA_SWIFT_ARGS[@]+"${EXTRA_SWIFT_ARGS[@]}"} --show-bin-path)"
elif [[ -n "$EFFECTIVE_OFFLINE" ]]; then
    BIN_PATH="$(DEVCLIPBOARD_OFFLINE="$EFFECTIVE_OFFLINE" swift build -c release ${EXTRA_SWIFT_ARGS[@]+"${EXTRA_SWIFT_ARGS[@]}"} --show-bin-path)"
else
    BIN_PATH="$(swift build -c release ${EXTRA_SWIFT_ARGS[@]+"${EXTRA_SWIFT_ARGS[@]}"} --show-bin-path)"
fi

BUILT_BINARY="$BIN_PATH/$APP_NAME"
if [[ ! -x "$BUILT_BINARY" ]]; then
    echo "error: Expected built binary at $BUILT_BINARY" >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# 3. Assemble build/DevClipboard.app bundle
# ---------------------------------------------------------------------------
echo "==> Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BUILT_BINARY" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

cp "$INFO_PLIST" "$APP_BUNDLE/Contents/Info.plist"
printf 'APPL????' > "$APP_BUNDLE/Contents/PkgInfo"

if [[ -f "$ICNS_PATH" ]]; then
    cp "$ICNS_PATH" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi
if [[ -f "$LOGO_PNG" ]]; then
    cp "$LOGO_PNG" "$APP_BUNDLE/Contents/Resources/logo.png"
fi

# Copy any SwiftPM resource bundles (e.g. KeyboardShortcuts_KeyboardShortcuts.bundle)
shopt -s nullglob
for resource_bundle in "$BIN_PATH"/*.bundle; do
    cp -R "$resource_bundle" "$APP_BUNDLE/Contents/Resources/"
done
shopt -u nullglob

# ---------------------------------------------------------------------------
# 4. Ad-hoc codesign with entitlements
# ---------------------------------------------------------------------------
echo "==> Ad-hoc codesigning $APP_NAME.app..."
codesign --force --deep --sign - --entitlements "$ENTITLEMENTS" "$APP_BUNDLE"

# ---------------------------------------------------------------------------
# 5. Install to /Applications (or fallback to ~/Applications)
# ---------------------------------------------------------------------------
INSTALL_DIR="${INSTALL_DIR:-/Applications}"
if [[ ! -d "$INSTALL_DIR" ]]; then
    mkdir -p "$INSTALL_DIR" 2>/dev/null || true
fi

if [[ ! -d "$INSTALL_DIR" || ! -w "$INSTALL_DIR" ]]; then
    FALLBACK_DIR="$HOME/Applications"
    echo "==> '$INSTALL_DIR' is not writable; falling back to '$FALLBACK_DIR'."
    INSTALL_DIR="$FALLBACK_DIR"
    mkdir -p "$INSTALL_DIR"
fi

TARGET_APP="$INSTALL_DIR/$APP_NAME.app"

echo "==> Installing to $TARGET_APP..."
pkill -x "$APP_NAME" 2>/dev/null || true
rm -rf "$TARGET_APP"
cp -R "$APP_BUNDLE" "$TARGET_APP"
touch "$TARGET_APP"

# ---------------------------------------------------------------------------
# 6. Launch (unless SKIP_LAUNCH=1)
# ---------------------------------------------------------------------------
if [[ "${SKIP_LAUNCH:-0}" != "1" ]]; then
    echo "==> Launching $APP_NAME..."
    open "$TARGET_APP"
fi

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
cat <<EOF

DevClipboard installed successfully!
  Path:          $TARGET_APP
  Build mode:    $BUILD_MODE
  App icon:      $ICON_STATUS
  Global hotkey: ⌘⇧V (Cmd+Shift+V)
  Accessibility: For optional Auto-Paste, grant Accessibility permission in
                 System Settings -> Privacy & Security -> Accessibility.
EOF
