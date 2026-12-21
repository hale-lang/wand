#!/bin/sh
# Check what building wand from source needs, before `hale build` fails on it
# with a message that does not say why:
#
#   sh toolchain.sh             # check only; says what is wrong and how to fix it
#   sh toolchain.sh --install   # also install the pinned hale when it is missing
#
# - the hale release wand is built and tested with: `[dna] toolchain` in
#   hale.toml. hale-lang.org's installer takes the latest release unless
#   HALE_VERSION names one, so `--install` passes it.
# - which `hale` PATH finds: the installer puts hale in ~/.hale/bin
#   ($HALE_INSTALL/bin) and leaves PATH alone, so an older hale earlier on
#   PATH wins, and fails on today's syntax with parse errors.
# - clang, which the toolchain compiles its runtime and links with, and the
#   C headers that runtime includes: zlib and OpenSSL.
#
# Exits 0 when everything is in place, 1 otherwise. Changes nothing unless
# given --install, and then only $HALE_INSTALL (default ~/.hale).
set -eu
cd "$(dirname "$0")"

install=0
case "${1:-}" in
  "") ;;
  --install) install=1 ;;
  -h|--help) sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) printf 'toolchain.sh: unknown argument %s (try --help)\n' "$1" >&2; exit 2 ;;
esac

say() { printf '%s\n' "$*"; }
ok() { say "ok    $*"; }
bad() { say "FIX   $*"; problems=$((problems + 1)); }
problems=0

tag=$(sed -n 's/^toolchain *= *"\(v[^"]*\)".*/\1/p' hale.toml | head -1)
[ -n "$tag" ] || { say "toolchain.sh: hale.toml names no [dna] toolchain" >&2; exit 1; }
home="${HALE_INSTALL:-$HOME/.hale}"
pinned="$home/bin/hale"
installer="curl -fsSL https://hale-lang.org/install.sh | HALE_VERSION=$tag sh"
[ "$home" = "$HOME/.hale" ] || installer="curl -fsSL https://hale-lang.org/install.sh | HALE_VERSION=$tag HALE_INSTALL=$home sh"

# "hale 0.46.0" -> v0.46.0; "" when it does not run
version_of() { "$1" --version 2>/dev/null | sed -n 's/^hale \([^ ]*\).*/v\1/p' | head -1; }

# --- the pinned hale, where the installer puts it
have=""
[ -x "$pinned" ] && have=$(version_of "$pinned")
if [ "$have" != "$tag" ] && [ "$install" = 1 ]; then
  say "installing hale $tag to $home"
  command -v curl >/dev/null || { say "toolchain.sh: curl is needed to install" >&2; exit 1; }
  curl -fsSL https://hale-lang.org/install.sh | HALE_VERSION="$tag" HALE_INSTALL="$home" sh
  have=$(version_of "$pinned")
fi
if [ "$have" = "$tag" ]; then
  ok "hale $tag is installed at $pinned"
elif [ -n "$have" ]; then
  bad "$pinned is hale $have, but hale.toml pins $tag (CI builds with that one); install it: $installer   (or: sh toolchain.sh --install)"
else
  bad "no hale at $pinned; install the pinned release: $installer   (or: sh toolchain.sh --install)"
fi

# --- the hale PATH finds
onpath=$(command -v hale 2>/dev/null || true)
if [ -z "$onpath" ]; then
  bad "no hale on PATH; add it: export PATH=\"$home/bin:\$PATH\""
else
  pathver=$(version_of "$onpath")
  if [ "$pathver" = "$tag" ]; then
    ok "hale on PATH is $onpath ($pathver)"
  elif [ "$have" = "$tag" ]; then
    bad "hale on PATH is $onpath (${pathver:-version unknown}), not the pinned $tag at $pinned; put that first: export PATH=\"$home/bin:\$PATH\"   (an older hale fails with parse errors such as \"expected top-level declaration\")"
  else
    bad "hale on PATH is $onpath (${pathver:-version unknown}), but hale.toml pins $tag; once it is installed: export PATH=\"$home/bin:\$PATH\""
  fi
fi

# --- clang and the headers the runtime includes
os=$(uname -s)
if [ "$os" = Darwin ]; then
  hint_clang="xcode-select --install"
  hint_zlib="xcode-select --install"
  hint_ssl="brew install openssl@3"
  hint_all="$hint_clang; and $hint_ssl"
else
  hint_zlib="on Debian/Ubuntu: sudo apt install zlib1g-dev"
  hint_ssl="on Debian/Ubuntu: sudo apt install libssl-dev"
  hint_all="on Debian/Ubuntu: sudo apt install clang zlib1g-dev libssl-dev"
fi

# whether clang finds <$1> on its default include path
header() { printf '#include <%s>\n' "$1" | clang -E -x c - >/dev/null 2>&1; }

if command -v clang >/dev/null; then
  ok "clang is $(command -v clang)"
  if header zlib.h; then ok "zlib.h"; else bad "clang finds no zlib.h ($hint_zlib)"; fi
  ssl=""
  if header openssl/ssl.h; then
    ssl=found
  elif [ "$os" = Darwin ]; then
    # where the toolchain looks for Homebrew's OpenSSL
    for d in /opt/homebrew/opt/openssl@3 /opt/homebrew/opt/openssl /usr/local/opt/openssl@3 /usr/local/opt/openssl; do
      [ -f "$d/include/openssl/ssl.h" ] && { ssl=found; break; }
    done
  fi
  if [ -n "$ssl" ]; then ok "openssl/ssl.h"; else bad "no openssl/ssl.h ($hint_ssl)"; fi
else
  bad "no clang on PATH; the toolchain compiles its runtime and links with it ($hint_all)"
  say "      (the zlib and OpenSSL headers are checked once clang is there)"
fi

if [ "$problems" -eq 0 ]; then
  say "ready: hale fetch && hale build ./agent && hale build ./tui && hale build ./legs && hale build ./relay"
else
  say "$problems to fix before building"
  exit 1
fi
