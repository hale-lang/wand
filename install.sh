#!/bin/sh
# wand installer — https://github.com/hale-lang/wand
#
#   curl -fsSL https://raw.githubusercontent.com/hale-lang/wand/main/install.sh | sh
#
# Downloads a prebuilt wand (the screen `wand`, wand-agent, wand-legs, wand-relay) from GitHub
# releases, checks its sha256, and installs it to ~/.local/bin (override
# with WAND_INSTALL). Without WAND_VERSION the latest release (a v* tag);
# while there is none yet, the newest nightly, and it says so.
# WAND_VERSION=<tag> pins one; WAND_VERSION=nightly takes the newest
# nightly, WAND_VERSION=nightly-2026-12-11 that day's.
#
# Prebuilt targets: x86_64 and aarch64 Linux (glibc 2.39 or newer), Apple
# Silicon macOS; an Intel Mac runs the arm64 build under Rosetta. Anything
# else builds from source: https://github.com/hale-lang/wand#running-it
set -eu

repo="hale-lang/wand"
api="https://api.github.com/repos/$repo"
dest="${WAND_INSTALL:-$HOME/.local/bin}"

say() { printf '%s\n' "$*" >&2; }
die() { say "wand install: $*"; exit 1; }

os=$(uname -s); arch=$(uname -m)
case "$os-$arch" in
  Linux-x86_64)            triple=x86_64-unknown-linux-gnu ;;
  Linux-aarch64|Linux-arm64) triple=aarch64-unknown-linux-gnu ;;
  Darwin-arm64)            triple=aarch64-apple-darwin ;;
  Darwin-x86_64)           triple=aarch64-apple-darwin; say "Intel Mac: installing the arm64 build, which runs under Rosetta" ;;
  *) die "no prebuilt wand for $os $arch; build from source: https://github.com/hale-lang/wand#running-it" ;;
esac

command -v curl >/dev/null || die "curl is needed"
fetch() { curl -fsSL "$@"; }

# the newest nightly-YYYY-MM-DD pre-release, "" when there is none
newest_nightly() {
  fetch "$api/releases?per_page=50" | tr -d '\n' | tr '{' '\n' \
    | grep -o '"tag_name": *"nightly-[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]"' \
    | sed 's/.*"\(nightly-[^"]*\)"/\1/' | sort -r | head -1
}

# the highest vX.Y.Z release, pre-release or not ("" when there is none): a
# v0 release is published as a pre-release, which `releases/latest` leaves out
newest_version() {
  fetch "$api/releases?per_page=100" | tr -d '\n' | tr '{' '\n' \
    | grep -o '"tag_name": *"v[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*"' \
    | sed 's/.*"v\([^"]*\)"/\1/' | sort -t. -k1,1n -k2,2n -k3,3n | tail -1 | sed 's/^/v/'
}

tag="${WAND_VERSION:-}"
case "$tag" in
  "")
    tag=$(fetch "$api/releases/latest" 2>/dev/null | grep -o '"tag_name": *"[^"]*"' | head -1 | sed 's/.*"\([^"]*\)"$/\1/' || true)
    [ -n "$tag" ] || tag=$(newest_version 2>/dev/null || true)
    [ "$tag" != "v" ] || tag=""
    if [ -z "$tag" ]; then
      tag=$(newest_nightly)
      [ -n "$tag" ] || die "no release and no nightly is published yet"
      say "no release is published yet: installing the newest nightly, $tag"
    fi ;;
  nightly)
    tag=$(newest_nightly); [ -n "$tag" ] || die "no nightly is published" ;;
esac

name="wand-$tag-$triple.tar.gz"
base="https://github.com/$repo/releases/download/$tag"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
say "downloading $name"
fetch -o "$tmp/$name" "$base/$name" || die "no $name under $base (is $tag built for $triple?)"
fetch -o "$tmp/$name.sha256" "$base/$name.sha256" || die "no checksum beside $name"
cd "$tmp"
if command -v sha256sum >/dev/null; then sha256sum -c "$name.sha256" >/dev/null || die "checksum mismatch for $name"
elif command -v shasum >/dev/null; then shasum -a 256 -c "$name.sha256" >/dev/null || die "checksum mismatch for $name"
else die "neither sha256sum nor shasum is available to verify the download"; fi
tar xzf "$name"
dir="wand-$tag-$triple"
mkdir -p "$dest"
for b in wand-agent wand-legs; do
  [ -f "$dir/$b" ] || die "the archive holds no $b"
  install -m 755 "$dir/$b" "$dest/$b"
done
# the relay a sandbox starts beside a confined command on Linux; an archive from before it has none
if [ -f "$dir/wand-relay" ]; then install -m 755 "$dir/wand-relay" "$dest/wand-relay"; fi
# the screen is `wand`; an archive from before the rename calls it wand-tui
if [ -f "$dir/wand" ]; then install -m 755 "$dir/wand" "$dest/wand"
elif [ -f "$dir/wand-tui" ]; then install -m 755 "$dir/wand-tui" "$dest/wand"
else die "the archive holds no wand"; fi
say "installed wand $tag to $dest: wand, wand-agent, wand-legs"
case ":$PATH:" in *":$dest:"*) ;; *) say "add $dest to your PATH, e.g.: export PATH=\"$dest:\$PATH\"" ;; esac
say "then, in a repository: wand   (the first run walks you through the gateway, key and roles)"
