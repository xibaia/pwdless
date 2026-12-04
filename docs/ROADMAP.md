# Where pwdless stands, and where it is going

## Why pwdless exists

Some hosts accept a password and nothing else: company policy, a fresh cloud VM, a machine with
public-key login switched off. For those, the choice was between typing the password every time
and putting it where it can be read: a file, `sshpass`, an environment variable, a chat with an
AI tool. pwdless is the way out. The password goes into the macOS Keychain once and is handed to ssh
through ssh's own askpass mechanism, where no file, history, process list or transcript sees it.

The name reads as *passwordless*. It was checked against Homebrew, npm, crates.io, PyPI and GitHub
before it was taken: nothing else answers to it.

The decisions behind the shape of it are in [the first architecture decision record](adr/0001-project-init.md).

## Milestones

| | Milestone | State |
|---|---|---|
| M0 | Repository, lint and test tooling | done |
| M1 | `add`, `connect`, `passwd`, `rm`, `list` with Keychain storage | done |
| M2 | `doctor`, completions for fish, zsh and bash, `install.sh`, `sync init`, `uninstall` | done |
| M3 | Documentation, threat model, guard for AI coding tools, CI workflow, Homebrew formula | written. CI and formula have not run anywhere but here. |
| M4 | Publish: push, tag `v0.1.0`, fill in the formula's checksum | not started |

## State on 2026-12-04

Everything in M0 to M3 is in this repository. On the machine it was developed on
(macOS 15, OpenSSH 9.9):

- `make lint` passes.
- `make test`: 83 unit tests pass.
- `make test-integration`: 10 integration tests pass, with the real ssh and the real Keychain.
- A run by hand through the whole product: install, add, doctor, connect, connect again over the
  reusable connection, rm, uninstall.

Not verified, in any form:

- The CI workflow on GitHub.
- The Homebrew formula. It has a placeholder for the checksum, which can only be computed once
  there is a tag.
- Tab completion in zsh and in bash.
- The guard for AI coding tools in a running AI tool. It is matched against sample tool calls.
- Anything on Linux. The code avoids bash 4 features, but there is no `security` to talk to.

## Code review before the first commit

The whole repository was reviewed on 2026-12-04, before anything was committed. Nothing critical,
nothing high. Four findings were fixed, each with a test:

- **`pwdless sync init` could nest the data directory inside itself.** Given a directory under
  `~/.config/pwdless`, the copy went into the directory it was copying from, until the path grew too
  long. Such a directory is refused now, and the data directory is left as it was.
- **A Keychain item was tied to the login user as well as to the alias.** After `User` was changed
  in a host file, `pwdless passwd` put the new password beside the old one, and the old one kept
  being found. The item's account name is the alias now, and the new password replaces the old one.
- **The documentation said that `pwdless <alias>` passes options on to ssh.** It does not: everything
  after the alias is the remote command. That is deliberate, and the safer way round: an option
  could send the connection, and with it the password, to another host. The documentation was
  wrong, the code was right, and there is a test on it now.
- **A `~/.ssh` created by pwdless was readable by other users.** It is created with mode 700, as ssh
  does.

Known, and left for later:

- `~/.ssh/config` is rewritten in place, truncated and then written, so that a symlink to it
  stays intact. A crash in between loses the file. `pwdless add` keeps a copy beside it, as
  `.pwdless-bak`; `pwdless uninstall` does not.
- The zsh completion file goes to one of two directories, depending on whether oh-my-zsh is
  installed. Install and uninstall disagree when that changes in between.

## Next steps

1. Push the repository. It takes a login as its owner on the machine that pushes.
2. Turn on private vulnerability reporting in the repository settings. `SECURITY.md` sends people
   there.
3. Decide on the architecture decision record. It is a proposal until its owner accepts it.
4. Tag `v0.1.0`, compute the checksum of the tarball, put it into `Formula/pwdless.rb`, run
   `brew audit`. Until then the formula cannot install anything.
5. Watch the first CI run. Both jobs are a guess at what GitHub's macOS runners have installed.

## Later

- A compiled helper in place of the shell script that answers ssh. It could be the only program the
  Keychain item trusts, which closes the largest gap in [the threat model](threat-model.md).
- `pwdless sync` for more than setting the directory up: a status, and a way back.
- A Linux port. It would need another keyring, and the test setup around `$HOME` would change.
- Real tests for the zsh and bash completions.

## Development notes

What is easy to get wrong, in the order in which it went wrong.

**`security add-generic-password -w` without a terminal stores an empty password and reports
success** whenever its two lines of input are missing, empty or different. pwdless reads the two lines
itself and refuses anything but two identical, non-empty ones. The fake `security` of the unit
tests reproduces the real behavior; an earlier fake was stricter and hid the problem.

**OpenSSH ignores `$HOME`.** The home directory comes from the account database. A redirected
`HOME` isolates the Keychain, not ssh. The tests pin ssh with `-F` and options in the host files.

**A Keychain item made by `security` may be read by any program of the user's**, through
`security`, without a prompt. That is a property of the Keychain, not a bug in pwdless, and it is why
[the threat model](threat-model.md) says what it says. An earlier description of pwdless promised a
prompt that never comes.

**A `ProxyJump` starts a second ssh**, the real binary from its own path rather than from `PATH`,
with the same environment. Without the PID check in the askpass, the password of the destination
would be offered to the jump host. Without `require_usable_jump_hosts`, the failure is one opaque
line from ssh.

**`ps -o comm=` reports a path on macOS and a bare name on Linux.** Compare the names.

**`/bin/bash` on macOS is 3.2.** No `mapfile`, no `$BASHPID`. Regular expressions go into a
variable before `[[ =~ ]]`. `${var//pattern/replacement}` with quotes inside it is accepted by
bash 3.2 and rejected by shfmt and shellcheck: use `sed`. A bracket expression like
`[a-zA-Z0-9._-]` in a UTF-8 locale lets `ünïcode` through: validate in the `C` locale.

**bats runs every test with `set -e`.** Write `cmd || status=$?`, not `cmd; status=$?`. And `$status`
is set by `run` only.

**An interactive `security add-generic-password` ignores the keychain it is given** and writes to
the default one. The integration tests therefore make a temporary keychain the default one, rather
than naming it. The first attempt left four items in the developer's real login Keychain; they were
removed by hand.

**A control socket's path has to stay under 104 bytes on macOS.** Keep the test directories short.

**fish completions can be tried without a terminal:** `fish --no-config -c 'source completions/pwdless.fish; complete -C "pwdless ")'`.

**A review finding needs an experiment before it is a finding.** The review suspected that
`pwdless <alias> -o HostName=...` would send the password to another host through keyboard-interactive
authentication. A probe against the test server showed the opposite: ssh takes everything after
the alias as the remote command, because of the `--` that pwdless puts in front of it. The
documentation was what needed fixing.
