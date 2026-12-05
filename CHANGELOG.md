# Changelog

pwdless follows [Semantic Versioning](https://semver.org/) and the layout of
[Keep a Changelog](https://keepachangelog.com/).

## [Unreleased]

## [0.1.0] - 2026-12-05

### Added

- `pwdless add`, `pwdless passwd`, `pwdless rm` and `pwdless list`: host definitions in
  `~/.config/pwdless/hosts/`, passwords in the macOS Keychain.
- `pwdless <alias> [command...]`: connects without a prompt, by handing ssh the password through
  ssh's own askpass mechanism. A wrong password is sent once.
- `pwdless doctor`, `pwdless sync init`, `pwdless uninstall`, and `install.sh`.
- Completions for fish, zsh and bash.
- `contrib/agent-guard.sh`, a hook for AI coding tools: it refuses to read passwords out of the
  Keychain and to connect to a host that pwdless manages, unless the host is allowed.
- Documentation: a threat model, notes on syncing between Macs, and on AI coding tools.
- Tests: unit tests with a fake `security` and a fake `ssh`; integration tests with the real ssh
  and the real Keychain against a local SSH server.
- A CI workflow for GitHub Actions and a Homebrew formula.

### Fixed

- Replace the SSH config atomically in `add` and `uninstall`. Preserve symlinks, existing permissions,
  and the original config if the replacement fails.
