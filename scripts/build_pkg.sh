#!/usr/bin/env bash
set -euo pipefail

APP_NAME="FluentMate"
VERSION="1.0.0"
IDENTIFIER="com.fluentmate.app"
BUILD_DIR="build"
APP_BUNDLE="${BUILD_DIR}/${APP_NAME}.app"
PKG_PATH="${BUILD_DIR}/${APP_NAME}-${VERSION}.pkg"

./scripts/build_app.sh

if [[ ! -d "${APP_BUNDLE}" ]]; then
    echo "Error: App bundle not found at ${APP_BUNDLE}" >&2
    exit 1
fi

echo "Building installer package ${PKG_PATH}..."
rm -f "${PKG_PATH}"
pkgbuild \
    --component "${APP_BUNDLE}" \
    --install-location "/Applications" \
    --identifier "${IDENTIFIER}" \
    --version "${VERSION}" \
    "${PKG_PATH}"

echo "Done! Installer package created at: ${PKG_PATH}"
