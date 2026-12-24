#!/usr/bin/env bash
# The xlang toolchain for CI from GitHub releases, never from the submodules (those are for local development only): the compiler
# `xlc` of hasirciogluhq/xlc and the stdlib of hasirciogluhq/xl-std.
#
#   toolchain.sh resolve <owner/repo> [tag]      prints the tag to use: the given one, else the newest stable release, else the
#                                                newest pre-release (the latest -rc.N), that has an archive for this machine
#   toolchain.sh install <xlc tag> <std tag> <dir>
#                                                <dir>/bin/xlc (xlc.exe on Windows) and <dir>/std/index.xl, every archive checked
#                                                against its release's checksums.txt
#
# Assets: xlc_<version>_<os>_<arch>.tar.gz (.zip on Windows) with os darwin|linux|windows and arch amd64|arm64, and
# xl-std_<version>.tar.gz holding one xl-std_<version>/ directory (xlang-docs/compiler/install.md). Needs `gh` with GH_TOKEN.
set -euo pipefail

# A release tag: v1.2.3 with an optional -suffix. `gh api` prints the error body of a 404 on stdout, so anything else is no tag.
is_tag() { [[ "$1" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]; }

# Sets `os` and `arch` to the names the release assets use for this machine.
host() {
  case "$(uname -s)" in
    Darwin) os=darwin ;;
    Linux) os=linux ;;
    MINGW* | MSYS* | CYGWIN*) os=windows ;;
    *) echo "error: unsupported OS $(uname -s)" >&2; exit 1 ;;
  esac
  case "$(uname -m)" in
    x86_64 | amd64) arch=amd64 ;;
    arm64 | aarch64) arch=arm64 ;;
    *) echo "error: unsupported CPU $(uname -m)" >&2; exit 1 ;;
  esac
}

resolve() {
  local repo=$1 tag=${2:-} os arch
  if [ -z "$tag" ]; then
    host
    # Only a release with an archive for this machine counts (the stdlib has one for all): not every release ships every OS, and
    # one still being published has no archives yet. The list is not ordered by date (rc.9 comes before rc.10), so the newest is
    # the one published last.
    tag=$(gh api "repos/$repo/releases?per_page=100" --jq '[.[] | select(.draft | not)
      | select(any(.assets[].name; startswith("xl-std_") or contains("_'"${os}_${arch}"'.")))] | sort_by(.published_at)
      | (map(select(.prerelease | not)) | last) // last | .tag_name // empty')
  fi
  is_tag "$tag" || { echo "error: no usable release of $repo (got '$tag')" >&2; exit 1; }
  echo "$tag"
}

# fetch <repo> <tag> <asset> <dir>: downloads the asset and checksums.txt into <dir> and checks the SHA-256.
fetch() {
  local repo=$1 tag=$2 asset=$3 dir=$4 want got
  mkdir -p "$dir"
  gh release download "$tag" -R "$repo" -D "$dir" -p "$asset" -p checksums.txt --clobber
  want=$(awk -v a="$asset" '$2 == a || $2 == "*" a { print $1 }' "$dir/checksums.txt")
  [ -n "$want" ] || { echo "error: checksums.txt of $repo $tag has no entry for $asset" >&2; exit 1; }
  if command -v sha256sum >/dev/null 2>&1; then got=$(sha256sum "$dir/$asset" | awk '{ print $1 }')
  else got=$(shasum -a 256 "$dir/$asset" | awk '{ print $1 }'); fi
  # GNU sha256sum starts the line with `\` when the file name contains a backslash (a Windows path): that is not part of the hash.
  got=${got#\\}
  [ "$got" = "$want" ] || { echo "error: checksum mismatch for $asset (got $got, want $want)" >&2; exit 1; }
}

install() {
  local xlc_tag=$1 std_tag=$2 dest=$3 os arch ext=tar.gz exe=
  host
  if [ "$os" = windows ]; then ext=zip; exe=.exe; fi
  rm -rf "$dest" && mkdir -p "$dest/bin"

  local asset="xlc_${xlc_tag#v}_${os}_${arch}.${ext}"
  fetch hasirciogluhq/xlc "$xlc_tag" "$asset" "$dest/download/xlc"
  # Archives are opened by a relative path from inside <dest>: GNU tar reads `-f D:/a/...` (Git Bash on Windows) as `host:path`
  # of a remote tape and fails with "Cannot connect to D: resolve failed" (https://www.gnu.org/software/tar/manual/html_node/file.html).
  # Git Bash on the Windows runner image no longer ships `unzip`; 7-Zip is on that image's PATH.
  if [ "$ext" != zip ]; then (cd "$dest/bin" && tar -xzf "../download/xlc/$asset")
  elif command -v unzip >/dev/null 2>&1; then unzip -q -o "$dest/download/xlc/$asset" -d "$dest/bin"
  else (cd "$dest/bin" && 7z x -y "../download/xlc/$asset" >/dev/null); fi
  chmod +x "$dest/bin/xlc$exe"

  local inner="xl-std_${std_tag#v}"
  fetch hasirciogluhq/xl-std "$std_tag" "$inner.tar.gz" "$dest/download/std"
  (cd "$dest" && tar -xzf "download/std/$inner.tar.gz")
  mv "$dest/$inner" "$dest/std"
  [ -f "$dest/std/index.xl" ] || { echo "error: $inner.tar.gz has no $inner/index.xl" >&2; exit 1; }

  rm -rf "$dest/download"
  "$dest/bin/xlc$exe" --version
}

case "${1:-}" in
  resolve) shift; resolve "$@" ;;
  install) shift; install "$@" ;;
  *) echo "usage: toolchain.sh resolve <owner/repo> [tag] | install <xlc tag> <std tag> <dir>" >&2; exit 2 ;;
esac
