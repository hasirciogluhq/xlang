#!/usr/bin/env bash
# End-to-end tests of the `xl` binary: every command against a real compiler and stdlib, in a temporary directory, without the
# network once the packages of xl are there (scripts/build.sh). Packages come from local git repositories (`source = "<dir>"`); `xl lc`, `xl std` and `xl self-update` read releases from a
# directory through XLANG_MIRROR (src/core/release.xl), laid out and checksummed like the GitHub releases.
#
# Usage: test/run.sh <xl> <xlc> <stdlib import root>
#   xl          the xl binary under test
#   xlc         a compiler binary; it is also packed as the mirror's compiler release
#   stdlib      the stdlib import root: the directory holding index.xl (`xl-std/src` of a checkout, or an installed release);
#               it is also packed, as it is, as the mirror's stdlib release
#
# `xl self-update` is also tested with a release built from this checkout's src/ as version 99.0.0.
#
# Runs on Linux, macOS and Windows (Git Bash: paths handed to native programs go through `cygpath -m`, archives through 7-Zip).
set -euo pipefail

[ "$#" -eq 3 ] || { echo "usage: $0 <xl> <xlc> <stdlib dir>" >&2; exit 2; }

case "$(uname -s)" in
  MINGW* | MSYS* | CYGWIN*) windows=1; EXE=.exe; ARCHIVE=zip; os=windows ;;
  Darwin) windows=0; EXE=; ARCHIVE=tar.gz; os=darwin ;;
  *) windows=0; EXE=; ARCHIVE=tar.gz; os=linux ;;
esac
case "$(uname -m)" in
  x86_64 | amd64) arch=amd64 ;;
  arm64 | aarch64) arch=arm64 ;;
  *) echo "unsupported CPU $(uname -m)" >&2; exit 2 ;;
esac

# A path as a native program wants it: `C:/x/y` on Windows, unchanged elsewhere.
native() { if [ "$windows" = 1 ]; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
absolute() { (cd "$(dirname "$1")" && printf '%s/%s' "$(pwd)" "$(basename "$1")"); }
sha() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{ print $1 }'; else shasum -a 256 "$1" | awk '{ print $1 }'; fi; }

xl=$(absolute "$1")
xlc=$(absolute "$2")
# Git Bash runs `xlc` for `xlc.exe`, but native programs (xl checks that $XLC exists) need the real name.
if [ "$windows" = 1 ]; then
  [[ "$xl" == *.exe ]] || xl="$xl.exe"
  [[ "$xlc" == *.exe ]] || xlc="$xlc.exe"
fi
# The stdlib import root: the directory the compiler gets as `-M std=`, which holds index.xl.
std=$(cd "$3" && pwd)
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# The tests own the environment: no installed toolchain, no overrides from the caller.
unset XLC XLANG_STD XLANG_MIRROR XL_VERBOSE XL_DOCS
# No test asks the real package index: nothing listens at the discard port of this machine.
export XL_REGISTRY=http://127.0.0.1:9
# The packages of xl itself, as scripts/build.sh left them (it clones what is missing): NAME=DIR per line.
packages=$("$root/scripts/build.sh" --roots)
export XLANG_HOME
XLANG_HOME=$(native "$work/home")
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid

passed=0
failed=0
out=""
code=0

# run <command...>: runs it, keeping its combined output in $out and its exit status in $code.
run() {
  set +e
  out=$("$@" 2>&1)
  code=$?
  set -e
}

# in_app <xl arguments...>: `run` of xl inside the package test project.
in_app() {
  set +e
  out=$(cd "$app" && "$xl" "$@" 2>&1)
  code=$?
  set -e
}

# inside <dir> <command...>: `run` inside <dir>.
inside() {
  local dir=$1
  shift
  set +e
  out=$(cd "$dir" && "$@" 2>&1)
  code=$?
  set -e
}

# expect <name> <status> <text>: the last `run` exited with <status> and printed <text> (empty: anything).
expect() {
  if [ "$code" = "$2" ] && { [ -z "$3" ] || [[ "$out" == *"$3"* ]]; }; then
    passed=$((passed + 1))
    echo "ok   $1"
  else
    failed=$((failed + 1))
    echo "FAIL $1: exit $code (want $2), want output containing '$3'; got:"
    printf '%s\n' "$out" | head -n 20 | awk '{ print "     " $0 }'
  fi
}

# commit <dir> <tag>: commits everything in the repository <dir> and tags it.
commit() {
  git -C "$1" add -A
  git -C "$1" commit -q -m "$2"
  git -C "$1" tag "$2"
}

# --- the inline tests of xl itself ---------------------------------------------------------------------------------------------------
run "$root/scripts/build.sh" --plain "$xlc" "$std" --test -o "$(native "$work/units$EXE")"
expect "build the inline tests of src" 0 ""
run "$work/units$EXE"
expect "the inline tests of src" 0 ""

# --- the CLI itself -----------------------------------------------------------------------------------------------------------------
run "$xl" version
expect "version" 0 ""
version=$out
run "$xl" help
expect "help" 0 "usage: xl <command>"
run "$xl" nonsense
expect "unknown command" 2 "unknown command"
run "$xl" run --help
expect "command help needs no toolchain" 0 "usage: xl run"

mkdir -p "$work/hello"
cat >"$work/hello/main.xl" <<'EOF'
from "std" import println
from "std/os/args" import fromArgv

@entry
fn main(argc: i32, argv: **u8) -> i32 {
    local args = fromArgv(argc, argv)
    for a, i in args { if i > 0 { println("arg {} = {}", i, a) } }
    return (args.length() - 1) as i32
}
EOF
hello=$(native "$work/hello/main.xl")

run "$xl" check "$hello"
expect "no toolchain is E0790" 1 "E0790"

# --- check, build, run, env with XLC and XLANG_STD ------------------------------------------------------------------------------------
export XLC XLANG_STD
XLC=$(native "$xlc")
XLANG_STD=$(native "$std")

run "$xl" check "$hello"
expect "check" 0 ""
run "$xl" build "$hello" -o "$(native "$work/hello/hello$EXE")"
expect "build" 0 ""
run "$work/hello/hello$EXE" one two
expect "built program" 2 "arg 2 = two"
run "$xl" run "$hello" first "second arg" --flag
expect "run passes arguments and status" 3 "arg 3 = --flag"
inside "$work/hello" "$xl" run -- -x
expect "run main.xl of the current directory" 1 "arg 1 = -x"
run "$xl" env --json "$hello"
expect "env --json" 0 "\"std\":\"$XLANG_STD\""
run "$xl" env --bogus
expect "env rejects unknown flags" 1 "E0740"

# What a build shows (src/build/progress.xl), read from `xlc --progress=json`; without a terminal only the lines that stay.
run "$xl" build "$hello" -o "$(native "$work/hello/hello$EXE")"
expect "build names what it compiles" 0 "Compiling std"
expect "build ends with its time" 0 "Finished in "
[[ "$out" == *'"event"'* || "$out" == *$'\x1b'* ]] && out="raw" || out="drawn"
expect "build shows no events and no escapes" 0 "drawn"
run "$xl" build "$hello" --progress=none -o "$(native "$work/hello/hello$EXE")"
expect "build --progress=none is silent" 0 ""
out="[$out]"
expect "build --progress=none prints nothing" 0 "[]"
run "$xl" check "$hello" --progress json
expect "--progress of the command line is xlc's own" 0 '"event":"finish"'
run "$xl" run "$hello"
[[ "$out" == *Compiling* || "$out" == *Finished* ]] && out="noisy" || out="clean"
expect "run shows no build lines" 0 "clean"
mkdir -p "$work/broken"
printf '@entry fn main() -> i32 { return missing }\n' >"$work/broken/main.xl"
run "$xl" build "$(native "$work/broken/main.xl")"
expect "a failed build prints the diagnostic" 1 "error[E"
expect "a failed build counts its errors" 1 "1 error(s), 0 warning(s)"
[[ "$out" == *Finished* ]] && out="finished" || out="failed"
expect "a failed build does not finish" 1 "failed"
# xl itself as the compiler has no --progress, like an older xlc: it is started without the flag.
run env XL_VERBOSE=1 XLC="$(native "$xl")" "$xl" build "$hello"
[[ "$out" == *--progress* ]] && out="passed" || out="left out"
expect "a compiler without --progress is not given it" 2 "left out"

# A prebuilt object (built without the stdlib, so it carries no second copy of it) is linked after the program root.
mkdir -p "$work/linked"
printf 'export(c) fn prebuiltAnswer() -> i32 { return 42 }\n' >"$work/linked/lib.xl"
printf 'from "std" import println\ndeclare fn prebuiltAnswer() -> i32\n@entry fn main() -> i32 {\n    println("prebuilt {}", prebuiltAnswer())\n    return 0\n}\n' >"$work/linked/main.xl"
run "$xlc" "$(native "$work/linked/lib.xl")" --emit=obj -o "$(native "$work/linked/lib.o")"
expect "object without the stdlib" 0 ""
run "$xl" build "$(native "$work/linked/main.xl")" "$(native "$work/linked/lib.o")" -o "$(native "$work/linked/app$EXE")"
expect "build links a prebuilt object" 0 ""
run "$work/linked/app$EXE"
expect "the linked program" 0 "prebuilt 42"

# --- xl test ------------------------------------------------------------------------------------------------------------------------
# A passing suite at the top, a failing suite, a file that does not build, and copies in directories the search skips.
suite="$work/suite"
mkdir -p "$suite/net/http" "$suite/build" "$suite/.cache"
cat >"$suite/a.test.xl" <<'EOF'
from "std/testing" import Suite, T, suiteInit, test, suiteRun, expectEq

fn adds(t: *T) { expectEq(t, 1 + 2, 3) }

@entry
fn main() -> i32 {
    local s: Suite
    suiteInit(&s)
    test(&s, "adds", adds)
    return suiteRun(&s)
}
EOF
sed 's/1 + 2, 3/1 + 2, 4/' "$suite/a.test.xl" >"$suite/net/fail.test.xl"
cp "$suite/a.test.xl" "$suite/net/http/ok.test.xl"
cp "$suite/a.test.xl" "$suite/build/skipped.test.xl"
cp "$suite/a.test.xl" "$suite/.cache/skipped.test.xl"
printf '@entry fn main() -> i32 { return missingName }\n' >"$suite/net/broken.test.xl"
printf 'from "std" import println\nfrom "std/os/args" import fromArgv\n@entry fn main(argc: i32, argv: **u8) -> i32 {\n    println("args {}", fromArgv(argc, argv).length() - 1)\n    return 0\n}\n' >"$suite/args.test.xl"

inside "$suite" "$xl" test --list
expect "test --list skips build/ and dot directories" 0 "net/http/ok.test.xl"
[[ "$out" != *skipped* ]] || code=9
expect "test --list leaves out skipped directories" 0 ""
inside "$suite" "$xl" test --list 'net/**' -x broken
expect "test glob and exclude" 0 "net/fail.test.xl"
[[ "$out" != *a.test.xl* && "$out" != *broken* ]] || code=9
expect "test glob and exclude select only those" 0 ""
inside "$suite" "$xl" test --list 'ok*'
expect "test glob without / matches at any depth" 0 "net/http/ok.test.xl"
inside "$suite" "$xl" test nothing-matches
expect "test pattern without files is E0711" 1 "E0711"
inside "$suite" "$xl" test -j 0
expect "test rejects -j 0" 1 "E0740"
inside "$suite" "$xl" test -o out
expect "test rejects -o" 1 "E0740"
inside "$suite" "$xl" test --no-color -q -j 2 a.test.xl net/http
expect "test passing files" 0 "2 passed"
inside "$suite" "$xl" test --no-color -j 3
expect "test reports a failed run" 1 "FAIL  net/fail.test.xl (exit 1)"
expect "test reports a failed build" 1 "FAIL  net/broken.test.xl (build failed)"
expect "test counts" 1 "2 failed, 3 passed"
inside "$suite" "$xl" test --no-color --fail-fast -j 1 -q
expect "test --fail-fast skips the rest" 1 "1 failed, 2 passed, 2 skipped"
inside "$suite" "$xl" test --no-color args -- one two
expect "test passes arguments after --" 0 "args 2"

# Inline tests (`@test fn`, xlc --test): a project whose index.xl has a passing, a failing and a crashing test, and whose
# main.xl imports it and adds one. A stdlib without the runner (std/testing/inline.xl) has them skipped with a note.
proj="$work/inline"
mkdir -p "$proj/src"
printf '[package]\nname = "example.com/t/inline"\nroot = "src"\n' >"$proj/xlang.toml"
cat >"$proj/src/index.xl" <<'EOF'
from "std/testing" import assert
export fn add(a: i32, b: i32) -> i32 { return a + b }
fn poke(p: *i32) { p[0] = 1 }
@test fn addWorks() { assert!(add(1, 2) == 3) }
@test fn addBroken() { assert!(add(2, 2) == 5) }
@test fn crashes() { poke(nil) }
@test fn afterCrash() { assert!(add(0, 1) == 1) }
EOF
printf 'from "./index" import add\nfrom "std/testing" import assert\n@test fn mainWorks() { assert!(add(1, 1) == 2) }\n@entry fn main() -> i32 { return 0 }\n' >"$proj/src/main.xl"
inside "$proj" "$xl" test --list
expect "test --list names the inline roots" 0 "main.xl (inline)"
inside "$proj" "$xl" test --no-color
if [ -f "$std/testing/inline.xl" ]; then
  expect "test reports an inline failure with its message" 1 "assertion failed"
  expect "test reports a test that killed the program" 1 "crashes"
  expect "test goes on after a crash, each test once" 1 "2 failed, 3 passed"
  # xl's own packages, named by path in a copy of src/: the xl under test has a package store of its own, and it is empty.
  cp -R "$root/src" "$work/own"
  printf '[dependencies]\n' >"$work/own/xlang.toml"
  while IFS= read -r line; do
    printf '"%s" = { path = "%s" }\n' "${line%%=*}" "${line#*=}" >>"$work/own/xlang.toml"
  done <<<"$packages"
  inside "$work/own" "$xl" test --no-color
  expect "the inline tests of xl itself" 0 "aPackageIsNamedByItsNameTagAndSource"
else
  expect "test says that the stdlib cannot run inline tests" 0 "inline tests skipped"
fi

# --- the downloader of xl itself ----------------------------------------------------------------------------------------------------
# src/download against servers on the loopback interface. Its certificates are made here: one the test trusts, one for another
# name and one that nothing trusts.
certs="$work/certs"
mkdir -p "$certs"
# certificate <file> <name>; MSYS_NO_PATHCONV keeps Git Bash from reading /CN=... as a path.
certificate() {
  MSYS_NO_PATHCONV=1 openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 2 -subj "/CN=$2" \
    -addext "subjectAltName=DNS:$2" -keyout "$(native "$certs/$1.key")" -out "$(native "$certs/$1.pem")" 2>/dev/null
}
certificate trusted localhost
certificate other other.test
certificate unknown localhost
cat "$certs/trusted.pem" "$certs/other.pem" >"$certs/roots.pem"
modules=(-M "std=$(native "$std")")
while IFS= read -r line; do modules+=(-M "$line"); done <<<"$packages"
run "$xlc" "$(native "$root/test/e2e/download.xl")" "${modules[@]}" --import std -DfeatureDefaultAllocator=true -o "$(native "$work/download$EXE")"
expect "build the download test" 0 ""
run "$work/download$EXE" "$(native "$certs")"
expect "downloads: redirects, TLS, limits, retries, checksums, archives" 0 "download: 0 failed"

# --- packages -----------------------------------------------------------------------------------------------------------------------
# a: v1.0.0 answers 1, v1.1.0 answers 11. b v0.1.0 needs a v1.0.0 and doubles its answer.
repos="$work/repos"
mkdir -p "$repos/a" "$repos/b"
git -C "$repos/a" init -q
printf 'export fn answer() -> i32 { return 1 }\n' >"$repos/a/index.xl"
commit "$repos/a" v1.0.0
printf 'export fn answer() -> i32 { return 11 }\n' >"$repos/a/index.xl"
commit "$repos/a" v1.1.0
git -C "$repos/b" init -q
printf 'from "example.com/t/a" import answer\nexport fn twice() -> i32 { return answer() * 2 }\n' >"$repos/b/index.xl"
# CRLF line ends, as Git for Windows checks files out with core.autocrlf: TOML accepts both.
printf '[dependencies]\r\n"example.com/t/a" = { version = "v1.0.0", source = "%s" }\r\n' "$(native "$repos/a")" >"$repos/b/xlang.toml"
commit "$repos/b" v0.1.0

app="$work/app"
mkdir -p "$app"
printf '[dependencies]\n"example.com/t/b" = { version = "v0.1.0", source = "%s" }\n' "$(native "$repos/b")" >"$app/xlang.toml"
cat >"$app/main.xl" <<'EOF'
from "std" import println
from "example.com/t/b" import twice
from "example.com/t/a" import answer

@entry
fn main() -> i32 {
    println("twice={} answer={}", twice(), answer())
    return 0
}
EOF

in_app run
expect "run before install is E0741" 1 "E0741"
in_app pkg install
expect "pkg install" 0 ""
[ -f "$app/xlang.lock" ] && grep -q 'name = "example.com/t/a"' "$app/xlang.lock" && out="lock lists a" || out="lock lacks a"
code=0; expect "lock records the indirect package" 0 "lock lists a"
in_app run
expect "run with packages" 0 "twice=2 answer=1"
in_app pkg list
expect "pkg list" 0 "example.com/t/a"
in_app env
expect "env maps packages" 0 "example.com/t/b"

in_app pkg tree
expect "pkg tree" 0 "└── example.com/t/b v0.1.0
    └── example.com/t/a v1.0.0"
in_app pkg outdated
expect "pkg outdated with nothing newer" 0 "up to date"

# the project's own requirement of a v1.1.0 wins over b's v1.0.0: the project chooses.
printf '"example.com/t/a" = { version = "v1.0.0", source = "%s" }\n' "$(native "$repos/a")" >>"$app/xlang.toml"
in_app pkg tree
expect "pkg tree shows a package twice" 0 "├── example.com/t/b v0.1.0"
in_app pkg install
in_app pkg outdated
expect "pkg outdated" 0 "example.com/t/a  v1.0.0   v1.1.0"
in_app pkg update example.com/t/a
expect "pkg update of one package" 0 "v1.0.0 -> v1.1.0"
grep -q '"example.com/t/a" = { version = "v1.1.0", source = ' "$app/xlang.toml" && out="kept" || out="lost"
expect "pkg update keeps the source" 0 "kept"
in_app pkg tree
expect "pkg tree says what a package asked for" 0 "example.com/t/a v1.1.0 (asks for v1.0.0)"
rm -rf "$app/xlang.lock"
in_app pkg tree
expect "pkg tree without a lock is E0741" 1 "[not installed]"
in_app pkg install
expect "pkg install after a raise" 0 ""
in_app run
expect "the project's requirement wins" 0 "twice=22 answer=11"

# A package whose name is a repository path: its tests import it, and what it depends on, as its users do.
self="$work/self"
mkdir -p "$self/src" "$self/test"
printf '[package]\nname = "example.com/t/self"\nroot = "src"\n\n[dependencies]\n"example.com/t/b" = { version = "v0.1.0", source = "%s" }\n' "$(native "$repos/b")" >"$self/xlang.toml"
printf 'export * from "sub"\n' >"$self/src/index.xl"
printf 'from "example.com/t/b" import twice\nexport fn four() -> i32 { return twice() + 2 }\n' >"$self/src/sub.xl"
cat >"$self/test/self.test.xl" <<'EOF'
from "example.com/t/self" import four
from "example.com/t/self/sub" import four as same
@entry fn main() -> i32 { return four() == 4 && same() == 4 ? 0 : 1 }
EOF
inside "$self" "$xl" pkg install
expect "pkg install of a package that names itself" 0 ""
inside "$self" "$xl" test --no-color
expect "a package's test imports it by its name" 0 "1 passed"

# xlang.local.toml points a at a checkout and adds a flag.
mkdir -p "$work/a-local"
printf 'export fn answer() -> i32 { return 5 }\n' >"$work/a-local/index.xl"
printf '[modules]\n"example.com/t/a" = "../a-local"\n\n[build]\nflags = ["-DlocalFlag=true"]\n' >"$app/xlang.local.toml"
in_app run
expect "xlang.local.toml replaces a module" 0 "twice=10 answer=5"
printf '[toolchain]\ncompiler = "x"\n' >"$app/xlang.local.toml"
in_app run
expect "a bad xlang.local.toml line is E0740" 1 "E0740"
rm "$app/xlang.local.toml"

in_app pkg add example.com/t/c@v2.0.0
expect "pkg add" 0 ""
grep -q '"example.com/t/c" = "v2.0.0"' "$app/xlang.toml" && out="added" || out="not added"
code=0; expect "pkg add writes xlang.toml" 0 "added"
in_app pkg remove example.com/t/c
expect "pkg remove" 0 ""
in_app pkg add 'not a repo'
expect "pkg add rejects a bad name" 1 "E07"

# --- the package store ($XLANG_HOME/pkg) ------------------------------------------------------------------------------------------------
# home <name>: gives the tests that follow an empty $XLANG_HOME of their own; $store is its package store.
home() {
  XLANG_HOME=$(native "$work/home-$1")
  store="$work/home-$1/pkg"
}
# consumer <name> <version> <repository>: the project $work/<name>, which prints the answer of a at that version.
consumer() {
  mkdir -p "$work/$1"
  printf '[dependencies]\n"example.com/t/a" = { version = "%s", source = "%s" }\n' "$2" "$(native "$3")" >"$work/$1/xlang.toml"
  printf 'from "std" import println\nfrom "example.com/t/a" import answer\n@entry fn main() -> i32 {\n    println("answer={}", answer())\n    return 0\n}\n' >"$work/$1/main.xl"
}
# stored: counts the packages of the store and the directories of unfinished work in it.
stored() {
  local packages partials
  packages=$(find "$store" -name .xlang-commit | wc -l | tr -d ' ')
  partials=$(find "$store" -maxdepth 1 -name 'partial-*' | wc -l | tr -d ' ')
  code=0 out="$packages packages, $partials partial"
}

home shared
consumer one v1.0.0 "$repos/a"
consumer two v1.0.0 "$repos/a"
inside "$work/one" "$xl" pkg install
expect "the first project downloads the package" 0 "1 packages locked"
[ -e "$work/one/.xlang" ] && out="written" || out="not written"
expect "nothing is stored in the project" 0 "not written"
mv "$repos/a" "$repos/a-away"
inside "$work/two" "$xl" pkg install
expect "the second project needs no download" 0 "1 packages locked"
mv "$repos/a-away" "$repos/a"
inside "$work/two" "$xl" run
expect "the second project uses the stored package" 0 "answer=1"
stored
expect "two projects share one copy" 0 "1 packages, 0 partial"
consumer three v1.1.0 "$repos/a"
inside "$work/three" "$xl" pkg install
inside "$work/three" "$xl" run
expect "a third project uses another version" 0 "answer=11"
# A fork with the same name and tag.
git clone -q "$repos/a" "$repos/a-fork"
printf 'export fn answer() -> i32 { return 7 }\n' >"$repos/a-fork/index.xl"
git -C "$repos/a-fork" commit -q -am fork
git -C "$repos/a-fork" tag -f v1.0.0 >/dev/null
consumer forked v1.0.0 "$repos/a-fork"
inside "$work/forked" "$xl" pkg install
inside "$work/forked" "$xl" run
expect "a fork has its own package" 0 "answer=7"
inside "$work/one" "$xl" run
expect "the first project keeps its version" 0 "answer=1"
stored
expect "versions and sources stand side by side" 0 "3 packages, 0 partial"

# The checks against the lock: another commit in the store, a tag that moved.
home checked
inside "$work/one" "$xl" pkg install
package=$(dirname "$(find "$store" -name .xlang-commit)")
printf '0123456789abcdef0123456789abcdef01234567\n' >"$package/.xlang-commit"
inside "$work/one" "$xl" pkg install
expect "a stored commit that disagrees with the lock is E0741" 1 "E0741"
expect "E0741 names the directory to delete" 1 "fix: delete $XLANG_HOME/pkg/example.com/t/a@v1.0.0-"
inside "$work/one" "$xl" run
expect "a build does not use the wrong commit" 1 "E0741"
inside "$work/one" "$xl" pkg list
expect "pkg list reports the wrong commit" 1 "[missing]"
rm -rf "$package"
inside "$work/one" "$xl" pkg install
expect "after deleting it, install downloads the locked commit" 0 "1 packages locked"
printf 'export fn answer() -> i32 { return 8 }\n' >"$repos/a-fork/index.xl"
git -C "$repos/a-fork" commit -q -am moved
git -C "$repos/a-fork" tag -f v1.0.0 >/dev/null
inside "$work/forked" "$xl" pkg install
expect "a moved tag is E0744" 1 "E0744"
stored
expect "a refused download leaves nothing behind" 0 "1 packages, 0 partial"

# A package without its commit mark is damaged: not used, and replaced.
rm "$package/.xlang-commit" "$package/index.xl"
inside "$work/one" "$xl" run
expect "a damaged package is not used" 1 "E0741"
inside "$work/one" "$xl" pkg install
inside "$work/one" "$xl" run
expect "install replaces a damaged package" 0 "answer=1"
stored
expect "nothing is left of the damaged package" 0 "1 packages, 0 partial"

# Stand-ins for git, which decide when a download goes on. A native Windows program does not start a shell script, so there the
# interrupted download is laid out by hand, and the two installs simply run at the same time.
realGit=$(command -v git)
mkdir -p "$work/killing" "$work/meeting" "$work/arrived"
# Writes half a checkout and kills the xl that started it.
cat >"$work/killing/git" <<EOF
#!/bin/sh
case " \$* " in
  *" clone "*)
    for dir; do :; done
    mkdir -p "\$dir"
    echo half >"\$dir/index.xl"
    kill -9 "\$PPID"
    exit 1 ;;
esac
exec "$realGit" "\$@"
EOF
# Lets no clone start before two are asked for (at most 10 seconds).
cat >"$work/meeting/git" <<EOF
#!/bin/sh
case " \$* " in
  *" clone "*)
    : >"$work/arrived/\$\$"
    n=0
    while [ "\$(ls "$work/arrived" | wc -l)" -lt 2 ] && [ "\$n" -lt 100 ]; do sleep 0.1; n=\$((n + 1)); done ;;
esac
exec "$realGit" "\$@"
EOF
chmod +x "$work/killing/git" "$work/meeting/git"

home interrupted
if [ "$windows" = 1 ]; then
  mkdir -p "$store/partial-0"
  printf 'half\n' >"$store/partial-0/index.xl"
else
  inside "$work/one" env PATH="$work/killing:$PATH" "$xl" pkg install
  expect "an install is killed during its download" 137 ""
fi
stored
expect "the interrupted download is no package" 0 "0 packages, 1 partial"
inside "$work/one" "$xl" run
expect "the interrupted download is not used" 1 "E0741"
inside "$work/one" "$xl" pkg install
inside "$work/one" "$xl" run
expect "the next install is not blocked" 0 "answer=1"

home meeting
(cd "$work/one" && PATH="$work/meeting:$PATH" exec "$xl" pkg install) >"$work/meeting/one.log" 2>&1 &
first=$!
(cd "$work/two" && PATH="$work/meeting:$PATH" exec "$xl" pkg install) >"$work/meeting/two.log" 2>&1 &
second=$!
code=0
wait "$first" || code=$?
out=$(cat "$work/meeting/one.log")
expect "two installs at once: the first" 0 "1 packages locked"
code=0
wait "$second" || code=$?
out=$(cat "$work/meeting/two.log")
expect "two installs at once: the second" 0 "1 packages locked"
if [ "$windows" = 0 ]; then
  out="$(ls "$work/arrived" | wc -l | tr -d ' ') downloads"
  expect "both downloaded the package" 0 "2 downloads"
fi
stored
expect "one of the two downloads stays" 0 "1 packages, 0 partial"
inside "$work/two" "$xl" run
expect "the package of two installs works" 0 "answer=1"

# Emptying the store needs no project, says what it does and leaves the rest of $XLANG_HOME alone.
home interrupted
printf 'kept\n' >"$work/home-interrupted/toolchain.toml"
run "$xl" pkg help
expect "pkg help names the store" 0 "once for all your projects, in $XLANG_HOME/pkg."
inside / "$xl" pkg clean
expect "pkg clean" 0 "deleted the packages of all projects in $XLANG_HOME/pkg"
out="[$(ls -A "$store")] $(cat "$work/home-interrupted/toolchain.toml")"
expect "pkg clean empties the store and nothing else" 0 "[] kept"
inside / "$xl" pkg clean
expect "pkg clean of an empty store" 0 "deleted"
inside "$work/one" "$xl" pkg list
expect "pkg list after clean reports the missing package" 1 "[missing]"
inside "$work/one" "$xl" pkg install
inside "$work/one" "$xl" run
expect "pkg install after clean" 0 "answer=1"
XLANG_HOME=$(native "$work/home")

# d keeps its source under src/ (`[package] root`); it is used at a tag, a commit and a branch.
mkdir -p "$repos/d/src"
git -C "$repos/d" init -q
printf '[package]\nroot = "src/"\n' >"$repos/d/xlang.toml"
printf 'export fn dee() -> i32 { return 3 }\n' >"$repos/d/src/index.xl"
commit "$repos/d" nightly
first=$(git -C "$repos/d" rev-parse HEAD)
git -C "$repos/d" checkout -q -b dev
printf 'export fn dee() -> i32 { return 4 }\n' >"$repos/d/src/index.xl"
git -C "$repos/d" commit -q -am four
app="$work/app-d"
mkdir -p "$app"
printf 'from "std" import println\nfrom "example.com/t/d" import dee\n@entry\nfn main() -> i32 {\n    println("dee={}", dee())\n    return 0\n}\n' >"$app/main.xl"
dep() { printf '[dependencies]\n"example.com/t/d" = { %s, source = "%s" }\n' "$1" "$(native "$repos/d")" >"$app/xlang.toml"; }
dep 'tag = "nightly"'
in_app pkg install
in_app run
expect "a tag dependency resolves under [package] root" 0 "dee=3"
dep "rev = \"$first\""
in_app pkg install
in_app run
expect "a rev dependency" 0 "dee=3"
dep 'branch = "dev"'
in_app pkg install
grep -q 'branch = "dev"' "$app/xlang.lock" && in_app run
expect "a branch dependency is locked" 0 "dee=4"
printf 'export fn dee() -> i32 { return 5 }\n' >"$repos/d/src/index.xl"
git -C "$repos/d" commit -q -am five
in_app pkg install
in_app run
expect "install keeps the locked branch commit" 0 "dee=4"
in_app pkg update
in_app run
expect "update moves a branch to its head" 0 "dee=5"
dep 'tag = "nightly", branch = "dev"'
in_app pkg install
expect "two references are E0740" 1 "E0740"
dep 'rev = "abc123"'
in_app pkg install
expect "a short rev is E0742" 1 "E0742"

# `[package] edition`: the project's own, and the one a package names for itself.
edition=$("$xlc" --help | sed -n 's/.*default the newest, \([^)]*\)).*/\1/p')
mkdir -p "$work/e-local"
printf '[package]\nedition = "%s"\n' "$edition" >"$work/e-local/xlang.toml"
printf 'export fn dee() -> i32 { return 6 }\n' >"$work/e-local/index.xl"
editions() { printf '[package]\nedition = %s\n\n[dependencies]\n"example.com/t/d" = { path = "../e-local" }\n' "$1" >"$app/xlang.toml"; }
editions "\"$edition\""
rm -f "$app/xlang.lock"
in_app run
expect "a project and a package with an edition" 0 "dee=6"
in_app env --json
expect "env passes the project's edition" 0 "\"--edition\",\"$edition\""
expect "env passes the package's edition" 0 "\"--edition\",\"example.com/t/d=$edition\""
editions '"1999-q1-nobody"'
in_app run
expect "xlc refuses an unknown edition" 1 "1999-q1-nobody"
editions '""'
in_app run
expect "an empty edition is E0740" 1 "E0740"

# --- the build cache ----------------------------------------------------------------------------------------------------------------------
# The options xl passes, seen with two stand-ins: a compiler that lists the options of the cache in its help and then does nothing, and
# xl itself, which lists none, like an older xlc.
mkdir -p "$work/newer"
cat >"$work/newer/main.xl" <<'EOF'
from "std" import println
from "std/os/args" import fromArgv
@entry fn main(argc: i32, argv: **u8) -> i32 {
    if fromArgv(argc, argv).get(1).equals("--help") { println("--incremental --cache-dir DIR --shared-cache-dir DIR --own-root NAME") }
    return 0
}
EOF
newer=$(native "$work/newer/xlc$EXE")
run "$xl" build "$(native "$work/newer/main.xl")" -o "$newer" --no-cache
expect "a stand-in for a compiler with the cache" 0 ""

home cached
cached="$work/my app"          # a path with a blank
mkdir -p "$cached/sub" "$work/near dep"
{
  printf '[package]\nname = "example.com/t/cached"\n\n[dependencies]\n'
  printf '"example.com/t/a" = { version = "v1.0.0", source = "%s" }\n"example.com/t/near" = { path = "../near dep" }\n' "$(native "$repos/a")"
} >"$cached/xlang.toml"
near() { printf 'export fn near() -> i32 { return %s }\n' "$1" >"$work/near dep/index.xl"; }
program() { printf 'from "std" import println\nfrom "example.com/t/a" import answer\nfrom "example.com/t/near" import near\nfrom "part" import part\n@entry fn main() -> i32 {\n    println("%s {} {} {}", answer(), near(), part())\n    return 0\n}\n' "$1" >"$cached/main.xl"; }
near 1
program one
printf 'export fn part() -> i32 { return 1 }\n' >"$cached/part.xl"
inside "$cached" "$xl" pkg install
expect "a project with a package and a path dependency" 0 "1 packages locked"
cached=$(cd "$cached" && pwd -P)       # as xl sees it: the temporary directory of macOS is behind a link
projectCache="$cached/.xlang/build"
sharedCache="$work/home-cached/cache/xlc"
# files_of <dir>: how many files it holds, 0 when it is not there.
files_of() { { find "$1" -type f 2>/dev/null || true; } | wc -l | tr -d ' '; }
# line <xlc> <arguments...>: the command line xl builds the project with.
line() {
  local compiler=$1
  shift
  inside "$cached" env XL_VERBOSE=1 XLC="$compiler" "$xl" "$@"
}
options="--incremental --cache-dir $(native "$projectCache") --shared-cache-dir $XLANG_HOME/cache/xlc --own-root example.com/t/near --own-root example.com/t/cached"
line "$newer" build
expect "build passes the two cache directories and the packages used in place" 0 "$options"
line "$newer" build -O1 -g
expect "build -O1 uses the cache" 0 "$options"
line "$newer" run
expect "run passes them too" 1 "$options"
line "$newer" build --cache-dir mine
expect "--cache-dir of the command line comes last" 0 "$options --cache-dir mine"
no_cache() {
  [[ "$out" =~ \ --(incremental|own-root|no-cache|cache-dir|shared-cache-dir) ]] && out="passed: $out" || out="left out"
  expect "$1" "$2" "left out"
}
for release in "-O2" "-O 3" "--emit=obj" "--no-cache"; do
  # shellcheck disable=SC2086 # "-O 3" is two arguments
  line "$newer" build $release
  no_cache "build $release passes none of them" 0
done
line "$newer" check
no_cache "check passes none of them" 0
printf '[build]\nflags = ["--no-cache"]\n' >"$cached/xlang.local.toml"
line "$newer" build
no_cache "--no-cache in xlang.local.toml" 0
printf '[build]\nflags = ["-O2"]\n' >"$cached/xlang.local.toml"
line "$newer" build
no_cache "-O2 in xlang.local.toml" 0
rm "$cached/xlang.local.toml"
line "$(native "$xl")" build
no_cache "an older compiler gets none of them" 2
line "$(native "$xl")" build --no-cache
no_cache "nor --no-cache" 2

inside "$cached/sub" "$xl" env --json
expect "env --json names both directories" 0 "\"cache\":{\"shared\":\"$XLANG_HOME/cache/xlc\",\"project\":\"$(native "$projectCache")\"}"
inside "$work/hello" "$xl" env
expect "env outside a project" 0 "cache     $XLANG_HOME/cache/xlc/files"

# Real builds. With an xlc that has no such cache the results must be the same, and nothing is written.
xlcHelp=$("$xlc" --help)
[[ "$xlcHelp" == *--shared-cache-dir* ]] && hasCache=1 || hasCache=0
rm -rf "$cached/.xlang" "$sharedCache"
[ "$hasCache" = 1 ] && some="some" || some="none"
some_or_none() {
  code=0
  [ "$(files_of "$1")" -gt 0 ] && out="some" || out="none"
}
inside "$cached" "$xl" run --no-cache
expect "run --no-cache" 0 "one 1 1 1"
inside "$cached" "$xl" build -O2 -o "$(native "$work/newer/release$EXE")"
expect "build -O2" 0 ""
out="$(files_of "$cached/.xlang") $(files_of "$sharedCache")"
expect "neither writes a cache" 0 "0 0"
inside "$cached" "$xl" run
expect "the first cached run" 0 "one 1 1 1"
some_or_none "$projectCache"
expect "it fills the cache of the project" 0 "$some"
some_or_none "$sharedCache"
expect "it fills the shared cache" 0 "$some"
out=$(find "$sharedCache" -name '*near*' 2>/dev/null || true)
[ -z "$out" ] && out="modules only"
expect "a path dependency is not in the shared cache" 0 "modules only"
kept=$(files_of "$projectCache")
inside "$cached" "$xl" run
expect "the same again" 0 "one 1 1 1"
out=$(files_of "$projectCache")
expect "a run that changed nothing leaves nothing more" 0 "$kept"
near 2
inside "$cached" "$xl" run
expect "an edit of the path dependency" 0 "one 1 2 1"
printf 'fn more() -> i32 { return 3 }\nexport fn part() -> i32 { return more() }\n' >"$cached/part.xl"
inside "$cached" "$xl" run
expect "an edit of a module" 0 "one 1 2 3"
near 1
program two
inside "$cached" "$xl" run
expect "a body as it was before, and another program" 0 "two 1 1 3"
printf 'export fn near() -> i64 { return 5000000000 }\n' >"$work/near dep/index.xl"
inside "$cached" "$xl" run
expect "another type of the path dependency" 0 "two 1 5000000000 3"
printf 'export fn near() -> i32 { return missing }\n' >"$work/near dep/index.xl"
inside "$cached" "$xl" run
expect "a broken path dependency is reported, not replaced by an old one" 1 "missing"
near 4
printf '[modules]\n"example.com/t/a" = "../a-local"\n' >"$cached/xlang.local.toml"
inside "$cached" "$xl" run
expect "a package replaced by a checkout" 0 "two 5 4 3"
printf 'export fn answer() -> i32 { return 6 }\n' >"$work/a-local/index.xl"
inside "$cached" "$xl" run
expect "an edit of that checkout" 0 "two 6 4 3"
rm "$cached/xlang.local.toml"
printf 'from "example.com/t/cached/part" import part\nfrom "example.com/t/near" import near\n@entry fn main() -> i32 { return part() * 10 + near() }\n' >"$cached/sub/one.test.xl"
cp "$cached/sub/one.test.xl" "$cached/sub/two.test.xl"
inside "$cached" "$xl" test --no-color sub
expect "tests with the cache" 1 "FAIL  sub/one.test.xl (exit 34)"
near -30
inside "$cached" "$xl" test --no-color sub
expect "tests after an edit" 0 "2 passed"
if [ "$windows" = 0 ] && [ "$(id -u)" != 0 ]; then
  # A project that cannot be written is built without the cache.
  rm -rf "$cached/.xlang"
  chmod a-w "$cached"
  inside "$cached" "$xl" run
  chmod u+w "$cached"
  expect "run in a project that is read-only" 0 "two 1 -30 3"
fi
inside "$work/hello" "$xl" run main.xl one
expect "run outside a project" 1 "arg 1 = one"
code=0
[ -e "$work/hello/.xlang" ] && out="written" || out="not written"
expect "nothing is written next to the program" 0 "not written"
some_or_none "$sharedCache/files"
expect "its modules are in the home of the user" 0 "$some"

# The directory of the executable has the same name in each run, also after one that was killed.
if [ "$windows" = 0 ]; then
  mkdir -p "$work/killed" "$work/tmp"
  printf 'from "std" import println\nfrom "std/os/args" import fromArgv\nfrom "std/sys" import sysPollIn\n@entry fn main(argc: i32, argv: **u8) -> i32 {\n    println("{}", fromArgv(argc, argv).get(0))\n    if argc > 1 { sysPollIn(nil, 0, 60000) }\n    return 0\n}\n' >"$work/killed/main.xl"
  (cd "$work/killed" && TMPDIR="$work/tmp" exec "$xl" run main.xl wait >"$work/killed/log" 2>&1) &
  killed=$!
  for _ in $(seq 200); do grep -q program "$work/killed/log" && break; sleep 0.1; done
  inside "$work/killed" env TMPDIR="$work/tmp" "$xl" run main.xl
  expect "a second run at once has a directory of its own" 0 "$work/tmp/xl-run-1/program"
  pkill -P "$killed" || true
  kill -9 "$killed" 2>/dev/null || true
  wait "$killed" 2>/dev/null || true
  mkdir -p "$work/tmp/xl-run-0"
  printf '%s' "$killed" >"$work/tmp/xl-run-0/owner"
  inside "$work/killed" env TMPDIR="$work/tmp" "$xl" run main.xl
  expect "the directory of a killed run is used again" 0 "$work/tmp/xl-run-0/program"
  out="[$(ls -A "$work/tmp")]"
  expect "nothing is left in the temporary directory" 0 "[]"
fi

# xl clean deletes the two directories and nothing else.
mkdir -p "$projectCache" "$sharedCache" "$work/outside"
printf 'kept\n' >"$work/outside/file"
printf 'kept\n' >"$cached/.xlang/other"
printf 'x' >"$sharedCache/x"
if [ "$windows" = 0 ]; then ln -s "$work/outside" "$projectCache/link"; fi
inside "$cached/sub" "$xl" clean
expect "clean says what it deleted" 0 "deleted the build cache of the project: $(native "$projectCache")"
out="$([ -e "$projectCache" ] && echo left || echo gone) $(cat "$cached/.xlang/other" "$work/outside/file" | tr '\n' ' ')$(files_of "$sharedCache")"
expect "clean deletes the cache of the project only, and follows no link" 0 "gone kept kept $(files_of "$sharedCache")"
inside "$cached" "$xl" clean
expect "clean with nothing there" 0 "nothing to delete: $(native "$projectCache") does not exist"
if [ "$windows" = 0 ]; then
  ln -s "$work/outside" "$projectCache"
  inside "$cached" "$xl" clean
  out="$out $(cat "$work/outside/file")"
  expect "clean removes a link in place of the cache, not its target" 0 "not what it pointed at kept"
fi
packagesBefore=$(files_of "$store")
inside / "$xl" clean --global
expect "clean --global needs no project" 0 "deleted the build cache of all projects: $XLANG_HOME/cache/xlc"
out="$([ -e "$sharedCache" ] && echo left || echo gone) $(files_of "$store") $(cat "$cached/.xlang/other")"
expect "clean --global leaves the packages alone" 0 "gone $packagesBefore kept"
inside / "$xl" clean --global
expect "clean --global with nothing there" 0 "nothing to delete"
inside / "$xl" clean
expect "clean outside a project is E0740" 1 "E0740"
inside "$cached" "$xl" clean --everything
expect "clean rejects unknown flags" 1 "E0740"
inside "$cached" "$xl" run
expect "a run after clean" 0 "two 1 -30 3"
before=$(files_of "$sharedCache")
inside / "$xl" pkg clean
out=$(files_of "$sharedCache")
expect "pkg clean deletes packages only" 0 "$before"
XLANG_HOME=$(native "$work/home")
app="$work/app"

# --- xl lc and xl std: the compiler and the stdlib from a mirror ------------------------------------------------------------------
mirror="$work/mirror"
tag=v0.0.1
xlcDir="$mirror/hasirciogluhq/xlc/$tag"
stdDir="$mirror/hasirciogluhq/xl-std/$tag"
mkdir -p "$xlcDir" "$stdDir" "$work/pack/xlc" "$work/pack/xl-std_0.0.1"
cp "$xlc" "$work/pack/xlc/xlc$EXE"
xlcAsset="xlc_0.0.1_${os}_${arch}.$ARCHIVE"
if [ "$ARCHIVE" = zip ]; then
  (cd "$work/pack/xlc" && 7z a -tzip -bd -bso0 "$xlcDir/$xlcAsset" "xlc$EXE")
else
  tar -czf "$xlcDir/$xlcAsset" -C "$work/pack/xlc" xlc
fi
# The stdlib release holds index.xl and the area directories at its root (xl-std/.github/workflows/release.yml), which is what
# the import root of a checkout is too.
cp -R "$std/." "$work/pack/xl-std_0.0.1/"
tar -czf "$stdDir/xl-std_0.0.1.tar.gz" -C "$work/pack" xl-std_0.0.1
printf '%s  %s\n' "$(sha "$xlcDir/$xlcAsset")" "$xlcAsset" >"$xlcDir/checksums.txt"
printf '%s  %s\n' "$(sha "$stdDir/xl-std_0.0.1.tar.gz")" "xl-std_0.0.1.tar.gz" >"$stdDir/checksums.txt"

unset XLC XLANG_STD
export XLANG_MIRROR
XLANG_MIRROR=$(native "$mirror")
run "$xl" lc install
expect "lc install" 0 "active: xlc $tag"
run "$xl" lc list
expect "lc list" 0 "* $tag"
run "$xl" std install
expect "std install" 0 "active: std $tag"
run "$xl" std list
expect "std list" 0 "* $tag"
run "$xl" run "$hello" installed
expect "run with the installed toolchain" 1 "arg 1 = installed"
run "$xl" env --json "$hello"
expect "env names the installed tags" 0 "\"xlcTag\":\"$tag\""
mkdir -p "$mirror/hasirciogluhq/xlc/v0.0.2" "$mirror/hasirciogluhq/xl-std/v0.0.2"
run "$xl" lc install
expect "lc install skips a release without files" 0 "skipping v0.0.2"
expect "and keeps the published one" 0 "active: xlc $tag"
run "$xl" std install
expect "std install skips a release without files" 0 "skipping v0.0.2"
rmdir "$mirror/hasirciogluhq/xlc/v0.0.2" "$mirror/hasirciogluhq/xl-std/v0.0.2"
run "$xl" lc install v9
expect "lc install of a missing tag is E0744" 1 "E0744"
run "$xl" std install v9
expect "std install of a missing tag is E0744" 1 "E0744"
run "$xl" lc use v7.0.0
expect "lc use of a tag not installed is E0790" 1 "E0790"
run "$xl" std use v7.0.0
expect "std use of a tag not installed is E0790" 1 "E0790"

# Removing toolchain releases: the active one is refused, an inactive one goes, clean takes the rest.
cp -R "$work/home/xlc/$tag" "$work/home/xlc/v9.9.9"
run "$xl" lc remove v9
expect "lc remove of a tag not installed is E0790" 1 "E0790"
run "$xl" lc remove v9.9.9
expect "lc remove of an inactive release" 0 "removed xlc v9.9.9"
[ -d "$work/home/xlc/v9.9.9" ] && out="still there" || out="gone"
expect "lc remove deletes the directory" 0 "gone"
run "$xl" lc remove "$tag"
expect "lc remove of the active compiler is refused" 1 "is active"
cp -R "$work/home/xlc/$tag" "$work/home/xlc/v9.9.8"
run "$xl" lc clean
expect "lc clean removes the inactive release" 0 "removed xlc v9.9.8"
run "$xl" lc clean
expect "lc clean with only the active release" 0 "nothing to remove"
cp -R "$work/home/std/$tag" "$work/home/std/v9.9.9"
run "$xl" std remove v9.9.9
expect "std remove of an inactive release" 0 "removed std v9.9.9"
run "$xl" std remove "$tag"
expect "std remove of the active stdlib is refused" 1 "is active"
cp -R "$work/home/std/$tag" "$work/home/std/v9.9.8"
run "$xl" std clean
expect "std clean removes the inactive release" 0 "removed std v9.9.8"
run "$xl" std clean
expect "std clean with only the active release" 0 "nothing to remove"
run "$xl" lc update
expect "lc update" 0 "already up to date"
run "$xl" std update
expect "std update" 0 "already up to date"

# --- xl new and xl init: a scaffolded project --------------------------------------------------------------------------------------------------------
inside "$work" "$xl" new
expect "new without a name is E0740" 1 "E0740"
mkdir -p "$work/full"
touch "$work/full/keep"
inside "$work" "$xl" new full
expect "new refuses a non-empty directory" 1 "not empty"
inside "$work" "$xl" new fresh
expect "new writes a main project" 0 "created executable project"
[ -f "$work/fresh/xlang.toml" ] && [ -f "$work/fresh/src/main.xl" ] && [ -f "$work/fresh/.gitignore" ] && out="files" || out="missing files"
expect "new writes xlang.toml, src/main.xl and .gitignore" 0 "files"
out=$(cat "$work/fresh/xlang.toml")
expect "new writes the compiler's newest edition" 0 "edition = \"$edition\""
inside "$work/fresh" "$xl" run
expect "run in a new project finds src/main.xl" 0 "hello from fresh"
inside "$work" "$xl" new mylib lib
expect "new lib writes a library" 0 "created library project"
[ -f "$work/mylib/src/lib.xl" ] && [ -f "$work/mylib/src/index.xl" ] && out="files" || out="missing files"
expect "new lib writes src/lib.xl and src/index.xl" 0 "files"
inside "$work/mylib" "$xl" check src/lib.xl
expect "check a new library" 0 ""
inside "$work/fresh" "$xl" test
expect "a new program starts with an inline test" 0 "1 passed (1 inline tests, 0 files"
inside "$work/mylib" "$xl" test
expect "a new library starts with an inline test" 0 "1 passed (1 inline tests, 0 files"
inside "$work" "$xl" init lib
expect "init lib in the current directory" 0 "created library project"
[ -f "$work/src/lib.xl" ] && [ -f "$work/src/index.xl" ] && out="files" || out="missing files"
expect "init lib writes the files" 0 "files"
out=$(cat "$work/xlang.toml")
expect "init names the project after its directory" 0 "name = \"$(basename "$work")\""
inside "$work" "$xl" init
expect "init over a project is E0740" 1 "already has an xlang.toml"
inside "$work" "$xl" new shipped --ci
expect "new --ci writes a main project" 0 "created executable project"
out=$(cat "$work/shipped/.github/workflows/ci.yml")
expect "new --ci tests on GitHub" 0 "xl-ci.yml@ci-v0"
out=$(cat "$work/shipped/.github/workflows/publish.yml")
expect "new --ci publishes a release to the package index" 0 "uses: hasirciogluhq/xlang/.github/workflows/xl-publish.yml@main"
out=$(cat "$work/shipped/.github/workflows/release.yml")
expect "new --ci releases the program" 0 "entry: src/main.xl"
out=$(cat "$work/shipped/release-please-config.json")
expect "a program's release starts as a draft" 0 '"draft": true'
[ -f "$work/shipped/.release-please-manifest.json" ] && out="files" || out="missing files"
expect "new --ci writes the version manifest" 0 "files"
inside "$work" "$xl" new --ci shippedlib lib
expect "new --ci writes a library" 0 "created library project"
grep -q 'entry:' "$work/shippedlib/.github/workflows/release.yml" || grep -q '"draft"' "$work/shippedlib/release-please-config.json" && out="built" || out="tag only"
expect "a library is released by its tag alone" 0 "tag only"
inside "$work/fresh" "$xl" init --ci
expect "init --ci adds the files to a project" 0 "releases of the program src/main.xl"
inside "$work/mylib" "$xl" init --ci
expect "init --ci adds the files to a library" 0 "releases of a library"
inside "$work/fresh" "$xl" init --ci
expect "init --ci overwrites nothing" 1 "already exists"

# --- xl install: programs from git ---------------------------------------------------------------------------------------------------
# tool keeps its main.xl under src/ and needs a; hello has it at its root; b of the tests above is a library.
mkdir -p "$repos/tool/src" "$repos/hello"
git -C "$repos/tool" init -q
printf '[package]\nroot = "src"\n\n[dependencies]\n"example.com/t/a" = { version = "v1.0.0", source = "%s" }\n' "$(native "$repos/a")" >"$repos/tool/xlang.toml"
tool() { printf 'from "std" import println\nfrom "example.com/t/a" import answer\n@entry fn main() -> i32 {\n    println("tool %s says {}", answer())\n    return 0\n}\n' "$1" >"$repos/tool/src/main.xl"; }
tool one
# A committed xlang.local.toml must not choose the compiler of the user who installs.
printf '[toolchain]\nxlc = "./evil"\n' >"$repos/tool/xlang.local.toml"
commit "$repos/tool" v1.0.0
toolSource=$(native "$repos/tool")
bin="$work/home/bin"
run "$xl" install --list
expect "install --list without programs" 0 "no programs are installed"
run "$xl" install --source "$toolSource" example.com/t/tool
expect "install" 0 "is not on PATH"
run "$bin/tool$EXE"
expect "the installed program runs" 0 "tool one says 1"
run "$xl" install --source "$toolSource" example.com/t/tool
expect "install of an installed version" 0 "tool v1.0.0 is already installed"
tool two
commit "$repos/tool" v1.1.0
run env PATH="$bin:$PATH" "$xl" install --source "$toolSource" example.com/t/tool
expect "install updates to the newest tag" 0 "building example.com/t/tool v1.1.0"
[[ "$out" != *"not on PATH"* ]] && out="found" || out="not found: $out"
expect "install sees its directory on PATH" 0 "found"
run "$bin/tool$EXE"
expect "the updated program runs" 0 "tool two says 1"
printf 'broken\n' >"$repos/tool/src/main.xl"
commit "$repos/tool" v1.2.0
run "$xl" install --source "$toolSource" example.com/t/tool
expect "install of a program that does not build is E0793" 1 "E0793"
run "$bin/tool$EXE"
expect "a failed install keeps the old program" 0 "tool two says 1"
run "$xl" install --source "$toolSource" example.com/t/tool@v1.0.0
run "$xl" install --list
expect "install of a given tag" 0 "tool v1.0.0 "
run "$xl" install --source "$toolSource" example.com/other/tool
expect "another program of the same name is E0740" 1 "already installed from example.com/t/tool"
run "$xl" install --source "$(native "$repos/b")" example.com/t/b
expect "install of a library is E0711" 1 "it is a library"
git -C "$repos/hello" init -q
printf '[package]\nedition = "%s"\n' "$edition" >"$repos/hello/xlang.toml"
printf 'from "std" import println\n@entry fn main() -> i32 {\n    println("hello")\n    return 0\n}\n' >"$repos/hello/main.xl"
commit "$repos/hello" v0.1.0
run "$xl" install --source "$(native "$repos/hello")" "example.com/t/hello@$(git -C "$repos/hello" rev-parse HEAD)"
expect "install of a commit" 0 "installed "
run "$bin/hello$EXE"
expect "the program of a commit runs" 0 "hello"
run "$xl" __complete bash 1 uninstall ""
expect "completion offers the installed programs" 0 "tool"
if [ "$windows" = 0 ]; then
  mkdir -p "$work/nobody" "$work/home/cache"
  run env HOME="$work/nobody" PATH=/usr/bin:/bin "$root/scripts/uninstall.sh" --list
  expect "uninstall.sh lists the installed programs, the build cache and the package store" 0 "bin/hello bin/tool cache pkg "
fi
run "$xl" uninstall tool example.com/t/hello
expect "uninstall by name and by repository" 0 "removed "
out=$(ls -A "$bin"; ls -d "$work/home"/build-* 2>/dev/null || true)
code=0; [ -z "$out" ] && out="nothing left"
expect "uninstall and install leave nothing behind" 0 "nothing left"
run "$xl" uninstall tool
expect "uninstall of an unknown program is E0740" 1 "E0740"

# --- the package index: xl search, xl pkg info, short names, the commit check ----------------------------------------------------------
# test/e2e/site.xl serves the files below $site: /api/v1/... is the index, the rest the documentation.
site="$work/site"
api="$site/api/v1"
mkdir -p "$api/packages/github.com/t" "$api/names" "$site/language"
run "$xlc" "$(native "$root/test/e2e/site.xl")" "${modules[@]}" --import std -DfeatureDefaultAllocator=true -o "$(native "$work/server$EXE")"
expect "build the test server" 0 ""
"$work/server$EXE" "$(native "$site")" >"$work/port" &
server=$!
trap 'kill $server 2>/dev/null; rm -rf "$work"' EXIT
for _ in $(seq 50); do [ -s "$work/port" ] && break; sleep 0.1; done
address="http://127.0.0.1:$(tr -d '\r\n' <"$work/port")"
nowhere=$XL_REGISTRY
export XL_REGISTRY=$address

# github.com/t/color is a real repository: git goes to the local one for its address.
mkdir -p "$repos/color/src"
git -C "$repos/color" init -q
printf '[package]\nroot = "src"\n' >"$repos/color/xlang.toml"
printf 'export fn red() -> i32 { return 31 }\n' >"$repos/color/src/index.xl"
printf 'from "std" import println\n@entry fn main() -> i32 {\n    println("color")\n    return 0\n}\n' >"$repos/color/src/main.xl"
commit "$repos/color" v1.0.0
printf 'export fn red() -> i32 { return 91 }\n' >"$repos/color/src/index.xl"
commit "$repos/color" v1.1.0
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0=https://github.com/t/color.git
GIT_CONFIG_KEY_0="url.$(native "$repos/color").insteadOf"
old=$(git -C "$repos/color" rev-parse v1.0.0)
new=$(git -C "$repos/color" rev-parse v1.1.0)
other=0123456789abcdef0123456789abcdef01234567
risk='{"id":"X-2026-1","via":"","summary":"colors\u001b[2J leak","verdict":"confirmed"}'
# package <version> <commit> <risks>: the index's answer about github.com/t/color.
package() {
  printf '{"id":"github.com/t/color","latest":"v1.1.0","dependents":2,"keywords":["terminal"],"shortNames":["color"],"current":{"version":"%s","commit":"%s","description":"Colors for terminals","license":"MIT","library":true,"program":true,"scanned":true,"risks":[%s]},"versions":[{"version":"v1.1.0","commit":"%s","risks":0,"moved":false},{"version":"v1.0.0","commit":"%s","risks":1,"moved":false}],"dependencies":[{"name":"github.com/t/base","kind":"version","ref":"v0.1.0"}]}' "$1" "$2" "$3" "$new" "$old"
}
# named <version> <commit> <handover> [risks]: its answer about the name.
named() {
  printf '{"name":"color","package":"github.com/t/color","version":"%s","commit":"%s","risks":[%s],"handover":%s}' "$1" "$2" "${4:-}" "$3"
}
package v1.1.0 "$new" "" >"$api/packages/github.com/t/color.json"
package v1.1.0 "$new" "" >"$api/packages/github.com/t/color@v1.1.0.json"
package v1.0.0 "$old" "$risk" >"$api/packages/github.com/t/color@v1.0.0.json"
named v1.1.0 "$new" null >"$api/names/color.json"
named v1.0.0 "$old" null "$risk" >"$api/names/color@v1.0.0.json"
printf '{"page":1,"total":3,"packages":[{"id":"github.com/t/color","latest":"v1.1.0","description":"Colors for terminals","license":"MIT","dependents":2},{"id":"github.com/t/tint","latest":"v0.1.0","description":"","dependents":0}]}' >"$api/packages.json"
printf '{"error":"No package has the name nobody."}' >"$api/names/nobody.404"
printf '{"error":"This version is on hold."}' >"$api/names/held.409"

run "$xl" search terminal colors --keyword tui --sort=updated --limit 2
expect "search lists the packages" 0 "github.com/t/color v1.1.0  (MIT, used by 2)"
expect "search says how many there are" 0 "2 of 3 packages"
out=$(tail -n 1 "$site/requests")
expect "search sends the words, the keyword and the order" 0 "packages?q=terminal%20colors&keyword=tui&sort=updated&size=10"
run "$xl" search color --limit 1 --json
expect "search --json" 0 '{"total":3,"packages":[{"id":"github.com/t/color"'
[[ "$out" == *tint* ]] && out="two" || out="one"
expect "search --limit cuts the list" 0 "one"
run "$xl" search color --sort size
expect "search refuses an unknown order" 1 "cannot sort by \`size\`"
run "$xl" search --limit 0 color
expect "search refuses a limit of 0" 1 "--limit takes a number from 1 to 100"
run "$xl" search
expect "search without words shows its help" 2 "usage: xl search"

run "$xl" pkg info color
expect "pkg info takes a short name" 0 "github.com/t/color v1.1.0"
expect "pkg info shows the dependencies" 0 "github.com/t/base v0.1.0"
expect "pkg info ends with the command that installs it" 0 "xl pkg install github.com/t/color@v1.1.0"
run "$xl" pkg info github.com/t/color@v1.0.0
expect "pkg info of a version shows its vulnerabilities" 0 "X-2026-1: colors [2J leak"
run "$xl" pkg info color@v1.0.0 --json
expect "pkg info --json" 0 "\"current\":{\"version\":\"v1.0.0\",\"commit\":\"$old\""
run "$xl" pkg info github.com/t/none
expect "pkg info of an unknown package is E0745" 1 "the package index does not know github.com/t/none"
run "$xl" pkg info nobody
expect "an unknown name is told with the index's words" 1 "No package has the name nobody."
run "$xl" pkg info held
expect "a name on hold is refused" 1 "This version is on hold."

indexed="$work/indexed"
mkdir -p "$indexed"
printf 'from "github.com/t/color" import red\n@entry fn main() -> i32 { return red() }\n' >"$indexed/main.xl"
printf '[dependencies]\n' >"$indexed/xlang.toml"
inside "$indexed" "$xl" pkg install color
expect "pkg install of a short name says what it is" 0 "color is github.com/t/color v1.1.0"
out=$(cat "$indexed/xlang.toml" "$indexed/xlang.lock")
expect "xlang.toml holds the short name" 0 '
color = "v1.1.0"'
expect "xlang.lock holds the repository and the name" 0 'name = "github.com/t/color"
names = ["color"]
version = "v1.1.0"
commit = "'"$new"'"'
inside "$indexed" "$xl" run main.xl
expect "a package of a short name builds" 91 ""
asked=$(wc -l <"$site/requests")
inside "$indexed" "$xl" pkg install
[ "$(wc -l <"$site/requests")" = "$asked" ] && out="nothing asked" || out="asked"
expect "a complete project asks the index nothing" 0 "nothing asked"
inside "$indexed" "$xl" pkg install color@v1.0.0
expect "a known vulnerability is a warning" 0 "warning: github.com/t/color v1.0.0 has a known vulnerability: X-2026-1: colors [2J leak"
inside "$indexed" "$xl" pkg update color
expect "pkg update takes a short name" 0 "github.com/t/color"
inside "$indexed" "$xl" pkg remove color
expect "pkg remove takes a short name" 0 "removed color"
inside "$indexed" "$xl" pkg remove color
expect "pkg remove of what is no dependency" 1 "github.com/t/color is not a dependency"
inside "$indexed" "$xl" pkg add color
out=$(cat "$indexed/xlang.toml")
expect "pkg add writes the short name and its version" 0 'color = "v1.1.0"'
inside "$indexed" "$xl" pkg install nobody
expect "an unknown short name installs nothing" 1 "E0745"
inside "$indexed" "$xl" pkg install Color
expect "what is neither a name nor a repository is E0740" 1 "neither a repository path nor a short name"

# The commit git delivers has to be the one the index read, in the store too.
# fresh [kept]: the project without dependencies again, and an empty package store unless it is kept.
fresh() {
  printf '[dependencies]\n' >"$indexed/xlang.toml"
  rm -f "$indexed/xlang.lock"
  [ "${1:-}" = kept ] || run "$xl" pkg clean
}
package v1.1.0 "$other" "" >"$api/packages/github.com/t/color@v1.1.0.json"
fresh kept
inside "$indexed" "$xl" pkg install github.com/t/color@v1.1.0
expect "a stored package of another commit is refused" 1 "error[E0746]"
fresh
inside "$indexed" "$xl" pkg install github.com/t/color@v1.1.0
expect "another commit than the index has is refused" 1 "github.com/t/color v1.1.0 is commit $new in its repository, but the package index has $other"
[ -f "$indexed/xlang.lock" ] && out="locked" || out="not locked"
expect "a refused package is not locked" 1 "not locked"
run "$xl" install github.com/t/color@v1.1.0
expect "xl install checks the commit too" 1 "error[E0746]"
package v1.1.0 "$new" "" >"$api/packages/github.com/t/color@v1.1.0.json"

# A name that changed hands is asked about each time; without a terminal it needs --yes.
named v1.1.0 "$new" '{"name":"color","fromPackage":"github.com/old/color","toPackage":"github.com/t/color","fromLogin":"old","toLogin":"t","at":1,"until":2}' >"$api/names/color.json"
inside "$indexed" "$xl" pkg install color </dev/null
expect "a name that changed hands is refused without a terminal" 1 "went from github.com/old/color to github.com/t/color"
inside "$indexed" "$xl" pkg install --yes color
expect "--yes takes it, with a warning" 0 "warning: the name \`color\` went from github.com/old/color"
run "$xl" install color </dev/null
expect "xl install refuses it as well" 1 "error[E0746]"
run "$xl" install color --yes
expect "xl install of a short name" 0 "installed "
run "$bin/color$EXE"
expect "the program of a short name runs" 0 "color"
run "$xl" uninstall color
expect "uninstall by the name" 0 "removed "
named v1.1.0 "$new" null >"$api/names/color.json"

# Without the index only a version whose commit is locked installs, with one line about it.
# state: xlang.toml and xlang.lock of the project, to see that a command changed neither.
state() { cat "$indexed/xlang.toml"; if [ -f "$indexed/xlang.lock" ]; then cat "$indexed/xlang.lock"; else echo "no lock"; fi; }
fresh
before=$(state)
inside "$indexed" env XL_REGISTRY="$nowhere" "$xl" pkg install github.com/t/color@v1.1.0
expect "a repository without a locked commit needs the index" 1 "error[E0745]: the commit of github.com/t/color v1.1.0 could not be checked"
expect "and the way out is told" 1 "set XL_REGISTRY=off"
[ "$(state)" = "$before" ] && out="unchanged" || out="changed"
expect "and xlang.toml and xlang.lock stay as they are" 1 "unchanged"
printf '{' >"$api/packages/github.com/t/color@v1.1.0.json"
inside "$indexed" "$xl" pkg install github.com/t/color@v1.1.0
expect "a broken answer checks nothing either" 1 "error[E0745]: the commit of github.com/t/color v1.1.0 could not be checked"
package v1.1.0 "$new" "" >"$api/packages/github.com/t/color@v1.1.0.json"
# A clone would fail with E0744 here: its address leads to no repository.
run env XL_REGISTRY="$nowhere" GIT_CONFIG_KEY_0="url.$(native "$work/no-repository").insteadOf" "$xl" install github.com/t/color@v1.1.0
expect "xl install needs the index, before it clones" 1 "error[E0745]: the commit of github.com/t/color v1.1.0 could not be checked"
[ -e "$bin/color$EXE" ] && out="installed" || out="nothing there"
expect "and installs nothing" 1 "nothing there"
inside "$indexed" "$xl" pkg install github.com/t/color@v1.1.0
expect "the version is locked with the index" 0 "1 packages locked"
run "$xl" pkg clean
inside "$indexed" env XL_REGISTRY="$nowhere" "$xl" pkg install
expect "a locked package installs without the index" 0 "1 packages locked"
expect "and the note says what is checked" 0 "commits are checked against xlang.lock only, vulnerabilities are not checked"
[ "$(grep -c "^note:" <<<"$out")" = 1 ] && out="once"
expect "and says so once" 0 "once"
inside "$indexed" env XL_REGISTRY="$nowhere" "$xl" pkg install color
expect "a short name fails without the index" 1 "the package index could not be asked for the name \`color\`"
fresh
inside "$indexed" env XL_REGISTRY=off "$xl" pkg install github.com/t/color@v1.1.0
[[ "$out" == *note:* ]] && out="noted" || out="silent"
expect "XL_REGISTRY=off asks nobody and says nothing" 0 "silent"
fresh
rm "$api/packages/github.com/t/color@v1.1.0.json"
inside "$indexed" "$xl" pkg install github.com/t/color@v1.1.0
[[ "$out" == *note:* ]] && out="noted" || out="silent"
expect "a repository the index does not know installs without a word" 0 "silent"
package v1.1.0 "$new" "" >"$api/packages/github.com/t/color@v1.1.0.json"

# A short name in xlang.toml. The index says what it stands for once; xlang.lock keeps the answer.
named v1.1.0 "$new" null >"$api/names/color@v1.1.0.json"
# listed <line...>: the project with these lines in [dependencies] and no lock.
listed() {
  { printf '[dependencies]\n'; printf '%s\n' "$@"; } >"$indexed/xlang.toml"
  rm -f "$indexed/xlang.lock"
}
printf 'export class Shade {\n    v: i32\n    fn init(self, v: i32) { self.v = v }\n}\nexport fn red() -> i32 { return 91 }\n' >"$repos/color/src/index.xl"
commit "$repos/color" v1.1.1
shade=$(git -C "$repos/color" rev-parse v1.1.1)
named v1.1.1 "$shade" null >"$api/names/color@v1.1.1.json"
# Both names are one module, or the types would differ.
printf 'from "color" import Shade, red\nfrom "github.com/t/color" import Shade as Same\nfn value(s: *Same) -> i32 { return s.v }\n@entry fn main() -> i32 {\n    local s = Shade(2)\n    return red() + value(&s)\n}\n' >"$indexed/both.xl"
for key in 'color' '"color"'; do
  listed "$key = \"v1.1.1\"   # kept"
  inside "$indexed" "$xl" run both.xl
  expect "$key: a build before the install is E0741" 1 "color is not installed"
  inside "$indexed" "$xl" pkg install
  expect "$key in xlang.toml installs" 0 "github.com/t/color v1.1.1 ${shade:0:12} [as color]"
  out=$(cat "$indexed/xlang.toml")
  expect "$key stays as it is written" 0 "$key = \"v1.1.1\"   # kept"
  inside "$indexed" "$xl" run both.xl
  expect "$key: both imports are one module" 93 ""
done
inside "$indexed" "$xl" run both.xl --no-cache
expect "without the cache too" 93 ""
inside "$indexed" "$xl" build both.xl -O2 -o "$(native "$work/both$EXE")"
expect "and with -O2" 0 ""
inside "$indexed" "$xl" check both.xl
expect "check takes both imports" 0 ""
printf 'from "color" import red\n@entry fn main() -> i32 { return red() - 91 }\n' >"$indexed/both.test.xl"
inside "$indexed" "$xl" test --no-color both.test.xl
expect "a test imports the short name" 0 "1 passed"
inside "$indexed" "$xl" env --json
expect "env gives the root of the short name" 0 '{"name":"color","dir":"'
expect "env gives the root of the repository" 0 '{"name":"github.com/t/color","dir":"'

# The lock needs no index: with another package behind the name, or without any index, the project stays what it is.
asked=$(wc -l <"$site/requests")
printf '{"name":"color","package":"github.com/t/tint","version":"v1.1.1","commit":"%s","risks":[],"handover":null}' "$other" >"$api/names/color.json"
inside "$indexed" "$xl" pkg install
expect "a locked name does not follow the index" 0 "github.com/t/color v1.1.1"
[ "$(wc -l <"$site/requests")" = "$asked" ] && out="nothing asked" || out="asked"
expect "and nobody is asked" 0 "nothing asked"
run "$xl" pkg clean
inside "$indexed" env XL_REGISTRY=off "$xl" pkg install
expect "a locked name installs with XL_REGISTRY=off" 0 "1 packages locked"
inside "$indexed" env XL_REGISTRY=off "$xl" pkg install color@v1.1.0
expect "another version of a locked name as well" 0 "github.com/t/color v1.1.0"
inside "$indexed" env XL_REGISTRY=off "$xl" pkg update color
expect "and update, which keeps the package" 0 "color v1.1.0 -> v1.1.1"
inside "$indexed" "$xl" pkg list
expect "pkg list shows the name" 0 "github.com/t/color v1.1.1 $shade [as color]"
inside "$indexed" "$xl" pkg tree
expect "pkg tree shows the name" 0 "└── github.com/t/color v1.1.1 [as color]"
inside "$indexed" "$xl" pkg outdated
expect "pkg outdated reads the lock" 0 "every dependency is up to date"
inside "$indexed" "$xl" __complete bash 2 pkg remove ""
expect "completion offers the name as it is written" 0 "color	v1.1.1"
rm "$indexed/xlang.lock"
inside "$indexed" env XL_REGISTRY=off "$xl" pkg install
expect "a name without a lock needs the index" 1 "the short name \`color\` needs the package index, and XL_REGISTRY is off"
expect "and the repository is the way out" 1 "fix: write the repository in its place: github.com/user/repo"
inside "$indexed" env XL_REGISTRY="$nowhere" "$xl" pkg install
expect "the same without an answer" 1 "the package index could not be asked for the name \`color\`"

# The name went to another package: update asks, install does not.
listed 'color = "v1.1.0"'
inside "$indexed" "$xl" pkg install
mkdir -p "$repos/tint"
git -C "$repos/tint" init -q
printf 'export fn red() -> i32 { return 7 }\n' >"$repos/tint/index.xl"
commit "$repos/tint" v1.0.0
export GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_1 GIT_CONFIG_VALUE_1=https://github.com/t/tint.git
GIT_CONFIG_KEY_1="url.$(native "$repos/tint").insteadOf"
tint=$(git -C "$repos/tint" rev-parse v1.0.0)
printf '{"name":"color","package":"github.com/t/tint","version":"v1.0.0","commit":"%s","risks":[],"handover":null}' "$tint" >"$api/names/color.json"
inside "$indexed" "$xl" pkg update </dev/null
expect "update stops when a name moved" 1 "error[E0746]: the name \`color\` stands for github.com/t/tint now, but xlang.lock has github.com/t/color"
out=$(cat "$indexed/xlang.toml" "$indexed/xlang.lock")
expect "and changes nothing" 1 'color = "v1.1.0"
# xlang.lock: written by `xl pkg`; do not edit.

[[package]]
name = "github.com/t/color"'
inside "$indexed" "$xl" pkg install color </dev/null
expect "install of the newest version stops too" 1 "error[E0746]"
inside "$indexed" "$xl" pkg update color --yes
expect "update --yes takes the other package" 0 "github.com/t/tint v1.0.0 ${tint:0:12} [as color]"
inside "$indexed" "$xl" run main.xl
expect "the old repository is no longer there" 1 "github.com/t/color"
named v1.1.1 "$shade" null >"$api/names/color.json"

# An index found to be away for a locked package is not asked again, and a new package after it still fails.
listed '"github.com/t/color" = "v1.1.1"'
inside "$indexed" "$xl" pkg install
expect "the first package is locked" 0 "1 packages locked"
printf '"github.com/t/tint" = "v1.0.0"\n' >>"$indexed/xlang.toml"
run "$xl" pkg clean
before=$(state)
inside "$indexed" env XL_REGISTRY="$nowhere" "$xl" pkg install
expect "the locked package passes without the index" 1 "note: the package index could not be asked"
expect "a new one after it does not" 1 "error[E0745]: the commit of github.com/t/tint v1.0.0 could not be checked"
[ "$(state)" = "$before" ] && out="unchanged" || out="changed"
expect "and the project stays as it is" 1 "unchanged"

# Either form finds a dependency that is written in the other one.
listed 'color = "v1.1.0"'
inside "$indexed" "$xl" pkg update github.com/t/color
expect "update by the repository, before the first install" 0 "color v1.1.0 -> v1.1.1"
inside "$indexed" "$xl" pkg install github.com/t/color@v1.1.0
out=$(cat "$indexed/xlang.toml")
expect "install by the repository keeps the name" 0 '[dependencies]
color = "v1.1.0"'
[[ "$out" == *github* ]] && out="two" || out="one"
expect "and adds no second line" 0 "one"
inside "$indexed" "$xl" pkg remove github.com/t/color
expect "remove by the repository" 0 "removed color"
listed '"github.com/t/color" = "v1.1.0"'
inside "$indexed" "$xl" pkg update color
expect "update by the name" 0 "github.com/t/color v1.1.0 -> v1.1.1"
inside "$indexed" "$xl" run both.xl
expect "a package listed by its repository has no short name" 1 "color"
inside "$indexed" "$xl" pkg remove color
expect "remove by the name" 0 "removed github.com/t/color"

# What cannot be: one repository twice, a short name with a source or a path.
listed 'color = "v1.1.0"' '"github.com/t/color" = "v1.1.0"'
inside "$indexed" "$xl" pkg install
expect "one repository under both names is E0740" 1 "xlang.toml:3: \`github.com/t/color\` is the same repository as \`color\` in line 2: github.com/t/color"
listed 'color = { path = "../near dep" }'
inside "$indexed" "$xl" check main.xl
expect "a short name has no path" 1 "xlang.toml:2: the short name \`color\` has a \`path\`"

# A package that uses a short name itself. painter v1.0.0 has no lock, v1.1.0 one that agrees, v1.2.0 one that does not.
painter="$repos/painter"
mkdir -p "$painter"
git -C "$painter" init -q
printf '[dependencies]\ncolor = "v1.1.1"\n' >"$painter/xlang.toml"
printf 'from "color" import red, Shade\nexport fn paint() -> i32 { return red() }\nexport fn shade() -> Shade { return Shade(3) }\n' >"$painter/index.xl"
commit "$painter" v1.0.0
painter_lock() { printf '[[package]]\nname = "%s"\nnames = ["color"]\nversion = "v1.1.1"\ncommit = "%s"\nsource = "https://%s.git"\n' "$1" "$shade" "$1" >"$painter/xlang.lock"; }
painter_lock github.com/t/color
commit "$painter" v1.1.0
painter_lock github.com/t/tint
commit "$painter" v1.2.0
painter_lock ../../evil
commit "$painter" v1.3.0
paints() { printf '"example.com/t/painter" = { version = "%s", source = "%s" }' "$1" "$(native "$painter")"; }
printf 'from "example.com/t/painter" import paint, shade\nfrom "github.com/t/color" import Shade\nfn value(s: *Shade) -> i32 { return s.v }\n@entry fn main() -> i32 {\n    local s = shade()\n    return paint() + value(&s)\n}\n' >"$indexed/painted.xl"
for tag in v1.0.0 v1.1.0; do
  listed "$(paints $tag)"
  inside "$indexed" "$xl" pkg install
  expect "a package's own short name is locked ($tag)" 0 "github.com/t/color v1.1.1 ${shade:0:12} [as color] [indirect]"
  inside "$indexed" "$xl" run painted.xl
  expect "and works in the files of that package ($tag)" 94 ""
done
inside "$indexed" "$xl" pkg tree
expect "pkg tree follows it" 0 "    └── github.com/t/color v1.1.1 [as color]"
listed "$(paints v1.2.0)" 'color = "v1.1.1"'
inside "$indexed" "$xl" pkg install
expect "two meanings of one name are E0743" 1 "error[E0743]: the short name \`color\` is github.com/t/color for the project, but github.com/t/tint for example.com/t/painter"
[ -f "$indexed/xlang.lock" ] && out="locked" || out="not locked"
expect "and lock nothing" 1 "not locked"
listed "$(paints v1.3.0)"
inside "$indexed" "$xl" pkg install
expect "a repository in a package's lock is checked" 1 "\`../../evil\` is not a repository path"
listed "$(paints v1.0.0)" '"github.com/t/color" = { path = "../repos/color" }'
inside "$indexed" "$xl" pkg install
expect "a path in place of a package others name shortly" 1 "example.com/t/painter needs github.com/t/color by its short name \`color\`, but the project lists it as a path"

# xlang.local.toml replaces a package under all its names, whichever it uses.
listed 'color = "v1.1.1"'
inside "$indexed" "$xl" pkg install
mkdir -p "$work/color-local"
printf 'export class Shade {\n    v: i32\n    fn init(self, v: i32) { self.v = v }\n}\nexport fn red() -> i32 { return 50 }\n' >"$work/color-local/index.xl"
for key in color github.com/t/color; do
  printf '[modules]\n"%s" = "../color-local"\n' "$key" >"$indexed/xlang.local.toml"
  inside "$indexed" "$xl" run both.xl
  expect "xlang.local.toml replaces $key under both names" 52 ""
done
rm "$indexed/xlang.local.toml"

# xlc takes an import root before the module next to a file, so a short name must not be the name of one.
mkdir -p "$indexed/deep"
printf 'export fn red() -> i32 { return 1 }\n' >"$indexed/deep/color.xl"
inside "$indexed" "$xl" run both.xl
expect "a module nobody imports by the name is no clash" 93 ""
printf 'from "color" import red\nexport fn two() -> i32 { return red() * 2 }\n' >"$indexed/deep/use.xl"
inside "$indexed" "$xl" run both.xl
expect "a module hidden by a short name is E0743" 1 "imports the module \"color\" next to it, but \`color\` is also the short name of a package"
rm -r "$indexed/deep"

# A name written by hand is confirmed at its first install, as one of the command line.
named v1.1.0 "$new" '{"name":"color","fromPackage":"github.com/old/color","toPackage":"github.com/t/color","fromLogin":"old","toLogin":"t","at":1,"until":2}' | tee "$api/names/color.json" >"$api/names/color@v1.1.0.json"
listed 'color = "v1.1.0"'
inside "$indexed" "$xl" pkg install </dev/null
expect "a listed name that changed hands is refused without a terminal" 1 "went from github.com/old/color to github.com/t/color within the last 30 days"
inside "$indexed" "$xl" pkg install --yes
expect "and taken with --yes" 0 "1 packages locked"
inside "$indexed" "$xl" pkg update color </dev/null
expect "update does not ask again about the package that is locked" 0 "color v1.1.0 -> v1.1.1"
named v1.1.0 "$new" null >"$api/names/color.json"

# A hostile or broken answer ends in an error, never in a crash.
for bad in '' '{' '[]' 'null' '<html>busy</html>' '{"packages":[{"id":"../../etc","latest":"v1.0.0"}]}' '{"packages":[{"id":"github.com/t/x","latest":"--upload-pack=x"}]}'; do
  printf '%s' "$bad" >"$api/packages.json"
  run "$xl" search color
  expect "search refuses the answer \`$bad\`" 1 "gave no valid answer"
done
head -c 200000 /dev/zero | tr '\0' '[' >"$api/packages.json"
run "$xl" search color
expect "search refuses an answer nested without end" 1 "gave no valid answer"
printf '{"name":"evil","package":"-x/../y","version":"v1.0.0","commit":"%s","risks":[],"handover":null}' "$old" >"$api/names/evil.json"
inside "$indexed" "$xl" pkg install evil
expect "a name that stands for no repository is refused" 1 "gave no valid answer"
rm "$api/packages.json"
printf '{"error":"slow down"}' >"$api/packages.429"
run "$xl" search color
expect "too many questions are told" 1 "try again in a minute"

# --- xl docs ----------------------------------------------------------------------------------------------------------------------------
export XL_DOCS=$address
cat >"$site/search-index.json" <<'EOF'
{"version":1,"site":"https://docs.test","pages":[
{"url":"/language/classes/","markdown":"/language/classes.md","locale":"en","tab":"Language","title":"Classes","description":"Resources","sections":[
{"id":"","heading":"","text":"A class owns a resource."},
{"id":"drop","heading":"Drop","text":"`drop` runs once, when the owner goes away."}]},
{"url":"/std/drop/","markdown":"/std/drop.md","locale":"en","tab":"Standard library","title":"Drop order","description":"","sections":[
{"id":"","heading":"","text":"Fields go last."}]}]}
EOF
printf '# Classes\n\nA class owns a resource.\n' >"$site/language/classes.md"
printf '# xlang in one page\n' >"$site/xlang.md"
run "$xl" docs dro
expect "docs shows the best page first" 0 "Drop order  (Standard library)
    $address/std/drop/"
expect "docs links to the section" 0 "$address/language/classes/#drop"
run "$xl" docs drop owner --json --limit 1
expect "docs --json" 0 '{"total":1,"hits":[{"page":"/language/classes/","title":"Classes","tab":"Language","heading":"Drop"'
run "$xl" docs unicorns
expect "docs without a hit" 0 "no page has all of these words"
# The addresses stand without their first slash: Git Bash reads /x as a path of its own directory.
run "$xl" docs --page language/classes/
expect "docs --page prints Markdown" 0 "# Classes"
run "$xl" docs --page "$address/language/classes/#drop"
expect "docs --page takes a URL" 0 "# Classes"
run "$xl" docs --page xlang.md
expect "docs --page takes the Markdown itself" 0 "# xlang in one page"
run "$xl" docs --page none/
expect "docs --page of an unknown page is E0745" 1 "the documentation has no page /none/"
run "$xl" docs --page /../secret.md
expect "docs --page stays on the site" 1 "is no address of a page"
asked=$(grep -c search-index "$site/requests")
run "$xl" docs drop
[ "$(grep -c search-index "$site/requests")" = "$asked" ] && [ "$asked" = 1 ] && out="cached" || out="asked again"
expect "the index is fetched once a day" 0 "cached"
find "$work/home/cache/docs" -type f -exec touch -t 202001010000 {} +
run "$xl" docs drop
out=$(grep -c search-index "$site/requests")
expect "an old index is fetched again" 0 "2"
find "$work/home/cache/docs" -type f -exec touch -t 202001010000 {} +
printf '{"version":2}' >"$site/search-index.json"
run "$xl" docs drop
expect "an old index is used when the site gives none" 0 "this is an older copy"
run env XL_DOCS="$nowhere" "$xl" docs drop
expect "docs without a copy and without the site is E0745" 1 "could not fetch"

# --- xl mcp -----------------------------------------------------------------------------------------------------------------------------
# mcp <message...>: the answers to the messages, one on each line; what xl says besides goes to $work/mcp.err.
mcp() {
  set +e
  out=$(printf '%s\n' "$@" | "$xl" mcp 2>"$work/mcp.err")
  code=$?
  set -e
}
run "$xl" mcp --help
expect "mcp --help shows a configuration that can be copied" 0 '  {"mcpServers": {"xlang": {"command": "xl", "args": ["mcp"]}}}'
start='{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"test","version":"1"}}}'
# tool <name> <arguments>: a call of the older protocol.
tool() { printf '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"%s","arguments":%s}}' "$1" "$2"; }
package v1.1.0 "$new" "" >"$api/packages/github.com/t/color@v1.1.0.json"
printf '{"page":1,"total":0,"packages":[]}' >"$api/packages.json"
mcp "$start" '{"jsonrpc":"2.0","method":"notifications/initialized"}' '{"jsonrpc":"2.0","id":"a","method":"tools/list"}' 'junk' '{"jsonrpc":"2.0","id":2,"method":"ping"}'
expect "mcp settles the version" 0 '"protocolVersion":"2025-11-25"'
expect "mcp lists its tools" 0 '"name":"read_file"'
expect "mcp answers what is no JSON" 0 '{"jsonrpc":"2.0","id":null,"error":{"code":-32700'
expect "mcp goes on after it" 0 '{"jsonrpc":"2.0","id":2,"result":{}}'
out="$(wc -l <<<"$out" | tr -d ' ') lines"
expect "mcp answers each request with one line" 0 "4 lines"
mcp '{"jsonrpc":"2.0","id":1,"method":"server/discover","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}}}'
expect "mcp speaks the protocol without a handshake" 0 '"supportedVersions":["2026-07-28"]'
mcp "$start" "$(tool search_docs '{"query":"drop"}')"
expect "mcp search_docs" 0 'Drop order'
mcp "$start" "$(tool read_doc '{"page":"/language/classes/","from":3,"lines":1}')"
expect "mcp read_doc" 0 '"text":"A class owns a resource.\n"'
mcp "$start" "$(tool search_packages '{"query":"x"}')"
expect "mcp search_packages" 0 '{\"total\":0,\"packages\":[]}'
mcp "$start" "$(tool get_package '{"package":"color"}')"
expect "mcp get_package" 0 'install: xl pkg install github.com/t/color@v1.1.0'
mcp "$start" "$(tool resolve_name '{"name":"color"}')"
expect "mcp resolve_name" 0 '\"package\":\"github.com/t/color\"'
mcp "$start" "$(tool list_files '{"package":"color","directory":"src"}')"
expect "mcp list_files" 0 'src/index.xl\nsrc/main.xl\n'
mcp "$start" "$(tool read_file '{"package":"github.com/t/color","version":"v1.0.0","path":"src/index.xl"}')"
expect "mcp read_file reads the version it is asked for" 0 'return 31'
mcp "$start" "$(tool read_file '{"package":"github.com/t/color","path":"../../../../programs.lock"}')"
expect "mcp read_file stays in the package" 0 'is no path inside a package'
expect "mcp marks a failure" 0 '"isError":true'
mcp "$start" "$(tool read_file '{"package":"github.com/t/color","path":"none.xl"}')"
expect "mcp read_file of no file" 0 'has no file none.xl'
if [ "$windows" = 0 ]; then
  ln -s /etc "$repos/color/out"
  ln -s /etc/passwd "$repos/color/src/secret.xl"
  commit "$repos/color" v1.2.0
  mcp "$start" "$(tool read_file '{"package":"github.com/t/color","version":"v1.2.0","path":"src/secret.xl"}')"
  expect "mcp follows no symbolic link" 0 'has no file src/secret.xl'
  mcp "$start" "$(tool read_file '{"package":"github.com/t/color","version":"v1.2.0","path":"out/passwd"}')"
  expect "mcp follows no linked directory" 0 'has no file out/passwd'
  mcp "$start" "$(tool list_files '{"package":"github.com/t/color","version":"v1.2.0"}')"
  [[ "$out" == *secret* || "$out" == *out/* ]] && out="listed" || out="left out"
  expect "mcp lists no symbolic link" 0 "left out"
fi
kill $server
trap 'rm -rf "$work"' EXIT
unset XL_DOCS GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0 GIT_CONFIG_KEY_1 GIT_CONFIG_VALUE_1
XL_REGISTRY=$nowhere

# --- xl task: the [scripts] of xlang.toml ------------------------------------------------------------------------------------------
tasks="$work/tasks"
mkdir -p "$tasks/sub"
inside / "$xl" task
expect "task outside a project is E0740" 1 "no xlang.toml"
{
  printf '[scripts]   # the commands of the project\n'
  printf 'args = '"'"'"%s" "from the script"'"'"'\n' "$(native "$work/hello/hello$EXE")"
  printf 'both = "echo first&& echo second"\nstop = "exit 7"\nhere = "echo in > where.txt"\n'
  printf '[other]\nnot-a-script = 1\n'
} >"$tasks/xlang.toml"
inside "$tasks/sub" "$xl" task
expect "task lists the scripts" 0 "both  echo first&& echo second"
[[ "$out" == *not-a-script* ]] && out="listed" || out="left out"
expect "task leaves other tables alone" 0 "left out"
inside "$tasks/sub" "$xl" task args "two words" 'a"b' '%PATH%' "it's"
expect "task passes arguments and the status" 5 "arg 1 = from the script"
expect "task keeps an argument with a blank whole" 5 "arg 2 = two words"
expect "task keeps a quote" 5 'arg 3 = a"b'
expect "task expands nothing in an argument" 5 "arg 4 = %PATH%"
expect "task keeps an apostrophe" 5 "arg 5 = it's"
inside "$tasks/sub" "$xl" task both
expect "task runs a command line of the shell" 0 "second"
inside "$tasks/sub" "$xl" task stop
expect "task returns the status of the script" 7 ""
inside "$tasks/sub" "$xl" task here
[ -f "$tasks/where.txt" ] && out="root" || out="elsewhere"
expect "task runs in the project root" 0 "root"
inside "$tasks" "$xl" task bth
expect "task suggests a name" 1 "did you mean \`both\`?"
printf '[scripts]\nbroken = 5\n' >"$tasks/xlang.toml"
inside "$tasks" "$xl" task
expect "a script that is no string is E0740" 1 "xlang.toml:2"

# --- xl watch: rebuild and restart on a change --------------------------------------------------------------------------------------
watched="$work/watched"
mkdir -p "$watched/src" "$watched/build"
printf '[package]\nroot = "src"\n' >"$watched/xlang.toml"
# answer <n> <statement>: a program that says <n> and then runs <statement>.
answer() {
  printf 'from "std" import println\nfrom "std/sys" import sysPollIn\nfrom "part" import part\n@entry fn main() -> i32 {\n    println("answer {}", part())\n    %s\n}\n' "$2" >"$watched/src/main.xl"
  printf 'export fn part() -> i32 { return %s }\n' "$1" >"$watched/src/part.xl"
}
# until_log <name> <text>: waits until the watch wrote <text>.
until_log() {
  out="" code=1
  for _ in $(seq 200); do
    out=$(cat "$work/watch.log")
    if [[ "$out" == *"$2"* ]]; then code=0; break; fi
    kill -0 "$watcher" 2>/dev/null || break
    sleep 0.1
  done
  expect "$1" 0 "$2"
}
# end_watch: ends the watch and the program it runs. The `kill` of Git Bash does not reach a native program reliably, and `wait` would
# then never return; taskkill ends the process tree by its Windows id (https://cygwin.com/cygwin-ug-net/proc.html, winpid).
end_watch() {
  if [ "$windows" = 1 ]; then
    taskkill //F //T //PID "$(cat "/proc/$watcher/winpid" 2>/dev/null)" >/dev/null 2>&1 || true
  else
    kill "$watcher" 2>/dev/null || true
    wait "$watcher" 2>/dev/null || true
  fi
}
# The first program waits 60 seconds (longer on Windows): only a watch that stops it gets to the next one.
answer 1 $'sysPollIn(nil, 0, 60000)\n    return 0'
(cd "$watched" && exec "$xl" watch >"$work/watch.log" 2>&1) &
watcher=$!
until_log "watch runs the program" "answer 1"
printf 'export fn part() -> i32 { return 2 }\n' >"$watched/src/part.xl"
until_log "watch restarts a running program when a module changes" "answer 2"
printf 'export fn part() -> i32 { return missing }\n' >"$watched/src/part.xl"
until_log "watch goes on after a failed build" "run failed; waiting for a change"
answer 3 'return 3'
until_log "watch builds again after a failed build" "answer 3"
until_log "watch reports how the program ended" "ended with status 3"
before=$(wc -l <"$work/watch.log")
printf 'ignored\n' >"$watched/build/other.xl"
printf 'ignored\n' >"$watched/src/notes.txt"
sleep 1
[ "$(wc -l <"$work/watch.log")" = "$before" ] && out="quiet" || out="ran again"
code=0; expect "watch ignores build/ and other files" 0 "quiet"
end_watch
(cd "$watched" && exec "$xl" watch check >"$work/watch.log" 2>&1) &
watcher=$!
until_log "watch check" "check done; waiting for a change"
rm "$watched/src/part.xl"
until_log "watch notices a removed file" "check failed; waiting for a change"
end_watch
inside "$watched" "$xl" watch nothing.xl
expect "watch of a missing file is E0711" 1 "E0711"

# --- xl completion: the commands on offer are those of `xl help`, the scripts work in the installed shells -------------------------
run "$xl" help
listed=$(printf '%s\n' "$out" | tr -d '\r' | sed -n 's/^  \([a-z-]*\) .*/\1/p' | LC_ALL=C sort | tr '\n' ' ')
run "$xl" __complete bash 0 ""
offered=$(printf '%s\n' "$out" | tr -d '\r' | sed -n 's/^\([a-z-]*\)\t.*/\1/p' | grep -vx help | LC_ALL=C sort | tr '\n' ' ')
out="$offered"
expect "completion offers every command of xl help" 0 "$listed"
for group in pkg lc std sysroot; do
  run "$xl" "$group" help
  # crt, sdk and wdk are the parts of `xl sysroot`, not commands.
  listed=$(printf '%s\n' "$out" | tr -d '\r' | sed -n 's/^  \([a-z]\{1,\}\) .*/\1/p' | grep -vxE 'crt|sdk|wdk' | LC_ALL=C sort -u | tr '\n' ' ')
  run "$xl" __complete bash 1 "$group" ""
  out=$(printf '%s\n' "$out" | tr -d '\r' | sed -n 's/^\([a-z-]*\)\t.*/\1/p' | LC_ALL=C sort | tr '\n' ' ')
  expect "completion offers every command of xl $group" 0 "$listed"
done
run "$xl" completion tcsh
expect "completion for another shell is E0740" 1 "E0740"
mkdir -p "$work/onpath"
cp "$xl" "$work/onpath/xl$EXE"
run "$root/test/shells.sh" "$work/onpath"
expect "completion in the shells" 0 " 0 failed"
printf '%s\n' "$out" | grep -E '^(skip|shells)' | awk '{ print "     " $0 }'

# --- xl fmt: the formatter -------------------------------------------------------------------------------------------------------------------------
mkdir -p "$work/fmtp"
cat >"$work/fmtp/a.xl" <<'EOF'
from "std" import println
fn   f( a,i ){   return   a+i  }   // add
@entry
fn main() -> i32 {
	if(true){   println("hi // there")  }
     return 0
}
EOF
inside "$work/fmtp" "$xl" fmt a.xl
expect "fmt formats in place" 0 ""
grep -q 'fn f(a, i) {' "$work/fmtp/a.xl" && out="ok" || out="bad"
expect "fmt normalizes spacing" 0 "ok"
grep -q '    return 0' "$work/fmtp/a.xl" && out="ok" || out="bad"
expect "fmt indents by depth" 0 "ok"
grep -q '// add' "$work/fmtp/a.xl" && out="ok" || out="bad"
expect "fmt keeps comments" 0 "ok"
run "$xl" fmt --check "$work/fmtp/a.xl"
expect "fmt check is clean after formatting" 0 ""
cat >"$work/fmtp/b.xl" <<'EOF'
fn g( ) {
  return 1
}
EOF
run "$xl" fmt --check "$work/fmtp/b.xl"
expect "fmt check flags a dirty file" 1 "would format"
run "$xl" fmt --diff "$work/fmtp/b.xl"
expect "fmt diff prints the change" 0 "+    return 1"
set +e
out=$(printf 'fn  h( ) {\nreturn 0\n}\n' | "$xl" fmt --stdin)
code=$?
set -e
expect "fmt stdin" 0 "fn h() {"
# Code in the usual style comes back byte for byte: the space before a bracket, aligned comments, lines that go on with a statement,
# directives, contract clauses, empty bodies.
cat >"$work/fmtp/kept.xl" <<'EOF'
from "std" import println,
    String

const A: [i32; 3] = [1, 2, 3]
define SHORT = 5          // aligned
define LONGER_NAME = 2    // with this one
                          // and this line

struct P {
    x: i32               // one
    name: *u8            // two
    f: fn(i32) -> i32
    y: i32               // three
}

#if os == "windows"
fn pick(a: u64, b: u32) -> u64 {
#else
fn pick(b: u32, a: u64) -> u64 {
#endif
    local half = (a + 1) / (b as u64)
    if a == 0 || (b == 1 && a > 2)
        || half == 3 {
        return 0
    }
    for x in [1, 2] { half += *x as u64 }
    for ; ; half++ { break }
#ifdef DEBUG
    println("}")
#endif
    return a > 1 ? half :
        b == 2 ? 1 : 2
}

fn root(n: u32) -> u32
    requires n < 100
{
    local text = String("a")
        // a comment before the call
        .clone()
    run(|x| {
        call(x,
             text)
    })
    switch n {
        case 1, 2,
             3 { }
        default {}
    }
    return n
}
EOF
run "$xl" fmt --diff "$work/fmtp/kept.xl"
[ -z "$out" ] && out="unchanged"
expect "fmt leaves code in the usual style alone" 0 "unchanged"
# Code at another indent moves as a whole, comments and continued lines included.
cat >"$work/fmtp/wide.xl" <<'EOF'
fn f() {
        local a=1          // one
        local bcd = [1,2]  // two
        call(a,
             bcd)
        }
EOF
cat >"$work/fmtp/want.xl" <<'EOF'
fn f() {
    local a=1           // one
    local bcd = [1, 2]  // two
    call(a,
         bcd)
}
EOF
inside "$work/fmtp" "$xl" fmt wide.xl
out=$(diff "$work/fmtp/want.xl" "$work/fmtp/wide.xl") && out="same"
expect "fmt moves comments and continued lines with their code" 0 "same"
mkdir -p "$work/fmtc"
printf '[fmt]\nindent = 2\n' >"$work/fmtc/xlang.toml"
cat >"$work/fmtc/c.xl" <<'EOF'
fn k( ) {
    return 2
}
EOF
inside "$work/fmtc" "$xl" fmt c.xl
grep -q '  return 2' "$work/fmtc/c.xl" && out="ok" || out="bad"
expect "fmt reads [fmt] indent" 0 "ok"
run "$xl" fmt --nonsense
expect "an unknown fmt flag is E0740" 1 "unknown flag"

# A damaged asset is refused before anything is unpacked.
printf '%s  %s\n' "0000000000000000000000000000000000000000000000000000000000000000" "xl-std_0.0.1.tar.gz" >"$stdDir/checksums.txt"
run env XLANG_HOME="$(native "$work/home2")" "$xl" std install
expect "a checksum mismatch is E0792" 1 "E0792"

# --- xl sysroot: Microsoft's libraries, here small stand-ins from the mirror -------------------------------------------------------
sysMirror="$mirror/sysroot"
sys="$work/home/sysroot/windows"
mkdir -p "$sysMirror"
# pack <archive> <file in it>...: a ZIP whose files hold their own path.
pack() {
  local archive=$1 dir="$work/pack/zip" f
  shift
  rm -rf "$dir"
  for f in "$@"; do
    mkdir -p "$dir/$(dirname "$f")"
    printf '%s' "$f" >"$dir/$f"
  done
  if [ "$windows" = 1 ]; then (cd "$dir" && 7z a -tzip -bd -bso0 "$(native "$archive")" .); else (cd "$dir" && zip -qr "$archive" .); fi
}
sdkPackage=microsoft.windows.sdk.cpp.x64.10.0.26100.6584.nupkg
wdkPackage=microsoft.windows.wdk.x64.10.0.26100.6584.nupkg
pack "$sysMirror/$sdkPackage" c/um/x64/Kernel32.Lib c/um/x64/notes.txt c/ucrt/x64/ucrt.lib c/ucrt_enclave/x64/ucrt.lib
pack "$sysMirror/$wdkPackage" c/Lib/10.0.26100.0/km/x64/ntoskrnl.lib c/Lib/10.0.26100.0/km/x64/ucx/1.0/ucxstub.lib
vc=Contents/VC/Tools/MSVC/14.44.1/lib
pack "$sysMirror/old.vsix" "$vc/x64/old.lib"
pack "$sysMirror/desktop.vsix" "$vc/x64/libcmt.lib" "$vc/x64/uwp/other.lib"
pack "$sysMirror/store.vsix" "$vc/x64/OLDNAMES.LIB"
for f in "$sdkPackage" "$wdkPackage"; do printf '%s  %s\n' "$(sha "$sysMirror/$f")" "$f"; done >"$sysMirror/checksums.txt"
printf '{"channelItems":[{"id":"x","type":"Bootstrapper"},{"id":"m","type":"Manifest","payloads":[{"url":"https://example.invalid/a/VisualStudio.vsman"}]}]}' >"$sysMirror/channel"
# item <id> <file>: one package of the manifest; Microsoft writes some hashes in upper case.
item() { printf '{"id":"%s","payloads":[{"fileName":"p","sha256":"%s","url":"https://example.invalid/b/%s"}]}' "$1" "$(sha "$sysMirror/$2" | tr a-f A-F)" "$2"; }
{
  printf '{"packages":['
  item Microsoft.VC.14.9.17.9.CRT.x64.Desktop.base old.vsix; printf ,
  item Microsoft.VC.14.44.17.14.CRT.x64.Desktop.base desktop.vsix; printf ,
  item Microsoft.VC.14.44.17.14.CRT.x64.Desktop.debug.base old.vsix; printf ,
  item Microsoft.VC.14.44.17.14.CRT.x64.Store.base store.vsix
  printf ']}'
} >"$sysMirror/VisualStudio.vsman"

run "$xl" sysroot install
expect "sysroot install without the license is E0740" 1 "--accept-license"
run "$xl" sysroot list
expect "sysroot list with nothing installed" 0 "(none)"
run "$xl" sysroot install --accept-license --arch x86 --parts wdk
expect "sysroot has no x86 driver libraries" 1 "E0740"
run "$xl" sysroot install --accept-license --arch mips
expect "sysroot install of an unknown CPU is E0740" 1 "not a value of --arch"
# Without a sysroot a build names none. The compiler is xl itself: only the command line matters.
driver=("$xl" build "$hello" --emit=driver --target x86_64-pc-windows-msvc)
run env XL_VERBOSE=1 XLC="$(native "$xl")" "${driver[@]}"
[[ "$out" == *--sysroot* ]] && out="named" || out="not named"
expect "a driver build without a sysroot" 2 "not named"
run "$xl" sysroot install --accept-license
expect "sysroot install" 0 "installed:"
out=$(cd "$sys" && find . -type f | LC_ALL=C sort | tr '\n' ' ')
expect "sysroot install writes the libraries only" 0 "./crt/lib/x64/libcmt.lib ./crt/lib/x64/oldnames.lib ./sdk/lib/km/x64/ntoskrnl.lib ./sdk/lib/ucrt/x64/ucrt.lib ./sdk/lib/um/x64/kernel32.lib "
[ -e "$sys.partial" ] && out="left" || out="clean"
expect "sysroot install leaves no partial tree" 0 "clean"
run "$xl" sysroot list
expect "sysroot list" 0 "sdk/lib/km/x64"
run env XL_VERBOSE=1 XLC="$(native "$xl")" "${driver[@]}"
expect "a driver build gets the sysroot" 2 "--sysroot $(native "$work/home")/sysroot/windows"
[[ "$out" == *"--import std"* ]] && out="imported" || out="not imported"
expect "a driver does not take in the user-mode stdlib" 2 "not imported"
run env XL_VERBOSE=1 XLC="$(native "$xl")" "${driver[@]}" --sysroot mine
[[ "$out" == *sysroot/windows* ]] && out="replaced" || out="kept"
expect "--sysroot of the command line wins" 2 "kept"
run env XL_VERBOSE=1 XLC="$(native "$xl")" "$xl" build "$hello" --target x86_64-pc-windows-msvc
[[ "$out" == *--sysroot* ]] && out="named" || out="not named"
expect "a program without the C runtime needs no sysroot" 2 "not named"
# A damaged package changes nothing.
printf 'x' >>"$sysMirror/desktop.vsix"
run "$xl" sysroot install --accept-license
expect "a damaged C runtime is E0792" 1 "E0792"
[ -f "$sys/crt/lib/x64/libcmt.lib" ] && [ ! -e "$sys.partial" ] && out="kept" || out="lost"
expect "a failed install keeps the installed tree" 1 "kept"
run "$xl" sysroot remove
expect "sysroot remove" 0 "removed"
[ -e "$sys" ] && out="left" || out="gone"
expect "sysroot remove deletes the tree" 0 "gone"

# --- xl self-update -----------------------------------------------------------------------------------------------------------------
xlDir="$mirror/hasirciogluhq/xlang/v99.0.0"
mkdir -p "$work/pack/xl" "$work/bin"
cp "$xl" "$work/bin/xl$EXE"
run "$work/bin/xl$EXE" self-update --check
expect "self-update without a release is E0791" 1 "E0791"
mkdir -p "$xlDir"
# The new release reports 99.0.0 only if it is that version: a copy of xl that says otherwise is refused.
cp "$xl" "$work/pack/xl/xl$EXE"
xlAsset="xl_99.0.0_${os}_${arch}.$ARCHIVE"
if [ "$ARCHIVE" = zip ]; then
  (cd "$work/pack/xl" && 7z a -tzip -bd -bso0 "$xlDir/$xlAsset" "xl$EXE")
else
  tar -czf "$xlDir/$xlAsset" -C "$work/pack/xl" xl
fi
printf '%s  %s\n' "$(sha "$xlDir/$xlAsset")" "$xlAsset" >"$xlDir/checksums.txt"
run "$work/bin/xl$EXE" self-update --check
expect "self-update --check" 0 "v99.0.0 is available"
run "$work/bin/xl$EXE" self-update
expect "self-update refuses a binary of another version" 1 "E0793"
run "$work/bin/xl$EXE" version
expect "the refused update leaves xl in place" 0 "$version"

# A tag exists before its release has files: the newest published one is taken instead, and only a few are passed over.
mkdir -p "$mirror/hasirciogluhq/xlang/v99.1.0"
run "$work/bin/xl$EXE" self-update --check
expect "self-update skips a release without files" 0 "skipping v99.1.0"
expect "and offers the one before it" 0 "v99.0.0 is available"
run "$work/bin/xl$EXE" self-update v99.1.0
expect "a named release without files is an error" 1 "has no checksums.txt"
mkdir -p "$mirror/hasirciogluhq/xlang/v99.1.1" "$mirror/hasirciogluhq/xlang/v99.1.2" "$mirror/hasirciogluhq/xlang/v99.1.3"
run "$work/bin/xl$EXE" self-update --check
expect "self-update gives up after a few releases without files" 1 "E0791"
rm -r "$mirror/hasirciogluhq/xlang/v99.1.1" "$mirror/hasirciogluhq/xlang/v99.1.2" "$mirror/hasirciogluhq/xlang/v99.1.3"

# The real 99.0.0: xl built from this checkout with that version.
run "$root/scripts/build.sh" --plain "$xlc" "$std" '-DxlVersion="99.0.0"' -o "$(native "$work/pack/xl/xl$EXE")"
expect "build xl 99.0.0" 0 ""
rm -f "$xlDir/$xlAsset"
if [ "$ARCHIVE" = zip ]; then
  (cd "$work/pack/xl" && 7z a -tzip -bd -bso0 "$xlDir/$xlAsset" "xl$EXE")
else
  tar -czf "$xlDir/$xlAsset" -C "$work/pack/xl" xl
fi
printf '%s  %s\n' "$(sha "$xlDir/$xlAsset")" "$xlAsset" >"$xlDir/checksums.txt"
run "$work/bin/xl$EXE" self-update
expect "self-update" 0 "-> v99.0.0"
run "$work/bin/xl$EXE" version
expect "the updated xl runs" 0 "99.0.0"
run "$work/bin/xl$EXE" self-update
expect "self-update when up to date" 0 "up to date"

echo
echo "$passed passed, $failed failed"
[ "$failed" = 0 ]
