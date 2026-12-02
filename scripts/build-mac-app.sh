#!/usr/bin/env bash
set -euo pipefail

# Build a development .app that uses this checkout's Python runtime and sources.
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ "$(uname -s)" != Darwin ]]; then
  echo "Mac 앱 빌드는 macOS와 Xcode Command Line Tools가 필요합니다." >&2
  exit 1
fi
if [[ ! -x "$PROJECT_DIR/.venv/bin/python" ]]; then
  echo "먼저 ./scripts/setup-app.sh 를 실행하세요." >&2
  exit 1
fi
source "$PROJECT_DIR/shared/updates/link-macos-sdk.sh"
SWIFT_BUILD_ARGS=(--package-path "$PROJECT_DIR/macos" -c release "${macos_sdk_link_flags[@]}")
SWIFT_BUILD_ROOT="${COSMOSS_SWIFT_SCRATCH_PATH:-$PROJECT_DIR/macos/.build}"
if [[ -n "${COSMOSS_SWIFT_SCRATCH_PATH:-}" ]]; then
  SWIFT_BUILD_ARGS+=(--scratch-path "$COSMOSS_SWIFT_SCRATCH_PATH")
fi
swift build "${SWIFT_BUILD_ARGS[@]}"
BIN_DIR="$(swift build "${SWIFT_BUILD_ARGS[@]}" --show-bin-path)"
APP_DIR="${COSMOSS_APP_DIR:-$PROJECT_DIR/dist/cosMOSS.app}"
mkdir -p "$APP_DIR/Contents/MacOS"
cp "$BIN_DIR/CosMOSS" "$APP_DIR/Contents/MacOS/CosMOSS"
mkdir -p "$APP_DIR/Contents/Resources"
cp "$PROJECT_DIR/LICENSE" "$APP_DIR/Contents/Resources/LICENSE"
cp "$PROJECT_DIR/docs/THIRD_PARTY_NOTICES.md" "$APP_DIR/Contents/Resources/THIRD_PARTY_NOTICES.md"
cp "$PROJECT_DIR/macos/Assets/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
mkdir -p "$APP_DIR/Contents/Frameworks"
SPARKLE_FRAMEWORK="$SWIFT_BUILD_ROOT/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
ditto "$SPARKLE_FRAMEWORK" "$APP_DIR/Contents/Frameworks/Sparkle.framework"
if ! otool -l "$APP_DIR/Contents/MacOS/CosMOSS" | grep -q '@executable_path/../Frameworks'; then
  install_name_tool -add_rpath '@executable_path/../Frameworks' "$APP_DIR/Contents/MacOS/CosMOSS"
fi
"$PROJECT_DIR/.venv/bin/python" - "$PROJECT_DIR" "$APP_DIR" <<'PY'
import json
import plistlib
import sys
import tomllib
from pathlib import Path

root, app = map(Path, sys.argv[1:])
version = tomllib.loads((root / 'pyproject.toml').read_text())['project']['version']
release = json.loads((root / 'scripts/release.json').read_text())
assert release['version'] == version, 'Release metadata version mismatch'
metadata = {
    'CFBundleName': 'cosMOSS',
    'CFBundleDisplayName': 'cosMOSS',
    'CFBundleIdentifier': 'io.github.hoonably.cosmoss',
    'CFBundleExecutable': 'CosMOSS',
    'CFBundleIconFile': 'AppIcon.icns',
    'CFBundlePackageType': 'APPL',
    'CFBundleShortVersionString': version,
    'CFBundleVersion': str(release['build']),
    'LSMinimumSystemVersion': '13.0',
    'NSHighResolutionCapable': True,
    'NSAppTransportSecurity': {'NSAllowsLocalNetworking': True},
    'CosMOSSProjectRoot': str(root),
    'SUFeedURL': release['feed_url'],
    'SUPublicEDKey': (root / 'macos/UpdatePublicKey.txt').read_text().strip(),
    'SUEnableAutomaticChecks': True,
    'SUAutomaticallyUpdate': False,
    'SUAllowsAutomaticUpdates': False,
    'SURequireSignedFeed': True,
    'SUVerifyUpdateBeforeExtraction': True,
    'SUSignedFeedFailureExpirationInterval': 0,
}
with (app / 'Contents/Info.plist').open('wb') as file:
    plistlib.dump(metadata, file)
PY
"$PROJECT_DIR/.venv/bin/python" "$PROJECT_DIR/scripts/sign-mac-app.py" "$APP_DIR"
echo "개발용 앱: $APP_DIR"
echo "실행: open \"$APP_DIR\""
