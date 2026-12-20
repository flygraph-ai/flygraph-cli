#!/bin/sh
set -eu

repo="flygraph-ai/flygraph-cli"
version="${FLYGRAPH_VERSION:-}"

fail() {
  printf 'flygraph install: %s\n' "$1" >&2
  exit 1
}

if [ -z "${FLYGRAPH_INSTALL_DIR:-}" ]; then
  if [ -z "${HOME:-}" ]; then
    fail "HOME is unset and FLYGRAPH_INSTALL_DIR is not set"
  fi
  install_dir="$HOME/.local/bin"
else
  install_dir="$FLYGRAPH_INSTALL_DIR"
fi

if [ -d "$install_dir/flygraph" ]; then
  fail "$install_dir/flygraph is a directory"
fi

need() {
  command -v "$1" >/dev/null 2>&1 || fail "requires $1"
}

need curl
need tar
need mktemp

os=$(uname -s)
arch=$(uname -m)
case "$os" in
  Darwin)
    case "$arch" in
      arm64 | aarch64) target="aarch64-apple-darwin" ;;
      x86_64) target="x86_64-apple-darwin" ;;
      *) fail "unsupported architecture: $arch" ;;
    esac
    ;;
  Linux)
    case "$arch" in
      x86_64 | amd64) target="x86_64-unknown-linux-musl" ;;
      aarch64 | arm64) target="aarch64-unknown-linux-gnu" ;;
      *) fail "unsupported architecture: $arch" ;;
    esac
    ;;
  *) fail "unsupported operating system: $os" ;;
esac

if [ -z "$version" ]; then
  latest_url=$(curl -fsSL -o /dev/null -w '%{url_effective}' "https://github.com/$repo/releases/latest") || fail "cannot resolve the latest release"
  version="${latest_url##*/}"
fi
case "$version" in
  v*) tag="$version" ;;
  *) tag="v$version" ;;
esac
case "$tag" in
  v | *[!A-Za-z0-9._-]*) fail "invalid version: $version" ;;
esac

archive="flygraph-$tag-$target.tar.gz"
base_url="https://github.com/$repo/releases/download/$tag"

tmp_dir=$(mktemp -d)
staged=""
cleanup() {
  rm -rf "$tmp_dir"
  if [ -n "$staged" ]; then
    rm -f "$staged"
  fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

curl -fsSL -o "$tmp_dir/$archive" "$base_url/$archive" || fail "cannot download $base_url/$archive"
curl -fsSL -o "$tmp_dir/SHA256SUMS.txt" "$base_url/SHA256SUMS.txt" || fail "cannot download $base_url/SHA256SUMS.txt"

expected=$(awk -v name="$archive" '$2 == name || $2 == "*" name { print $1; exit }' "$tmp_dir/SHA256SUMS.txt")
[ -n "$expected" ] || fail "SHA256SUMS.txt has no entry for $archive"

if command -v sha256sum >/dev/null 2>&1; then
  actual=$(sha256sum "$tmp_dir/$archive" | awk '{ print $1 }')
elif command -v shasum >/dev/null 2>&1; then
  actual=$(shasum -a 256 "$tmp_dir/$archive" | awk '{ print $1 }')
else
  fail "requires sha256sum or shasum"
fi
[ "$actual" = "$expected" ] || fail "SHA-256 mismatch for $archive"

tar -xzf "$tmp_dir/$archive" -C "$tmp_dir" || fail "cannot extract $archive"
binary="$tmp_dir/flygraph-$tag-$target/flygraph"
[ -f "$binary" ] || fail "$archive does not contain flygraph-$tag-$target/flygraph"

mkdir -p "$install_dir" || fail "cannot create $install_dir"
staged="$install_dir/.flygraph.install.$$"
cp "$binary" "$staged" || fail "cannot write to $install_dir"
chmod 755 "$staged" || fail "cannot set permissions in $install_dir"
mv -f "$staged" "$install_dir/flygraph" || fail "cannot install to $install_dir/flygraph"
staged=""

printf 'Installed flygraph %s to %s/flygraph\n' "${tag#v}" "$install_dir"
case ":$PATH:" in
  *":$install_dir:"*) ;;
  *) printf 'Add %s to PATH: export PATH="%s:$PATH"\n' "$install_dir" "$install_dir" ;;
esac
