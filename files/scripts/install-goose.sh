#!/usr/bin/env bash
set -euo pipefail

# Build-time script for DuffyOS (Bluefin Dakota — distroless bootc image):
# 1. Installs the latest Vulkan-accelerated Goose CLI (x86_64 Linux) from aaif-goose/goose
#    using gzip (.tar.gz) so no bzip2 dependency is needed on distroless GNOME OS.
# 2. Ensures /usr/bin/duffy-doctor is executable.

echo "[duffy-os] Ensuring /usr/bin/duffy-doctor permissions..."
if [[ -f /usr/bin/duffy-doctor ]]; then
  chmod 0755 /usr/bin/duffy-doctor
fi

echo "[duffy-os] Installing Goose CLI (x86_64 Vulkan build)..."
GOOSE_REPO="aaif-goose/goose"
ASSET_NAME="goose-x86_64-unknown-linux-gnu-vulkan.tar.gz"
DOWNLOAD_URL="https://github.com/${GOOSE_REPO}/releases/latest/download/${ASSET_NAME}"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

curl -fsSL --retry 3 --retry-delay 2 "${DOWNLOAD_URL}" -o "${TMP_DIR}/${ASSET_NAME}"
tar -xzf "${TMP_DIR}/${ASSET_NAME}" -C "${TMP_DIR}"

GOOSE_BIN="$(find "${TMP_DIR}" -maxdepth 3 -type f -name goose | head -n 1)"
if [[ -z "${GOOSE_BIN}" ]]; then
  echo "[duffy-os] ERROR: could not locate 'goose' binary inside ${ASSET_NAME}" >&2
  exit 1
fi

install -m 0755 "${GOOSE_BIN}" /usr/bin/goose
echo "[duffy-os] Installed Goose CLI: $(/usr/bin/goose --version || true)"
