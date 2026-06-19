#!/usr/bin/env bash
set -euo pipefail

REPO="RigCodeAI/rig-preview"
TAG="apple-silicon-20260619-120816"
TARGET="aarch64-apple-darwin"
ARCHIVE="rig-preview-${TARGET}.tar.gz"

if [ "$(uname -s)" != "Darwin" ] || [ "$(uname -m)" != "arm64" ]; then
  echo "Rig preview currently supports Apple Silicon Macs only." >&2
  exit 1
fi

INSTALL_DIR="${RIG_INSTALL_DIR:-$HOME/.rig-preview}"
LINK_DIR="${RIG_LINK_DIR:-$HOME/.local/bin}"
URL="https://github.com/${REPO}/releases/download/${TAG}/${ARCHIVE}"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$INSTALL_DIR" "$LINK_DIR"

echo "Downloading Rig preview..."
curl -fsSL "$URL" -o "$tmp/$ARCHIVE"

echo "Installing into $INSTALL_DIR..."
tar -xzf "$tmp/$ARCHIVE" -C "$INSTALL_DIR" --strip-components=1

chmod +x "$INSTALL_DIR/bin/rig" "$INSTALL_DIR/bin/rigd"
ln -sf "$INSTALL_DIR/bin/rig" "$LINK_DIR/rig"
ln -sf "$INSTALL_DIR/bin/rigd" "$LINK_DIR/rigd"

if command -v xattr >/dev/null 2>&1; then
  xattr -dr com.apple.quarantine "$INSTALL_DIR" 2>/dev/null || true
fi

case ":$PATH:" in
  *":$LINK_DIR:"*) path_configured=1 ;;
  *) path_configured=0 ;;
esac

if [ "$path_configured" -eq 0 ]; then
  profile="${SHELL##*/}"
  case "$profile" in
    zsh) shell_rc="$HOME/.zshrc" ;;
    bash) shell_rc="$HOME/.bash_profile" ;;
    *) shell_rc="$HOME/.profile" ;;
  esac

  path_line="export PATH=\"$LINK_DIR:\$PATH\""
  if [ ! -f "$shell_rc" ] || ! grep -Fq "$path_line" "$shell_rc"; then
    mkdir -p "$(dirname "$shell_rc")"
    {
      echo
      echo "# Added by Rig preview installer"
      echo "$path_line"
    } >> "$shell_rc"
    echo "Added $LINK_DIR to PATH in $shell_rc"
  fi

  export PATH="$LINK_DIR:$PATH"
fi

echo
echo "Installed Rig preview."
echo "Run:"
echo "  rig"
echo
if [ "$path_configured" -eq 0 ]; then
  echo "Open a new terminal, or run this once in the current shell:"
  echo "  export PATH=\"$LINK_DIR:\$PATH\""
fi
