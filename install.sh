#!/bin/sh
# orcctl installer for Linux and macOS.
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/codeffekt/orcctl/main/install.sh | sh
#
# Environment overrides:
#   ORCCTL_VERSION       Release tag to install (default: latest, e.g. orcctl-v0.4.0)
#   ORCCTL_INSTALL_DIR   Destination directory (default: /usr/local/bin)
#   ORCCTL_REPO          Override GitHub repo (default: codeffekt/orcctl)
#
# Exits non-zero on any error and leaves no partial install behind.

set -eu

REPO="${ORCCTL_REPO:-codeffekt/orcctl}"
VERSION="${ORCCTL_VERSION:-latest}"
INSTALL_DIR="${ORCCTL_INSTALL_DIR:-/usr/local/bin}"

err() { printf 'orcctl-install: %s\n' "$*" >&2; }

# Detect OS.
uname_s=$(uname -s 2>/dev/null || echo unknown)
case "$uname_s" in
  Linux)   OS=linux ;;
  Darwin)  OS=darwin ;;
  *)
    err "unsupported OS: $uname_s (supported: Linux, Darwin)"
    exit 1
    ;;
esac

# Detect arch.
uname_m=$(uname -m 2>/dev/null || echo unknown)
case "$uname_m" in
  x86_64|amd64)         ARCH=x64 ;;
  aarch64|arm64)        ARCH=arm64 ;;
  *)
    err "unsupported architecture: $uname_m"
    err "supported: x86_64/amd64 (x64), aarch64/arm64"
    exit 1
    ;;
esac

ASSET="orcctl-${OS}-${ARCH}.tar.gz"

# Build download URL.
if [ "$VERSION" = "latest" ]; then
  BASE_URL="https://github.com/${REPO}/releases/latest/download"
else
  BASE_URL="https://github.com/${REPO}/releases/download/${VERSION}"
fi

# Pick a downloader.
if command -v curl >/dev/null 2>&1; then
  fetch() { curl -fsSL "$1" -o "$2"; }
elif command -v wget >/dev/null 2>&1; then
  fetch() { wget -qO "$2" "$1"; }
else
  err "neither curl nor wget found in PATH"
  exit 1
fi

# Pick a checksum tool.
if command -v sha256sum >/dev/null 2>&1; then
  hash_cmd() { sha256sum "$1" | awk '{print $1}'; }
elif command -v shasum >/dev/null 2>&1; then
  hash_cmd() { shasum -a 256 "$1" | awk '{print $1}'; }
else
  err "neither sha256sum nor shasum found in PATH"
  exit 1
fi

TMPDIR=$(mktemp -d 2>/dev/null || mktemp -d -t orcctl-install)
trap 'rm -rf "$TMPDIR"' EXIT INT TERM

ARCHIVE="$TMPDIR/$ASSET"
SUMS="$TMPDIR/SHA256SUMS"

printf 'orcctl-install: downloading %s ...\n' "$ASSET"
fetch "${BASE_URL}/${ASSET}"   "$ARCHIVE"
fetch "${BASE_URL}/SHA256SUMS" "$SUMS"

# Verify checksum: extract the line for our asset, compare digest.
EXPECTED=$(grep " ${ASSET}\$\|  ${ASSET}\$" "$SUMS" | awk '{print $1}' || true)
if [ -z "$EXPECTED" ]; then
  err "no checksum for ${ASSET} in SHA256SUMS"
  exit 1
fi
ACTUAL=$(hash_cmd "$ARCHIVE")
if [ "$ACTUAL" != "$EXPECTED" ]; then
  err "checksum mismatch for ${ASSET}"
  err "  expected: $EXPECTED"
  err "  actual:   $ACTUAL"
  exit 1
fi

printf 'orcctl-install: checksum OK\n'

# Extract.
tar -xzf "$ARCHIVE" -C "$TMPDIR"
EXTRACTED_BIN="$TMPDIR/orcctl-${OS}-${ARCH}/orcctl"
if [ ! -x "$EXTRACTED_BIN" ]; then
  err "expected binary not found at $EXTRACTED_BIN"
  exit 1
fi

# Install.
mkdir -p "$INSTALL_DIR" 2>/dev/null || true
DEST="$INSTALL_DIR/orcctl"

if ! mv "$EXTRACTED_BIN" "$DEST" 2>/dev/null; then
  if command -v sudo >/dev/null 2>&1; then
    printf 'orcctl-install: %s is not user-writable, retrying with sudo...\n' "$INSTALL_DIR"
    sudo mv "$EXTRACTED_BIN" "$DEST"
    sudo chmod 0755 "$DEST"
  else
    err "cannot write to $INSTALL_DIR (no sudo available)"
    err "set ORCCTL_INSTALL_DIR to a writable directory"
    exit 1
  fi
else
  chmod 0755 "$DEST"
fi

printf 'orcctl-install: installed to %s\n' "$DEST"
"$DEST" --version
