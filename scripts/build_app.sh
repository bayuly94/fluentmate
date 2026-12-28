#!/usr/bin/env bash
set -euo pipefail

APP_NAME="FluentMate"
EXECUTABLE_NAME="FluentMateApp"
BUILD_DIR="build"
APP_BUNDLE="${BUILD_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

echo "Building ${EXECUTABLE_NAME} (release)..."
swift build -c release

BIN_PATH=".build/release/${EXECUTABLE_NAME}"
if [[ ! -f "${BIN_PATH}" ]]; then
    echo "Error: Binary not found at ${BIN_PATH}" >&2
    exit 1
fi

echo "Packaging ${APP_BUNDLE}..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp "${BIN_PATH}" "${MACOS_DIR}/${EXECUTABLE_NAME}"
cp "Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"
if [[ -f "Resources/AppIcon.icns" ]]; then
    cp "Resources/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
fi
chmod +x "${MACOS_DIR}/${EXECUTABLE_NAME}"

echo "Ad-hoc signing ${APP_BUNDLE}..."
codesign --force --sign - --entitlements "Resources/FluentMate.entitlements" "${APP_BUNDLE}"

echo "Done! App bundle created at: ${APP_BUNDLE}"
