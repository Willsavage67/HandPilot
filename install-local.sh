#!/bin/sh
set -eu

PROJECT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
BUILD_DIR="${TMPDIR:-/tmp}/HandPilotBuild"
INSTALL_DIR="$HOME/Applications"

if ! command -v xcodebuild >/dev/null 2>&1; then
    echo "Xcode is required. Install Xcode from the Mac App Store and open it once, then rerun this script." >&2
    exit 1
fi

mkdir -p "$INSTALL_DIR"
xcodebuild \
    -project "$PROJECT_DIR/HandPilot.xcodeproj" \
    -scheme HandPilot \
    -configuration Release \
    -sdk macosx \
    -derivedDataPath "$BUILD_DIR" \
    CODE_SIGNING_ALLOWED=NO

ditto "$BUILD_DIR/Build/Products/Release/HandPilot.app" "$INSTALL_DIR/HandPilot.app"
echo "Installed to $INSTALL_DIR/HandPilot.app"
