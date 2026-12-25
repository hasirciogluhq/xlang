# Roadmap

What comes next for xlang, in order. Written on 2026-12-25, when the newest releases were `xl` 1.0.0-rc.12, `xlc` 1.0.0-rc.19 and `xl-std` 1.9.0. Gaps in what already exists are listed in the [known limitations](xlang-docs/src/content/docs/known-limitations.md); an item leaves this file when it is released.

**State** is one of: *ready* (can start now), *waiting* (needs the named release or work first), *partly done*, *planned* (not designed in detail yet).

## 1. Follow the compiler to rc.20

xlc 1.0.0-rc.20 changes and adds syntax. What depends on it moves with it.

| Item | Why | Where | Depends on | State |
| --- | --- | --- | --- | --- |
| Editor grammars for `fn(c)(...)`, `static fn` and `super.init(...)` | new syntax is highlighted wrongly, and the grammar check of xl-zed fails on it | xl-vscode, xl-zed | xlc rc.20 | waiting |
| Editor grammars for `@threadLocal` and `@weak` | the same | xl-vscode, xl-zed | the xlc release after rc.20 | waiting |
| Win32 callbacks as `fn(c)(...)` | `wndProc` and the monitor callbacks are plain xlang functions, which the new compiler no longer passes to C | xl-window | xlc rc.20 | waiting |
| Closures that capture | `xl-retry` takes only closures that capture nothing | xl-retry | xlc rc.20 | waiting |
| `sleepMs` of the stdlib | the packages carry a sleep of their own | xl-retry, xl-limit | xl-std 1.10.0 (`sleepMs` is on its `main`) | waiting |
| Threads with a thread-local block of their own | all threads of a Linux program share one block | xl-std | the xlc release with `@threadLocal` | waiting |

## 2. Gaps in the standard library

| Item | Why | Where | Depends on | State |
| --- | --- | --- | --- | --- |
| UTF-8 console on Windows | the console's code page is never set, so letters outside ASCII, Turkish ones included, can come out garbled | xl-std | nothing | ready, first |
| Raw keyboard input and terminal size | every terminal program needs them; `xl-prompt` has them for all three systems | xl-std, from xl-prompt | nothing | ready |
| `assert` as a `macro` | it still uses the older `define` form, which the compiler will then drop | xl-std, then xlc | nothing | ready |
| `HashKey` for the integer types | a map keyed by an integer needs a wrapper such as `I32Key` today | xl-std | nothing | ready |
| A test of `@hashKey` on a generic type | derived keys are tested on plain types only | xl-std | nothing | ready |

## 3. HTTPS in xl-web

The framework speaks HTTP only and needs a proxy in front. It gets TLS from `xl-xls`, xlang's own TLS library, over the streams of `xl-fiber`.

- **Where:** xl-web.
- **Depends on:** `xl-xls`, released as 0.1.1.
- **State:** ready.

## 4. `xl` commands, phase 2: quality

Phase 1 is done: `xl task`, `xl watch`, `xl install`, `xl completion`, `xl pkg tree` and `xl pkg outdated`.

| Command | What it does | Compare | Where | Depends on | State |
| --- | --- | --- | --- | --- | --- |
| `xl bench` | measures functions and compares with the run before | `go test -bench` | xl, xl-std | nothing | planned |
| `xl test --coverage` | shows the lines the tests reach | `go test -cover` | xl, xlc | counters written by the compiler | planned |
| `xl lint` | finds suspicious code; `--fix` repairs it | clippy, `go vet` | xl, xlc | nothing | planned |
| `xl doc` | makes a documentation site from the doc comments | `cargo doc` | xl | nothing | planned |

## 5. xl-rpc

A server and a client for typed calls between programs, on `xl-fiber` and `xl-xls`.

- **Where:** a new package, `xl-rpc`.
- **Depends on:** `xl-ulak`, the typed messages (in work, not released).
- **State:** waiting.

## 6. `xl` commands, phase 3: scale

| Command | What it does | Compare | Where | Depends on | State |
| --- | --- | --- | --- | --- | --- |
| Workspaces | several packages in one repository, built and tested together | cargo workspaces | xl | nothing | planned |
| `xl search` | finds packages | crates.io, pkg.go.dev | xl | an index of the packages | planned |
| `xl audit` | reports dependencies with known vulnerabilities | `cargo audit`, `govulncheck` | xl | a list of advisories | planned |
| `xl fuzz` | looks for failures with generated input | `go test -fuzz` | xl, xl-std | nothing | planned |
| `xl verify` | proves the contracts of a program through `xlc --verify`; none of cargo, go, zig and bun has it built in | | xl | nothing | planned |

## 7. New packages

One small package per repository, as with the existing ones.

| Package | What it is | State |
| --- | --- | --- |
| `xl-log` | structured logging | planned |
| `xl-redis` | a Redis client on xl-fiber | planned |
| `xl-ws` | WebSocket server and client, also for xl-web | planned |
| `xl-sqlite` | SQLite databases | planned |

## 8. HTTP/2 and gRPC

HTTP/2 for servers and clients, then gRPC on top of it, so that xlang programs can talk to existing services.

- **Where:** xl-std or a package of its own; not decided.
- **Depends on:** protocol negotiation (ALPN) in `xl-xls` for HTTP/2 over TLS; Protobuf encoding (`xl-proto`, not released) for gRPC.
- **State:** planned.

## Platforms, language and distribution

Not in the order above; each can go in between.

| Item | Why | Where | Depends on | State |
| --- | --- | --- | --- | --- |
| macOS in CI, and macOS binaries | both are off because the runners' queue is too long; the last compiler for a Mac is rc.18, and newer macOS code is only type-checked | every repository with a `macos-off` mark in `.github` | runner capacity | waiting |
| Const generics | types with a number as a parameter, such as `Matrix<4, 4>` | xlc | nothing | planned |
| Cortex-M0 and Cortex-M33 | the compiler supports Cortex-M3, M4 and M7 only | xlc | nothing | planned |
| Open VSX | editors built on VS Code, such as VSCodium and Cursor, install from there | xl-vscode | an account with the namespace; the publishing job exists | waiting |
| Zed's extension registry | the extension is installed by hand until Zed lists it | xl-zed | a pull request to `zed-industries/extensions`, which a person has to open | waiting |
