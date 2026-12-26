#!/usr/bin/env bash
# Builds `xl` from src/. `xl` needs packages (xlang.toml), so a released earlier `xl`, the bootstrap, installs them and builds the
# new one. The compiler and the stdlib are named by XLC and XLANG_STD, or are the active ones of the bootstrap.
#
#   scripts/build.sh [flags of `xl build`]          e.g. scripts/build.sh -O2 -o xl
#   scripts/build.sh --plain <xlc> <std> [flags]    the way back without any `xl`: git and the compiler alone
#   scripts/build.sh --roots                        NAME=DIR of every package, one per line (for `xlc -M`)
#
# XL_BOOTSTRAP=<path> names an `xl` to use as the bootstrap; without it the pinned release is downloaded once into
# .xlang/bootstrap and checked against the hash below. With the bootstrap and the packages in place no network is used.
# Runs under bash on Linux, macOS and Windows (Git Bash).
set -euo pipefail

# The bootstrap: a release, and the SHA-256 of each of its archives (from its checksums.txt). Move it forward only to a release
# that is published; a new `xl` must stay buildable by it.
VERSION=1.0.0-rc.15
pinned() {
  case "$1" in
    darwin_amd64.tar.gz) echo 662d8a81d4159702aa3f0ecafb821e36af8a5719f1a1b90f012d1b0811bc04c7 ;;
    darwin_arm64.tar.gz) echo 3e84459b9972fb471d52ddad8d8dbb714ca7cf12342afc6e51a3402e3e218e4d ;;
    linux_amd64.tar.gz) echo 5124ea3a0ec8d1c45dff310e7350bc2c12d654cbe21d36e9c32ec0ad11077402 ;;
    linux_arm64.tar.gz) echo c0ac81bee67256da0ed7ce5839d32ae6c73b45adf8b7e7a103530712c825fc0e ;;
    windows_amd64.zip) echo 4fbc4154dbda0b45a986c5600fd57d216343de90918eab0a24d7e54db348fbcd ;;
    *) return 1 ;;
  esac
}

die() { echo "build.sh: $*" >&2; exit 1; }

root=$(cd "$(dirname "$0")/.." && pwd)

# A path the native tools understand: Git Bash writes D:/... as /d/...
native() {
  if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s' "$1"; fi
}

sha() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# The path of the bootstrap `xl`, downloading it first when needed.
bootstrap() {
  if [ -n "${XL_BOOTSTRAP:-}" ]; then
    printf '%s' "$XL_BOOTSTRAP"
    return
  fi
  local os arch ext=tar.gz exe=
  case "$(uname -s)" in
    Linux) os=linux ;;
    Darwin) os=darwin ;;
    MINGW* | MSYS* | CYGWIN*) os=windows; ext=zip; exe=.exe ;;
    *) die "no xl release for $(uname -s); use --plain" ;;
  esac
  case "$(uname -m)" in
    x86_64 | amd64) arch=amd64 ;;
    arm64 | aarch64) arch=arm64 ;;
    *) die "no xl release for $(uname -m); use --plain" ;;
  esac
  local dir="$root/.xlang/bootstrap/$VERSION-${os}_$arch"
  if [ ! -x "$dir/xl$exe" ]; then
    local asset="xl_${VERSION}_${os}_$arch.$ext" want have
    want=$(pinned "${os}_$arch.$ext") || die "no xl release for $os $arch; use --plain"
    # `set -e` does not reach into the $(...) that calls this function, so every step says when it failed.
    mkdir -p "$dir" || die "cannot create $dir"
    curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --tlsv1.2 \
      -o "$dir/$asset" "https://github.com/hasirciogluhq/xlang/releases/download/v$VERSION/$asset" || die "could not download $asset"
    have=$(sha "$dir/$asset")
    [ "$have" = "$want" ] || { rm -f "$dir/$asset"; die "$asset has sha256 $have, expected $want"; }
    # Git Bash may have no unzip, and its GNU tar reads no ZIP; the tar.exe of Windows (bsdtar) does.
    local tar=tar
    if [ "$os" = windows ]; then tar=$(cygpath -u "$SYSTEMROOT")/System32/tar.exe; fi
    "$tar" -xf "$(native "$dir/$asset")" -C "$(native "$dir")" "xl$exe" || die "could not unpack $asset"
    rm -f "$dir/$asset"
  fi
  printf '%s' "$dir/xl$exe"
}

# NAME=DIR of each package of xlang.lock, cloned first when it is not there, at the commit the lock names.
roots() {
  local line key value name="" version="" commit=""
  while IFS= read -r line || [ -n "$line" ]; do
    line=${line%$'\r'}
    key=${line%% =*}
    value=${line#*= \"}
    value=${value%\"}
    case "$key" in
      name) name=$value ;;
      version) version=$value ;;
      commit) commit=$value ;;
      source)
        local dir="$root/.xlang/cache/$name@$version"
        if [ ! -d "$dir" ]; then
          dir="$root/.xlang/plain/$name@$version"
          if [ ! -d "$dir" ]; then
            git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$version" "$value" "$dir" >&2 ||
              die "could not clone $name $version"
          fi
          local at
          at=$(git -C "$dir" rev-parse HEAD) || die "$dir is no git clone; delete it"
          [ "$at" = "$commit" ] || die "$name $version is commit $at, xlang.lock names $commit (in $dir)"
        fi
        if grep -q '^root *= *"src"' "$dir/xlang.toml" 2>/dev/null; then dir="$dir/src"; fi
        printf '%s=%s\n' "$name" "$(native "$dir")"
        ;;
    esac
  done <"$root/xlang.lock"
}

case "${1:-}" in
  --roots)
    roots
    ;;
  --plain)
    [ $# -ge 3 ] || die "usage: scripts/build.sh --plain <xlc> <std> [flags of xlc]"
    xlc=$2
    std=$3
    shift 3
    modules=(-M "std=$(native "$std")")
    listed=$(roots)
    while IFS= read -r line; do modules+=(-M "$line"); done <<<"$listed"
    "$xlc" "$(native "$root/src/main.xl")" "${modules[@]}" --import std -DfeatureDefaultAllocator=true "$@"
    ;;
  *)
    xl=$(bootstrap)
    (cd "$root" && "$xl" pkg install >&2)
    "$xl" build "$(native "$root/src/main.xl")" "$@"
    ;;
esac
