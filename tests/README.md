# Tests

There are two kinds, and they are kept apart on purpose.

| | Unit tests, `make test` | Integration tests, `make test-integration` |
|---|---|---|
| What runs | pwdless, with a fake `security` and a fake `ssh` from `tests/fixtures/` | the real ssh, the real `security`, the real Keychain, against an SSH server on 127.0.0.1 |
| What they prove | every decision pwdless makes, fast | that the password really gets from the Keychain through ssh to a server, with nobody at a terminal |
| What they touch | nothing outside the test directory | nothing outside a temporary HOME |
| What they need | bats-core | macOS, `python3` and paramiko, which the Makefile installs into `.venv` |

`make check` is `make lint` plus `make test`. `make lint` also needs shellcheck, shfmt, fish and zsh.

## How the unit tests stay away from your machine

`HOME` points at a temporary directory, and `PATH` has the fakes in front. The fake `security`
keeps its items in a file and logs every call's arguments; it behaves like the real one where the
real one is surprising, see below. The fake `ssh` answers `-G` by asking the real ssh about the
test configuration, and records everything else instead of connecting.

## How the integration tests stay away from your machine

Each test gets a fresh directory `/tmp/pwdless-it.XXXXXX` as `HOME`, with a Keychain and an SSH
server of its own. Three things make that work, and each of them was learned the hard way:

- **OpenSSH does not read `$HOME`.** It takes the home directory from the account database. So the
  ssh on `PATH` is a wrapper (`tests/fixtures/sshd/ssh`) that runs the real ssh with the test
  configuration, and `it_add` writes the test options into each host's file as well: the ssh that
  ssh itself starts for a `ProxyJump` runs the real binary and would otherwise use the real
  `~/.ssh` of whoever runs the tests.
- **The `security` command does read `$HOME`.** With the test HOME it works on a temporary Keychain,
  created in `$HOME/Library/Keychains` and unlocked before being selected as the test default.
  The test sets its search list to that keychain and deletes it at teardown.
- **Trusting a host key is a person's decision.** The tests normally trust the test server's key
  up front with `ssh-keyscan`. The installed CLI test uses macOS's `expect` in a pseudoterminal to
  confirm the loopback server's host key through the real prompt before testing connection reuse.

The path is short because a control socket's path has to stay under 104 bytes on macOS.

The server is `tests/sshd_stub.py`. It accepts one user with a password, one through
keyboard-interactive only, and forwards connections for the jump host tests.

## Running them

```
make check
make test-integration
bats tests/test/unit/add.bats                     # one file
bats tests/test/integration/connect.bats -f jump  # the tests whose name matches a regex
```

## Limits

- macOS only. There is no `security` anywhere else.
- The tests run on the bash 3.2 that comes with macOS. No bash 4.
- The fish completions are checked for syntax by `make lint`, and were tried by hand in a fish
  session. The zsh and bash completions have had the syntax check only.
- The guard for AI coding tools is matched against sample tool calls, not against a running tool.
