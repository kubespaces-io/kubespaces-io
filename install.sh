#!/bin/sh
# KubeSpaces CLI installer
#   curl -fsSL https://kubespaces.io/install.sh | sh
# Env overrides: KUBESPACES_VERSION (e.g. v0.1.0), KUBESPACES_INSTALL_DIR
set -eu

REPO="kubespaces-io/kubespaces"
BINARY="kubespaces"

os=$(uname -s | tr '[:upper:]' '[:lower:]')
case "$os" in
  linux|darwin) ;;
  *) echo "error: unsupported OS: $os (use Homebrew on macOS, or build from source)" >&2; exit 1 ;;
esac

arch=$(uname -m)
case "$arch" in
  x86_64|amd64) arch=amd64 ;;
  aarch64|arm64) arch=arm64 ;;
  *) echo "error: unsupported architecture: $arch" >&2; exit 1 ;;
esac

version="${KUBESPACES_VERSION:-}"
if [ -z "$version" ]; then
  # Resolve the latest tag from the releases/latest redirect — unlike the
  # GitHub API, this is not rate-limited for anonymous users.
  version=$(curl -fsSLI -o /dev/null -w '%{url_effective}' \
    "https://github.com/${REPO}/releases/latest")
  version=${version##*/}
  [ "$version" != "latest" ] || version=""
fi
[ -n "$version" ] || { echo "error: could not determine latest version" >&2; exit 1; }

# goreleaser artifact names strip the leading v from the version
ver_num=${version#v}
artifact="${BINARY}_${ver_num}_${os}_${arch}.tar.gz"
url="https://github.com/${REPO}/releases/download/${version}/${artifact}"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

echo "Downloading ${BINARY} ${version} (${os}/${arch})..."
curl -fsSL "$url" -o "$tmp/$artifact"

# Verify checksum when sha256sum/shasum is available
sums_url="https://github.com/${REPO}/releases/download/${version}/checksums.txt"
if command -v sha256sum >/dev/null 2>&1 || command -v shasum >/dev/null 2>&1; then
  curl -fsSL "$sums_url" -o "$tmp/checksums.txt" || true
  if [ -s "$tmp/checksums.txt" ]; then
    expected=$(grep " ${artifact}\$" "$tmp/checksums.txt" | awk '{print $1}')
    if command -v sha256sum >/dev/null 2>&1; then
      actual=$(sha256sum "$tmp/$artifact" | awk '{print $1}')
    else
      actual=$(shasum -a 256 "$tmp/$artifact" | awk '{print $1}')
    fi
    if [ -n "$expected" ] && [ "$expected" != "$actual" ]; then
      echo "error: checksum mismatch for $artifact" >&2; exit 1
    fi
  fi
fi

tar -xzf "$tmp/$artifact" -C "$tmp" "$BINARY"

install_dir="${KUBESPACES_INSTALL_DIR:-}"
if [ -z "$install_dir" ]; then
  if [ -w /usr/local/bin ]; then
    install_dir=/usr/local/bin
  else
    install_dir="$HOME/.local/bin"
    mkdir -p "$install_dir"
  fi
fi

install -m 0755 "$tmp/$BINARY" "$install_dir/$BINARY"
echo "Installed $BINARY to $install_dir/$BINARY"
case ":$PATH:" in
  *":$install_dir:"*) ;;
  *) echo "note: $install_dir is not on your PATH" ;;
esac
"$install_dir/$BINARY" version || true
