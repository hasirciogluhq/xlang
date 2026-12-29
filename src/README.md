# src: the `xl` tool

`xl` is written in xlang and uses packages (`xlang.toml`, `xlang.lock` at the root): xl-fiber and xl-http for downloads,
xl-archive for tar.gz and ZIP. A released earlier `xl`, the bootstrap, installs them and builds the new one:

```bash
scripts/build.sh '-DxlVersion="1.0.0-dev"' -o xl       # with XLC and XLANG_STD, or the bootstrap's active toolchain
scripts/build.sh --plain <xlc> <std> -o xl             # without any xl: git and the compiler
```

The bootstrap release and the SHA-256 of its archives are pinned in `scripts/build.sh`; `XL_BOOTSTRAP=<path>` names another
`xl`. Move the pin only to a published release, and keep the sources buildable by it.

Without `-DxlVersion` the binary reports `0.0.0-dev`. Tests: `test/run.sh <xl> <xlc> <std>` (every command and the inline tests,
no network once the packages are there; `xl test` runs the inline tests alone, after `xl pkg install`; the third argument is the stdlib import root, the directory holding `index.xl`); CI and
releases: `.github/workflows/ci.yml`, `release.yml`. The commands are documented in the repository
[xlang-docs](https://github.com/hasirciogluhq/xlang-docs), which comments here name as `xlang-docs/`: `compiler/cli.md`,
`packages.md` and `install.md`.

| Path | Content |
| --- | --- |
| `main.xl` | entry point: dispatches `run`, `build`, `check`, `test`, `watch`, `task`, `env`, `clean`, `fmt`, `new`, `init`, `pkg`, `search`, `install`, `uninstall`, `lc`, `std`, `sysroot`, `docs`, `mcp`, `completion`, `self-update`, `version`, `help` |
| `core/problem.xl` | `Problem` (code, message, fix) and the `Done`/`fail`/`finish` helpers every command returns through |
| `core/host.xl` | OS and CPU names, `$XLANG_HOME`, environment variables, path joining |
| `core/proc.xl` | `Line`: a child process command line; `call` (inherit stdio), `capture` (collect stdout) and `callLines` (stderr line by line) |
| `core/git.xl` | `git ls-remote` (tags, branch heads), `git clone` of a tag and a shallow fetch of one commit |
| `core/tag.xl` | release tags and version specs (`latest`, `v3`, `v3.4`, `v3.4.1`) and choosing among a repository's tags |
| `core/scan.xl` | the TOML subset xl reads: keys, strings, inline tables, one-line string arrays |
| `core/json.xl` | reading JSON of others: a checked text, and views of its values in which what is missing reads as empty |
| `core/text.xl` | text for a terminal (no control characters) and for a path or URL (percent encoding) |
| `core/options.xl` | the options of a command that have a value: `--limit 5`, `--limit=5` |
| `core/suggest.xl` | "did you mean": the known name closest to a mistyped one |
| `core/store.xl` | atomic file writes (temporary file, then rename) |
| `core/release.xl` | GitHub release assets (or `$XLANG_MIRROR`), `checksums.txt` verification, choice of the newest published release, `.tar.gz`/`.zip` unpacking |
| `core/version.xl` | `VERSION` from `-DxlVersion` |
| `download/fetch.xl` | downloads of `xl`: a document into memory, or a file checked against its SHA-256; the answer of an API with its status; redirects, retries, time and size limits |
| `download/stream.xl` | one TCP or TLS connection (xl-fiber) as the byte stream of xl-http, with a limit on every wait |
| `download/rules.xl` | why a download failed, what is tried again, and where a redirect leads |
| `pkg/manifest.xl` | `xlang.toml`: the `[dependencies]` table (version, tag, branch, rev, source, path) and `[package] root` and `edition`, edited line by line so comments and other tables survive |
| `pkg/lock.xl` | `xlang.lock`: one `[[package]]` per resolved repository, with the short names it was resolved from |
| `pkg/names.xl` | what the short names in `xlang.toml` stand for: from the lock, else the index, and one meaning for each name in a build |
| `pkg/resolve.xl` | minimal version selection over the dependency graph |
| `pkg/store.xl` | the package store `$XLANG_HOME/pkg`, shared by all projects: the directory of a package, downloading, the commit check, emptying it |
| `pkg/spec.xl` | what a person writes for a package: a repository path or a short name, with an optional `@ref` |
| `pkg/source.xl` | the files of a package version and the text of one, for `xl mcp` |
| `pkg/command.xl` | `xl pkg add|install|update|remove|info|list|tree|outdated|clean` |
| `pkg/report.xl` | the reports of `xl pkg tree` and `xl pkg outdated` |
| `registry/index.xl` | the package index (<https://xl-packages.hasircioglu.workers.dev>, `$XL_REGISTRY`): the only module that talks to its API |
| `registry/answer.xl` | its answers read and checked |
| `registry/guard.xl` | what an install asks it: the repository of a short name, the commit of a version, known vulnerabilities, a name that changed hands |
| `registry/command.xl` | `xl search` and `xl pkg info` |
| `docs/index.xl` | the documentation site (`$XL_DOCS`): its search index and its pages as Markdown, kept in `$XLANG_HOME/cache/docs` for a day |
| `docs/search.xl` | ranking the pages for some words |
| `docs/command.xl` | `xl docs` |
| `mcp/protocol.xl` | the messages of the Model Context Protocol, of revision 2026-07-28 and of the older ones with `initialize` |
| `mcp/tools.xl` | its tools: their table, the check of a call, what each does |
| `mcp/command.xl` | `xl mcp`: the server on stdin and stdout |
| `program/command.xl` | `xl install` and `xl uninstall`: programs built from git into `$XLANG_HOME/bin`, recorded in `$XLANG_HOME/programs.lock` |
| `lc/toolchain.xl` | installed compilers and stdlibs under `$XLANG_HOME`, the active pair, `$XLC`/`$XLANG_STD` |
| `lc/command.xl` | `xl lc install|update|list|use|remove|clean` (the compiler) |
| `stdlib/command.xl` | `xl std install|update|list|use|remove|clean` (the standard library) |
| `sysroot/source.xl` | Microsoft's libraries for a Windows sysroot: the NuGet packages of the SDK and the WDK (pinned SHA-256), the C runtime of the Visual Studio channel, and which file of which archive is kept |
| `sysroot/command.xl` | `xl sysroot install|list|remove` |
| `build/setup.xl` | the build environment of one file: toolchain, package roots, language editions, `xlang.local.toml` |
| `build/clash.xl` | refuses a short name that hides a module of the project, a package or the stdlib from xlc |
| `build/command.xl` | `xl check|build|run|env` |
| `build/cache.xl` | the build cache: its two directories, which builds use it, `xl clean` |
| `build/abilities.xl` | which options the compiler knows, from its `--help` |
| `build/flags.xl` | reading xlc's flags on a command line of xl |
| `build/scratch.xl` | the temporary directories of the executables of `run`, `watch` and `test` |
| `build/progress.xl` | what a build shows: the events of `xlc --progress=json` read and drawn |
| `build/test.xl` | `xl test`: selecting `*.test.xl` files, building and running them several at a time, the report |
| `build/inline.xl` | `xl test`, inline part: each program root (`index.xl`, `main.xl`) built with `xlc --test`, run with `--format=json`, each result printed as its line arrives, a crashed run restarted after the test it died in |
| `fmt/format.xl` | the formatter's engine: the indent of each line (blocks, lines that go on with a statement, `#if` branches), the columns of comments, blank lines |
| `fmt/line.xl` | one source line for the engine: the spacing within the code, the comment, the brackets |
| `fmt/command.xl` | `xl fmt`: the files, `--check`, `--diff`, `--stdin`, `--indent`, and the `[fmt]` table of xlang.toml |
| `watch/command.xl` | `xl watch`: `run`, `build`, `check` or `test` again whenever a source changes |
| `watch/files.xl` | which files are watched, and noticing that one changed |
| `task/command.xl` | `xl task`: the `[scripts]` table of xlang.toml, run by the system's shell |
| `new/command.xl` | `xl new` and `xl init`: a scaffolded project (xlang.toml with `[package] root = "src"` and the newest `edition`, `src/main.xl` or `src/lib.xl` + `src/index.xl`, `.gitignore`); the kind is asked on a terminal, `main` without one |
| `complete/command.xl` | `xl completion`, and `xl __complete`, which its scripts call for the candidates |
| `complete/table.xl` | what completion offers: the commands, the kinds of their arguments, their flags |
| `complete/shells.xl` | the scripts for bash, zsh, fish and PowerShell |
| `new/ci.xl` | `--ci` of both: the GitHub workflows that call `.github/workflows/xl-ci.yml`, `xl-release.yml` and `xl-publish.yml`, and the release-please files |
| `self/command.xl` | `xl self-update` |
