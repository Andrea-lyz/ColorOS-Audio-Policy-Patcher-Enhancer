#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROP_FILE="$ROOT_DIR/module.prop"

if [[ ! -f "$PROP_FILE" ]]; then
  echo "module.prop not found: $PROP_FILE" >&2
  exit 1
fi

CURRENT_VERSION="$(sed -n 's/^version=//p' "$PROP_FILE" | head -n 1)"
CURRENT_VERSION_CODE="$(sed -n 's/^versionCode=//p' "$PROP_FILE" | head -n 1)"
VERSION="${1:-$CURRENT_VERSION}"
VERSION="${VERSION#v}"
OUTPUT_DIR="${2:-$ROOT_DIR/dist}"

if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Version must use MAJOR.MINOR.PATCH, for example 3.1.1" >&2
  exit 1
fi

IFS=. read -r MAJOR MINOR PATCH <<< "$VERSION"
if (( 10#$MINOR > 99 || 10#$PATCH > 99 )); then
  echo "Minor and patch components must be between 0 and 99" >&2
  exit 1
fi

if [[ "$VERSION" == "$CURRENT_VERSION" && "$CURRENT_VERSION_CODE" =~ ^[0-9]+$ ]]; then
  VERSION_CODE="$CURRENT_VERSION_CODE"
else
  VERSION_CODE=$((10#$MAJOR * 10000 + 10#$MINOR * 100 + 10#$PATCH))
fi

for command in zip unzip; do
  if ! command -v "$command" >/dev/null 2>&1; then
    echo "Required command not found: $command" >&2
    exit 1
  fi
done

RUNTIME_PATHS=(
  META-INF
  apps.conf
  common
  config.conf
  customize.sh
  module.prop
  packages.txt
  post-fs-data.sh
  post-mount.sh
  service.sh
  webroot
)

for path in "${RUNTIME_PATHS[@]}"; do
  if [[ ! -e "$ROOT_DIR/$path" ]]; then
    echo "Required module path not found: $path" >&2
    exit 1
  fi
done

mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd)"
ARCHIVE="$OUTPUT_DIR/ColorOS-Audio-Policy-Patcher-Enhancer-v$VERSION.zip"
STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGE_DIR"' EXIT

for path in "${RUNTIME_PATHS[@]}"; do
  cp -a "$ROOT_DIR/$path" "$STAGE_DIR/$path"
done

sed -i "s/^version=.*/version=$VERSION/" "$STAGE_DIR/module.prop"
sed -i "s/^versionCode=.*/versionCode=$VERSION_CODE/" "$STAGE_DIR/module.prop"

chmod 0755 \
  "$STAGE_DIR/customize.sh" \
  "$STAGE_DIR/post-fs-data.sh" \
  "$STAGE_DIR/post-mount.sh" \
  "$STAGE_DIR/service.sh" \
  "$STAGE_DIR/common/patch_multimedia.sh" \
  "$STAGE_DIR/common/patch_meta_audio.sh" \
  "$STAGE_DIR/common/policy.sh" \
  "$STAGE_DIR/META-INF/com/google/android/update-binary"
chmod 0644 \
  "$STAGE_DIR/module.prop" \
  "$STAGE_DIR/common/policy_xml.awk" \
  "$STAGE_DIR/config.conf" \
  "$STAGE_DIR/apps.conf" \
  "$STAGE_DIR/packages.txt" \
  "$STAGE_DIR/META-INF/com/google/android/updater-script"

chmod 0755 "$STAGE_DIR"/common/*.sh "$STAGE_DIR/webroot"
chmod 0644 "$STAGE_DIR"/webroot/*

rm -f "$ARCHIVE"
(
  cd "$STAGE_DIR"
  zip -q -X -r "$ARCHIVE" .
)
unzip -tq "$ARCHIVE" >/dev/null

printf '%s\n' "$ARCHIVE"
