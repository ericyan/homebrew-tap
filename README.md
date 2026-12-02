# homebrew-tap

This tap provides Homebrew formulas for [`herdr-core`](https://github.com/herdrdev/herdr-core) and [`mise`](https://mise.jdx.dev/). Both install prebuilt upstream binaries for Apple Silicon macOS; Linuxbrew and Intel Macs are not supported.

## Install

```sh
brew tap ericyan/tap
brew install ericyan/tap/herdr-core ericyan/tap/mise
```

Use `ericyan/tap/mise` to select this formula; `mise` is also available in Homebrew Core.

## Upgrade

```sh
brew update
brew upgrade ericyan/tap/herdr-core ericyan/tap/mise
```

## Maintainance

Formula templates in `templates/` are the source of truth. Generate a formula from the latest upstream release with:

```sh
ruby scripts/generate herdr-core
ruby scripts/generate mise
```

GitHub Actions checks for updates daily or on manual dispatch, opening a separate pull request for each formula. Pull requests run formula checks on Apple Silicon macOS.
