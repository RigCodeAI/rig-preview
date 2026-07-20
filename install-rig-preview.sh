#!/usr/bin/env bash
set -euo pipefail

REPO="RigCodeAI/rig-preview"
TARGET="aarch64-apple-darwin"

if [ "$(uname -s)" != "Darwin" ] || [ "$(uname -m)" != "arm64" ]; then
  echo "Rig preview currently supports Apple Silicon Macs only." >&2
  exit 1
fi

INSTALL_DIR="${RIG_INSTALL_DIR:-$HOME/.rig-preview}"
LINK_DIR="${RIG_LINK_DIR:-$HOME/.local/bin}"

echo "Resolving latest Rig preview release..."
RELEASE_URL="$(curl -fsSL -o /dev/null -w '%{url_effective}' \
  "https://github.com/${REPO}/releases/latest")"
TAG="${RELEASE_URL##*/}"
if [[ ! "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Unable to resolve a versioned Rig preview release (got: $TAG)." >&2
  exit 1
fi

VERSION="${TAG#v}"
ARCHIVE="rig-${TARGET}-${VERSION}.tar.gz"
URL="https://github.com/${REPO}/releases/download/${TAG}/${ARCHIVE}"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

echo "Downloading Rig preview ${TAG}..."
curl -fL "$URL" -o "$tmp/$ARCHIVE"
curl -fL "$URL.sha256" -o "$tmp/$ARCHIVE.sha256"

(
  cd "$tmp"
  shasum -a 256 -c "$ARCHIVE.sha256"
)

tar -tzf "$tmp/$ARCHIVE" | sort > "$tmp/archive.contents"
printf "mlx.metallib\nrig\nrigd\n" > "$tmp/expected.contents"
if ! diff -u "$tmp/expected.contents" "$tmp/archive.contents"; then
  echo "Release archive does not contain exactly rig, rigd, and mlx.metallib." >&2
  exit 1
fi

mkdir -p "$tmp/unpacked"
tar -xzf "$tmp/$ARCHIVE" -C "$tmp/unpacked"

mkdir -p "$INSTALL_DIR/bin" "$LINK_DIR"

echo "Installing into $INSTALL_DIR..."
install -m 0755 "$tmp/unpacked/rig" "$INSTALL_DIR/bin/rig"
install -m 0755 "$tmp/unpacked/rigd" "$INSTALL_DIR/bin/rigd"
install -m 0644 "$tmp/unpacked/mlx.metallib" "$INSTALL_DIR/bin/mlx.metallib"

ln -sf "$INSTALL_DIR/bin/rig" "$LINK_DIR/rig"
ln -sf "$INSTALL_DIR/bin/rigd" "$LINK_DIR/rigd"
# MLX resolves mlx.metallib relative to the path used to launch rigd. Since
# rigd is exposed through LINK_DIR, expose the runtime asset there as well.
ln -sf "$INSTALL_DIR/bin/mlx.metallib" "$LINK_DIR/mlx.metallib"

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
