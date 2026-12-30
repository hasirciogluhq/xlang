# Changelog

## [1.0.0-rc.19](https://github.com/hasirciogluhq/xlang/compare/v1.0.0-rc.18...v1.0.0-rc.19) (2026-12-30)


### Bug Fixes

* **pkg:** refuse a version whose commit cannot be checked ([eec16b8](https://github.com/hasirciogluhq/xlang/commit/eec16b8fe73354eda8e8b09cb1ff4c5f274c69d7))

## [1.0.0-rc.18](https://github.com/hasirciogluhq/xlang/compare/v1.0.0-rc.17...v1.0.0-rc.18) (2026-12-29)


### Features

* **docs:** search the documentation and read its pages ([cd4ba95](https://github.com/hasirciogluhq/xlang/commit/cd4ba95c0a3ad2aa5f2d93f350d96dffc7ce52e8))
* **mcp:** serve the documentation and the packages to AI agents ([a993fda](https://github.com/hasirciogluhq/xlang/commit/a993fda4d69dbe7e62668dcecd7f67e8ec00885c))
* **new:** --ci writes the workflow that publishes to the package index ([5455af9](https://github.com/hasirciogluhq/xlang/commit/5455af95f08f5a1abb20eb424f7e09b283b40c35))
* **pkg:** ask the package index for short names, commits and vulnerabilities ([cb44f50](https://github.com/hasirciogluhq/xlang/commit/cb44f5037af2d5c48c108a81cc07b9c512dc6414))
* **pkg:** short names of the package index in xlang.toml ([cfeb073](https://github.com/hasirciogluhq/xlang/commit/cfeb073014a4856662c098a84237a2e1a78e1985))


### Bug Fixes

* **docs:** show page addresses that Git Bash leaves alone ([a088f7a](https://github.com/hasirciogluhq/xlang/commit/a088f7aff42447799d79d094b6a8d4d244012ef8))
* **fmt:** keep texts of several lines and raw literals as they are ([a883f69](https://github.com/hasirciogluhq/xlang/commit/a883f692fffcf97444dc864d509315ca570636fb))
* **lc:** list only version tags as installed releases ([71e8781](https://github.com/hasirciogluhq/xlang/commit/71e8781d0929c0a45282e3be696e8845285e7213))
* **mcp:** show the configuration with single braces ([9b574b7](https://github.com/hasirciogluhq/xlang/commit/9b574b7325048a548295b314c350241935341be2))
* **watch:** build with xl-std 2.3 ([d69067d](https://github.com/hasirciogluhq/xlang/commit/d69067dd5f8781acfa5e95c713d604ac3eea0f1c))

## [1.0.0-rc.17](https://github.com/hasirciogluhq/xlang/compare/v1.0.0-rc.16...v1.0.0-rc.17) (2026-12-26)


### Bug Fixes

* **examples:** use xl-web v0.7.0, which builds without std/compress ([5e93fae](https://github.com/hasirciogluhq/xlang/commit/5e93fae2d238076678971cb9e311a511a5e88b46))
* **release:** pass over a newest tag whose release has no files yet ([103c692](https://github.com/hasirciogluhq/xlang/commit/103c69246bef67ccfc4da8a6d5048442fbd49794))

## [1.0.0-rc.16](https://github.com/hasirciogluhq/xlang/compare/v1.0.0-rc.15...v1.0.0-rc.16) (2026-12-26)


### Features

* **build:** keep what builds compiled for the next one ([46cfe67](https://github.com/hasirciogluhq/xlang/commit/46cfe67c329a1784269c761d2630f56d46d56c92))
* **download:** download with xl-fiber and xl-http, built by an earlier release ([1c200de](https://github.com/hasirciogluhq/xlang/commit/1c200de6cc1333834745f63540386f4511f1c89f))
* **pkg:** store packages once per user ([a11b46a](https://github.com/hasirciogluhq/xlang/commit/a11b46a3cc1514ab8a93cc5e401bd226aa6ec505))


### Bug Fixes

* **build:** unpack the bootstrap zip with the tar of Windows ([95bd563](https://github.com/hasirciogluhq/xlang/commit/95bd563afc8ccdb69b22dd7186f52d89d7e7e6d5))
* **download:** say why a connection failed, and check real HTTPS on Windows CI ([dcc9ced](https://github.com/hasirciogluhq/xlang/commit/dcc9cedd41566e9142d43ee15468be6ce3d41dac))

## [1.0.0-rc.15](https://github.com/hasirciogluhq/xlang/compare/v1.0.0-rc.14...v1.0.0-rc.15) (2026-12-25)


### Features

* **build:** show the packages and the stage being compiled ([64a2954](https://github.com/hasirciogluhq/xlang/commit/64a295489c347d53933d7ec0101c423077db4d46))

## [1.0.0-rc.14](https://github.com/hasirciogluhq/xlang/compare/v1.0.0-rc.13...v1.0.0-rc.14) (2026-12-25)


### Bug Fixes

* **completion:** the bash line to set it up works in Bash 3.2 of macOS ([d1eb697](https://github.com/hasirciogluhq/xlang/commit/d1eb697c438503a1f8cf10b19106cac56f8ed83c))
* **release:** releases have the macOS archives again ([d1eb697](https://github.com/hasirciogluhq/xlang/commit/d1eb697c438503a1f8cf10b19106cac56f8ed83c))

## [1.0.0-rc.13](https://github.com/hasirciogluhq/xlang/compare/v1.0.0-rc.12...v1.0.0-rc.13) (2026-12-25)


### Features

* **completion:** xl completion for bash, zsh, fish and PowerShell ([b22d832](https://github.com/hasirciogluhq/xlang/commit/b22d8328e79699db046369c0702d234e4412eac4))
* **install:** xl install and xl uninstall for programs from git ([b22d832](https://github.com/hasirciogluhq/xlang/commit/b22d8328e79699db046369c0702d234e4412eac4))
* **new:** a new project starts with an inline test ([b22d832](https://github.com/hasirciogluhq/xlang/commit/b22d8328e79699db046369c0702d234e4412eac4))
* **pkg:** a package's tests and examples import it by its own name ([6fbc1a2](https://github.com/hasirciogluhq/xlang/commit/6fbc1a22d345816f50ed70af0fcc227d975909b1))
* **pkg:** xl pkg tree and xl pkg outdated ([b22d832](https://github.com/hasirciogluhq/xlang/commit/b22d8328e79699db046369c0702d234e4412eac4))
* **task:** xl task runs the [scripts] of xlang.toml ([b22d832](https://github.com/hasirciogluhq/xlang/commit/b22d8328e79699db046369c0702d234e4412eac4))
* **watch:** xl watch runs, builds, checks or tests again when a source changes ([b22d832](https://github.com/hasirciogluhq/xlang/commit/b22d8328e79699db046369c0702d234e4412eac4))


### Bug Fixes

* **new:** `xl init` on Windows names the project after its directory, not the whole path ([0d71467](https://github.com/hasirciogluhq/xlang/commit/0d7146735814ffd9bac82263e237ae4509833c82))
* **pkg:** do not free the output of git twice ([b22d832](https://github.com/hasirciogluhq/xlang/commit/b22d8328e79699db046369c0702d234e4412eac4))
* **pkg:** write entries with a source, a branch or a rev again ([b22d832](https://github.com/hasirciogluhq/xlang/commit/b22d8328e79699db046369c0702d234e4412eac4))
* **uninstall:** uninstall.sh stopped when a kind of release was not installed ([b22d832](https://github.com/hasirciogluhq/xlang/commit/b22d8328e79699db046369c0702d234e4412eac4))

## [1.0.0-rc.12](https://github.com/hasirciogluhq/xlang/compare/v1.0.0-rc.11...v1.0.0-rc.12) (2026-12-25)


### Features

* **ci:** reusable workflows that test and release an xlang project ([ed02795](https://github.com/hasirciogluhq/xlang/commit/ed02795e4036d3891a325d63dd4f4b01e774a2f4))
* **new:** xl new --ci writes the workflows that test and release the project ([3408fe4](https://github.com/hasirciogluhq/xlang/commit/3408fe4d718deac9e960dee8a85c3ebdf706c874))


### Bug Fixes

* **fmt:** leave code in the usual style alone ([eca7a64](https://github.com/hasirciogluhq/xlang/commit/eca7a6460a6d4fb0b36d535180b51f7ae0cf2989))

## [1.0.0-rc.11](https://github.com/hasirciogluhq/xlang/compare/v1.0.0-rc.10...v1.0.0-rc.11) (2026-12-24)


### Features

* **build:** xl runs on xlc v1.0.0-rc.18 ([9663325](https://github.com/hasirciogluhq/xlang/commit/966332543b96cddd5ef12fb0cf2f0f2d3be93c97))
* **pkg:** xlang.toml names the language edition ([098e5dd](https://github.com/hasirciogluhq/xlang/commit/098e5dd89d2de9e5bc4130cdeba545736a71d752))
* **sysroot:** xl sysroot fetches Microsoft's libraries for Windows builds ([a3d40ca](https://github.com/hasirciogluhq/xlang/commit/a3d40ca0ce09578882cbcbd20b0b5bd7a4ecf02b))
* **sysroot:** xl sysroot fetches Microsoft's libraries for Windows builds ([4bb3b76](https://github.com/hasirciogluhq/xlang/commit/4bb3b7660db471942a96e7a6e66f61195daeb487))
* **test:** xl test runs the inline [@test](https://github.com/test) functions of the project ([bb24882](https://github.com/hasirciogluhq/xlang/commit/bb248828d694472f4a1e112b3ddccb569432d044))
* xl on xlc v1.0.0-rc.18, with language editions ([12bb469](https://github.com/hasirciogluhq/xlang/commit/12bb4699495bd3fb04b94e8867d3db5b6d6539df))


### Bug Fixes

* **examples:** every example builds and runs again ([47f6229](https://github.com/hasirciogluhq/xlang/commit/47f62291f67d7b75c733a40fe7c57b68810f67a4))
* **install:** pick the newest release that has a binary for the machine ([#4](https://github.com/hasirciogluhq/xlang/issues/4)) ([456920f](https://github.com/hasirciogluhq/xlang/commit/456920f78f5de17629489bf3423458684dc65edf))
