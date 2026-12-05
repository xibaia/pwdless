# pwdless

Zero-prompt SSH for hosts that only accept a password. The passwords stay in the macOS Keychain.

*pwdless*, as in *passwordless*.

Some machines cannot be logged into with a key: company policy, a freshly created cloud VM, a
device with public-key login switched off. Until now that meant typing the password every time, or
putting it in a file, on a command line, or into `sshpass`. pwdless does neither. Add the host once,
type the password once, and from then on `pwdless <alias>` logs in without asking, in a terminal,
from a script, or from an agent.

> If the host accepts keys, use keys and stop reading. pwdless is for the hosts that do not.

## What it does

```
$ pwdless add buildbox
Host (IP address or domain name): 203.0.113.10
User [kim]: deploy
password data for new item:        ← typed once; macOS stores it in the Keychain
retype password for new item:
Added 'buildbox'. Connect with: pwdless buildbox

$ pwdless buildbox uname -a           ← no prompt
$ pwdless buildbox                    ← interactive login
$ pwdless list
HOST      USER@HOST:PORT            PASSWORD  CONNECTION
buildbox  deploy@203.0.113.10:22   stored    reusable
```

pwdless writes each host to its own file under `~/.config/pwdless/hosts/` and makes ssh read those
files through a single `Include` line at the top of `~/.ssh/config`. Everything that talks to ssh
works with the alias too: `scp`, `rsync`, `git`, an IDE. A connection stays reusable for a while
(`--persist`, 4 hours by default), and those tools ride on it without a password as well.

## What it does not do

pwdless keeps the password off your disk and out of your command lines, shell history and process
lists, and away from anything that merely reads files. It does **not** stop another program that
runs as you from fetching the password out of the Keychain: the Keychain is there for your own
programs. Read [the threat model](docs/threat-model.md) before you rely on it, and
[how to keep the passwords away from an AI coding tool](docs/agent-guard.md).

## Requirements

macOS, with OpenSSH 8.4 or newer. `pwdless doctor` tells you when the ssh is too old. Developed and
tested on macOS 15.

## Install

### Homebrew

```sh
brew tap xibaia/pwdless https://github.com/xibaia/pwdless
brew install xibaia/pwdless/pwdless
```

Remove this installation with `brew uninstall xibaia/pwdless/pwdless`.

### From a checkout

```
git clone https://github.com/xibaia/pwdless.git
sh pwdless/install.sh
```

This copies pwdless to `~/.local/share/pwdless`, links it into `/opt/homebrew/bin`, `/usr/local/bin` or
`~/.local/bin`, and installs completions for the shells it finds on the machine. Running it again
is safe, which is all it takes to set pwdless up on another Mac. `sh install.sh --prefix DIR` puts
the launcher somewhere else.

## Use

| Command | What it does |
|---|---|
| `pwdless <alias> [command...]` | Connect to a host, or run one command on it |
| `pwdless add <alias>` | Add a host and store its password.<br>`--host`, `--user`, `--port`, `--persist` |
| `pwdless list` | List hosts, with whether the password is stored and a connection is reusable |
| `pwdless passwd <alias>` | Store a new password |
| `pwdless rm <alias>` | Remove a host and its stored password |
| `pwdless doctor` | Check the installation and every host |
| `pwdless sync init <dir>` | Move the host definitions to a directory that syncs |
| `pwdless uninstall` | Remove an `install.sh` installation and keep hosts and passwords |

pwdless takes no ssh options of its own. Everything after the alias is the command for the remote
host, so nothing can be slipped in that sends the connection elsewhere or switches off the check
of the host key. Options belong to plain `ssh <alias>`, which knows the alias as well.

Without a terminal, `pwdless add` and `pwdless passwd` take the password from standard input, as two
identical lines:

```
printf '%s\n%s\n' "$PASSWORD" "$PASSWORD" | pwdless add buildbox --host 203.0.113.10 --user deploy
```

Anything else, a single line or none at all, is refused: an empty password would look like success
and fail only when you connect.

Two things are left to a person, on purpose:

- **The first connection to a host** asks you to confirm its host key, as ssh always does. Do it
  once in a terminal with `pwdless <alias>`. With nobody to ask, the connection fails.
- **A jump host that pwdless manages** gets no password from pwdless. Connect to the jump host first,
  then to the destination while that connection is reusable, or give the jump host a key.

## Several Macs

`pwdless sync init <dir>` moves the host definitions to any directory that syncs: iCloud Drive, a git
repository, Syncthing. Passwords travel with iCloud Keychain, if you have that turned on. Details
are in [docs/sync.md](docs/sync.md).

## How it works

1. `pwdless add` stores the password with macOS's own `security` command, which asks for it on the
   terminal itself. pwdless never sees it. The host goes into `~/.config/pwdless/hosts/<alias>.conf`,
   an ordinary ssh config snippet that you may edit.
2. `pwdless <alias>` replaces itself with `ssh`, after setting `SSH_ASKPASS=pwdless` and
   `SSH_ASKPASS_REQUIRE=force`. From then on ssh is the program you are talking to.
3. When ssh needs the password it starts `pwdless` as its askpass program, exactly as it would ask a
   person. That pwdless answers with the password from the Keychain, after checking that
   - the asking process is the very ssh process that pwdless started, and
   - the password is meant for the host pwdless was told to connect to.
   Any other question, such as the host key confirmation, is put to the person at the terminal.
4. A wrong password is sent once rather than three times, so servers with fail2ban do not ban you.

The reasoning behind each of these checks, and what remains possible anyway, is in
[the threat model](docs/threat-model.md).

## Development

```
make check              lint and unit tests: no Keychain, no network
make test-integration   the real ssh and the real Keychain, in a throw-away HOME, against a local test server
```

See [tests/README.md](tests/README.md) for how the tests keep away from your real configuration.

## License

[MIT](LICENSE)
