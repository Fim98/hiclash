#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

ARCH="$(uname -m)"
MIHOMO_VERSION="${MIHOMO_VERSION:-v1.19.35}"
OS="$(uname -s | tr '[:upper:]' '[:lower:]')"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --arch)
      ARCH="$2"
      shift 2
      ;;
    --mihomo-version)
      MIHOMO_VERSION="$2"
      shift 2
      ;;
    *)
      echo "Unknown option: $1" >&2
      echo "Usage: $0 [--arch arm64|x86_64] [--mihomo-version v1.19.35]" >&2
      exit 1
      ;;
  esac
done

case "$ARCH" in
  arm64|aarch64)
    TARGET_ARCH="arm64"
    ;;
  x86_64|amd64)
    TARGET_ARCH="x86_64"
    ;;
  *)
    echo "Unsupported architecture: $ARCH" >&2
    exit 1
    ;;
esac

if [[ "$OS" == "darwin" ]]; then
  BIN_DIR="$ROOT_DIR/assets/bin/macos"
  mkdir -p "$BIN_DIR"
  MIHOMO_ARCH="$TARGET_ARCH"
  [[ "$TARGET_ARCH" == "x86_64" ]] && MIHOMO_ARCH="amd64"
  MIHOMO_ASSET="mihomo-darwin-${MIHOMO_ARCH}-${MIHOMO_VERSION}.gz"
  MIHOMO_BIN="$BIN_DIR/mihomo"

  if [[ ! -x "$MIHOMO_BIN" ]]; then
    echo "==> Downloading Mihomo ${MIHOMO_VERSION} (darwin-${MIHOMO_ARCH})..."
    URL="https://github.com/MetaCubeX/mihomo/releases/download/${MIHOMO_VERSION}/${MIHOMO_ASSET}"
    curl -fSL --retry 3 --max-time 120 "$URL" -o "${MIHOMO_BIN}.gz"
    gunzip -f "${MIHOMO_BIN}.gz"
    chmod 755 "$MIHOMO_BIN"
  fi

  echo "==> Compiling hiclash-helper (${TARGET_ARCH})..."
  clang \
    -O2 \
    -Wall -Wextra -Werror \
    -arch "${TARGET_ARCH}" \
    -mmacosx-version-min=14.0 \
    "$ROOT_DIR/native/macos/hiclash-helper.c" \
    -o "$BIN_DIR/hiclash-helper"
  strip "$BIN_DIR/hiclash-helper"
  chmod 755 "$BIN_DIR/hiclash-helper"
else
  BIN_DIR="$ROOT_DIR/assets/bin/${OS}"
  mkdir -p "$BIN_DIR"
  echo "==> Prepare ${OS} (${TARGET_ARCH}) Mihomo binary in $BIN_DIR"
fi

ensure_geodata() {
  local local_name="$1"
  local remote_name="$2"
  local dst="$BIN_DIR/$local_name"
  local sz=0
  if [[ -f "$dst" ]]; then
    sz=$(wc -c < "$dst" | tr -d ' ')
  fi
  if (( sz < 1000000 )); then
    echo "==> Downloading MetaCubeX ${remote_name}..."
    local url="https://github.com/MetaCubeX/meta-rules-dat/releases/download/latest/${remote_name}"
    curl -fSL --retry 3 --max-time 120 "$url" -o "${dst}.tmp"
    mv -f "${dst}.tmp" "$dst"
  fi
}

ensure_geodata "geoip.metadb" "geoip.metadb"
ensure_geodata "GeoSite.dat" "geosite.dat"

echo "✓ Sidecars ready in $BIN_DIR"
ls -lh "$BIN_DIR"
