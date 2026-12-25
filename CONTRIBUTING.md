# Contributing to xlang

xlang is licensed under the [Apache License 2.0](LICENSE). Unless you state otherwise, any contribution you submit is licensed under the same terms (Apache-2.0 §5).

## Repositories

| Repository | Content |
| --- | --- |
| [xlang](https://github.com/hasirciogluhq/xlang) | CLI, tooling, build, integration (this repository) |
| [xlc](https://github.com/hasirciogluhq/xlc) | the compiler |
| [xl-std](https://github.com/hasirciogluhq/xl-std) | the standard library and its tests |
| [xlang-docs](https://github.com/hasirciogluhq/xlang-docs) | documentation site |
| [xl-vscode](https://github.com/hasirciogluhq/xl-vscode) | VS Code extension |

Open an issue or pull request in the repository the change belongs to. Library and compiler rules are in [`CLAUDE.md`](CLAUDE.md); read the stdlib and compiler sections before changing them.

## Workflow

1. Open an issue first for large changes or new language features.
2. Fork, branch from `main`, keep the change focused.
3. Build and run the tests of what you changed (see the [README](README.md#build)); run the full suites once before opening the PR.
4. Update the affected documentation in [xlang-docs](https://github.com/hasirciogluhq/xlang-docs) with the change.
5. Open a pull request against `main` and fill in the template. A maintainer review is required.

Behavior changes on `main` remove the old form completely; there are no compatibility layers.

## Commits

Write [Conventional Commits](https://www.conventionalcommits.org/) with the area as the scope (`feat(pkg): ...`, `fix(lc): ...`): an English subject of at most 72 characters in the imperative mood, the why in the body. release-please builds the version and `CHANGELOG.md` from them; neither is edited by hand.

## Security and conduct

Report vulnerabilities privately as described in [SECURITY.md](SECURITY.md). Participation is governed by the [Code of Conduct](CODE_OF_CONDUCT.md).
