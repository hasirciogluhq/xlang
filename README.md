# xlang

A low-level systems programming language with a self-hosted native compiler, no libc and no C runtime. The compiler, `xlc`, is written in xlang and builds itself; every backend stage is its own xlang code: the code generators of each CPU, the object writers and the linker. No external compiler, assembler or linker runs. The compiler knows the language, the CPU primitives and a closed list of builtins; memory, I/O, threads, sockets, HTTP and TLS are ordinary xlang code in the standard library.

[Documentation](https://hasirciogluhq.github.io/xlang-docs/) · [Known limitations](https://hasirciogluhq.github.io/xlang-docs/compiler/limitations/) · [Contributing](CONTRIBUTING.md) · [License](LICENSE)

```xlang
from "std" import println

@entry fn main() -> i32 {
    for i in 1..=3 {
        println(i)
    }
    return 0
}
```

## Highlights

- Self-hosted: the compiler, its code generators and its linker are written in xlang.
- Native objects, executables, static and shared libraries and C headers for Linux, macOS and Windows (x86-64, arm64, i686, armv7), with cross-compilation from any host.
- Structs, classes with single inheritance, interfaces, payload enums, monomorphized generics, tuples, slices, `defer`, `try`/`catch`, hygienic macros.
- Bounds-checked arrays by default; allocator, panic and unwind are replaceable stdlib functions.
- Packages are plain git repositories of `.xl` source, pinned by `xlang.lock`; builds never use the network.
- Coded diagnostics with fixes (`xlc --explain E0709`).

## Repositories

| Repository | Content |
| --- | --- |
| [xlang](https://github.com/hasirciogluhq/xlang) | the `xl` tool, written in xlang (this repository) |
| [xlc](https://github.com/hasirciogluhq/xlc) | the compiler |
| [xl-std](https://github.com/hasirciogluhq/xl-std) | the standard library and its tests |
| [xlang-docs](https://github.com/hasirciogluhq/xlang-docs) | documentation site |
| [xl-vscode](https://github.com/hasirciogluhq/xl-vscode) | VS Code extension |
| [xl-zed](https://github.com/hasirciogluhq/xl-zed) | Zed extension |
| [xl-lsp](https://github.com/hasirciogluhq/xl-lsp) | language server, written in xlang |

## Install

Releases exist for Linux and macOS (x86-64, arm64) and Windows (x86-64). The installer puts the newest `xl` into `~/.local/bin` and verifies every archive against the release's `checksums.txt`; it installs nothing but `xl`. The compiler and the stdlib come afterwards: `xl lc install` and `xl std install` put them under `~/.xlang`. The packages of `xl pkg install` go to `~/.xlang/pkg`, once for all projects, and what builds made of them and of the stdlib to `~/.xlang/cache`.

<!-- x-release-please-start-version -->

```bash
curl -fsSL https://github.com/hasirciogluhq/xlang/releases/download/v1.0.0-rc.18/install.sh | bash
```

```powershell
irm https://github.com/hasirciogluhq/xlang/releases/download/v1.0.0-rc.18/install.ps1 | iex   # Windows
```

<!-- x-release-please-end -->

`bash -s -- --version latest-rc` (or `latest-stable`, or a tag) picks another release.

To remove xlang, including what older versions installed, run the uninstall script from the `main` branch. It lists what it finds and asks what to remove:

```bash
curl -fsSL https://raw.githubusercontent.com/hasirciogluhq/xlang/main/scripts/uninstall.sh | bash
```

```powershell
irm https://raw.githubusercontent.com/hasirciogluhq/xlang/main/scripts/uninstall.ps1 | iex   # Windows
```

The compiler needs no other tool: it links executables and libraries with its own linker. Details: [installation](https://hasirciogluhq.github.io/xlang-docs/start/install/).

## Usage

```bash
xl run hello.xl a b                   # build to a temporary file and run with arguments
xl build app.xl -O2 -o app            # executable; --emit=obj|header|static|shared
xl build app.xl --target aarch64-apple-darwin
xl check app.xl                       # type-check only
xl test -q net/ -x slow               # build and run the *.test.xl files, several at a time
xl watch                              # run again whenever a source changes; also watch build, check, test
xl task serve                         # a command of the [scripts] table of xlang.toml
xl env app.xl                         # the compiler, stdlib, package roots and cache directories a build uses
xl clean                              # delete the build cache of the project; --global: the one all projects share
xl search http server                 # find packages in the package index; --keyword, --sort, --limit, --json
xl pkg info github.com/user/repo      # its versions, dependencies, license and known vulnerabilities
xl pkg install github.com/user/repo   # add a package; also add, update, remove, list, tree, outdated, clean
xl install github.com/user/tool       # build a program from git and install it for the user
xl docs class drop                    # search the documentation; --page /language/classes/ prints a page
xl mcp                                # the documentation and the packages for AI agents: claude mcp add xlang -- xl mcp
xl lc update                          # the newest compiler
xl std update                         # the newest stdlib
xl self-update                        # the newest xl
```

`build`, `run` and `test` compile only what changed, with a compiler newer than 1.0.0-rc.22: the stdlib and the packages are compiled once for all projects, the modules of a project are kept in its `.xlang/build`. Packages given by a `path` count as modules of the project. Builds with `-O2` or `-O3` and with `--no-cache` compile everything.

Packages are git repositories; the [package index](https://xl-packages.hasircioglu.workers.dev) lists them and stores no code. `xlang.toml` names a package by its repository or by its short name in the index, and keeps the form you wrote:

```toml
[dependencies]
"github.com/user/xl-color" = "v1.0.0"
xl-web = "v3.0.0"
```

The second one is imported as `"xl-web"` or by its repository. `xlang.lock` holds the repository, the commit and the short name, so a locked project never asks the index what a name stands for; `xl pkg update` does, and asks you when it is another package now.

When a version is installed for the first time, its commit is compared with the one the index has, and known vulnerabilities are printed. A version the index does not know installs. When the index cannot be asked, a version installs only if `xlang.lock` has its commit; otherwise `xl` stops with `E0745` and changes nothing. `XL_REGISTRY=off` asks the index nothing and installs without this check, so no name of a private repository leaves the machine, and `XL_REGISTRY=<url>` names another one.

The commands are documented in [the xl tool](https://hasirciogluhq.github.io/xlang-docs/xl/); the language and the standard library in [xlang-docs](https://hasirciogluhq.github.io/xlang-docs/).

## Build from source

`xl` is written in xlang (`src/`, layout in [src/README.md](src/README.md)); the compiler is [`xlc`](https://github.com/hasirciogluhq/xlc), built in its own repository. `xl` uses packages (`xlang.toml`, `xlang.lock`), so a released earlier `xl` builds the new one: `scripts/build.sh` downloads that release once, checks its SHA-256, installs the packages with it and builds. `XLC` and `XLANG_STD` name the compiler and the stdlib, else the active ones are used:

```bash
scripts/build.sh '-DxlVersion="1.0.0-dev"' -O2 -o xl
test/run.sh ./xl <xlc> <std>
```

If that release does not work, the compiler and git are enough: `scripts/build.sh --plain <xlc> <std> -o xl` clones the packages at the commits of `xlang.lock` and passes them to `xlc` with `-M`. Once the packages are there, neither way uses the network.

## Status

`xl` is a release candidate (the newest one is on the [releases page](https://github.com/hasirciogluhq/xlang/releases)); the language and the compiler are pre-1.0. The `main` branch carries no backward compatibility: when behavior changes, the old form is removed from code, tests and docs. Open gaps are recorded in the [known limitations](https://hasirciogluhq.github.io/xlang-docs/compiler/limitations/), and what comes next in the [roadmap](ROADMAP.md).

## Releases

Releases are made by [release-please](https://github.com/googleapis/release-please) from [Conventional Commits](https://www.conventionalcommits.org/) on `main` (`feat(pkg): ...`, `fix(lc): ...`). It keeps a release pull request open; merging it writes `CHANGELOG.md`, sets the tag in the install commands above, tags the merge commit and starts `.github/workflows/release.yml`, which tests the tag, attaches the archives and publishes the release, a draft until then.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Report vulnerabilities as described in [SECURITY.md](SECURITY.md). This project follows the [Code of Conduct](CODE_OF_CONDUCT.md).

## License

Licensed under the [Apache License, Version 2.0](LICENSE).
